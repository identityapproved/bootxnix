#!/usr/bin/env bash
#
# __wg.sh
#
# wg-quick names the interface after the config file (resolving symlinks), so
# the chosen config is copied to a root-only tmpfs file and the interface is
# always "wg". Rotation swaps the peer in place when the new config has the
# same PrivateKey and Address (Mullvad: one key per device): routes and DNS
# stay, and with no peer set packets are dropped, never sent out eth0.
#
# __wg - WireGuard: up, rotate, down, status, list
#
# Usage: __wg [ACTION] [NAME|FILTER] [FLAGS]
#
# Description:
#   Brings one config from DIR up as interface wg. An exact NAME picks
#   that config, a FILTER (ch, ch-zrh) picks at random among names starting
#   with it, nothing picks at random from all. Only the tunnel this script
#   started is rotated or taken down. Short flags bundle (-uc).
#
# Actions (at most one; --status is the default):
#   -u, --up [NAME|FILTER]    bring the tunnel up
#   -r, --rotate [FILTER]     switch server, in place when keys match
#   -d, --down                take the tunnel down
#   -s, --status              tunnel state plus any other wg/tun links
#   -l, --list [FILTER]       config names in DIR
#
# Flags:
#   --dir DIR        config directory (default: /etc/wireguard)
#   -c, --check      ask am.i.mullvad.net for the exit after the action
#   -q, --quiet      no command trace
#   -h, --help       show this help
#
# Examples:
#   __wg -l ch            Swiss configs
#   __wg -u ch -c         random Swiss server, then show the exit
#   __wg -r               another random server, tunnel stays up
#   __wg -d               take it down
#
# Files:
#   /run/wg/wg.conf    copy of the active config (root, tmpfs)
#   /run/wg/server        name of the active config

set -euo pipefail

dir=/etc/wireguard
ifc=wg
state=/run/wg
check=0 verbose=1 started=0
cmd="" subject=""

die() {
  printf '%s\n' "$*" >&2
  exit 1
}
note() { printf '%s\n' "$*"; }
usage() { sed -n '/^# __[a-z0-9]* - /,/^$/s/^# \{0,1\}//p' "$0"; }
trace() { ((!verbose)) || printf '+ %s\n' "$*" >&2; }
run() {
  trace "$@"
  "$@"
}
set_cmd() {
  [[ -z $cmd || $cmd == "$1" ]] || die "--$cmd and --$1 are separate actions; pick one"
  cmd=$1
}

# No short flag takes a value, so a bundle (-uc) just splits.
args=()
for a in "$@"; do
  if [[ $a =~ ^-[a-zA-Z]{2,}$ ]]; then
    for ((i = 1; i < ${#a}; i++)); do args+=("-${a:i:1}"); done
  else
    args+=("$a")
  fi
done
set -- ${args[@]+"${args[@]}"}

while (($#)); do
  case $1 in
  -u | --up) set_cmd up ;;
  -r | --rotate) set_cmd rotate ;;
  -d | --down) set_cmd down ;;
  -s | --status) set_cmd status ;;
  -l | --list) set_cmd list ;;
  --dir)
    [[ -n ${2:-} && $2 != -* ]] || die "--dir needs a value"
    dir=$2
    shift
    ;;
  -c | --check) check=1 ;;
  -q | --quiet) verbose=0 ;;
  -h | --help)
    usage
    exit 0
    ;;
  -*) die "unknown flag: $1 (try --help)" ;;
  *)
    [[ -z $subject ]] || die "unexpected argument: $1"
    subject=$1
    ;;
  esac
  shift
done

cmd=${cmd:-status}
if [[ $cmd == down || $cmd == status ]] && [[ -n $subject ]]; then
  die "--$cmd takes no argument, got: $subject"
fi
[[ $subject =~ ^[a-zA-Z0-9_=+.-]*$ ]] || die "bad name or filter: $subject"
[[ -d $dir ]] || die "no config directory: $dir (--dir DIR)"
command -v wg-quick >/dev/null 2>&1 || die "wg-quick missing: add wireguard-tools"

esc=""
((EUID == 0)) || esc=$(command -v doas || command -v sudo || true)
root() { run ${esc:+"${esc##*/}"} "$@"; }

