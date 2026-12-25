local parsers = {
  'bash',
  'go',
  'gomod',
  'gosum',
  'gowork',
  'gotmpl',
  'json',
  'python',
  'toml',
  'yaml',
}

-- install() reloads the parser table and fires `User TSUpdate` even when every
-- parser is installed, so it is only called for the missing ones.
local ensure_parsers = function()
  local ts = require('nvim-treesitter')
  local installed = ts.get_installed()
  local missing = vim.tbl_filter(function(lang)
    return not vim.tbl_contains(installed, lang)
  end, parsers)
  if #missing > 0 then
    ts.install(missing)
  end
end

---@class plugins.treesitter.Spec: config.pack.Spec
---@field parsers string[]

---@type plugins.treesitter.Spec
return {
  src = 'nvim-treesitter/nvim-treesitter',
  config = function()
    vim.api.nvim_create_autocmd('FileType', {
      group = vim.api.nvim_create_augroup('vim-treesitter-start', {}),
      callback = function()
        pcall(vim.treesitter.start)
      end,
    })
    if #vim.api.nvim_list_uis() > 0 then
      vim.schedule(ensure_parsers)
    end
  end,
  on_changed = function()
    vim.cmd('TSUpdate')
    ensure_parsers()
  end,
  parsers = parsers,
}
