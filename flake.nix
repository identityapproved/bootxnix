{
  description = "bootxnix - unprivileged Incus NixOS lab box (dwm, Rose Pine) for CTF/lab work";

  inputs = {
    # Pinned to the release that matches the linuxcontainers image:
    #   incus image list images: nixos  ->  nixos/26.05 (container, amd64)
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

    zen-browser = {
      url = "github:youwen5/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # brightio/penelope is a single stdlib-only script with no flake of its
    # own; used only if the pinned nixpkgs has no `penelope` attribute.
    penelope = {
      url = "github:brightio/penelope";
      flake = false;
    };

    # navi cheatsheets (the ctfstick replacement). Pinned as an input rather
    # than cloned at runtime by `navi repo add`: the cheats then belong to the
    # generation, update with `nfu` + rebuild, and need no network from the
    # shell. Not a flake - it is a tree of .cheat files.
    pwn-navi = {
      url = "github:identityapproved/pwn.navi";
      flake = false;
    };
  };

  # allowUnfree is set in hosts/bootxnix.nix (several pentest tools are
  # unfree-licensed). No proprietary GUI apps are installed by choice.
  outputs = { self, nixpkgs, zen-browser, penelope, pwn-navi, ... }:
    let
      system = "x86_64-linux";
    in
    {
      nixosConfigurations.bootxnix = nixpkgs.lib.nixosSystem {
        inherit system;
        specialArgs = { inherit zen-browser penelope pwn-navi; };
        modules = [ ./hosts/bootxnix.nix ];
      };
    };
}
