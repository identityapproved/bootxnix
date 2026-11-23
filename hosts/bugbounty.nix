# bugbounty: web / bug bounty; tooling grows as targets need it.
# Identity (user, hostname) comes from the gitignored secrets/identities.nix,
# so no name for this box is committed. Incus address 10.77.0.11 (README, Deploy).
{ pkgs, lib, ... }:
let
  pick = import ../lib/pick.nix lib;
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

  # bugbounty-only tooling; web.nix is shared with ctf.
  environment.systemPackages = builtins.concatLists [
    (pick pkgs "bbot")              # recursive recon: subdomains, ports, web
  ]
  # Coding agents. Not `pick`: a missing one should fail the build rather
  # than ship a box without it. claude-code is unfree (allowUnfree,
  # modules/box.nix); updates come with flake updates.
  ++ [
    pkgs.claude-code
    pkgs.opencode
  ];
}
