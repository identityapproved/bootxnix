# VPN and tunnelling, on every box. openvpn is in base.nix. The tun device is
# an incus device on each container (README, first deploy) and tun0 is trusted
# in modules/box.nix. wg-quick needs the wireguard module already loaded on the
# VPS kernel: an unprivileged container cannot load it.
{ pkgs, lib, ... }:
let
  pick = import ../lib/pick.nix lib;
in
{
  environment.systemPackages = builtins.concatLists [
    (pick pkgs "wireguard-tools")
    (pick pkgs "chisel")
    (pick pkgs "ligolo-ng")
    (pick pkgs "proxychains-ng")
    (pick pkgs "socat")
  ];
}
