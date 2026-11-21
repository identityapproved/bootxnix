# Intercepting proxies: ZAP + mitmproxy (no Burp by choice, see tooling/web.nix).
#
# Installing them was never the missing piece - a proxy you cannot trust and
# cannot select is not usable. This module owns the three things that were
# missing:
#   1. CA trust. Both tools mint their own root CA on first run, under $HOME.
#      Firefox and Zen keep their own trust store and read the paths below
#      through the `Certificates` policy (modules/browsers.nix); Chromium and
#      Brave read the per-user NSS db, which only `certutil` can write - that is
#      the `proxyca` shell function in config/zsh/rc.d/36-proxy.zsh.
#   2. A way to select a proxy. No extension (FoxyProxy imports never took):
#      `brave-proxy` / `chromium-proxy` run a separate, extension-free profile
#      routed by an editable PAC file seeded from /etc/bootxnix/proxy.pac,
#      generated here from the ports so there is one source of truth.
#   3. The Java/AWT environment. ZAP is Swing, dwm is non-reparenting, and AWT
#      assumes the WM reparents its windows - without _JAVA_AWT_WM_NONREPARENTING
#      ZAP comes up as a blank white rectangle that still reacts to clicks.
{ config, lib, pkgs, ... }:
let
  user = config.bootxnix.user;
  home = config.users.users.${user}.home;
  group = config.users.users.${user}.group;
  ports = config.bootxnix.proxyPorts;

  pick = name: lib.optional (builtins.hasAttr name pkgs) pkgs.${name};

  # PAC template for the proxied browser launchers below. The catch-all lists
  # both proxies as alternatives, not a chain: whichever one is running gets
  # the traffic, and with no DIRECT entry nothing ever skips the proxy.
  pac = ''
    // bootxnix proxy routing, read by brave-proxy / chromium-proxy.
    // Edit, then relaunch the browser: it is re-read on every launch.
    // Fresh copy: delete this file; the next launch seeds it from
    // /etc/bootxnix/proxy.pac.
    //
    // HTTPS hands the PAC only scheme and host, never the path: route by
    // host. First matching rule wins, so put specific hosts above wildcards.
    function FindProxyForURL(url, host) {
      // Block a host: nothing listens on the discard port, so it fails fast.
      // (*.brave.com is already blocked by the launcher itself.)
      // if (dnsDomainIs(host, ".ads.example.com")) return "PROXY 127.0.0.1:9";

      // Skip the proxies for a host (DIRECT).
      // if (dnsDomainIs(host, ".cdn.example.com")) return "DIRECT";
      // if (shExpMatch(host, "*.googleapis.com")) return "DIRECT";

      // One tool only for a host: ZAP, or mitmproxy.
      // if (dnsDomainIs(host, ".target.example")) return "PROXY 127.0.0.1:${toString ports.zap}";
      // if (host == "api.target.example") return "PROXY 127.0.0.1:${toString ports.mitm}";

      // Everything else: ZAP if it is up, else mitmproxy. Neither running
      // means nothing loads - on purpose.
      return "PROXY 127.0.0.1:${toString ports.zap}; PROXY 127.0.0.1:${toString ports.mitm}";
    }
  '';

  # Appended to every launcher's PAC: wraps whatever FindProxyForURL the file
  # defined so the browser vendor's own traffic (Brave's updater, variations,
  # dictionaries, stats) dies at the discard port and never reaches a proxy
  # history or the internet, whatever the user's rules say.
  pacGuard = ''
    var bootxnixPAC = FindProxyForURL;
    FindProxyForURL = function (url, host) {
      if (host == "brave.com" || dnsDomainIs(host, ".brave.com"))
        return "PROXY 127.0.0.1:9";
      return bootxnixPAC(url, host);
    };
  '';

  # A separate profile with no extensions. tool = null routes by the user's
  # PAC copy (`<browser>-proxy`); a tool name pins every request to that proxy
  # (`<browser>-zap`, `<browser>-mitm`), each with its own profile so they run
  # side by side. The PAC goes in as a data: URL because Chromium may refuse
  # file:// PAC. The flags stop most background fetches from being attempted
  # at all; the guard catches whatever still tries.
  proxied = name: bin: tool:
    let
      id = if tool == null then "${name}-proxy" else "${name}-${tool}";
      rules =
        if tool == null then ''
          pac="''${XDG_CONFIG_HOME:-$HOME/.config}/bootxnix/proxy.pac"
          [ -e "$pac" ] || install -Dm 0644 /etc/bootxnix/proxy.pac "$pac"
          rules=$(cat "$pac") || exit 1
        '' else ''
          rules='function FindProxyForURL(url, host) { return "PROXY 127.0.0.1:${toString ports.${tool}}"; }'
        '';
    in
    pkgs.writeShellScriptBin id ''
      ${rules}
      b64=$(printf '%s\n%s' "$rules" ${lib.escapeShellArg pacGuard} | base64 -w0)
      exec ${bin} \
        --user-data-dir="$HOME/.local/share/bootxnix/${id}" \
        --proxy-pac-url="data:application/x-ns-proxy-autoconfig;base64,$b64" \
        --disable-extensions --no-first-run \
        --disable-background-networking --disable-component-update \
        --disable-domain-reliability --no-pings "$@"
    '';

  launchers = lib.concatMap (b:
    lib.optionals (pkgs ? ${b}) (map (proxied b "${pkgs.${b}}/bin/${b}") [ null "zap" "mitm" ]))
    [ "brave" "chromium" ];
