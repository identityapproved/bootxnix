# OSINT starter kit, osint box only. A first guess at a useful set, meant to be
# pruned and grown with use. Every entry goes through `pick` (lib/pick.nix), so
# anything the pinned nixpkgs lacks is skipped; `uvx <tool>` covers the rest.
# Egress is the VPS IP unless a VPN is up (openvpn/wireguard, tunneling.nix);
# Tor Browser is in browsers.nix.
{ pkgs, lib, ... }:
let
  pick = import ../../lib/pick.nix lib;
in
{
  environment.systemPackages =
    # People / usernames / emails
    builtins.concatLists [
      (pick pkgs "sherlock")        # username across sites
      (pick pkgs "maigret")         # sherlock successor, richer reports
      (pick pkgs "holehe")          # which sites an email is registered on
      (pick pkgs "h8mail")          # email breach lookup
    ]
    # Frameworks
    ++ builtins.concatLists [
      (pick pkgs "theharvester")    # emails/hosts from public sources
      (pick pkgs "recon-ng")
      (pick pkgs "spiderfoot")      # web UI, many modules
      (pick pkgs "bbot")            # recursive OSINT/recon, many modules
    ]
    # Domains / infrastructure
    ++ builtins.concatLists [
      (pick pkgs "whois")
      (pick pkgs "dnsutils")
      (pick pkgs "amass")
      (pick pkgs "subfinder")
      (pick pkgs "gau")
      (pick pkgs "waybackurls")
    ]
    # Media / documents
    ++ builtins.concatLists [
      (pick pkgs "exiftool")        # read metadata
      (pick pkgs "mat2")            # strip metadata from your own files
      (pick pkgs "yt-dlp")          # archive video before it disappears
    ];
}
