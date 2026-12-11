---@type vim.lsp.Config
local config = {
  cmd = { 'rumdl', 'server' },
  filetypes = { 'markdown' },
  root_markers = {
    '.rumdl.toml',
    'rumdl.toml',
    'pyproject.toml',
    '.git',
  },
}

return config
