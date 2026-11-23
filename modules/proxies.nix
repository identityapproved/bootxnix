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
#      `brave-proxy` / `chromium-proxy` run a separate profile routed by an
#      editable PAC file seeded from /etc/bootxnix/proxy.pac,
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

  # A separate profile with the policy extension set (Vimium C etc. - their
  # first fetch goes through the proxy too). tool = null routes by the user's
  # PAC copy (`<browser>-proxy`); a tool name pins every request to that proxy
  # (`<browser>-zap`, `<browser>-mitm`), each with its own profile so they run
  # side by side. The PAC goes in as a data: URL because Chromium may refuse
  # file:// PAC. No --disable-background-networking: it also stops the
  # extension updater, which is what installs the policy extensions. The
  # remaining flags cut what they can; the guard catches Brave's own calls.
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
        --no-first-run --disable-component-update \
        --disable-domain-reliability --no-pings "$@"
    '';

  # mitmproxy/mitmweb/mitmdump all read ~/.mitmproxy/config.yaml; linked to
  # this so every activation brings it back to the repo's version.
  mitmConfig = ''
    # Managed by bootxnix (modules/proxies.nix); edits here are replaced on
    # the next switch. One-off overrides: `mitmproxy --set key=value`.

    # Loopback only, on the PAC's port (plain mitmproxy would bind 0.0.0.0:8080).
    listen_host: 127.0.0.1
    listen_port: ${toString ports.mitm}

    # Console: plain dark palette over the terminal's own background.
    console_palette: dark
    console_palette_transparent: true

    # nvim/vim end every saved file with a newline, which landed in the last
    # form field of an edited body (password_confirmation: test123\n).
    console_strip_trailing_newlines: true

    # Readable traffic: no 304s hiding bodies, no gzip/br to decode, and the
    # Host header (not the IP) in flow URLs.
    anticache: true
    anticomp: true
    showhost: true

    # Lab targets run self-signed certs; don't refuse them upstream.
    ssl_insecure: true

    # Every flow is kept: appended to one file per day, reopened with
    # `mitmproxy -r ~/.mitmproxy/flows/<date>.mitm`.
    save_stream_file: +~/.mitmproxy/flows/%Y-%m-%d.mitm

    # Downloads past 10 MB stream through instead of filling RAM (and are not
    # stored or editable).
    stream_large_bodies: 10m

    # mitmweb: no browser launch (it would open unproxied); browse to
    # 127.0.0.1:8081 yourself.
    web_open_browser: false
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
    environment.etc."bootxnix/mitmproxy/config.yaml".text = mitmConfig;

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
      # L+ re-points it every activation (replacing any file there), so the
      # repo's mitmproxy config is what runs; `mitm -p` still overrides.
      "d ${home}/.mitmproxy 0755 ${user} ${group} -"
      "L+ ${home}/.mitmproxy/config.yaml - - - - /etc/bootxnix/mitmproxy/config.yaml"
    ];
  };
}
