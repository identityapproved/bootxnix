# navi: cheatsheet launcher, the replacement for ctfstick's menu. The cheats are
# the pinned pwn.navi flake input, exported as $NAVI_PATH in modules/shell.nix,
# so `navi` works on first login with nothing cloned into $HOME. They are a
# read-only store path: edit cheats upstream, then `__nixbox -u` and rebuild.
#
# The widget (pick a cheat, fill its arguments, leave the command on the prompt
# editable instead of running it) keeps navi's own CTRL-G, which is the key its
# docs use everywhere. fzf's cd widget used to sit there and moved to CTRL-O in
# 40-keybindings.zsh.
#
# Bound by keymap name from a precmd hook, for the reasons spelled out at the
# top of 40-keybindings.zsh: `navi widget zsh` ends in a bare `bindkey '^g'`,
# which resolves `main` as it is eval'd - not necessarily the keymap the prompt
# reads once oh-my-zsh and its vi-mode plugin have had their turn.
_bootxnix_navi_load() {
  command -v navi >/dev/null 2>&1 || return
  # Defines _navi_widget (and binds it, in the current keymap only).
  eval "$(navi widget zsh)"
}

_bootxnix_navi_bind() {
  local km
  for km in main viins; do
    (( $+widgets[_navi_widget] )) && bindkey -M $km '^G' _navi_widget
  done
}

_bootxnix_navi_precmd() {
  (( ${_bootxnix_navi_done:-0} )) && return
  _bootxnix_navi_done=1
  _bootxnix_navi_load
  _bootxnix_navi_bind
}
autoload -Uz add-zsh-hook
add-zsh-hook precmd _bootxnix_navi_precmd

# Non-widget use: run a cheat straight away, or search by text.
#   cheat            -> browse everything
#   cheat smb        -> pre-filtered
cheat() { navi --query "$*"; }
