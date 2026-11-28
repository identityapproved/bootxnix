#!/usr/bin/env bash
#
# __serve.sh
#
# File transfer to a target. Ports below 1024 (80, 445) are privileged in the
# box, so only then the server runs as root (doas, then sudo).
#
# __serve - serve a directory over HTTP or SMB
#
# Usage: __serve [FLAGS] [SHARE]
#
# Description:
#   HTTP with python's http.server by default; --smb serves the same
#   directory as an SMB2 share (impacket), named SHARE (default: SHARE).
#
# Flags:
#   -s, --smb          SMB instead of HTTP
#   -p, --port N       listen port (default: 8000 HTTP, 445 SMB)
#   --dir DIR          directory to serve (default: current)
#   -q, --quiet        no command trace
#   -h, --help         show this help
#
# Examples:
#   __serve                 HTTP on 8000
#   __serve -p 80           HTTP on 80 (asks for root)
#   __serve -s loot         SMB share "loot" on 445

set -euo pipefail

smb=0 port="" dir=. verbose=1 share=""

die() {
  printf '%s\n' "$*" >&2
  exit 1
}
usage() { sed -n '/^# __[a-z0-9]* - /,/^$/s/^# \{0,1\}//p' "$0"; }
trace() { ((!verbose)) || printf '+ %s\n' "$*" >&2; }
need_val() { [[ -n ${2:-} && ${2:-} != -* ]] || die "$1 needs a value"; }

while (($#)); do
  case $1 in
  -s | --smb) smb=1 ;;
  -p | --port)
    need_val "$1" "${2:-}"
    port=$2
    shift
    ;;
  --dir)
    need_val "$1" "${2:-}"
    dir=$2
    shift
    ;;
  -q | --quiet) verbose=0 ;;
  -h | --help)
    usage
    exit 0
    ;;
  -*) die "unknown flag: $1 (try --help)" ;;
  *)
    [[ -z $share ]] || die "unexpected argument: $1"
    share=$1
    ;;
  esac
  shift
done

((smb)) || [[ -z $share ]] || die "SHARE only applies with --smb"
((smb)) && port=${port:-445} || port=${port:-8000}
if ! [[ $port =~ ^[0-9]+$ ]] || ((port < 1 || port > 65535)); then
  die "--port takes 1-65535, not '$port'"
fi
[[ -d $dir ]] || die "no such directory: $dir"
dir=$(realpath -- "$dir")

if ((smb)); then
  command -v smbserver.py >/dev/null 2>&1 || die "smbserver.py missing: add impacket"
  cmdline=(smbserver.py -smb2support -port "$port" "${share:-SHARE}" "$dir")
else
  cmdline=(python3 -m http.server "$port" --directory "$dir")
fi

if ((port < $(cat /proc/sys/net/ipv4/ip_unprivileged_port_start) && EUID != 0)); then
  for c in doas sudo; do
    if command -v "$c" >/dev/null 2>&1; then
      cmdline=("$c" "${cmdline[@]}")
      break
    fi
  done
fi

trace "${cmdline[@]}"
exec "${cmdline[@]}"
