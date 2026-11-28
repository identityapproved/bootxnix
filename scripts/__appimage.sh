#!/usr/bin/env bash
#
# __appimage.sh
#
# The box has no GPU (xorgxrdp software rendering), so Electron AppImages
# start with WebGL blocklisted and the window closes. Routing GL through
# ANGLE on SwiftShader fixes that. The flags are Chromium-only, so native
# AppImages take --plain.
#
# __appimage - run an AppImage, with software-GL flags for Electron
#
# Usage: __appimage [FLAGS] APPIMAGE [-- ARGS...]
#
# Flags:
#   --plain            no Electron flags (native AppImages)
#   -q, --quiet        no command trace
#   -h, --help         show this help
#
# Examples:
#   __appimage Obsidian.AppImage
#   __appimage --plain Tool.AppImage -- --some-flag

set -euo pipefail

plain=0 verbose=1 app=""

die() {
  printf '%s\n' "$*" >&2
  exit 1
}
usage() { sed -n '/^# __[a-z0-9]* - /,/^$/s/^# \{0,1\}//p' "$0"; }

while (($#)); do
  case $1 in
  --plain) plain=1 ;;
  -q | --quiet) verbose=0 ;;
  -h | --help)
    usage
    exit 0
    ;;
  --)
    shift
    break
    ;;
  -*) die "unknown flag: $1 (try --help)" ;;
  *)
    [[ -z $app ]] || die "unexpected argument: $1 (app arguments go after --)"
    app=$1
    ;;
  esac
  shift
done

[[ -n $app ]] || die "no AppImage given (try --help)"
[[ -f $app ]] || die "no such file: $app"
command -v appimage-run >/dev/null 2>&1 || die "appimage-run missing: programs.appimage"

cmdline=(appimage-run "$app")
((plain)) || cmdline+=(--use-gl=angle --use-angle=swiftshader --ignore-gpu-blocklist --enable-unsafe-swgl)
cmdline+=("$@")

((!verbose)) || printf '+ %s\n' "${cmdline[*]}" >&2
exec "${cmdline[@]}"
