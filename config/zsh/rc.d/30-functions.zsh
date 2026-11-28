# yazi: cd to the directory yazi was left in on exit.
function yy() {
  local tmp="$(mktemp -t "yazi-cwd.XXXXXX")"
  yazi "$@" --cwd-file="$tmp"
  if cwd="$(cat -- "$tmp")" && [[ -n "$cwd" && "$cwd" != "$PWD" ]]; then
    builtin cd -- "$cwd"
  fi
  rm -f -- "$tmp"
}

# fuzzy-pick a command, then man / tldr it
fman()  { local c; c=$(print -rl -- ${(k)commands} | sort -u | fzf --no-preview) && man "$c"; }
ftldr() { if (( $# )); then tldr "$@"; return; fi
          local c; c=$(print -rl -- ${(k)commands} | sort -u | fzf --no-preview) && tldr "$c"; }

# fuzzy-pick a path under $HOME and cd into its directory
fcd() { cd ~ || return; local t; t=$(fzf | sed 's:/[^/]*$::') && [[ -n "$t" ]] && cd "$t"; }

# fuzzy-pick a file and open/cat/bat it
fv()   { local f; f=$(fzf) && [[ -n "$f" ]] && vim "$f"; }
fcat() { local f; f=$(find . -type f | fzf) && [[ -n "$f" ]] && cat "$f"; }
fbat() { local f; f=$(find . -type f | fzf) && [[ -n "$f" ]] && bat "$f"; }

# scratch markdown buffer
vt() { vim "$(mktemp "${TMPDIR:-/tmp}/vt-XXXXXX.md")"; }

# fuzzy alias / git-alias browsers
falias() { alias | fzf; }
galias() { git config --get-regexp '^alias\.' | fzf; }