# KEY = value from a config; sed, not awk -F=, because base64 keys end in '='.
field() { sed -n "s/^$2 *= *//p" "$1" | head -n 1; }
is_up() { [[ -e /sys/class/net/$ifc ]]; }

# One config path: the exact name, else a random match of the filter,
# never the name in $2 (the current server) when there is a choice.
pick() {
  local -a m=()
  [[ -n $1 && -f $dir/$1.conf && $1 != "${2:-}" ]] && {
    printf '%s\n' "$dir/$1.conf"
    return
  }
  for f in "$dir/$1"*.conf; do
    [[ -f $f && ${f##*/} != "${2:-}.conf" ]] && m+=("$f")
  done
  ((${#m[@]})) || die "no other config matches '$1' in $dir (try --list)"
  printf '%s\n' "${m[RANDOM%${#m[@]}]}"
}

save_state() {
  root install -d -m 0755 "$state"
  root install -m 0600 "$1" "$state/$ifc.conf"
  basename "$1" .conf | root tee "$state/server" >/dev/null
}

# Undo a half-finished up only; a finished one belongs to --down.
cleanup() {
  ((started)) && return 0
  if is_up; then root wg-quick down "$state/$ifc.conf" || true; fi
  root rm -f "$state/$ifc.conf" "$state/server"
}

exit_check() {
  ((check)) || return 0
  run curl -fsS --max-time 10 https://am.i.mullvad.net/connected || note "exit check failed"
}

bring_up() {
  trap cleanup EXIT INT TERM HUP
  save_state "$1"
  root wg-quick up "$state/$ifc.conf"
  started=1
  note "up: $(basename "$1" .conf)"
}

bring_down() {
  if is_up; then root wg-quick down "$state/$ifc.conf"; fi
  root rm -f "$state/$ifc.conf" "$state/server"
}

cmd_up() {
  is_up && die "$ifc is already up: --rotate or --down"
  bring_up "$(pick "$subject")"
  exit_check
}

cmd_rotate() {
  local cur new old
  cur=$(cat "$state/server" 2>/dev/null) || true
  is_up && [[ -n $cur ]] || die "no $ifc tunnel started by __wg: --up first"
  old=$dir/$cur.conf
  [[ -f $old ]] || die "$cur is not in $dir any more: --down, then --up"
  new=$(pick "$subject" "$cur")
  if [[ $(field "$new" PrivateKey) != "$(field "$old" PrivateKey)" ||
  $(field "$new" Address) != "$(field "$old" Address)" ||
  -n $(field "$new" PresharedKey)$(field "$old" PresharedKey) ]]; then
    note "keys, address or PSK differ: down, then up"
    bring_down
    bring_up "$new"
    exit_check
    return
  fi
  if ! root wg set "$ifc" peer "$(field "$old" PublicKey)" remove \
    peer "$(field "$new" PublicKey)" endpoint "$(field "$new" Endpoint)" \
    allowed-ips "$(field "$new" AllowedIPs | tr -d ' ')"; then
    root wg set "$ifc" peer "$(field "$old" PublicKey)" endpoint "$(field "$old" Endpoint)" \
      allowed-ips "$(field "$old" AllowedIPs | tr -d ' ')" || true
    die "peer swap failed: kept $cur"
  fi
  save_state "$new"
  note "rotated: $cur -> $(basename "$new" .conf)"
  exit_check
}

cmd_down() {
  [[ -f $state/server ]] || die "no tunnel started by __wg (nothing in $state)"
  bring_down
  note "down"
}

cmd_status() {
  if is_up; then
    note "server: $(cat "$state/server" 2>/dev/null || echo 'unknown (not started by __wg)')"
    root wg show "$ifc"
  else
    note "$ifc down"
  fi
  run ip -br addr show type wireguard 2>/dev/null || true
  run ip -br addr show type tun 2>/dev/null || true
  exit_check
}

cmd_list() {
  local -a m=()
  for f in "$dir/$subject"*.conf; do [[ -f $f ]] && m+=("${f##*/}"); done
  ((${#m[@]})) || die "no config matches '$subject' in $dir"
  printf '%s\n' "${m[@]%.conf}" | column
}

case $cmd in
up) cmd_up ;;
rotate) cmd_rotate ;;
down) cmd_down ;;
status) cmd_status ;;
list) cmd_list ;;
esac
