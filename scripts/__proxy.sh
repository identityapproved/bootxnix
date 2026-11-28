#!/usr/bin/env bash
#
# __proxy.sh
#
# ZAP and mitmproxy both default to 8080; the box gives each its own port
# (PROXY_PORT_ZAP / PROXY_PORT_MITM, set system-wide by modules/proxies.nix).
# Firefox/Zen trust the CAs by policy; Chromium/Brave read ~/.pki/nssdb, which
# only certutil can write, hence --ca. ZAP keeps its CA only inside
# config.xml (base64url PKCS12 with ZAP's fixed keystore password), so --ca
# exports it as PEM first; mitmproxy mints its CA on first start, so --ca
# gives mitmdump a two-second run when it is missing.
#
# __proxy - start mitmproxy or ZAP on its port, or trust their CAs
#
# Usage: __proxy [ACTION] [FLAGS]
#
# Actions (at most one; --mitm is the default):
#   -m, --mitm         mitmproxy console
#   -w, --web          mitmweb UI
#   -z, --zap          ZAP GUI
#   -c, --ca           add both CAs to Chromium/Brave's NSS db
#
# Flags:
#   -p, --port N       listen port (default: the box's mitm/zap port)
#   -q, --quiet        no command trace
#   -h, --help         show this help
#
# Examples:
#   __proxy            mitmproxy on the mitm port
#   __proxy -z         ZAP on the zap port
#   __proxy -c         after each proxy has run once; restart the browser

set -euo pipefail

port="" verbose=1 cmd=""
zapca=$HOME/.local/share/bootxnix/ca/zap-root-ca.pem
mitmca=$HOME/.mitmproxy/mitmproxy-ca-cert.pem
nssdb=$HOME/.pki/nssdb

die() {
  printf '%s\n' "$*" >&2
  exit 1
}
usage() { sed -n '/^# __[a-z0-9]* - /,/^$/s/^# \{0,1\}//p' "$0"; }
run() {
  ((!verbose)) || printf '+ %s\n' "$*" >&2
  "$@"
}
set_cmd() {
  [[ -z $cmd || $cmd == "$1" ]] || die "--$cmd and --$1 are separate actions; pick one"
  cmd=$1
}

# -p takes a value and ends a bundle (-zp9000 is -z -p 9000).
args=()
for a in "$@"; do
  if [[ $a =~ ^-[a-zA-Z]{2,} ]]; then
    for ((i = 1; i < ${#a}; i++)); do
      args+=("-${a:i:1}")
      if [[ ${a:i:1} == p ]]; then
        ((i + 1 < ${#a})) && args+=("${a:i+1}")
        break
      fi
    done
  else
    args+=("$a")
  fi
done
set -- ${args[@]+"${args[@]}"}

while (($#)); do
  case $1 in
  -m | --mitm) set_cmd mitm ;;
  -w | --web) set_cmd web ;;
  -z | --zap) set_cmd zap ;;
  -c | --ca) set_cmd ca ;;
  -p | --port)
    [[ -n ${2:-} && $2 != -* ]] || die "$1 needs a value"
    port=$2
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

cmd=${cmd:-mitm}
[[ $cmd != ca || -z $port ]] || die "--port does not apply to --ca"
case $cmd in
zap) port=${port:-${PROXY_PORT_ZAP:-8090}} ;;
*) port=${port:-${PROXY_PORT_MITM:-8082}} ;;
esac
if ! [[ $port =~ ^[0-9]+$ ]] || ((port < 1 || port > 65535)); then
  die "--port takes 1-65535, not '$port'"
fi

need() { command -v "$1" >/dev/null 2>&1 || die "$1 missing: this box has no proxies module"; }

export_zap_ca() {
  local ks
  ks=$(sed -n 's:.*<ks>\(.*\)</ks>.*:\1:p' "$HOME/.ZAP/config.xml" 2>/dev/null | head -n 1)
  [[ -n $ks ]] || return 0
  mkdir -p "${zapca%/*}"
  printf '%s' "$ks" | tr '_-' '/+' | base64 -di 2>/dev/null |
    openssl pkcs12 -nokeys -passin pass:0w45P.Z4p 2>/dev/null |
    openssl x509 -out "$zapca" || {
    rm -f "$zapca"
    echo "could not export ZAP's CA from config.xml" >&2
  }
}

cmd_ca() {
  local found=0 name src
  need certutil
  if [[ ! -f $mitmca ]] && command -v mitmdump >/dev/null 2>&1; then
    echo "generating the mitmproxy CA..."
    mitmdump -q -p "$port" >/dev/null 2>&1 &
    sleep 2
    kill $! 2>/dev/null || true
    wait $! 2>/dev/null || true
  fi
  mkdir -p "$nssdb"
  [[ -f $nssdb/cert9.db ]] || run certutil -N -d "sql:$nssdb" --empty-password
  export_zap_ca
  for name in zap mitmproxy; do
    [[ $name == zap ]] && src=$zapca || src=$mitmca
    [[ -f $src ]] || {
      echo "no $name CA yet ($src)"
      continue
    }
    # -A replaces a same-named entry, so a re-run is a no-op.
    run certutil -A -d "sql:$nssdb" -t "C,," -n "$name CA" -i "$src" && found=1
  done
  ((found)) || die "start each proxy once (__proxy, __proxy -z), then re-run"
  echo "restart chromium/brave; firefox/zen read the same files by policy"
}

case $cmd in
mitm) need mitmproxy && run exec mitmproxy -p "$port" ;;
web) need mitmweb && run exec mitmweb -p "$port" ;;
zap) need zap && run exec zap -config "network.localServers.mainProxy.port=$port" ;;
ca) cmd_ca ;;
esac
