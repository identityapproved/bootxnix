{ lib, ... }:
{
  # tmux itself is installed in base.nix. We ship /etc/tmux.conf directly rather
  # than via programs.tmux.enable, which would define the same etc file and
  # conflict. tmux reads /etc/tmux.conf before any per-user config.
  environment.etc."tmux.conf".source = ../config/tmux/tmux.conf;

  # Interactive ssh logins land in tmux session "ssh" (created or reattached).
  # mkBefore runs it ahead of oh-my-zsh so the outer shell does not load twice;
  # exec means detaching (prefix d) closes the ssh connection, the session stays.
  # `ssh host cmd`, scp and sftp are non-interactive and never reach this.
  programs.zsh.interactiveShellInit = lib.mkBefore ''
    if [[ -n $SSH_CONNECTION && -z $TMUX && -t 0 && $TERM != dumb ]] && (( $+commands[tmux] )); then
      exec tmux new-session -A -s ssh
    fi
  '';
}
