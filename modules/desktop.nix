# X + suckless desktop, reached over xrdp. dwm/st/slstatus are the nixpkgs
# packages with our config: dwm via the `conf` argument (full config.h), st and
# slstatus via postPatch edits so a version bump doesn't need a new whole file.
{ config, lib, pkgs, ... }:
let
  user = config.bootxnix.user;
  home = config.users.users.${user}.home;
  group = config.users.users.${user}.group;

  dwm = pkgs.dwm.override {
    conf = builtins.readFile ../config/suckless/dwm/config.h;
  };

  # st and slstatus ship a full, version-matched config.def.h (the Makefile
  # copies config.def.h -> config.h). Full files instead of in-place edits so
  # there is no regex fragility; re-check them only if upstream bumps the
  # config layout.
  st = pkgs.st.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      cp ${../config/suckless/st/config.h} config.def.h
    '';
  });

  slstatus = pkgs.slstatus.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      cp ${../config/suckless/slstatus/config.h} config.def.h
    '';
  });

  # The one script in the repo: xrdp needs a single session command, generated
  # into the store. Runs as the logged-in user.
  session = pkgs.writeShellScript "bootxnix-session" ''
    export PATH=${lib.makeBinPath [ pkgs.feh slstatus pkgs.coreutils dwm pkgs.setxkbmap pkgs.xset ]}:$PATH
    # X's own screen saver blanks at 600s by default and nothing under dwm turns
    # it off; over RDP a blanked xorgxrdp session is easy to mistake for a hung
    # one. There is no monitor behind this X server, so it is pure downside.
    # No `-dpms`: xorgxrdp ships no DPMS extension (confirmed - xset answers
    # "server does not have extension for -dpms option"), so the screen saver
    # is the only blanking there is to disable.
    xset s off s noblank
    # Keymap: xrdp/xorgxrdp pushes the client's keymap into the session *after*
    # this script starts, clobbering both services.xserver.xkb and a one-shot
    # setxkbmap here (confirmed: slstatus was running but `setxkbmap -query`
    # showed no options). So set it now and re-assert it over the first ~10s,
    # by which point xrdp has finished.
    bootxnix_keymap() {
      setxkbmap -layout us -option caps:swapescape
    }
    bootxnix_keymap
    ( for d in 1 2 3 5; do sleep "$d"; bootxnix_keymap; done ) &
    # xrdp starts this through sesman, which does not always source
    # /etc/set-environment - so the two variables the session actually depends
    # on are repeated here rather than assumed. GTK_THEME overrides whatever a
    # settings.ini says, and it is the only knob GTK4 still honours; without
    # _JAVA_AWT_WM_NONREPARENTING, ZAP and ghidra paint nothing (dwm does not
    # reparent, and AWT assumes it does).
    export GTK_THEME=Adwaita:dark
    export _JAVA_AWT_WM_NONREPARENTING=1
    feh --no-fehbg --randomize --bg-fill /etc/bootxnix/wallpapers
    ( while sleep 900; do feh --no-fehbg --randomize --bg-fill /etc/bootxnix/wallpapers; done ) &
    slstatus &
    exec dwm
  '';
in
{
  services.xserver = {
    enable = true;
    windowManager.dwm.enable = true;
    windowManager.dwm.package = dwm;
    displayManager.startx.enable = true; # no greeter; xrdp drives the session

    # Caps and Escape swapped, as on every other machine here. Over RDP the
    # client sends scancodes and the *remote* side decides what they mean, so
    # without this the laptop's swap does not carry into the session and Caps
    # behaves as Caps inside dwm/vim.
    #
    # US only, and no group toggle: this box is reached over RDP from one
    # laptop and does not need the ua layout.
    #
    # This alone is not enough - xrdp overrides it at session start; the real
    # enforcement is the setxkbmap re-assert in the session script below.
    xkb = {
      layout = "us";
      options = "caps:swapescape";
    };
  };

  services.xrdp = {
    enable = true;
    port = config.bootxnix.rdpPort;
    openFirewall = false; # host nftables + hosts/bootxnix.nix gate the port
    defaultWindowManager = "${session}";
  };

  environment.systemPackages = [
    st slstatus dwm pkgs.dmenu pkgs.feh pkgs.xclip pkgs.xterm
    # Theming, not chrome: the Adwaita *theme* is built into GTK, but the icon
    # set and the GTK2 Adwaita-dark theme directory are separate packages, and
    # without them the file chooser loses its icons and GTK2 tools stay light.
    pkgs.adwaita-icon-theme
    pkgs.gnome-themes-extra
  ];

  # Read-only data under /etc/bootxnix.
  environment.etc."bootxnix/wallpapers".source = ../config/wallpapers;
  environment.etc."bootxnix/gtk".source = ../config/gtk;

  # Dark GTK, for everything that is not a terminal: the file chooser a browser
  # opens on a download, print dialogs, wireshark, the GTK pentest tools. GTK
  # reads these per-user paths directly - there is no xsettings daemon under dwm
  # - so they are symlinked out of /etc rather than copied, which keeps the
  # single source of truth in config/gtk/ and leaves nothing writable behind.
  # The leading directories are created explicitly so they belong to the user;
  # tmpfiles would otherwise make them root-owned on the way to the link.
  systemd.tmpfiles.rules = [
    "d ${home}/.config 0755 ${user} ${group} -"
    "d ${home}/.config/gtk-3.0 0755 ${user} ${group} -"
    "d ${home}/.config/gtk-4.0 0755 ${user} ${group} -"
    "L+ ${home}/.config/gtk-3.0/settings.ini - - - - /etc/bootxnix/gtk/gtk-3.0/settings.ini"
    "L+ ${home}/.config/gtk-4.0/settings.ini - - - - /etc/bootxnix/gtk/gtk-4.0/settings.ini"
    "L+ ${home}/.gtkrc-2.0 - - - - /etc/bootxnix/gtk/gtkrc-2.0"
  ];

  # Qt follows none of the above - wireshark is the one Qt app here and came up
  # white. Going through the NixOS option rather than QT_STYLE_OVERRIDE by hand
  # matters: nixpkgs' Qt apps carry their own QT_PLUGIN_PATH from
  # wrapQtAppsHook, so a style plugin merely installed into systemPackages is
  # never found. This option is what puts it on the path they actually read.
  qt = {
    enable = true;
    platformTheme = "gnome";
    style = "adwaita-dark";
  };

  # Set for login shells and anything sh-spawned (dmenu). The session script
  # repeats GTK_THEME because xrdp's sesman does not reliably source these.
  environment.sessionVariables.GTK_THEME = "Adwaita:dark";

  fonts.packages = with pkgs; [
    nerd-fonts.anonymice
    nerd-fonts.symbols-only
    noto-fonts
  ];
}
