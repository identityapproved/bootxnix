# Language runtimes, salvaged from the archived config.
#
# No pipx: `uvx <tool>` covers ephemeral Python tools and `uv` project envs, and
# pipx 1.8.0 fails its own test suite on nixpkgs 26.05 (a `packaging` bump
# changed canonical spec spacing). penelope, the one tool the old config
# installed via pipx, is a proper package in modules/tooling/ctf.nix now.
#
# C: `gcc poc.c -o poc -D_FILE_OFFSET_BITS=64 -static -lfuse -ldl` works as on
# Debian. gcc comes from nvim.nix; headers and .a files are found through the
# system profile, since NixOS has no /usr/include or /usr/lib.
{ pkgs, ... }:
let
  # nixpkgs builds with --disable-static; keep libfuse.a for -static PoCs.
  fuse2 = pkgs.fuse2.overrideAttrs { dontDisableStatic = true; };
  sw = "/run/current-system/sw";
in
{
  environment.systemPackages = with pkgs; [
    lua
    luarocks
    nodejs
    python3
    rustup
    uv
    go
    # Named outputs: plain `fuse2` installs only `bin`, not the libs in `out`.
    fuse2.out
    fuse2.dev
    glibc.static   # libc.a, libdl.a for -static
  ];

  environment.pathsToLink = [ "/include" "/lib" ];
  environment.variables = {
    C_INCLUDE_PATH = "${sw}/include";
    LIBRARY_PATH = "${sw}/lib";
  };
}
