# bootxnix

An unprivileged Incus NixOS container for CTF / lab work: suckless desktop
(dwm + st + dmenu + slstatus), a pentest toolset, and a Rose Pine theme, reached
from a trusted laptop over RDP.

This repo is for lab boxes. **This first box uses plain, readable identifiers**
(user `identityapproved`, host/instance `bootxnix`, well-known repo name). A
later, more sensitive box should copy this repo as a reference and obfuscate its
identifiers — the user name, host name and instance name all live in one place
(`hosts/<box>.nix`) so that is a small change.

## Layout

```
flake.nix              nixosConfigurations.bootxnix; inputs: nixpkgs 26.05, zen-browser, penelope, pwn.navi
hosts/bootxnix.nix     the only host file; user, hostname, ports (45022 ssh / 45389 rdp), firewall
lib/rose-pine.nix      the palette, single source of truth for the hand-written themes
modules/
  base.nix             CLI base + lainland CLI stack; navi (cheats pinned as an input)
  languages.nix        python/go/node/rust/lua runtimes
  tooling.nix          pentest tools (guarded by `pick`); penelope pinned, no boot-time installers
  ssh.nix              key-only sshd on 45022
  shell.nix            zsh (oh-my-zsh random theme, vi-mode plugin) + rc.d loader
  tmux.nix / vim.nix   /etc configs; vim is a light nvim-like setup, no plugin manager
  desktop.nix          dwm/st/slstatus (Rose Pine), xrdp session, wallpapers, dark GTK/Qt
  browsers.nix         firefox/chromium/brave/tor + zen, startpage homepage, dark + proxy CAs
  proxies.nix          ZAP/mitmproxy: CA paths, FoxyProxy import file, Java/AWT env
config/                the actual dotfiles/configs shipped read-only under /etc/bootxnix
secrets/               ssh-keys.nix (gitignored); commit the .example only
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
`hosts/<box>.nix` and everything else - the FoxyProxy file, the shell helpers -
is generated from them.

## Web proxies

Installed is not usable: what was missing was CA trust and a way to select a
proxy.

- **CA trust.** ZAP and mitmproxy each mint a root CA the first time they run,
  under `$HOME`. Firefox and Zen keep their own trust store and read those two
  paths through the `Certificates` policy, so they need nothing from you beyond
  a restart. Chromium and Brave read `~/.pki/nssdb`, which only `certutil` can
  write and no policy can reach, so run **`proxyca`** once after starting each
  proxy for the first time. It generates the mitmproxy CA if it is missing,
  loads whatever exists into the NSS db, and says which ones it found.
- **FoxyProxy.** Its settings live in extension storage, which no policy file
  can seed, so the profiles ship as its own import format at
  `/etc/bootxnix/foxyproxy.json` (zap 8090, mitmproxy 8082). Import once per
  browser: *FoxyProxy -> Options -> Import Settings*. It is deliberately not
  force-fed through managed storage, which would need no import but would turn
  the options UI read-only - wrong when per-engagement include/exclude patterns
  get edited constantly.
- **Shell helpers** (`config/zsh/rc.d/36-proxy.zsh`): `mitm` / `mitmw` and
  `zapgui` start each tool on its own port instead of the shared 8080 default.

ZAP's OAST callback binds `0.0.0.0` on a random high port on every start. The
input-drop firewall in `hosts/<box>.nix` is what keeps that off `eth0`.

## Cheatsheets

`navi` replaces the ctfstick menu. Its cheats are the
[pwn.navi](https://github.com/identityapproved/pwn.navi) repo, pinned as a flake
input and exported as `$NAVI_PATH` in `modules/shell.nix` - so they are present
on first login with nothing cloned into `$HOME` and no `navi repo add`. That also
makes them read-only: a cheat changes upstream, then `nfu` and a rebuild.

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
next rebuild of the collection. `modules/tooling.nix` therefore re-points two
stable paths at it on every activation - `/etc/bootxnix/wordlists` (also
`$WORDLISTS`) and `~/wordlists`, a symlink to the former. Inside is the
collection's own layout: `rockyou.txt`, `nmap.lst`, `seclists/`. `~/wordlists`
is re-made on each activation, so it is a link and not somewhere to keep lists
of your own.

## Browser extensions

Firefox and Zen install by AMO slug; Chromium and Brave by CRX id, from
`config/browser/chromium-extensions.nix`, which maps each id to whether it gets
a toolbar button. Every id carries its store name as a trailing comment - the
ids are opaque and the store is the only lookup, so the re-resolve command lives
in that file's header.

Five are pinned (`force_pinned`): FoxyProxy, Wappalyzer, Hack-Tools,
EditThisCookie, Dark Reader. The other thirteen are installed but
`default_unpinned` - all eighteen pinned would leave no room for the URL bar at
RDP widths. Pinning is Chrome-family only; Firefox has no policy for it, so the
Firefox and Zen sets stay in the unified extensions panel.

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
  whatever the platform says, so those are locked by policy. Chromium and Brave
  follow GTK for their chrome, and Dark Reader handles page content.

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
| Alt+v | toggle floating |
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
sudo firewall-cmd --zone=trusted --change-interface=incusbr0 --permanent
sudo firewall-cmd --reload
# only with Docker on the host:
printf '{\n  "ip-forward-no-drop": true\n}\n' | sudo tee /etc/docker/daemon.json
sudo systemctl restart docker && sudo iptables -P FORWARD ACCEPT
```

