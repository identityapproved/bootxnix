# scripts

Optional helpers, installed on every box by `modules/scripts.nix` as
commands without the `.sh` (`__wg`, `__nixbox`, ...). Each is a plain bash
file that also runs straight from a clone. `--help` on any of them prints its
usage. Every script echoes the commands it runs (`+ cmd` on stderr);
`-q` turns that off.

| Script | What it does |
| --- | --- |
| `__wg` | WireGuard: up a random or named config, rotate the server in place, down, status, list |
| `__nixbox` | rebuild the box (switch/build/test/rollback), update the flake, gc, generations, nix lookups |
| `__serve` | serve a directory over HTTP or SMB for file transfer to a target |
| `__fixhosts` | make `/etc/hosts` writable until the next rebuild or reboot |
| `__arsenal` | fetch upload-to-target payloads into `~/arsenal` |
| `__proxy` | mitmproxy / mitmweb / ZAP on the box's ports; trust their CAs in Chromium/Brave |
| `__appimage` | run an AppImage, with software-GL flags for Electron apps |

## Not wanted?

Any one of these, then rebuild:

- all off: `bootxnix.scripts.enable = false;` in a host file
- some off: `bootxnix.scripts.exclude = [ "__arsenal" ];`
- remove the `./scripts.nix` import from `modules/box.nix`
- delete this directory (the module then installs nothing)

## Adding one

Drop an executable `__name.sh` here. The next rebuild shellchecks it and puts
it on PATH as `__name`. Use flags for actions (`-u/--up`, never bare words),
check for the tools it needs, and keep it short enough to read in one go.
