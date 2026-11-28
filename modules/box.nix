# Everything the three lab boxes share. A host file (hosts/<role>.nix) sets the
# box's identity from the gitignored secrets/identities.nix and imports its
# role tooling; the rest is here. Option defaults are the ports every box uses.
{ config, lib, pkgs, modulesPath, ... }:
let
  cfg = config.bootxnix;
in
{
  imports = [
    (modulesPath + "/virtualisation/lxc-container.nix")
    ./base.nix
    ./languages.nix
    ./tunneling.nix
    ./ssh.nix
    ./shell.nix
    ./tmux.nix
    ./nvim.nix   # vim.nix is parked: kept in the repo, not built
    ./desktop.nix
    ./browsers.nix
    ./scripts.nix   # optional __* helpers (scripts/README.md)
  ];

  # Read by the modules; see modules/*.nix.
  options.bootxnix = {
    user = lib.mkOption {
      type = lib.types.str;
      description = "Primary interactive user for this lab box.";
    };
    # Matches the host user's uid, so an incus disk device with shift=true
    # shows host files as owned by this user.
    uid = lib.mkOption {
      type = lib.types.int;
      default = 1001;
      description = "uid of the primary user; keep equal to the host user's uid.";
    };
    role = lib.mkOption {
      type = lib.types.str;
      description = "Flake attribute this box is built from (nixosConfigurations.<role>).";
    };
    # Non-default on purpose (README, Ports); the host nftables rule is the gate.
    sshPort = lib.mkOption { type = lib.types.port; default = 45022; };
    rdpPort = lib.mkOption { type = lib.types.port; default = 45389; };
    # Intercepting-proxy listen ports, loopback only. One set of numbers for the
    # PAC template, the shell helpers and the docs; both tools default
    # to 8080 and would otherwise collide. Used where proxies.nix is imported.
    proxyPorts = lib.mkOption {
      type = lib.types.attrsOf lib.types.port;
      default = { zap = 8090; mitm = 8082; };
      description = "Loopback ports the intercepting proxies listen on.";
    };
    # Declared here, not in proxies.nix, because browsers.nix reads it on every
    # box and a box without the proxies module just has none.
    proxyCAs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = ''
        Where ZAP and mitmproxy put their root CA. The files do not exist until
        each tool has been started once; Firefox ignores a Certificates.Install
        entry that is not there, so listing them unconditionally is safe.
      '';
    };
  };

  config = {
    assertions = [{
      assertion = cfg.user != "CHANGEME" && config.networking.hostName != "CHANGEME";
      message = "fill in this box's entry in secrets/identities.nix";
    }];

    # Lab box: allow unfree so the full pentest toolset evaluates (several
    # nixpkgs security tools carry an unfree license). No proprietary GUI apps
    # are installed by choice; see modules/tooling/ and modules/browsers.nix.
    nixpkgs.config.allowUnfree = true;

    # /etc/passwd and /etc/shadow are rebuilt from this config on every switch,
    # so users or passwords added on the box do not survive it.
    users.mutableUsers = false;
    users.users.${cfg.user} = {
      isNormalUser = true;
      inherit (cfg) uid;
      description = cfg.user;
      extraGroups = [ "wheel" ];
      shell = pkgs.zsh;
      openssh.authorizedKeys.keys = import ../secrets/ssh-keys.nix;
      # Read at activation from outside the store: the flake (secrets/
      # included) is copied into the world-readable /nix/store.
      hashedPasswordFile = "/var/lib/bootxnix/user.hash";
    };
    # The LXC image module gives root an empty password for the console;
    # root is reached with incus exec, which never asks for one.
    users.users.root.hashedPassword = "!";
    # Passwordless doas/sudo would let a popped RDP session escalate silently;
    # wheel keeps the password prompt.
    security.sudo.wheelNeedsPassword = true;

    # Inner firewall layer. eth0 faces incusbr0; the host's nftables forward
    # chain is the real gate. Only the two service ports are reachable there.
    networking.firewall = {
      enable = true;
      allowedTCPPorts = [ cfg.sshPort cfg.rdpPort ];
      # Reverse shells, payload servers and VPN peers arrive over the tun,
      # which never crosses the host forward rules. Trust the tunnel wholesale
      # so listeners on any port (incl. privileged :80/:445) are reachable from
      # targets; eth0 stays gated by allowedTCPPorts above.
      trustedInterfaces = [ "tun0" ];
    };

    # The zsh config is system-wide (/etc/bootxnix/zsh, read-only), so the user
    # never needs a writable ~/.zshrc. An empty one stops zsh-newuser-install
    # from prompting on first login. No literal home path: derived from the
    # account NixOS created.
    systemd.tmpfiles.rules = [
      "f ${config.users.users.${cfg.user}.home}/.zshrc 0644 ${cfg.user} ${config.users.users.${cfg.user}.group} -"
    ];

    # __nixbox (scripts/) builds #$BOOTXNIX_ROLE.
    environment.sessionVariables.BOOTXNIX_ROLE = cfg.role;

    time.timeZone = "UTC";
    i18n.defaultLocale = "en_US.UTF-8";

    # A long-lived lab container accumulates rebuild generations; collect them
    # on a timer (`__nixbox -g` for on-demand) and dedupe the store.
    nix.gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 14d";
    };
    nix.settings.auto-optimise-store = true;

    # The box is deployed with `nixos-rebuild --flake`, which injects these
    # into its own nix calls; a bare `nix flake lock`/`nix build` on the box
    # does not and fails with "experimental Nix feature ... is disabled".
    nix.settings.experimental-features = [ "nix-command" "flakes" ];

    system.stateVersion = "26.05";
  };
}
