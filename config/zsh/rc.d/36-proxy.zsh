# Intercepting-proxy helpers. The declarative half lives in modules/proxies.nix
# (PAC template, brave-proxy/chromium-proxy, Firefox/Zen CA policy, the Java/AWT
# environment); what is left is the part no config file can do, because it
# writes into per-user databases the tools create at runtime.
#
# $PROXY_PORT_ZAP / $PROXY_PORT_MITM come from environment.sessionVariables, so
# they are set for sh-spawned commands too, not just this shell.

# Start mitmproxy on the box's mitm port instead of its 8080 default, so it and
# ZAP can run at the same time. `mitm` is interactive, `mitmw` is the web UI.
mitm()  { mitmproxy -p "${1:-$PROXY_PORT_MITM}"; }
mitmw() { mitmweb   -p "${1:-$PROXY_PORT_MITM}"; }

# ZAP on its own port. The key is the network add-on's (ZAP 2.12+); ZAP still
# defaults to 8080, which collides with anything else listening there.
zapgui() {
  zap -config "network.localServers.mainProxy.port=${PROXY_PORT_ZAP}" "$@"
}

# Trust the proxy CAs.
#
# Firefox and Zen pick them up on their own: the Certificates policy in
# modules/browsers.nix points at the paths below and Firefox re-reads it every
# start. Chromium and Brave do not - they read ~/.pki/nssdb, which is a per-user
# NSS database that only certutil can write. That is what this is for.
#
# Run it once after starting each proxy for the first time (the CA does not
# exist until then), and again if you ever regenerate one.
proxyca() {
  local nssdb="$HOME/.pki/nssdb" found=0 name src

  if ! command -v certutil >/dev/null 2>&1; then
    echo "proxyca: certutil not found (nss); Firefox/Zen still work via policy" >&2
    return 1
  fi

  # mitmproxy mints its CA on startup and never on demand, so give it a
  # two-second run if the CA is not there yet. The CA is written while the
  # config loads, before the listener binds, so this still works when another
  # mitmproxy already holds the port.
  if [[ ! -f "$HOME/.mitmproxy/mitmproxy-ca-cert.pem" ]] \
     && command -v mitmdump >/dev/null 2>&1; then
    echo "proxyca: generating the mitmproxy CA..."
    mitmdump -q -p "${PROXY_PORT_MITM:-8082}" >/dev/null 2>&1 &
    local pid=$!
    sleep 2
    kill "$pid" 2>/dev/null
    wait "$pid" 2>/dev/null
  fi

  mkdir -p "$nssdb"
  # An empty NSS db has to be created before anything can be added to it.
  [[ -f "$nssdb/cert9.db" ]] || certutil -N -d "sql:$nssdb" --empty-password

  # ZAP keeps its root CA only inside config.xml: a base64url PKCS12 under
  # <rootCa><ks>, with ZAP's fixed keystore password. Export it as PEM so the
  # NSS db and the Firefox/Zen policy (modules/proxies.nix) can read it.
  local zapca="$HOME/.local/share/bootxnix/ca/zap-root-ca.pem" ks
  ks=$(sed -n 's:.*<ks>\(.*\)</ks>.*:\1:p' "$HOME/.ZAP/config.xml" 2>/dev/null)
  if [[ -n "$ks" ]]; then
    mkdir -p "${zapca:h}"
    print -rn -- "${ks[(f)1]}" | tr '_-' '/+' | base64 -di 2>/dev/null \
      | openssl pkcs12 -nokeys -passin pass:0w45P.Z4p 2>/dev/null \
      | openssl x509 -out "$zapca" \
      || { echo "proxyca: could not export ZAP's CA from config.xml" >&2; rm -f "$zapca"; }
  fi

  for name src in \
    zap       "$zapca" \
    mitmproxy "$HOME/.mitmproxy/mitmproxy-ca-cert.pem"
  do
    [[ -f "$src" ]] || { echo "proxyca: no $name CA yet ($src)"; continue; }
    # -A replaces an entry with the same nickname, so re-running is a no-op
    # rather than a duplicate. CT means: trusted to issue server certs.
    if certutil -A -d "sql:$nssdb" -t "C,," -n "$name CA" -i "$src"; then
      echo "proxyca: $name CA -> chromium/brave"
      found=1
    fi
  done

  if (( found )); then
    echo "proxyca: restart chromium/brave to pick it up."
    echo "proxyca: firefox/zen read the same files by policy - just restart them."
  else
    echo "proxyca: start each proxy once (zapgui / mitm), then re-run." >&2
    return 1
  fi
}