Symptoms each line prevents:

- No firewalld trusted zone: the container never gets an IPv4 (DHCP and DNS to
  dnsmasq on the bridge are dropped).
- No `ip-forward-no-drop`: DNS works but nothing leaves the host, because
  Docker sets the iptables FORWARD policy to DROP. With it, inbound forwarding
  from `eth0` is still rejected by firewalld's `public` zone.

ABB also adds the firewalld policy `abb-docker-isolate` (zone `docker` to zone
`trusted`: DROP), so Docker containers - untrusted tools - cannot reach this
box on `incusbr0` or tailnet peers. By hand:

```sh
sudo firewall-cmd --permanent --new-policy=abb-docker-isolate
sudo firewall-cmd --permanent --policy=abb-docker-isolate --add-ingress-zone=docker
sudo firewall-cmd --permanent --policy=abb-docker-isolate --add-egress-zone=trusted
sudo firewall-cmd --permanent --policy=abb-docker-isolate --set-target=DROP
sudo firewall-cmd --reload
```

VPN for CTF platforms runs inside the container (the `tun` device), never
routed through a Docker VPN container: that would put the untrusted Docker
side on this box's path.

### Container: first deploy

As a member of `incus-admin`:

```sh
cp secrets/ssh-keys.nix.example secrets/ssh-keys.nix   # one dedicated key per client
incus init images:nixos/26.05 bootxnix \
  -c security.nesting=true -c limits.memory=5GiB -c limits.cpu=3
incus config device override bootxnix eth0 ipv4.address=10.77.0.10
incus config device add bootxnix tun unix-char path=/dev/net/tun
incus start bootxnix
incus file push -r ~/github/bootxnix bootxnix/root/
incus exec bootxnix --env NIX_CONFIG='experimental-features = nix-command flakes' -- \
  /run/current-system/sw/bin/nixos-rebuild switch --flake path:/root/bootxnix#bootxnix
incus exec bootxnix -- /run/current-system/sw/bin/passwd identityapproved
incus snapshot create bootxnix clean
```

- `security.nesting=true` is required by the NixOS image; the `tun` device is
  what lets the HTB/THM VPN come up inside.
- The static address lets the host's `~/.ssh/config` and the tailnet route
  name the box without DHCP lookups.
- `incus exec` uses a fixed PATH without `/run/current-system/sw/bin`, so
  NixOS binaries need the full path ("Command not found" otherwise).
- The stock image has flakes off. `NIX_CONFIG` is only for this first switch;
  after it, `hosts/<box>.nix` has enabled them on the box.
- `path:` (not a bare git flake) is required so the gitignored
  `secrets/ssh-keys.nix` is seen at build time.

### Container: update

```sh
incus file push -r ~/github/bootxnix bootxnix/root/
incus exec bootxnix -- /run/current-system/sw/bin/nixos-rebuild switch \
  --flake path:/root/bootxnix#bootxnix
```

`incus snapshot restore bootxnix clean` rolls the whole container back.

### Connecting

RDP on 45389 and sshd on 45022 both run at boot. Both sshds - the box's
(`modules/ssh.nix`) and the VPS's - forbid TCP forwarding, so neither can carry
`ProxyJump`, `LocalForward` or a SOCKS proxy. Instead the VPS advertises the one
container address to the tailnet:

```sh
# on the VPS; then approve the route in the Tailscale admin console
sudo tailscale set --advertise-routes=10.77.0.10/32
# on the laptop
sudo tailscale set --accept-routes
```

Then RDP and ssh from the laptop go straight to `10.77.0.10`. Nothing is published
on the VPS's public address; `tailscale0` and `incusbr0` are both in firewalld's
trusted zone, and Tailscale ACLs decide which tailnet devices may use the route.

Each client uses its own key, only for this box, listed in
`secrets/ssh-keys.nix`. The same `~/.ssh/config` block works on the VPS host and
on the laptop; only `IdentityFile` differs:

```
Host bootxnix
    HostName 10.77.0.10
    Port 45022
    User identityapproved
    IdentityFile ~/.ssh/id_ed25519_bootxnix_vps   # laptop: its own bootxnix key
```

Without sshd, a shell from the host still works: `incus exec bootxnix --
/run/current-system/sw/bin/su - identityapproved`.

## Archive

The previous contents of this repo — a VirtualBox/Vagrant + nixos-anywhere VM
template — live on the local-only branch `archive/virtualbox` (never pushed).
