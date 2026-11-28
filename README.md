# bootxnix

Unprivileged Incus NixOS containers for lab work: suckless desktop (dwm + st +
dmenu + slstatus), a role toolset, and a Rose Pine theme, reached from a trusted
laptop over RDP. Three roles share everything but their tools:

| role        | address    | tooling                                                     |
|-------------|------------|-------------------------------------------------------------|
| `ctf`       | 10.77.0.10 | CTF / pentest: web + recon, AD, exploitation, RE, pwn, RF   |
| `bugbounty` | 10.77.0.11 | web + recon, ZAP/mitmproxy; grows as targets need tools     |
| `osint`     | 10.77.0.12 | OSINT starter kit (people, domains, metadata)               |

Every box has VPN and tunnelling (openvpn, wireguard, chisel, ligolo-ng,
proxychains, socat) and a `tun` device.

**No user or host name is committed.** They live in the gitignored
`secrets/identities.nix`, one entry per role (copy the `.example`); the flake
attributes and `hosts/` files use role names only. Below, `<user>` and
`<instance>` stand for those values. Incus instance names are chosen on the VPS
and never touch the repo.

## Layout

```
flake.nix              nixosConfigurations.{ctf,bugbounty,osint}; inputs: nixpkgs 26.05, zen-browser, penelope, pwn.navi
hosts/<role>.nix       thin: identity from secrets/identities.nix + the role's tooling imports
lib/rose-pine.nix      the palette, single source of truth for the hand-written themes
lib/pick.nix           include a package only if the pinned nixpkgs has it
modules/
  box.nix              shared by every box: options (ports 45022 ssh / 45389 rdp), user, firewall, nix, shared imports
  tunneling.nix        wireguard/chisel/ligolo-ng/proxychains/socat (openvpn is in base.nix)
  base.nix             CLI base + lainland CLI stack; navi (cheats pinned as an input)
  languages.nix        python/go/node/rust/lua runtimes; C headers + static libfuse/glibc
  tooling/web.nix      web/bug-bounty + recon, wordlists/payloads (ctf, bugbounty)
  tooling/ctf.nix      AD, exploitation, RE, pwn, RF, ~/arsenal; penelope pinned (ctf)
  tooling/osint.nix    OSINT starter set (osint)
  ssh.nix              key-only sshd on 45022
  shell.nix            zsh (oh-my-zsh random theme, vi-mode plugin) + rc.d loader
  tmux.nix             /etc config; ssh logins auto-attach tmux "ssh"
  nvim.nix             neovim + stock LazyVim (config/nvim); LSPs/formatters from Nix, Mason off
  vim.nix              parked custom vim, kept but not imported
  desktop.nix          dwm/st/slstatus (Rose Pine), xrdp session, wallpapers, dark GTK/Qt
  browsers.nix         firefox/chromium/brave/tor + zen, startpage homepage, dark + proxy CAs
  proxies.nix          ZAP/mitmproxy: CA paths, PAC + proxied browser launchers, Java/AWT env (ctf, bugbounty)
  scripts.nix          optional: scripts/__*.sh on PATH (toggle: bootxnix.scripts.enable / exclude)
scripts/               optional __* helpers (__wg, __nixbox, __serve, ...); see scripts/README.md
config/                the actual dotfiles/configs shipped read-only under /etc/bootxnix
secrets/               ssh-keys.nix, identities.nix (gitignored); commit the .examples only
```

## What runs, and as whom

- **root (stock NixOS services only):** sshd, xrdp/xrdp-sesman, nix-daemon, and
  the container's systemd basics. This repo defines **no** systemd units, timers
  or root scripts of its own.
- **the logged-in user, per RDP session:** the generated session command, dwm,
  slstatus, a `feh` wallpaper loop, and whatever is launched from dwm.
- `/etc/bootxnix/` holds only data (zsh rc.d, wallpapers, startpage, browser
  themes, wordlists). Nothing there is on `$PATH`.

## Ports

Non-default on purpose: sshd 45022, xrdp 45389. That is obscurity, not the
control — the real gate is the host's nftables forward rule, which only lets the
one laptop reach these two ports. The host's own 22/2222/3389 stay closed.

