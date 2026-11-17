# ctf: CTF / lab box, the full pentest toolset.
# Identity (user, hostname) comes from the gitignored secrets/identities.nix,
# so no name for this box is committed. Incus address 10.77.0.10 (README, Deploy).
{ ... }:
let
  id = (import ../secrets/identities.nix).ctf;
in
{
  imports = [
    ../modules/box.nix
    ../modules/tooling/web.nix
    ../modules/tooling/ctf.nix
    ../modules/proxies.nix
  ];

  bootxnix.role = "ctf";
  bootxnix.user = id.user;
  networking.hostName = id.host;
}
