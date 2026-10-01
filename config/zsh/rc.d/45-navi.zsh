# navi: cheatsheet launcher, the replacement for ctfstick's menu. The cheats are
# the pinned pwn.navi flake input, exported as $NAVI_PATH in modules/shell.nix,
# so `navi` works on first login with nothing cloned into $HOME. They are a
# read-only store path: edit cheats upstream, then `nfu` and rebuild.
#
# The widget (pick a cheat, fill its arguments, leave the command on the prompt
# editable instead of running it) keeps navi's own CTRL-G, which is the key its
# docs use everywhere. fzf's cd widget used to sit there and moved to CTRL-O in
# 40-keybindings.zsh; that file loads first, so the eval below is free to take
# CTRL-G without clobbering it.
#
# Deferred like the fzf bindings: zsh-vi-mode rebuilds the viins keymap on the
# first prompt and would otherwise clobber this.
_bootxnix_navi_bindings() {
  command -v navi >/dev/null 2>&1 || return
  # Defines _navi_widget and binds it to CTRL-G itself.
  eval "$(navi widget zsh)"
  # Re-assert it: harmless if the eval already did it, and it keeps the key
  # correct if a navi release ever changes its default.
  (( $+widgets[_navi_widget] )) && bindkey '^G' _navi_widget
}
if typeset -f zvm_after_init >/dev/null 2>&1 || [[ -n ${ZVM_VERSION:-} ]]; then
  zvm_after_init_commands+=('_bootxnix_navi_bindings')
else
  _bootxnix_navi_bindings
fi

# Non-widget use: run a cheat straight away, or search by text.
#   cheat            -> browse everything
#   cheat smb        -> pre-filtered
cheat() { navi --query "$*"; }
