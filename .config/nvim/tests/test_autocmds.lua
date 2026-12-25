local helpers = require('tests.helpers')
local scratch = helpers.scratch

local T = helpers.new_set()

T['yank highlight'] = function()
  scratch({ 'alpha', 'beta', 'gamma' })
  vim.cmd('normal! yy')
end

-- The window options come from nvim's own TermOpen autocmd (nvim.terminal); only
-- the config's part is checked. A real terminal is not opened because it needs a
-- pty, which the Claude Code sandbox refuses.
T['terminal autocmd'] = function()
  scratch({ '' })
  local called = false
  vim.cmd.startinsert = function()
    called = true
  end
  local ok, err = pcall(vim.api.nvim_exec_autocmds, 'TermOpen', { buf = 0 })
  vim.cmd.startinsert = nil
  assert(ok, err)
  assert(called, 'TermOpen did not start insert mode')
end

return T
