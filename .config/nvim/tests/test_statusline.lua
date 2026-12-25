local helpers = require('tests.helpers')
local scratch = helpers.scratch

local T = helpers.new_set()

T['statusline shows a running progress message once escaped'] = function()
  scratch({ 'alpha' })
  local statusline = require('config.statusline')
  local function rendered()
    return vim.api.nvim_eval_statusline(statusline.render(), { maxwidth = 200 }).str
  end
  vim.ui.progress_status() -- registers the Progress tracker before the first message
  local id = vim.api.nvim_echo({ { 'smoke' } }, false, {
    kind = 'progress',
    source = 'smoke',
    status = 'running',
    percent = 40,
  })
  local text = rendered()
  vim.api.nvim_echo({ { 'smoke' } }, false, {
    id = id,
    kind = 'progress',
    source = 'smoke',
    status = 'success',
    percent = 100,
  })
  -- Plugin and parser installs on a fresh machine add their own progress to the count.
  assert(text:find('%d+%%%(%d+%) |'), 'progress not rendered: ' .. text)
end

T['statusline right side keeps its items on a bare buffer'] = function()
  scratch({ 'alpha' })
  vim.bo.filetype = ''
  vim.bo.fileencoding = ''
  local statusline = require('config.statusline')
  local text = vim.api.nvim_eval_statusline(statusline.render(), { maxwidth = 200 }).str
  local want = ('noft | %s | %s | 100%% | 1:1 '):format(vim.o.encoding, vim.bo.fileformat)
  assert(vim.endswith(text, want), ('want the right side %q, got %q'):format(want, text))
end

return T
