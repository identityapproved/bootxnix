# Optional helper scripts (scripts/__*.sh) on PATH, without the .sh. The set
# is separable on purpose: `bootxnix.scripts.enable = false`, an `exclude`
# list, dropping the import in box.nix, or deleting scripts/ all turn this
# into a no-op. shellcheck runs at build time, so a broken script fails the
# rebuild instead of the shell.
{ config, lib, pkgs, ... }:
let
  cfg = config.bootxnix.scripts;
  dir = ../scripts;
  names = lib.optionals (builtins.pathExists dir) (lib.filter
    (n: lib.hasPrefix "__" n && lib.hasSuffix ".sh" n
      && !(lib.elem (lib.removeSuffix ".sh" n) cfg.exclude))
    (lib.attrNames (builtins.readDir dir)));
  scripts = pkgs.runCommand "bootxnix-scripts" { nativeBuildInputs = [ pkgs.shellcheck ]; } ''
    mkdir -p $out/bin
    for n in ${lib.escapeShellArgs names}; do
      shellcheck ${dir}/$n
      install -m 0755 ${dir}/$n $out/bin/''${n%.sh}
    done
    patchShebangs $out/bin
  '';
in
{
  options.bootxnix.scripts = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Install the helper scripts from scripts/ on PATH.";
    };
    exclude = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "__arsenal" ];
      description = "Script names (without .sh) to leave out.";
    };
  };

  config = lib.mkIf (cfg.enable && names != [ ]) {
    environment.systemPackages = [ scripts ];
  };
}
