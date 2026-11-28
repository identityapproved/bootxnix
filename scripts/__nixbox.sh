#!/usr/bin/env bash
#
# __nixbox.sh
#
# The box rebuilds from a flake pushed to /root/bootxnix. path: (not a git
# ref) so the gitignored secrets/ are part of the build. The role defaults to
# BOOTXNIX_ROLE, which modules/box.nix sets on every box.
#
# __nixbox - rebuild this box, manage generations, look up packages
#
# Usage: __nixbox [ACTION] [PKG|QUERY] [FLAGS]
#
# Description:
#   Wraps nixos-rebuild and the nix lookups used day to day. Rebuild,
#   update, gc and generations run as root (doas, then sudo).
#
# Actions (at most one; --switch is the default):
#   -s, --switch       build and activate
#   -b, --build        build only
#   -t, --test         activate until reboot, no boot entry
#   -r, --rollback     switch back to the previous generation
#   -u, --update       update flake.lock
#   -g, --gc           delete generations older than --days
#   -G, --gens         list system generations
#   -S, --search Q     nix search nixpkgs Q
#   -x, --shell PKG    shell with PKG on PATH
#   -w, --why PKG      why the system depends on PKG
#   -f, --files PKG    list PKG's store files
#
# Flags:
#   --flake DIR        flake directory (default: /root/bootxnix)
#   --role NAME        configuration (default: $BOOTXNIX_ROLE)
#   --days N           age for --gc (default: 7)
#   -q, --quiet        no command trace
#   -h, --help         show this help
#
# Examples:
#   __nixbox           rebuild and switch
#   __nixbox -u        update inputs, then __nixbox to apply
#   __nixbox -x nmap   one-off shell with nmap

set -euo pipefail

flake=/root/bootxnix
role=${BOOTXNIX_ROLE:-}
days=7
verbose=1 cmd="" subject=""

die() {
  printf '%s\n' "$*" >&2
  exit 1
}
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
need_val() { [[ -n ${2:-} && ${2:-} != -* ]] || die "$1 needs a value"; }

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
  -s | --switch) set_cmd switch ;;
  -b | --build) set_cmd build ;;
  -t | --test) set_cmd test ;;
  -r | --rollback) set_cmd rollback ;;
  -u | --update) set_cmd update ;;
  -g | --gc) set_cmd gc ;;
  -G | --gens) set_cmd gens ;;
  -S | --search) set_cmd search ;;
  -x | --shell) set_cmd shell ;;
  -w | --why) set_cmd why ;;
  -f | --files) set_cmd files ;;
  --flake)
    need_val "$1" "${2:-}"
    flake=$2
    shift
    ;;
  --role)
    need_val "$1" "${2:-}"
    role=$2
    shift
    ;;
  --days)
    need_val "$1" "${2:-}"
    days=$2
    shift
    ;;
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

cmd=${cmd:-switch}
[[ $days =~ ^[0-9]+$ ]] || die "--days takes whole days, not '$days'"
case $cmd in
search | shell | why | files) [[ -n $subject ]] || die "--$cmd needs a package or query" ;;
*) [[ -z $subject ]] || die "--$cmd takes no argument, got: $subject" ;;
esac
case $cmd in
switch | build | test)
  [[ -n $role ]] || die "no role: --role NAME (BOOTXNIX_ROLE is unset)"
  [[ -d $flake ]] || die "no flake at $flake (--flake DIR)"
  ;;
esac

root() {
  if ((EUID == 0)); then
    run "$@"
    return
  fi
  local c
  for c in doas sudo; do
    if command -v "$c" >/dev/null 2>&1; then
      run "$c" "$@"
      return
    fi
  done
  die "needs root: doas or sudo"
}

case $cmd in
switch | build | test) root nixos-rebuild "$cmd" --flake "path:$flake#$role" ;;
rollback) root nixos-rebuild switch --rollback ;;
update) root nix flake update --flake "$flake" ;;
gc) root nix-collect-garbage --delete-older-than "${days}d" ;;
gens) root nix-env --list-generations -p /nix/var/nix/profiles/system ;;
search) run nix search nixpkgs "$subject" ;;
shell) run nix shell "nixpkgs#$subject" ;;
why) run nix why-depends /run/current-system "nixpkgs#$subject" ;;
files)
  out=$(run nix build --no-link --print-out-paths "nixpkgs#$subject")
  run ls -lR "$out"
  ;;
esac
