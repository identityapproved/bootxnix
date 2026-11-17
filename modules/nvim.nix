# Neovim with the stock LazyVim starter (config/nvim). lazy.nvim fetches the
# plugins on first launch into ~/.local/share/nvim; this module supplies what
# LazyVim expects on PATH. Mason is disabled in the config, so any LSP or
# formatter a new extra wants is added here. Moving the plugins themselves
# into Nix is a possible later step.
{ config, pkgs, lib, ... }:
let
  pick = import ../lib/pick.nix lib;
  user = config.bootxnix.user;
  home = config.users.users.${user}.home;
in
{
  programs.neovim = {
    enable = true;
    viAlias = true;   # vim.nix is parked, so `vim`/`vi` are free for nvim
    vimAlias = true;
  };

  environment.systemPackages =
    # LazyVim runtime: treesitter compiles parsers, the picker shells out
    builtins.concatLists [
      (pick pkgs "gcc")
      (pick pkgs "gnumake")
      (pick pkgs "tree-sitter")
      (pick pkgs "unzip")
      (pick pkgs "curl")
      (pick pkgs "git")
      (pick pkgs "ripgrep")
      (pick pkgs "fd")
      (pick pkgs "fzf")
      (pick pkgs "lazygit")
      (pick pkgs "xclip")
    ]
    # LSPs + formatters: LazyVim defaults (lua, sh) and the extras in lazy.lua
    ++ builtins.concatLists [
      (pick pkgs "lua-language-server")
      (pick pkgs "stylua")
      (pick pkgs "shfmt")
      (pick pkgs "vscode-langservers-extracted")   # jsonls (lang.json)
      (pick pkgs "yaml-language-server")           # lang.yaml
      (pick pkgs "marksman")                       # lang.markdown
      (pick pkgs "markdownlint-cli2")
      (pick pkgs "markdown-toc")
      (pick pkgs "pyright")                        # lang.python
      (pick pkgs "ruff")
      (pick pkgs "nil")                            # lang.nix
      (pick pkgs "nixfmt")
      (pick pkgs "jq")
    ]
    # formatting.prettier; top-level in newer nixpkgs, nodePackages before that
    ++ (if pkgs ? prettier then [ pkgs.prettier ]
        else lib.optionals (pkgs ? nodePackages) (pick pkgs.nodePackages "prettier"));

  environment.variables.MANPAGER = "nvim +Man!";

  environment.etc."bootxnix/nvim".source = ../config/nvim;

  # ~/.config itself is created user-owned in desktop.nix. L+ re-points the link
  # every activation; lazy's lockfile and LazyVim's state are kept in the data
  # dir because this target is read-only.
  systemd.tmpfiles.rules = [
    "L+ ${home}/.config/nvim - - - - /etc/bootxnix/nvim"
  ];
}
