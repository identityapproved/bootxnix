#!/usr/bin/env bash
#
# __arsenal.sh
#
# Payloads live in your home, not the Nix store, so they can be refreshed
# from upstream without a rebuild. Add a tool by adding its URL to a set.
#
# __arsenal - fetch upload-to-target payloads into ~/arsenal
#
# Usage: __arsenal [FLAGS]
#
# Description:
#   Downloads reverse-shell scripts (shells/) and privesc tools (enum/),
#   overwriting older copies. A failed download is reported and skipped.
#
# Flags:
#   --dir DIR          target directory (default: ~/arsenal)
#   --set NAME         fetch one set only: shells or enum
#   -q, --quiet        no command trace
#   -h, --help         show this help
#
# Examples:
#   __arsenal                    fetch everything
#   __arsenal --set enum         privesc tools only
#   cd ~/arsenal/enum && __serve -p 80

set -euo pipefail

root=$HOME/arsenal
only="" verbose=1

shells=(
  https://raw.githubusercontent.com/besimorhino/powercat/master/powercat.ps1
  https://raw.githubusercontent.com/antonioCoco/ConPtyShell/master/Invoke-ConPtyShell.ps1
)
enum=(
  https://github.com/DominicBreuker/pspy/releases/download/v1.2.1/pspy64
  https://github.com/DominicBreuker/pspy/releases/download/v1.2.1/pspy32
  https://github.com/carlospolop/PEASS-ng/releases/latest/download/linpeas.sh
  https://raw.githubusercontent.com/rebootuser/LinEnum/master/LinEnum.sh
  https://raw.githubusercontent.com/diego-treitos/linux-smart-enumeration/master/lse.sh
  https://github.com/carlospolop/PEASS-ng/releases/latest/download/winPEASx64.exe
  https://github.com/carlospolop/PEASS-ng/releases/latest/download/winPEASx86.exe
  https://github.com/carlospolop/PEASS-ng/releases/latest/download/winPEAS.bat
)

die() {
  printf '%s\n' "$*" >&2
  exit 1
}
usage() { sed -n '/^# __[a-z0-9]* - /,/^$/s/^# \{0,1\}//p' "$0"; }
need_val() { [[ -n ${2:-} && ${2:-} != -* ]] || die "$1 needs a value"; }

while (($#)); do
  case $1 in
  --dir)
    need_val "$1" "${2:-}"
    root=$2
    shift
    ;;
  --set)
    need_val "$1" "${2:-}"
    only=$2
    shift
    ;;
  -q | --quiet) verbose=0 ;;
  -h | --help)
    usage
    exit 0
    ;;
  *) die "unknown argument: $1 (try --help)" ;;
  esac
  shift
done

[[ -z $only || $only == shells || $only == enum ]] || die "--set takes shells or enum, not '$only'"
command -v curl >/dev/null 2>&1 || die "curl missing"

fetch() {
  local set=$1 u
  shift
  mkdir -p "$root/$set"
  for u in "$@"; do
    ((!verbose)) || printf '+ curl -fsSL %s -o %s\n' "$u" "$root/$set/${u##*/}" >&2
    curl -fsSL "$u" -o "$root/$set/${u##*/}" || printf 'FAILED: %s\n' "$u"
  done
}

[[ $only == enum ]] || fetch shells "${shells[@]}"
[[ $only == shells ]] || {
  fetch enum "${enum[@]}"
  chmod +x "$root"/enum/*.sh "$root"/enum/pspy* 2>/dev/null || true
}
echo "arsenal ready in $root"
