# zsh, system-wide, shaped like lainland: a thin loader that sources
# /etc/bootxnix/zsh/rc.d/*.zsh in filename order. NixOS's programs.zsh.ohMyZsh
# stands in for lainland's 00-omz.zsh (theme "random", as in nixlabdots), so the
# rc.d modules here start at 10. No starship.
{ lib, pkgs, pwn-navi, ... }:
{
  programs.zsh = {
    enable = true;
    autosuggestions.enable = true;
    syntaxHighlighting.enable = true;

    ohMyZsh = {
      enable = true;
      theme = "random";
      # vi-mode is oh-my-zsh's own plugin, so the mode is declared here rather
      # than inferred: zsh otherwise picks viins only because $EDITOR matches
      # *vi*, and oh-my-zsh's lib/key-bindings.zsh undoes that with `bindkey -e`
      # a moment later. The plugin runs after that lib and wins.
      plugins = [ "git" "extract" "history" "sudo" "vi-mode" ];
    };

    # Read by the vi-mode plugin as it loads, which is inside oh-my-zsh.sh and
    # therefore before interactiveShellInit below. /etc/zshenv is the one place
    # early enough. Beam cursor in insert, block in command; inside st that
    # needs no tmux DCS wrapping.
    shellInit = ''
      VI_MODE_SET_CURSOR=true
      # gallois' preexec shells out to perl on every command; there is no perl here.
      ZSH_THEME_RANDOM_IGNORED=(gallois)
    '';

    # mkOrder 1600, not a plain definition: every rc.d module is written as
    # "oh-my-zsh has already run, now change it", and a plain definition leaves
    # that to module merge order. It lost - oh-my-zsh.sh ended up sourced after
    # the loop, its `bindkey -e` relinked main away from the keymap the fzf and
    # navi binds had just been written into, and both keys read as unbound. 1600
    # is past oh-my-zsh (1000) and past the syntax-highlighting and
    # autosuggestion inits NixOS appends with mkAfter (1500), so the rc.d tree
    # is the last word. The keybinding modules no longer trust this either: they
    # bind from a precmd hook, into `main` and `viins` by name.
    interactiveShellInit = lib.mkOrder 1600 ''
      for _f in /etc/bootxnix/zsh/rc.d/*.zsh(N); do
        source "$_f"
      done
      unset _f
    '';
  };

  users.defaultUserShell = pkgs.zsh;

  # rc.d and the aliases file, read-only under /etc.
  environment.etc."bootxnix/zsh/rc.d".source = ../config/zsh/rc.d;
  environment.etc."bootxnix/zsh/aliases".source = ../config/zsh/aliases;
  environment.etc."bootxnix/fzf/rose-pine.fzfrc".source = ../config/fzf/rose-pine.fzfrc;
  # yazi reads $YAZI_CONFIG_HOME; ship the Rose Pine theme there (read-only).
  environment.etc."bootxnix/yazi/theme.toml".source = ../config/yazi/theme.toml;

  environment.sessionVariables = {
    EDITOR = "nvim";
    VISUAL = "nvim";
    PAGER = "less";
    BAT_THEME = "ansi";
    FZF_DEFAULT_OPTS_FILE = "/etc/bootxnix/fzf/rose-pine.fzfrc";
    YAZI_CONFIG_HOME = "/etc/bootxnix/yazi";
    # navi reads its cheats from $NAVI_PATH (colon-separated) and needs no
    # config file for that. Pointing it at the pinned pwn.navi input means the
    # cheats are there on first login with no clone and no `navi repo add`; they
    # are read-only, and change by `__nixbox -u` + rebuild. Prepend a writable dir here
    # if box-local cheats are ever wanted.
    NAVI_PATH = "${pwn-navi}";
  };
}
