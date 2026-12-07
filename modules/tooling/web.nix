# Web / bug-bounty and recon tooling, wordlists and payloads. Shared by
# ctf and bugbounty; bugbounty grows here (or in its host file) as tools
# are actually needed. Every entry goes through `pick` (lib/pick.nix).
{ config, pkgs, lib, ... }:
let
  pick = import ../../lib/pick.nix lib;
  home = config.users.users.${config.bootxnix.user}.home;
  # Interpreter that can `import mitmproxy` (offline addon/flow tooling); the
  # system python3 cannot, each package has its own isolated env.
  mitmPy = pkgs.python3.withPackages (ps: [ ps.mitmproxy ]);
in
{
  environment.systemPackages =
    # Web proxies (interception). No Burp by choice; ZAP + mitmproxy instead.
    builtins.concatLists [
      (pick pkgs "zap")
      (pick pkgs "mitmproxy")
    ]
    # Distinct name so it never shadows plain python3.
    ++ lib.optional (pkgs.python3Packages ? mitmproxy)
      (pkgs.runCommand "python3-mitm" { } ''
        mkdir -p $out/bin
        ln -s ${mitmPy}/bin/python3 $out/bin/python3-mitm
      '')
    # Web / Bug Bounty
    ++ builtins.concatLists [
      (pick pkgs "ffuf")
      (pick pkgs "wfuzz")
      (pick pkgs "gobuster")
      (pick pkgs "feroxbuster")
      (pick pkgs "nikto")
      (pick pkgs "sqlmap")
      (pick pkgs "httpx")
      (pick pkgs "nuclei")
      (pick pkgs "gau")
      (pick pkgs "waybackurls")
      (pick pkgs "arjun")
      (pick pkgs "dalfox")
      (pick pkgs "whatweb")
      (pick pkgs "wafw00f")
      (pick pkgs "wpscan")
    ]
    # Recon / Enumeration
    ++ builtins.concatLists [
      (pick pkgs "nmap")
      (pick pkgs "masscan")
      (pick pkgs "amass")
      (pick pkgs "subfinder")
      (pick pkgs "assetfinder")
      (pick pkgs "dnsx")
      (pick pkgs "naabu")
      (pick pkgs "theharvester")
      (pick pkgs "enum4linux-ng")
      (pick pkgs "ldapdomaindump")
      (pick pkgs "rustscan")
      (pick pkgs "dnsutils")        # dig/nslookup/host - cs dig-recon flow
    ]
    # Payloads / Wordlists
    ++ builtins.concatLists [
      (pick pkgs "seclists")
      (pick pkgs "wordlists")
      (pick pkgs "payloadsallthethings")
    ];

  # Wordlists at a path worth typing. pkgs.wordlists is a symlinkJoin, so its
  # own prefix carries a store hash: a cheat, a tool confdir or a saved command
  # that names it is stale after the next rebuild of that collection. These two
  # paths are re-pointed at the current store path on every activation instead,
  # so nothing downstream has to be rewritten:
  #   /etc/bootxnix/wordlists  - the stable name, data under /etc like the rest
  #   ~/wordlists              - what the pwn.navi cheats use
  #   $WORDLISTS               - for a cheat that would rather not hardcode it
  # Layout inside is the collection's own: rockyou.txt, nmap.lst, seclists/.
  environment.etc = lib.optionalAttrs (pkgs ? wordlists) {
    "bootxnix/wordlists".source = "${pkgs.wordlists}/share/wordlists";
  };

  environment.sessionVariables =
    lib.optionalAttrs (pkgs ? wordlists) { WORDLISTS = "/etc/bootxnix/wordlists"; };

  # L+ so the link is re-made every activation rather than kept once; the target
  # is the stable /etc path, so this rule itself never changes. Anything that
  # was sitting at ~/wordlists is replaced - it is a link, not a place to put
  # your own lists. Keep those elsewhere and reach them by their own path.
  # The two Kali paths too: feroxbuster's built-in default wordlist is
  # /usr/share/seclists/Discovery/Web-Content/raft-medium-directories.txt, and
  # writeups/cheats assume both. NixOS has no /usr/share otherwise.
  systemd.tmpfiles.rules = lib.optionals (pkgs ? wordlists) [
    "L+ ${home}/wordlists - - - - /etc/bootxnix/wordlists"
    "L+ /usr/share/wordlists - - - - /etc/bootxnix/wordlists"
    "L+ /usr/share/seclists - - - - /etc/bootxnix/wordlists/seclists"
  ];
}