The intercepting proxies listen on loopback only: **ZAP 8090, mitmproxy 8082**
(both default to 8080 and would collide). Those numbers are `proxyPorts` in
`modules/box.nix` and everything else - the PAC template, the shell helpers -
is generated from them.

## Web proxies

Installed is not usable: what was missing was CA trust and a way to select a
proxy.

- **CA trust.** ZAP and mitmproxy each mint a root CA the first time they run,
  under `$HOME`. Firefox and Zen keep their own trust store and read those two
  paths through the `Certificates` policy, so they need nothing from you beyond
  a restart. Chromium and Brave read `~/.pki/nssdb`, which only `certutil` can
  write and no policy can reach, so run **`__proxy -c`** once after starting each
  proxy for the first time. It generates the mitmproxy CA if it is missing,
  exports ZAP's (ZAP writes no CA file; the root sits inside
  `~/.ZAP/config.xml`) to `~/.local/share/bootxnix/ca/zap-root-ca.pem`, loads
  whatever exists into the NSS db, and says which ones it found. Firefox/Zen
  read that exported file too, so they also need `__proxy -c` once for ZAP.
- **Proxied browsers.** No proxy extension (FoxyProxy imports never took, so
  it is removed everywhere). `brave-proxy` and `chromium-proxy` (also in
  dmenu) start a separate profile under `~/.local/share/bootxnix/` with the
  same policy extensions as normal Brave/Chromium (Vimium C included; the
  first launch fetches them through the proxy, so start ZAP or mitmproxy
  first), routed by `~/.config/bootxnix/proxy.pac`. The first launch seeds
  that file from `/etc/bootxnix/proxy.pac`; it is yours to edit and is re-read
  on every launch, so edit and relaunch. Default: everything to ZAP 8090, or
  mitmproxy 8082 if ZAP is down (with both up, ZAP gets it all; run one, or
  route hosts per tool in the file) - two alternatives, not a chain, and never
  DIRECT, so with neither running nothing loads. Commented examples in the
  file: one tool for a host, DIRECT exclusions, blocking. Routing is by host
  only (HTTPS hides the path from PAC). Normal Brave/Chromium, Firefox and Zen
  stay unproxied.
- **One tool per browser.** `brave-zap`, `brave-mitm`, `chromium-zap`,
  `chromium-mitm` ignore the PAC file and send everything to that one proxy,
  each from its own profile, so e.g. Brave through ZAP and Chromium through
  mitmproxy run side by side. One process per profile: a second launch while
  a window is open only adds a window and ignores new flags or PAC edits, so
  close them all before relaunching.