in
{
  config = {
    # ZAP (2.17) writes no CA file at all - the root lives as a PKCS12 blob in
    # ~/.ZAP/config.xml, and `proxyca` exports it here. mitmproxy writes four
    # encodings of its CA and .pem is the one Firefox wants.
    bootxnix.proxyCAs = [
      "${home}/.local/share/bootxnix/ca/zap-root-ca.pem"
      "${home}/.mitmproxy/mitmproxy-ca-cert.pem"
    ];

    # certutil, for the Chromium/Brave NSS db. nixpkgs splits the NSS binaries
    # out of the library in some revisions and not others, so take whichever of
    # the two attributes this nixpkgs has.
    environment.systemPackages =
      (if pkgs ? nssTools then [ pkgs.nssTools ] else pick "nss")
      ++ [ pkgs.openssl ] # proxyca: ZAP's CA out of its PKCS12 keystore
      ++ launchers;

    environment.etc."bootxnix/proxy.pac".text = pac;

    # Both proxies bind loopback, so nothing here needs a firewall hole. ZAP's
    # OAST callback service is the exception - it logs
    # "Started callback service on 0.0.0.0:37195" on every start - and the
    # input-drop policy in modules/box.nix is what keeps that off eth0.
    environment.sessionVariables = {
      # Set for every login shell as well as the X session: dmenu spawns
      # commands with sh, which reads no zsh file at all.
      _JAVA_AWT_WM_NONREPARENTING = "1";
      # Swing otherwise renders unhinted, aliased text. Java prints a
      # "Picked up _JAVA_OPTIONS" line on stderr for this; harmless.
      _JAVA_OPTIONS = "-Dawt.useSystemAAFontSettings=lcd -Dswing.aatext=true";
      PROXY_PORT_ZAP = toString ports.zap;
      PROXY_PORT_MITM = toString ports.mitm;
    };

    # mitmproxy reads ~/.mitmproxy and ZAP ~/.ZAP; both create their own
    # directory, but `proxyca` wants somewhere to copy exported certs to that is
    # not the tool's own confdir. Parents are listed so they belong to the user:
    # tmpfiles makes missing ones root-owned, and a root-owned ~/.local/share
    # stops xrdp-chansrv (clipboard) creating its log dir, so it never starts.
    systemd.tmpfiles.rules = [
      "d ${home}/.local 0755 ${user} ${group} -"
      "d ${home}/.local/share 0755 ${user} ${group} -"
      "d ${home}/.local/share/bootxnix 0755 ${user} ${group} -"
      "d ${home}/.local/share/bootxnix/ca 0700 ${user} ${group} -"
      # Plain `mitmproxy`/`mitmweb`/`mitmdump` otherwise bind 0.0.0.0:8080,
      # off the PAC's port and off loopback. Created only if missing (`f`),
      # so an existing config is left alone; `mitm -p` still overrides.
      "d ${home}/.mitmproxy 0755 ${user} ${group} -"
      "f ${home}/.mitmproxy/config.yaml 0644 ${user} ${group} - {listen_host: 127.0.0.1, listen_port: ${toString ports.mitm}}"
    ];
  };
}
