# Base CLI. The archived VM list, plus the lainland CLI stack the zsh rc.d
# modules and aliases assume (eza, delta, yazi, xclip, vivid, ...).
{ pkgs, ... }:
{
  # LXC mounts /proc/sys read-only, so systemd-sysctl is skipped and the usual
  # net.ipv4.ping_group_range never applies; grant the capability on the binary.
  security.wrappers.ping = {
    owner = "root";
    group = "root";
    capabilities = "cap_net_raw+p";
    source = "${pkgs.iputils}/bin/ping";
  };

  environment.systemPackages = with pkgs; [
    # archived base
    bat
    curl
    fd
    fzf
    git
    htop
    jq
    lazygit
    # cheatsheets; the cheats and the CTRL-G widget are wired up in
    # shell.nix + config/zsh/rc.d/45-navi.zsh. Needs fzf, above.
    navi
    netcat-openbsd
    openvpn
    ripgrep
    rsync
    sqlite-interactive          # `sqlite3` CLI (readline); plain pkgs.sqlite is lib-first
    tmux
    tldr
    wget
    zoxide
    # lainland CLI stack
    eza
    delta
    yazi
    btop
    vivid
    fastfetch
    xclip
    feh
    # CLI only: NixOS ships the openssl library in the closure but not the
    # binary, so `openssl x509`/`s_client` are unavailable without this.
    openssl
    unzip
    p7zip
    file
    tree
  ];
}