- **No vendor noise.** Every launcher blocks `*.brave.com` in the PAC it
  generates (the browser's updater, variations, dictionary and stats calls),
  whatever your file says, and starts with component updates, domain
  reliability reports and pings switched off. Background networking stays on:
  switching it off would also stop the extension installs.
- **Launcher** (`scripts/__proxy.sh`): `__proxy` (mitmproxy), `__proxy -w`
  (mitmweb) and `__proxy -z` (ZAP) start each tool on its own port instead of
  the shared 8080 default.
  Plain `mitmproxy`/`mitmweb` land on 127.0.0.1:8082 too.
- **mitmproxy config.** `~/.mitmproxy/config.yaml` is a link to
  `/etc/bootxnix/mitmproxy/config.yaml` (`mitmConfig` in
  `modules/proxies.nix`), re-made on every switch: dark palette, loopback
  8082, the editor's trailing newline stripped from edited bodies,
  anticache/anticomp, Host header in URLs, upstream self-signed certs
  accepted (`ssl_insecure`), bodies over 10 MB streamed, and every flow
  appended to `~/.mitmproxy/flows/<date>.mitm` (`mitmproxy -r` to reopen;
  prune it yourself). mitmweb opens no browser: use 127.0.0.1:8081. Change it
  in the repo; one-offs with `--set key=value`.

ZAP's OAST callback binds `0.0.0.0` on a random high port on every start. The
input-drop firewall in `modules/box.nix` is what keeps that off `eth0`.

## Scripts

Logic lives in `scripts/` rather than in shell aliases. `modules/scripts.nix`
puts every `scripts/__*.sh` on PATH without the `.sh`, and shellchecks it at
build time. zsh keeps only the short aliases and the functions that have to
change the current shell (`target`, `yy`, `fcd`). The set is optional:
`bootxnix.scripts.enable = false;`, an `exclude` list, or deleting the
directory removes it (scripts/README.md).

- `__wg`: WireGuard from `/etc/wireguard` as interface `wg`. `-u [FILTER]`
  brings up a random or named config, `-r` rotates the server in place (same
  key, so no teardown), `-d` takes it down, `-s` shows status, `-l` lists
  configs, `-c` checks the exit.
- `__nixbox`: rebuild (`-s` default, `-b`, `-t`, `-r`), `-u` flake update,
  `-g` gc, `-G` generations, `-S`/`-x`/`-w`/`-f` nix lookups.
- `__serve`, `__fixhosts`, `__arsenal`: CTF file transfer,
  /etc/hosts and payloads.
- `__proxy`: mitmproxy, mitmweb or ZAP on the box's ports; `-c` trusts their CAs.
- `__appimage`: Electron AppImages with software GL.

## Editor

`nvim` (also `vim`, `vi`, `v`, `$EDITOR`) runs the stock LazyVim starter from
`config/nvim`, linked read-only at `~/.config/nvim`. The **first launch clones
the plugins from GitHub** into `~/.local/share/nvim`, so the box needs internet
then; after that `:Lazy` shows them and `:Lazy update` updates on demand (no
background checker). The lockfile and LazyVim's extras state live in that data
dir because the config dir is read-only.

Mason is disabled: its downloaded binaries do not run on NixOS. LSPs and
formatters are Nix packages in `modules/nvim.nix` - add one there when an extra
or filetype wants it. Enabled extras (`config/nvim/lua/config/lazy.lua`): json,
yaml, markdown, python, nix, prettier. Format with `<leader>cf`; `:ConformInfo`
and `:LspInfo` show what is attached.

## Cheatsheets

`navi` replaces the ctfstick menu. Its cheats are the
[pwn.navi](https://github.com/identityapproved/pwn.navi) repo, pinned as a flake
input and exported as `$NAVI_PATH` in `modules/shell.nix` - so they are present
on first login with nothing cloned into `$HOME` and no `navi repo add`. That also
makes them read-only: a cheat changes upstream, then `__nixbox -u` and a rebuild.

`CTRL-G` pulls a cheat onto the prompt with its arguments filled in and leaves it
editable; `cheat [query]` runs the same picker as a command. `CTRL-G` is navi's
own default and the key its docs use, so it keeps it - fzf's cd widget, which sat
there before, moved to `CTRL-O` in `config/zsh/rc.d/40-keybindings.zsh`.

Both modules bind from a `precmd` hook and name the keymap (`bindkey -M main
-M viins`). A bare `bindkey` resolves `main` once, at rc.d time, and oh-my-zsh's
`lib/key-bindings.zsh` relinks it afterwards - the bind survives in a keymap the
prompt is no longer reading, and the key reads as unbound. That is what had
`CTRL-G` and the fzf keys doing nothing. Vi mode is oh-my-zsh's `vi-mode`
plugin, declared in `modules/shell.nix`, not inferred from `$EDITOR`.

Wordlist paths the cheats can rely on: `pkgs.wordlists` is a `symlinkJoin`, so
its own prefix carries a store hash and any command naming it goes stale on the
next rebuild of the collection. `modules/tooling/web.nix` therefore re-points two
stable paths at it on every activation - `/etc/bootxnix/wordlists` (also
`$WORDLISTS`) and `~/wordlists`, a symlink to the former. Inside is the
collection's own layout: `rockyou.txt`, `nmap.lst`, `seclists/`. `~/wordlists`
is re-made on each activation, so it is a link and not somewhere to keep lists
of your own. The Kali paths `/usr/share/wordlists` and `/usr/share/seclists`
are linked the same way, so feroxbuster's built-in default wordlist and
commands copied from writeups resolve as-is.

## Browser extensions

Firefox and Zen install by AMO slug; Chromium and Brave by CRX id, from
`config/browser/chromium-extensions.nix`, which maps each id to whether it gets
a toolbar button. Every id carries its store name as a trailing comment - the
ids are opaque and the store is the only lookup, so the re-resolve command lives
in that file's header.

None are pinned now: all eleven are installed `default_unpinned`, behind the
puzzle-piece menu (pinning many leaves no room for the URL bar at RDP widths).
A value of `true` pins one with `force_pinned`. Pinning is Chrome-family only;
Firefox has no policy for it, so the Firefox and Zen sets stay in the unified
extensions panel.

Switched-off extensions stay in that file as comments (Wappalyzer, Hack-Tools,
EditThisCookie, UA Switcher, Open Multiple URLs), and `modules/browsers.nix`
marks them `removed` so installed copies are uninstalled. Restoring one means
uncommenting it there and deleting its line from the `removed` list, which
wins. Firefox's Wappalyzer is likewise `blocked`, its old line kept commented.

An id the store serves no name for is a delisted listing and cannot be fetched
from the update service, so its policy install fails quietly on every start.
One such id came over with the original set and was dropped.

This box deliberately carries no OSINT/throwaway-identity set (Temp Mail,
Hunter, Shodan, S3BucketList, d3coder, Mitaka, Vortimo): unused here, and each
is another origin holding host permissions on every page. A different box that
wants them adds the ids back.

## Dark

The box came up white in everything that was not a terminal. Three separate
systems had to be told, because none of them follows another:

- **GTK** (the file chooser a browser opens on a download, print dialogs, the
  GTK tools): `config/gtk/` is symlinked into the user's home by a tmpfiles
  rule, and `GTK_THEME=Adwaita:dark` is exported in the session as well, since
  GTK4 honours little else. Adwaita itself is inside GTK; the icon set and the
  GTK2 theme directory come from `adwaita-icon-theme` / `gnome-themes-extra`.
- **Qt** (wireshark): `qt.enable` with `platformTheme = "gnome"` and
  `style = "adwaita-dark"`. Going through the NixOS option matters - nixpkgs Qt
  apps carry their own `QT_PLUGIN_PATH`, so a style plugin merely installed into
  `systemPackages` is never found.
- **Firefox and Zen** read their own `browser.theme.*` prefs and come up light
  whatever the platform says, so those are locked by policy; Dark Reader
  handles their page content. Chromium and Brave follow GTK for their chrome
  and leave pages as sites draw them (Dark Reader was removed there as too
  noisy).

**Java/Swing** is a fourth case and not a theme at all: dwm does not reparent
windows, AWT assumes the WM does, and without `_JAVA_AWT_WM_NONREPARENTING=1`
ZAP and ghidra come up as blank white rectangles that still react to clicks. It
is exported both in `environment.sessionVariables` and in the session script,
because xrdp's sesman does not reliably source the former.

The session script also runs `xset s off s noblank`. X blanks the screen after
600s on its own and nothing under dwm turns that off, and over RDP a blanked
xorgxrdp session is easy to mistake for a hung one. There is no `-dpms`:
xorgxrdp ships no DPMS extension, so the screen saver is the only blanking that
exists here. It has to be `xset` in the session, not
`services.xserver.serverFlagsSection` - sesman starts xorgxrdp with its own X
config, so those server flags never reach this server.

## dwm keys (mod = Alt)

Alt is the mod so nothing clashes with a Super-based compositor elsewhere.
Because dwm grabs `Alt`+key, some terminal `Alt` shortcuts do not reach apps
inside dwm; notably fzf's `Alt-C` cd widget is remapped to `Ctrl-O` in the zsh
config, leaving `Ctrl-G` to navi's widget.

| key | action |
|---|---|
| Alt+Return | st running tmux (`main`) |
| Alt+Shift+Return | plain st |
| Alt+e | yazi in st |
| Alt+space | dmenu |
| Alt+w | random wallpaper |
| Alt+b | toggle bar |
| Alt+j/k (l/h, Tab) | focus next/prev |
| Alt+Shift+h/j/k/l | swap with master (zoom) |
| Alt+Ctrl+Shift+h/l | shrink/grow master |
| Alt+Ctrl+Shift+j/k | fewer/more masters |
| Alt+t / Alt+f / Alt+n | tile / monocle / cycle layout |
| Alt+v | toggle floating (per window; dialogs no longer auto-float) |
| Alt+q / Alt+Shift+q | kill client / quit dwm |
| Alt+1..9 (+Shift) | view / move to tag |
| Alt+comma/period | previous / next tag |

## Deploy

### Host (Arch VPS, no nested virtualization)

ABB's `utilities` task does all of this when Incus is enabled; this is the same
by hand, for a host ABB does not manage:

```sh
sudo pacman -S incus
echo 'root:1000000:1000000000' | sudo tee -a /etc/subuid /etc/subgid
sudo systemctl enable --now incus.socket
sudo usermod -aG incus-admin "$USER"            # re-login
incus storage create default btrfs source=/var/lib/incus/storage-pools/default   # dir if / is not btrfs
incus network create incusbr0 ipv4.address=10.77.0.1/24 ipv4.nat=true ipv6.address=none
incus profile device add default root disk path=/ pool=default
incus profile device add default eth0 nic network=incusbr0 name=eth0
# then the firewalld zone and policies under "Host firewall" below
# only with Docker on the host:
printf '{\n  "ip-forward-no-drop": true\n}\n' | sudo tee /etc/docker/daemon.json
sudo systemctl restart docker && sudo iptables -P FORWARD ACCEPT
```

Symptoms each line prevents:

- No `incus` zone (or bridge left in the default `public` zone): the container
  never gets an IPv4 (DHCP and DNS to dnsmasq on the bridge are rejected).
- No `abb-incus-out` policy: DHCP works but nothing leaves the host.
- No `wireguard` module: wg-quick fails inside the box (an unprivileged
  container cannot load it); openvpn only needs the `tun` device.
- No `ip-forward-no-drop`: DNS works but nothing leaves the host, because
  Docker sets the iptables FORWARD policy to DROP. With it, inbound forwarding
  from `eth0` is still rejected by firewalld's `public` zone.

### Host firewall

ABB's `utilities` task sets this up (same zone and policy names). The boxes
and Docker containers both run untrusted code, so neither bridge is in
`trusted` (which accepts everything, the host's sshd included); `trusted` holds
only `tailscale0`. "Internet" is the default zone, `public` here (`eth0`):

| from \ to | host | internet | tailnet | incus | docker |
| --- | --- | --- | --- | --- | --- |
| `incus` (incusbr0) | dhcp, dns | yes | no | no | no |
| `docker` | nothing | yes | no | no | same zone |
| other zones | - | - | - | tailnet route | no |

```sh
fw() { sudo firewall-cmd --permanent "$@"; }
fw --new-zone=incus
fw --zone=incus --add-service=dhcp
fw --zone=incus --add-service=dns
fw --zone=incus --remove-forward
fw --zone=incus --change-interface=incusbr0
fw --new-policy=abb-incus-out
fw --policy=abb-incus-out --add-ingress-zone=incus
fw --policy=abb-incus-out --add-egress-zone=public
fw --policy=abb-incus-out --set-target=ACCEPT
sudo firewall-cmd --reload
sudo modprobe wireguard
echo wireguard | sudo tee /etc/modules-load.d/abb-wireguard.conf
```

`--remove-forward` drops box-to-box traffic in firewalld too (Docker loads
br_netfilter, so bridged traffic reaches it), behind `security.port_isolation`.
If the default zone carries sshd reject rich rules (ABB's network-access
lockdown), copy them to `incus` as well. New connections from a box to the
host (other than DHCP/DNS), to tailnet peers and to Docker are rejected.
Replies to connections the host or the laptop opens (ssh/RDP over the tailnet
route) still pass: `trusted` forwards into `incus`, and established traffic is
always accepted.

With Docker on the host: Docker is a test bench (VPN tool traffic goes through
gluetun's network namespace), not a service host, so containers get internet
egress only. Docker creates its `docker` zone (target `ACCEPT`) and
`docker-forwarding` (any zone to `docker`, priority -1) and leaves both alone
once they exist, so these changes survive Docker restarts. The two DROP
policies run at -100, ahead of `docker-forwarding`, so published ports are
reachable from the host only. `docker` stays out of the inbound list, so
container-to-container traffic (tor mesh) is unaffected.

```sh
fw() { sudo firewall-cmd --permanent "$@"; }
fw --new-policy=abb-docker-out
fw --policy=abb-docker-out --add-ingress-zone=docker
fw --policy=abb-docker-out --add-egress-zone=public
fw --policy=abb-docker-out --set-target=ACCEPT
fw --new-policy=abb-docker-isolate
fw --policy=abb-docker-isolate --add-ingress-zone=docker
fw --policy=abb-docker-isolate --add-egress-zone=trusted
fw --policy=abb-docker-isolate --add-egress-zone=incus
fw --policy=abb-docker-isolate --set-priority=-100
fw --policy=abb-docker-isolate --set-target=DROP
fw --new-policy=abb-docker-inbound
for z in public trusted incus block drop; do
  fw --policy=abb-docker-inbound --add-ingress-zone=$z
done
fw --policy=abb-docker-inbound --add-egress-zone=docker
fw --policy=abb-docker-inbound --set-priority=-100
fw --policy=abb-docker-inbound --set-target=DROP
fw --zone=docker --set-target=default
sudo firewall-cmd --reload
```

ABB adds every zone except `docker` to `abb-docker-inbound`; the loop above
lists the ones that hold interfaces or are commonly used. A container that has
to reach a service on the host itself (`host-gateway`) needs that port added to
the `docker` zone explicitly.

VPN for CTF platforms runs inside the container (the `tun` device), never
routed through a Docker VPN container: that would put the untrusted Docker
side on this box's path.

### Container: first deploy

As a member of `incus-admin`. Pick the row for the box (`<role>` and address
from the table at the top; `<instance>` is any name you like):

```sh
cp secrets/ssh-keys.nix.example secrets/ssh-keys.nix       # one dedicated key per client
cp secrets/identities.nix.example secrets/identities.nix   # fill in user/host per role
incus init images:nixos/26.05 <instance> \
  -c security.nesting=true -c limits.memory=5GiB -c limits.cpu=3
incus config device override <instance> eth0 ipv4.address=<address> security.port_isolation=true
incus config device add <instance> tun unix-char path=/dev/net/tun
incus start <instance>
incus file push -r ~/github/bootxnix <instance>/root/
openssl passwd -6 > user.hash                 # prompts; the password to keep
incus exec <instance> -- /run/current-system/sw/bin/mkdir -p -m 0700 \
  /var/lib/bootxnix
incus file push --mode 0600 --uid 0 --gid 0 user.hash \
  <instance>/var/lib/bootxnix/user.hash
rm user.hash
incus exec <instance> --env NIX_CONFIG='experimental-features = nix-command flakes' -- \
  /run/current-system/sw/bin/nixos-rebuild switch --flake path:/root/bootxnix#<role>
incus snapshot create <instance> clean
```

- `security.nesting=true` is required by the NixOS image; the `tun` device is
  what lets openvpn/wireguard come up inside.
- `security.port_isolation=true` stops containers on `incusbr0` from reaching
  each other; each still reaches the host and the internet. Existing boxes:
  `incus config device set <instance> eth0 security.port_isolation=true`.
- WireGuard: an unprivileged container cannot load kernel modules, so the VPS
  must have `wireguard` loaded (Host firewall, above; ABB does it). openvpn
  only needs the `tun` device.
- The static address lets the host's `~/.ssh/config` and the tailnet route
  name the box without DHCP lookups.
- `incus exec` uses a fixed PATH without `/run/current-system/sw/bin`, so
  NixOS binaries need the full path ("Command not found" otherwise).
- The stock image has flakes off. `NIX_CONFIG` is only for this first switch;
  after it, `modules/box.nix` has enabled them on the box.
- `path:` (not a bare git flake) is required so the gitignored
  `secrets/ssh-keys.nix` and `secrets/identities.nix` are seen at build time.
  An unfilled `CHANGEME` entry fails the build with an assertion. The build
  copies them into the world-readable `/nix/store`, so `secrets/` may only hold
  values that are safe for any process on the box to read: names and public
  keys, never private keys, tokens or password hashes.
- Users are immutable (`users.mutableUsers = false`): `/etc/passwd` and
  `/etc/shadow` are rebuilt on every switch, and `passwd` on the box is undone
  by the next one. The user's password comes from
  `/var/lib/bootxnix/user.hash` (outside the store, root-only). Push the hash
  before the first switch, or the account is locked and sudo and xrdp refuse
  it. To change the password, push a new hash and switch.
- The host owns every box: root on the VPS and every member of `incus-admin`
  can `incus exec` into any box as root and read its disk under
  `/var/lib/incus`. Keep `incus-admin` to your own account and leave
  `core.https_address` unset so the Incus API stays on the local socket.

### Container: update

`incus file push -r` merges into what is there and never deletes, so a file
removed from the repo would stay in the box's copy and still be built. Clear
the copy first:

```sh
incus exec <instance> -- /run/current-system/sw/bin/rm -rf /root/bootxnix
incus file push -r ~/github/bootxnix <instance>/root/
incus exec <instance> -- /run/current-system/sw/bin/nixos-rebuild switch \
  --flake path:/root/bootxnix#<role>
```

`incus snapshot restore <instance> clean` rolls the whole container back.

Renaming an instance (`incus stop <instance> && incus move <instance> <new>`)
keeps its address, `tun` device and snapshots - they belong to the instance.
Only the host-side commands and the `<instance>.incus` DNS name on the bridge
change; the hostname inside comes from `secrets/identities.nix`.

### Connecting

RDP on 45389 and sshd on 45022 both run at boot. Both sshds - the box's
(`modules/ssh.nix`) and the VPS's - forbid TCP forwarding, so neither can carry
`ProxyJump`, `LocalForward` or a SOCKS proxy. Instead the VPS advertises the
container addresses to the tailnet:

```sh
# on the VPS; then approve the routes in the Tailscale admin console
sudo tailscale set --advertise-routes=10.77.0.10/32,10.77.0.11/32,10.77.0.12/32
# on the laptop
sudo tailscale set --accept-routes
```

Then RDP and ssh from the laptop go straight to the box address. Nothing is
published on the VPS's public address; Tailscale ACLs decide which tailnet
devices may use the routes.

Each client uses its own key, listed in `secrets/ssh-keys.nix` and shared by
all boxes. Those are public keys: a compromised box learns nothing it can log
in with. The same `~/.ssh/config` block works on the VPS host and on the laptop;
only `IdentityFile` differs:

```
Host <instance>
    HostName <address>
    Port 45022
    User <user>
    IdentityFile ~/.ssh/id_ed25519_lab_vps   # laptop: its own key
```

An interactive ssh login execs into tmux session `ssh` (created or reattached);
prefix is `Ctrl+Space` (`Ctrl-s` also works). `prefix d` detaches and closes
the connection, leaving the session running. `ssh <instance> <cmd>`, scp and
sftp are unaffected.

Without sshd, a shell from the host still works: `incus exec <instance> --
/run/current-system/sw/bin/su - <user>`.

### Isolation: what a compromised box can reach

The boxes run untrusted code (PoCs, targets' files, reverse shells). Unprivileged
Incus maps container root to an unprivileged host uid, so escaping needs a
kernel bug. The network is the wider door:

- **Other boxes:** blocked by `security.port_isolation` (above).
- **The VPS itself:** `incusbr0` is in its own `incus` zone (Host firewall,
  above), which accepts only DHCP and DNS from the bridge.
- **Tailnet peers (the laptop):** no policy forwards `incus` to `trusted`, so
  new connections from a box to the tailnet are rejected. Tailscale ACLs stay
  the second layer: the VPS node should not be allowed to open connections to
  the laptop, only to accept them.
- **Docker networks:** blocked both ways (`abb-docker-inbound`,
  `abb-docker-isolate`).

## Archive

The previous contents of this repo — a VirtualBox/Vagrant + nixos-anywhere VM
template — live on the local-only branch `archive/virtualbox` (never pushed).
