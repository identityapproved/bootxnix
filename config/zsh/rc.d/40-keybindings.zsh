# fzf key-bindings: CTRL-R history, CTRL-T files, CTRL-O cd.
#
# ALT-C is remapped to CTRL-O here: under dwm the mod key is Alt, so Alt+c is
# grabbed by the window manager and never reaches the shell. CTRL-O (not the
# CTRL-G this used to use) because navi's widget wants CTRL-G and that is its
# documented key everywhere; CTRL-O is zsh's accept-line-and-down-history, which
# nothing here uses. The completion trigger stays fzf's default (**<TAB>).
#
# Two rules keep these binds alive, and both matter:
#   - bind into `viins`, and into `main` by name. `main` is not a keymap, it is
#     the link to the one zle is currently reading, so `-M main` always hits the
#     live one. A bare `bindkey` resolves that link once, at rc.d time: zsh
#     starts with main -> viins ($EDITOR is vim), oh-my-zsh's
#     lib/key-bindings.zsh then relinks it, and the bind is left behind in a
#     keymap the prompt is no longer reading - the key reads as unbound. That is
#     what broke CTRL-G and the fzf keys.
#   - bind from a precmd hook, not inline. precmd fires after all of /etc/zshrc
#     and ~/.zshrc, so nothing sourced later (oh-my-zsh's vi-mode plugin, the
#     syntax-highlighting/autosuggestion inits NixOS appends) can rebuild a
#     keymap underneath us.
# Loading fzf's file and binding the widgets are split so the binds can be
# re-asserted without re-sourcing anything.
_bootxnix_fzf_load() {
  local kb=/run/current-system/sw/share/fzf/key-bindings.zsh
  [[ -r $kb ]] || kb=/etc/profiles/per-user/${USER:-$(id -un)}/share/fzf/key-bindings.zsh
  [[ -r $kb ]] && source "$kb"
}

# CTRL-E edits the current command line in $EDITOR (nvim). Registered once here;
# the actual bind rides the same main/viins precmd path as the fzf keys below,
# so the vi-mode plugin's keymap relink cannot strand it.
autoload -Uz edit-command-line
zle -N edit-command-line

_bootxnix_fzf_bind() {
  local km
  for km in main viins; do
    (( $+widgets[fzf-history-widget] )) && bindkey -M $km '^R' fzf-history-widget
    (( $+widgets[fzf-file-widget] )) && bindkey -M $km '^T' fzf-file-widget
    # the cd widget, off ALT-C onto CTRL-O
    (( $+widgets[fzf-cd-widget] )) && bindkey -M $km '^O' fzf-cd-widget
    # CTRL-E -> edit the line in nvim (clobbers the default end-of-line)
    (( $+widgets[edit-command-line] )) && bindkey -M $km '^E' edit-command-line
  done
}

# Once, at the first prompt. The flag, rather than removing the hook, because
# precmd_functions is being iterated while this runs.
_bootxnix_fzf_precmd() {
  (( ${_bootxnix_fzf_done:-0} )) && return
  _bootxnix_fzf_done=1
  _bootxnix_fzf_load
  _bootxnix_fzf_bind
}
autoload -Uz add-zsh-hook
add-zsh-hook precmd _bootxnix_fzf_precmd

export FZF_DEFAULT_OPTS='--reverse --info=inline'
export FZF_CTRL_T_OPTS="--preview 'bat --color=always --line-range :100 {}'"
# The cd widget reads FZF_ALT_C_OPTS whatever key it ends up bound to - it is
# fzf's name for the widget, not for the key - so this keeps that name.
export FZF_ALT_C_OPTS="--preview 'ls -1 {}'"

# Vi mode itself is oh-my-zsh's vi-mode plugin (modules/shell.nix), including
# the per-mode cursor shape - nothing to set here.

# Esc (Caps here) leaves viins only after KEYTIMEOUT (default 40 = 0.4s), while
# zle waits to see if it starts an escape sequence. Over RDP that reads as lag.
# 1 = 10ms; costs only multi-key vicmd chords like the plugin's `vv`.
KEYTIMEOUT=1
