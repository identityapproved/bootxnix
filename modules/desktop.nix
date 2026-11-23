# X + suckless desktop, reached over xrdp. dwm/st/slstatus are the nixpkgs
# packages with our config: dwm via the `conf` argument (full config.h), st and
# slstatus via postPatch edits so a version bump doesn't need a new whole file.
{ config, lib, pkgs, ... }:
let
  user = config.bootxnix.user;
  home = config.users.users.${user}.home;
  group = config.users.users.${user}.group;

  # dwm auto-floats new windows from three places, which is what pops
  # Brave/ZAP/file-chooser dialogs out of the tiling: transient or fixed-size
  # windows in manage(), _NET_WM_WINDOW_TYPE_DIALOG in updatewindowtype() (runs
  # before that manage() line, so GTK file pickers floated past the first
  # patch alone), and a later WM_TRANSIENT_FOR change in propertynotify(). All
  # three are disabled; the rules table (e.g. Pinentry) and manual Mod+v still
  # float. --replace-fail stops the build if a dwm bump moves any of them.
  dwm = (pkgs.dwm.override {
    conf = builtins.readFile ../config/suckless/dwm/config.h;
  }).overrideAttrs (old: {
    # Leading newline is required: dwm's own `conf` postPatch ends in
    # `cp ... config.def.h` with no terminator, and a Nix '' string drops its
    # first newline, so without this the substituteInPlace runs on as arguments
    # to that cp (cp: unrecognized option '--replace').
    postPatch = (old.postPatch or "") + "\n" + ''
      substituteInPlace dwm.c \
        --replace-fail 'c->isfloating = c->oldstate = trans != None || c->isfixed;' \
                       'c->isfloating = c->oldstate = 0;' \
        --replace-fail 'if (wtype == netatom[NetWMWindowTypeDialog])' \
                       'if (0)' \
        --replace-fail 'if (!c->isfloating && (XGetTransientForHint(dpy, c->win, &trans)) &&' \
                       'if (0 && (XGetTransientForHint(dpy, c->win, &trans)) &&'
    '';
  });

  # st and slstatus ship a full, version-matched config.def.h (the Makefile
  # copies config.def.h -> config.h). Full files instead of in-place edits so
  # there is no regex fragility; re-check them only if upstream bumps the
  # config layout.
  #
  # Paste: the RDP clipboard (xfreerdp -> xrdp-chansrv) hands over CRLF text,
  # and st's selnotify() rewrites every \n to \r, so each line arrived as \r\r -
  # two Enters, breaking `\` continuations in zsh and doubling lines in vim. The
  # inserted pass drops a \r that precedes \n before that rewrite. --replace-fail
  # stops the build if an st bump moves the loop.
  st = pkgs.st.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + "\n" + ''
      cp ${../config/suckless/st/config.h} config.def.h
      crlf=$(cat <<'EOF'
      if (format == 8) {
      	uchar *s, *d;
      	for (s = d = data; s < last; s++)
      		if (!(*s == '\r' && s + 1 < last && s[1] == '\n'))
      			*d++ = *s;
      	nitems -= s - d;
      	last = d;
      }
      while ((repl = memchr(repl, '\n', last - repl))) {
      EOF
      )
      substituteInPlace x.c --replace-fail \
        "while ((repl = memchr(repl, '\n', last - repl))) {" "$crlf"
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
    # Keymap: xorgxrdp loads the client's keymap on every connect, clobbering
    # services.xserver.xkb and any one-shot setxkbmap (confirmed: `setxkbmap
    # -query` showed no options). That happens at first connect *and* on every
    # reconnect to this running session, where this script does not rerun - so
    # a fixed re-assert window lost the swap after any reconnect. Watch for it
    # instead; exits once the X server is gone.
    bootxnix_keymap() {
      setxkbmap -layout us -option caps:swapescape
    }
    bootxnix_keymap
    ( while sleep 2; do
        q=$(setxkbmap -query 2>/dev/null) || exit 0
        case "$q" in *caps:swapescape*) ;; *) bootxnix_keymap ;; esac
      done ) &
    # xrdp starts this through sesman, which does not always source
    # /etc/set-environment - so the two variables the session actually depends
    # on are repeated here rather than assumed. GTK_THEME overrides whatever a
    # settings.ini says, and it is the only knob GTK4 still honours; without
    # _JAVA_AWT_WM_NONREPARENTING, ZAP and ghidra paint nothing (dwm does not
    # reparent, and AWT assumes it does).
    export GTK_THEME=Adwaita:dark
    export _JAVA_AWT_WM_NONREPARENTING=1
    # The Mod+w command, run once. X starts at 1024x768 and the client resizes
    # it a few seconds after login, which tiles a wallpaper set before that, so
    # wait it out. A reconnect at another size tiles it again: press Mod+w.
    ( sleep 6; feh --no-fehbg --randomize --bg-fill /etc/bootxnix/wallpapers ) &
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
    openFirewall = false; # host nftables + modules/box.nix gate the port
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
