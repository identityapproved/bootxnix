# CTF / HTB / THM workflow helpers. Native reimplementations of the docker-based
# serve helpers from refs/maxos-legacy (bootxnix has no docker): the tools they
# wrapped - impacket, penelope, python3 - are installed directly here. Loaded
# after 30-functions.zsh by the rc.d loop in modules/shell.nix.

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

# HTB/THM VPN address at a glance (pairs with the `myip` alias).
tun() { ip -br a show tun0 2>/dev/null || echo "tun0 down"; }

# Make /etc/hosts writable for this boot. NixOS ships it as a read-only store
# symlink, so `sudo vi /etc/hosts` fails with E166; this swaps it for a regular
# copy you then edit normally. Undone by the next nixos-rebuild/reboot. `fixhosts`.
fixhosts() {
  [[ -L /etc/hosts ]] || { echo "/etc/hosts already a writable file"; return 0; }
  sudo cp --remove-destination "$(readlink -f /etc/hosts)" /etc/hosts &&
    sudo chmod 0644 /etc/hosts &&
    echo "/etc/hosts writable now: sudo vi /etc/hosts  (resets on rebuild/reboot)"
}

# Serve the current directory over HTTP. `serve` or `serve 8080` (default 8000).
serve()     { python3 -m http.server "${1:-8000}"; }
httpserve() { serve "$@"; }

# Serve the current directory over SMB for file transfer to a target.
# Port 445 is privileged: run under sudo (wheel has it, with a password).
#   smbserve            -> share name SHARE
#   smbserve loot       -> share name loot
smbserve() {
  local share="${1:-SHARE}"
  echo "smb://<you>:445/${share}  ->  $PWD  (needs sudo for :445)"
  smbserver.py -smb2support "$share" "$PWD"
}

# Reverse-shell listener via penelope (auto-upgrades the shell). `listen` or
# `listen 9001` (default 4444).
listen() { penelope "${1:-4444}"; }

# Fill ~/arsenal with the upload-to-target payloads: shells/ (reverse-shell
# scripts) and enum/ (privesc binaries + scripts). The dir, its subdirs and a
# README exist at login (modules/tooling/ctf.nix) so you see them without running
# anything; `arsenal` populates them. Then `cd ~/arsenal/<dir> && serve 80`.
# Add a tool by dropping its URL in the matching list below.
arsenal() {
  local root="$HOME/arsenal" u dir
  local -A sets=(
    shells "
      https://raw.githubusercontent.com/besimorhino/powercat/master/powercat.ps1
      https://raw.githubusercontent.com/antonioCoco/ConPtyShell/master/Invoke-ConPtyShell.ps1
    "
    enum "
      https://github.com/DominicBreuker/pspy/releases/download/v1.2.1/pspy64
      https://github.com/DominicBreuker/pspy/releases/download/v1.2.1/pspy32
      https://github.com/carlospolop/PEASS-ng/releases/latest/download/linpeas.sh
      https://raw.githubusercontent.com/rebootuser/LinEnum/master/LinEnum.sh
      https://raw.githubusercontent.com/diego-treitos/linux-smart-enumeration/master/lse.sh
      https://github.com/carlospolop/PEASS-ng/releases/latest/download/winPEASx64.exe
      https://github.com/carlospolop/PEASS-ng/releases/latest/download/winPEASx86.exe
      https://github.com/carlospolop/PEASS-ng/releases/latest/download/winPEAS.bat
    "
  )
  for dir in ${(k)sets}; do
    mkdir -p "$root/$dir"
    for u in ${=sets[$dir]}; do
      printf '  %-6s -> %s\n' "$dir" "${u:t}"
      curl -fsSL "$u" -o "$root/$dir/${u:t}" || printf '     FAILED: %s\n' "$u"
    done
  done
  chmod +x "$root"/enum/*.sh "$root"/enum/pspy* 2>/dev/null
  printf 'arsenal ready in %s\n' "$root"
}
