local config_files = { '.golangci.yml', '.golangci.yaml', '.golangci.toml', '.golangci.json' }

---@type vim.lsp.Config
return {
  cmd = { 'golangci-lint-langserver' },
  filetypes = { 'go', 'gomod' },
  root_dir = function(bufnr, on_dir)
    local root = vim.fs.root(bufnr, config_files)
    if root then
      on_dir(root)
    end
  end,
  init_options = {
    command = {
      'golangci-lint',
      'run',
      '--output.json.path=stdout',
      '--show-stats=false',
      '--issues-exit-code=1',
      -- gopls already reports these (lsp/gopls.lua enables every staticcheck analyzer).
      '--disable=staticcheck,govet,modernize',
    },
  },
}
