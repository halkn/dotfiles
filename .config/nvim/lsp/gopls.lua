---@type vimrc.lsp.Config
local config = {
  cmd = { 'gopls' },
  filetypes = { 'go', 'gomod', 'gowork', 'gotmpl' },
  root_markers = { 'go.work', 'go.mod', '.git' },
  -- Go projects format with golangci-lint (docs/neovim.md), so saving must not rewrite
  -- the buffer with gopls's own formatter.
  on_init = function(client)
    client.server_capabilities.documentFormattingProvider = false
    client.server_capabilities.documentRangeFormattingProvider = false
  end,
  settings = {
    gopls = {
      usePlaceholders = true,
      semanticTokens = true,
      templateExtensions = { 'gotmpl', 'gohtml' },
      staticcheck = false,
      codelenses = {
        test = true,
      },
      hints = {
        assignVariableTypes = true,
        compositeLiteralFields = true,
        compositeLiteralTypes = true,
        constantValues = true,
        functionTypeParameters = true,
        ignoredError = true,
        parameterNames = true,
        rangeVariableTypes = true,
      },
    },
  },
}

return config
