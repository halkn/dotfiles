local helpers = require('tests.helpers')
local scratch = helpers.scratch

local T = helpers.new_set()

T['quickfix autocmd and ftplugin'] = function()
  vim.fn.setqflist({ { filename = 'init.lua', lnum = 1, text = 'smoke' } })
  vim.api.nvim_exec_autocmds('QuickFixCmdPost', { pattern = 'vimgrep' })
  assert(vim.bo.buftype == 'quickfix', 'quickfix window did not open')
  local map = vim.fn.maparg('q', 'n', false, true)
  assert(map.buffer == 1, 'missing buffer-local q mapping')
  vim.cmd('cclose')
end

T['help ftplugin'] = function()
  vim.cmd('help help')
  for _, lhs in ipairs({ '<CR>', '<BS>', 'q' }) do
    local map = vim.fn.maparg(lhs, 'n', false, true)
    assert(map.buffer == 1, 'missing buffer-local mapping: ' .. lhs)
  end
  assert(vim.fn.winlayout()[1] == 'row', 'help did not open in a vertical split')
  vim.cmd('helpclose')
end

T['gitcommit ftplugin'] = function()
  scratch({ 'smoke: message' })
  vim.bo.filetype = 'gitcommit'
  assert(vim.wo.spell, 'spell is disabled')
  assert(vim.bo.spelllang == 'cjk,en', 'wrong spelllang: ' .. vim.bo.spelllang)
end

return T
