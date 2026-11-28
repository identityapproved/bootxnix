# Browsers: firefox, chromium, brave, tor-browser (nixpkgs), plus zen from its
# flake input. The startpage is the homepage for the first three via native
# policy files. Tor is left stock so its fingerprint stays default.
#
# Three things every browser here is forced into, because the defaults made the
# box unusable for testing:
#   - Dark. The chrome follows GTK (see modules/desktop.nix), but Firefox and
#     Zen also read their own browser.theme.* prefs and come up light regardless,
#     so those are locked here.
#   - The proxy CAs. Firefox and Zen keep a trust store of their own and ignore
#     both the system one and the NSS db, so the ZAP/mitmproxy roots have to be
#     listed as policy. Chromium/Brave are handled by `__proxy -c` instead
#     (config/zsh/rc.d/36-proxy.zsh); there is no Linux policy for it.
#   - DuckDuckGo, so a search from the URL bar does not go to Google.
{ config, lib, pkgs, zen-browser, ... }:
let
  pick = name: lib.optional (builtins.hasAttr name pkgs) pkgs.${name};

  startpageUrl = "file:///etc/bootxnix/startpage/index.html";

  # Firefox/Zen install extensions by AMO slug -> latest signed xpi.
  amo = slug: "https://addons.mozilla.org/firefox/downloads/latest/${slug}/latest.xpi";

  # Chromium/Brave pentest extension set: CRX id -> pinned? (see that file for
  # the names and how to re-resolve one). force_pinned puts an extension on the
  # toolbar from the first run, default_unpinned leaves it installed but behind
  # the puzzle-piece menu. Chrome-family only - there is no Firefox policy for
  # pinning, so the Firefox/Zen sets below stay in the unified extensions panel.
  chromiumExtensions =
    { "*" = { installation_mode = "allowed"; }; }
    // lib.mapAttrs (_id: pinned: {
      installation_mode = "normal_installed";
      update_url = "https://clients2.google.com/service/update2/crx";
      toolbar_pin = if pinned then "force_pinned" else "default_unpinned";
    }) (import ../config/browser/chromium-extensions.nix)
    # Dropped extensions: dropping one from the list alone would leave
    # installed copies behind, so "removed" uninstalls them. FoxyProxy was
    # replaced by brave-proxy/chromium-proxy (modules/proxies.nix); Dark Reader
    # was too noisy here (Firefox and Zen keep it); the rest are unused and
    # commented out in chromium-extensions.nix (EditThisCookie also posts to
    # analytics.editcookie.com). This list wins: restoring one means deleting
    # its line here too.
    // lib.genAttrs [
      "gcknhkkoolaabfmlnjonogaaifnjlfnp" # FoxyProxy
      "eimadpbcbfnmbkopoojfekhnkhdbieeh" # Dark Reader
      "gppongmhjkpfnbhagpmjfkannfbllamg" # Wappalyzer
      "cmbndhnoonmghfofefkcccljbkdpamhi" # Hack-Tools
      "ojfebgpkimhlhcblbalbfjblapadhbol" # EditThisCookie (V3)
      "omanlgcpomfhgbfnlhmfilokfggfpblb" # UA Switcher
      "oifijhaokejakekmnjmphonojcfkpbbh" # Open Multiple URLs
    ] (_: { installation_mode = "removed"; });

  # Proxy CA paths, owned by modules/proxies.nix. Firefox silently skips an
  # entry whose file does not exist, so listing both before either proxy has
  # ever run is safe - they start working the first time the browser restarts
  # after the proxy minted its CA.
  proxyCAs = config.bootxnix.proxyCAs;

  certificates = {
    ImportEnterpriseRoots = true;
    Install = proxyCAs;
  };

  # Locked dark. content-theme/toolbar-theme 0 is "dark" (1 light, 2 system);
  # ui.systemUsesDarkTheme covers the in-content pages that ask the platform.
  darkPrefs = {
    "browser.theme.content-theme" = { Value = 0; Status = "locked"; };
    "browser.theme.toolbar-theme" = { Value = 0; Status = "locked"; };
    "ui.systemUsesDarkTheme" = { Value = 1; Status = "locked"; };
  };

  searchEngines = {
    Default = "DuckDuckGo";
    PreventInstalls = false;
  };

  chromiumPolicies = builtins.toJSON {
    HomepageLocation = startpageUrl;
    HomepageIsNewTabPage = false;
    RestoreOnStartup = 4;
    RestoreOnStartupURLs = [ startpageUrl ];
    MetricsReportingEnabled = false;
    DefaultSearchProviderEnabled = true;
    DefaultSearchProviderName = "DuckDuckGo";
    DefaultSearchProviderKeyword = "ddg";
    DefaultSearchProviderSearchURL = "https://duckduckgo.com/?q={searchTerms}";
    DefaultSearchProviderSuggestURL = "https://duckduckgo.com/ac/?q={searchTerms}&type=list";
    ExtensionSettings = chromiumExtensions;
  };

  # Firefox: the pentest/web-recon set. Zen gets its own set below and is
  # deliberately kept clean (no proxy/recon extensions). IDs must match the
  # add-on's real extension id; verify any additions against about:debugging.
  firefoxPolicies = builtins.toJSON {
    policies = {
      Homepage = { URL = startpageUrl; Locked = false; };
      DisableTelemetry = true;
      DisablePocket = true;
      SearchEngines = searchEngines;
      Preferences = darkPrefs;
      Certificates = certificates;
      ExtensionSettings = {
        "*" = { installation_mode = "allowed"; };
        "uBlock0@raymondhill.net"   = { installation_mode = "normal_installed"; install_url = amo "ublock-origin"; };
        # Dropped for brave-proxy/chromium-proxy + PAC (modules/proxies.nix);
        # "blocked" also uninstalls it from profiles that already have it.
        "foxyproxy@eric.h.jung"     = { installation_mode = "blocked"; };
        # Unused; "blocked" uninstalls it. To restore, swap the two lines.
        # "wappalyzer@crunchlabz.com" = { installation_mode = "normal_installed"; install_url = amo "wappalyzer"; };
        "wappalyzer@crunchlabz.com" = { installation_mode = "blocked"; };
        "addon@darkreader.org"      = { installation_mode = "normal_installed"; install_url = amo "darkreader"; };
      };
    };
  };

  # Zen: privacy / daily-driver browser. No proxy or pentest extensions by
  # design - Dark Reader, uBlock, NoScript, Bitwarden, Vimium C, plus WebRTC
  # disabled (media.peerconnection.enabled) in the wrapper prefs below.
  zenPolicies = {
    DisableTelemetry = true;
    DisablePocket = true;
    DisableAppUpdate = true;
    SearchEngines = searchEngines;
    Certificates = certificates;
    ExtensionSettings = {
      "*" = { installation_mode = "allowed"; };
      "addon@darkreader.org"                     = { installation_mode = "normal_installed"; install_url = amo "darkreader"; };
      "uBlock0@raymondhill.net"                  = { installation_mode = "normal_installed"; install_url = amo "ublock-origin"; };
      "{73a6fe31-595d-460b-a920-fcc0f8843232}"   = { installation_mode = "normal_installed"; install_url = amo "noscript"; };
      "{446900e4-71c2-419f-a6a7-df9c091e268b}"   = { installation_mode = "normal_installed"; install_url = amo "bitwarden-password-manager"; };
      # Vimium C's real add-on id. The brace-uuid this used to carry was a
      # guess and never matched, so the policy was a no-op and Vimium C was
      # simply absent.
      "vimium-c@gdh1995.cn"                      = { installation_mode = "normal_installed"; install_url = amo "vimium-c"; };
    };
  };

  # zen from the flake input (unwrapped -> wrapped with our homepage prefs).
  zenPkg = zen-browser.packages.${pkgs.stdenv.hostPlatform.system};
  zen = pkgs.wrapFirefox
    (zenPkg.zen-browser-unwrapped or zenPkg.default)
    {
      extraPolicies = zenPolicies;
      extraPrefs = ''
        lockPref("browser.startup.homepage", "${startpageUrl}");
        lockPref("browser.startup.page", 1);
        // Privacy browser: no WebRTC (prevents local/VPN IP leaks).
        lockPref("media.peerconnection.enabled", false);
        // Dark, locked - same three prefs as the Firefox policy above.
        lockPref("browser.theme.content-theme", 0);
        lockPref("browser.theme.toolbar-theme", 0);
        lockPref("ui.systemUsesDarkTheme", 1);
      '';
    };
in
{
  environment.systemPackages =
    (pick "firefox")
    ++ (pick "chromium")
    ++ (pick "brave")
    ++ (pick "tor-browser")
    ++ [ zen ];

  # Startpage + Rose Pine browser theme assets, read-only under /etc.
  environment.etc."bootxnix/startpage".source = ../config/startpage;
  environment.etc."bootxnix/themes/zen".source = ../config/browser/zen;
  environment.etc."bootxnix/themes/dark-reader".source = ../config/browser/dark-reader;

  # Native browser policies.
  environment.etc."firefox/policies/policies.json".text = firefoxPolicies;
  environment.etc."chromium/policies/managed/bootxnix.json".text = chromiumPolicies;
  environment.etc."brave/policies/managed/bootxnix.json".text = chromiumPolicies;
}
