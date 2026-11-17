# bugbounty: web / bug bounty; tooling grows as targets need it.
# Identity (user, hostname) comes from the gitignored secrets/identities.nix,
# so no name for this box is committed. Incus address 10.77.0.11 (README, Deploy).
{ ... }:
let
  id = (import ../secrets/identities.nix).bugbounty;
in
{
  imports = [
    ../modules/box.nix
    ../modules/tooling/web.nix
    ../modules/proxies.nix
  ];

  bootxnix.role = "bugbounty";
  bootxnix.user = id.user;
  networking.hostName = id.host;
}
