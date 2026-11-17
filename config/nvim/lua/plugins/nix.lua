-- Mason downloads generic Linux binaries that do not run on NixOS; every LSP and
-- formatter is a Nix package instead (modules/nvim.nix).
return {
  { "mason-org/mason.nvim", enabled = false },
  { "mason-org/mason-lspconfig.nvim", enabled = false },
}
