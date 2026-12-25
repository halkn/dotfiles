local helpers = require('tests.helpers')
local scratch = helpers.scratch
local feed = helpers.feed

local T = helpers.new_set()

T['Atlas can review GitHub pull requests'] = function()
  assert(require('atlas.config').provider_options('github'), 'GitHub provider is disabled')
end

T['Atlas keeps window and change navigation consistent'] = function()
  local resolve = require('atlas.core.keymaps').resolve
  local want = {
    ['pulls.review.atlas.next_hunk'] = ']c',
    ['pulls.review.atlas.prev_hunk'] = '[c',
    ['pulls.review.atlas.next_file'] = ']f',
    ['pulls.review.atlas.prev_file'] = '[f',
    ['pulls.review.next_comment'] = ']h',
    ['pulls.review.prev_comment'] = '[h',
  }
  for action, key in pairs(want) do
    assert(vim.deep_equal(assert(resolve(action), action).key, { key }), 'wrong key for ' .. action)
  end
  for lhs, rhs in pairs({ ['<Tab>'] = '<C-W>w', ['<S-Tab>'] = '<C-W>W' }) do
    assert(vim.fn.maparg(lhs, 'n') == rhs, 'wrong mapping: ' .. lhs)
  end
end

T['provider wiring'] = function()
  local input = require('kago.input')
  local notify = require('kago.notify')
  local picker = require('kago.picker')
  assert(vim.ui.input == input.input)
  assert(vim.ui.select == picker.ui_select)
  assert(vim.notify == notify.notify)
  assert(vim.api.nvim_get_commands({}).NotifyHistory ~= nil)
end

-- Mapping values are dotfiles configuration; kago.nvim owns none of them, so
-- their presence has no equivalent regression on the kago.nvim side. Wiring to
-- the wrong kago function (e.g. <Leader>g and <Leader>G swapped) reports
-- 'wired' without checking the callback, so compare identity where dotfiles
-- passes a named function directly. Surround/pairs/replace/yankring bind
-- anonymous closures inside kago itself and can only be checked for presence
-- here.
T['personal mappings wired'] = function()
  local explorer = require('kago.explorer')
  local picker = require('kago.picker')
  local terminal = require('kago.terminal')
  local yankring = require('kago.yankring')

  local wired = {
    { lhs = '<Leader>e', fn = explorer.toggle },
    { lhs = '<Leader>f', fn = picker.files },
    { lhs = '<Leader>b', fn = picker.buffers },
    { lhs = '<Leader>G', fn = picker.grep },
    { lhs = '<Leader>g', fn = picker.git },
    { lhs = '<Leader>l', fn = picker.buf_lines },
    { lhs = '<C-t>', fn = terminal.toggle },
    { lhs = '<Leader>y', fn = yankring.show },
  }
  for _, m in ipairs(wired) do
    local map = vim.fn.maparg(m.lhs, 'n', false, true)
    assert(map.callback == m.fn, 'wrong callback for ' .. m.lhs)
  end

  for _, lhs in ipairs({ 'sa', 'sd', 'sr', 'R', 'RR', '<Leader>ad', '<Leader>aD', '<Leader>ar' }) do
    assert(vim.fn.maparg(lhs, 'n') ~= '', 'missing mapping: ' .. lhs)
  end
end

-- This is a dotfiles integration boundary: kago.replace owns the R operator,
-- while the personal RR mapping must still enter builtin Replace mode.
T['RR enters Replace mode'] = function()
  scratch({ 'abcdef' })
  feed('RRxyz<Esc>')
  assert(vim.api.nvim_get_current_line() == 'xyzdef')
end

-- gitsigns maps ]c / [c globally; in a diff they must still jump between
-- changes and honour the count.
T['gitsigns ]c [c keep the diff jump in diff mode'] = function()
  vim.cmd('tabnew')
  local ok, err = pcall(function()
    scratch({ 'a', 'b', 'c', 'd', 'e', 'f', 'g' })
    vim.cmd('diffthis')
    vim.cmd('vnew')
    scratch({ 'a', 'X', 'c', 'Y', 'e', 'Z', 'g' })
    vim.cmd('diffthis')
    local function jump(keys, from)
      vim.api.nvim_win_set_cursor(0, { from, 0 })
      feed(keys)
      return vim.api.nvim_win_get_cursor(0)[1]
    end
    local row = jump(']c', 1)
    assert(row == 2, ']c: cursor at line ' .. row)
    row = jump('2]c', 1)
    assert(row == 4, '2]c: cursor at line ' .. row)
    row = jump('2[c', 7)
    assert(row == 4, '2[c: cursor at line ' .. row)
  end)
  vim.cmd('diffoff!')
  vim.cmd('tabclose!')
  assert(ok, err)
end

T['treesitter parsers declared are installable'] = function()
  local parsers = require('plugins.treesitter').parsers
  local available = require('nvim-treesitter').get_available()
  for _, lang in ipairs(parsers) do
    assert(vim.tbl_contains(available, lang), lang .. ' has no nvim-treesitter parser')
  end
end

return T
