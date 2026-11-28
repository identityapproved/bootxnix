# CTF / HTB / THM: only what has to change the current shell lives here. The
# rest are scripts: __serve, __fixhosts, __arsenal, and __wg -s
# for tun/wg addresses (scripts/README.md).

# Set the current target: exports IP/RHOST and stashes it so a new shell can
# pick it back up. `target 10.10.10.10`, then `$IP` / `$RHOST` everywhere.
target() {
  if (( $# )); then
    export IP="$1" RHOST="$1"
    print -r -- "$1" > "${TMPDIR:-/tmp}/target"
    echo "target=$1"
  elif [[ -r "${TMPDIR:-/tmp}/target" ]]; then
    export IP="$(<"${TMPDIR:-/tmp}/target")" RHOST="$IP"
    echo "target=$IP"
  else
    echo "usage: target <ip>"; return 1
  fi
}
