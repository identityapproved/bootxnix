# Chromium/Brave managed-extension set: CRX id -> pinned to the toolbar?
# modules/browsers.nix turns this into the ExtensionSettings policy block. Every
# entry is installed the same way (normal_installed, so each can still be
# disabled or removed by hand); the boolean is only which ones get a toolbar
# button, because 19 pinned icons leave no room for the URL bar over RDP. The
# rest are installed and one click away in the puzzle-piece menu.
#
# Originally copied from /mnt/ctfstick/kali_configuration/config/brave/
# extensions.json (external media; not referenced from the flake). Firefox and
# Zen use a separate AMO-slug policy in modules/browsers.nix, and Zen carries no
# pentest extensions on purpose.
#
# The ids are opaque, so the name is recorded next to each one. To re-resolve
# after adding an id (the store is the only lookup there is, so this is a
# deliberate network step, run from the container):
#
#   sed -n 's/^  "\([a-p]\{32\}\)".*/\1/p' config/browser/chromium-extensions.nix |
#   doas incus exec bootxnix -T -- sh -c '
#     while read -r id; do
#       printf "%s  %s\n" "$id" "$(curl -sL "https://chromewebstore.google.com/detail/$id" |
#         sed -n "s/.*<title>\(.*\)<\/title>.*/\1/p")"
#     done'
#
# An id the store serves no name for is a delisted listing: it cannot be fetched
# from the update service, so the policy install fails quietly on every start.
# Drop it rather than carrying it.
#
# Dropped for this box (OSINT/throwaway-identity tooling it has no use for, and
# each one is an extra origin with host permissions on every page): Temp Mail,
# Hunter, Shodan, S3BucketList, d3coder, Mitaka, Vortimo.
#
# Commented out = switched off, kept for an easy way back. modules/browsers.nix
# lists them as "removed" so installed copies are uninstalled; to restore one,
# uncomment it here and delete its line there (that list wins over this one).
{
  # Proxy / interception
  "fjkmabmdepjfammlpliljpnbhleegehm" = false; # WebRTC Control

  # Recon / fingerprinting
  # "gppongmhjkpfnbhagpmjfkannfbllamg" = true;  # Wappalyzer - Technology profiler
  "pampamgoihgcedonnphgehgondkhikel" = false; # DotGit
  "kfhniponecokdefffkpagipffdefeldb" = false; # FindSomething
  "ppliilneafplhagjhhphcjmjdmbjagcp" = false; # EndPointer
  "bpjdkodgnbfalgghnbeggfbfjpcfamkf" = false; # Link Gopher
  "fpnmgdkabkmnadcjpehmlllkndpkmiak" = false; # Wayback Machine
  "mmbhfeiddhndihdjeganjggkmjapkffm" = false; # EXIF Viewer Pro

  # Request / DOM tampering
  # "cmbndhnoonmghfofefkcccljbkdpamhi" = true;  # Hack-Tools
  # "ojfebgpkimhlhcblbalbfjblapadhbol" = true;  # EditThisCookie (V3)
  # "omanlgcpomfhgbfnlhmfilokfggfpblb" = false; # UA Switcher
  "cidlcjdalomndpeagkjpnefhljffbnlo" = false; # Toggle JavaScript
  "lkpfjhmpbmpflldmdpdoabimdbaclolp" = false; # DOMLogger++
  "dhildnnjbegaggknfkagdpnballiepfm" = false; # rep+

  # Quality of life
  # "oifijhaokejakekmnjmphonojcfkpbbh" = false; # Open Multiple URLs
  "hfjbmagddngcpeloejdejnfgbamkjaeg" = false; # Vimium C - All by Keyboard
}
