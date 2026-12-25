local helpers = require('tests.helpers')
local scratch = helpers.scratch
local feed = helpers.feed

local T = helpers.new_set()

-- Since 0.13 ins-repeat replays cursor keys, so <C-b>/<C-f>/<C-e> have to end
-- the repeated insert the way <Left>/<Right>/<End> did up to 0.12.
T['. after an insert-mode motion repeats only the text after it'] = function()
  local cases = {
    { name = '<C-b> at end of line', line = '', keys = 'ifoo<C-b>X<Esc>.', want = 'foXXo' },
    { name = '<C-f>', line = 'ab', keys = 'iX<C-f>Y<Esc>.', want = 'XaYYb' },
    { name = '<C-f> onto end of line', line = 'ab', keys = 'aX<C-f>Y<Esc>.', want = 'aXbYY' },
    { name = '<C-e>', line = 'ab', keys = 'iX<C-e>Y<Esc>.', want = 'XabYY' },
  }
  for _, c in ipairs(cases) do
    scratch({ c.line })
    feed(c.keys)
    local got = vim.api.nvim_get_current_line()
    assert(got == c.want, ('%s: got %q, want %q'):format(c.name, got, c.want))
  end
end

-- After an operator, <Leader>c has to end at the comment block: a trailing
-- key left over from the mapping would start a second command on the next
-- motion.
T['<Leader>c after an operator'] = function()
  scratch({ '-- a', '-- b', 'x = 1', 'y = 2' })
  vim.bo.filetype = 'lua'
  vim.cmd('execute "normal d\\<Space>cj"')
  assert(
    vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), { 'x = 1', 'y = 2' }),
    'd<Leader>c deleted beyond the comment block'
  )
end

return T
