local helpers = require('tests.helpers')
local scratch = helpers.scratch
local feed = helpers.feed

local T = helpers.new_set()

---@return [integer, integer][]
local function highlighted()
  return vim.tbl_map(function(mark)
    return { mark[2], mark[3] }
  end, vim.api.nvim_buf_get_extmarks(0, -1, 0, -1, { type = 'highlight' }))
end

T['yank highlight'] = function()
  scratch({ 'alpha', 'beta', 'gamma' })
  vim.cmd('normal! yy')
  assert(vim.deep_equal(highlighted(), { { 0, 0 } }), vim.inspect(highlighted()))
end

-- kago.yankring maps p but leaves the highlight to this config.
T['put highlight'] = function()
  scratch({ 'alpha', 'beta' })
  vim.cmd('normal! yy')
  -- Drop the yank's own mark, so that only the put can leave one.
  vim.api.nvim_buf_clear_namespace(0, -1, 0, -1)
  feed('p')
  assert(vim.deep_equal(highlighted(), { { 1, 0 } }), vim.inspect(highlighted()))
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
