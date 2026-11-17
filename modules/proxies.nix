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
#   2. A FoxyProxy profile set. FoxyProxy keeps its settings in extension
#      storage, which no policy file can reach, so the only way in is its own
#      import format: /etc/bootxnix/foxyproxy.json, generated here from the
#      ports so there is one source of truth for them.
#   3. The Java/AWT environment. ZAP is Swing, dwm is non-reparenting, and AWT
#      assumes the WM reparents its windows - without _JAVA_AWT_WM_NONREPARENTING
#      ZAP comes up as a blank white rectangle that still reacts to clicks.
{ config, lib, pkgs, ... }:
let
  user = config.bootxnix.user;
  home = config.users.users.${user}.home;
  group = config.users.users.${user}.group;
  ports = config.bootxnix.proxyPorts;
  rose = import ../lib/rose-pine.nix;

  pick = name: lib.optional (builtins.hasAttr name pkgs) pkgs.${name};

  # FoxyProxy's import format. "mode" and "data" are both required and "data"
  # must be a non-empty array, or FoxyProxy silently ignores the file. The
  # colours are cosmetic - they are what the toolbar button turns when a profile
  # is selected, so they match the rest of the box.
  fpProxy = title: port: color: {
    active = true;
    inherit title color;
    type = "http";
    hostname = "127.0.0.1";
    port = toString port;
    username = "";
    password = "";
    cc = "";
    city = "";
    pac = "";
    pacString = "";
    proxyDNS = true;
    include = [ ];
    exclude = [ ];
    tabProxy = [ ];
  };

  # The envelope matches a real FoxyProxy export. "container" and "commands"
  # are not cosmetic: the importer walks both on the way in, and when either is
  # absent it throws and drops the whole import - the proxies never get added
  # and the UI reports nothing. They have to be present, even empty.
  foxyproxy = builtins.toJSON {
    mode = "disable";
    sync = false;
    autoBackup = false;
    passthrough = "localhost, 127.0.0.1";
    theme = "";
    container = { };
    commands = {
      setProxy = "";
      setTabProxy = "";
      includeHost = "";
      excludeHost = "";
    };
    data = [
      (fpProxy "zap" ports.zap rose.gold)
      (fpProxy "mitmproxy" ports.mitm rose.iris)
    ];
  };
in
{
  config = {
    # ZAP 2.12+ keeps the root CA in the network add-on's directory; mitmproxy
    # writes four encodings of the same CA and .pem is the one Firefox wants.
    bootxnix.proxyCAs = [
      "${home}/.ZAP/network/root_ca.pem"
      "${home}/.mitmproxy/mitmproxy-ca-cert.pem"
    ];

    # certutil, for the Chromium/Brave NSS db. nixpkgs splits the NSS binaries
    # out of the library in some revisions and not others, so take whichever of
    # the two attributes this nixpkgs has.
    environment.systemPackages =
      if pkgs ? nssTools then [ pkgs.nssTools ] else pick "nss";

    # The FoxyProxy import file (issue: "no file to import"). Import it once per
    # browser: FoxyProxy -> Options -> Import Settings. It is deliberately not
    # seeded through managed storage (3rdparty policy), which would work with no
    # import step but turns FoxyProxy's options read-only - wrong for a box where
    # per-engagement include/exclude patterns get edited constantly.
    environment.etc."bootxnix/foxyproxy.json".text = foxyproxy;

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
    ];
  };
}
