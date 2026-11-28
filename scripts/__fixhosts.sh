#!/usr/bin/env bash
#
# __fixhosts.sh
#
# NixOS ships /etc/hosts as a read-only store symlink, so editing it fails
# with E166. Replacing the link with a regular copy makes it editable until
# the next rebuild or reboot, which puts the symlink back.
#
# __fixhosts - make /etc/hosts writable for this boot
#
# Usage: __fixhosts [FLAGS]
#
# Flags:
#   -q, --quiet        no command trace
#   -h, --help         show this help
#
# Examples:
#   __fixhosts         then: sudoedit /etc/hosts

set -euo pipefail

verbose=1

die() {
  printf '%s\n' "$*" >&2
  exit 1
}
usage() { sed -n '/^# __[a-z0-9]* - /,/^$/s/^# \{0,1\}//p' "$0"; }
run() {
  ((!verbose)) || printf '+ %s\n' "$*" >&2
  "$@"
}

while (($#)); do
  case $1 in
  -q | --quiet) verbose=0 ;;
  -h | --help)
    usage
    exit 0
    ;;
  *) die "unknown argument: $1 (try --help)" ;;
  esac
  shift
done

if [[ ! -L /etc/hosts ]]; then
  echo "/etc/hosts is already a regular file"
  exit 0
fi

esc=""
if ((EUID != 0)); then
  for c in doas sudo; do
    if command -v "$c" >/dev/null 2>&1; then
      esc=$c
      break
    fi
  done
  [[ -n $esc ]] || die "needs root: doas or sudo"
fi

src=$(readlink -f /etc/hosts)
run ${esc:+"$esc"} cp --remove-destination "$src" /etc/hosts
run ${esc:+"$esc"} chmod 0644 /etc/hosts
[[ -f /etc/hosts && ! -L /etc/hosts ]] || die "/etc/hosts is still a symlink"
echo "/etc/hosts is writable until the next rebuild or reboot"
