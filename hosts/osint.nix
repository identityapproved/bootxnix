# osint: OSINT starter box.
# Identity (user, hostname) comes from the gitignored secrets/identities.nix,
# so no name for this box is committed. Incus address 10.77.0.12 (README, Deploy).
{ ... }:
let
  id = (import ../secrets/identities.nix).osint;
in
{
  imports = [
    ../modules/box.nix
    ../modules/tooling/osint.nix
  ];

  bootxnix.role = "osint";
  bootxnix.user = id.user;
  networking.hostName = id.host;
}
