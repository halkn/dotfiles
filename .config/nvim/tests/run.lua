-- Runs the tests inside a Neovim that has started with this config:
--   nvim --headless -i NONE -c 'luafile .config/nvim/tests/run.lua'

local startup_messages = vim.api.nvim_exec2('messages', { output = true }).output
local dir = vim.fs.dirname(vim.fs.abspath(assert(debug.getinfo(1, 'S')).source:sub(2)))

-- The register provider is irrelevant here and fails without a system clipboard.
vim.o.clipboard = ''

local ok, err = xpcall(function()
  -- Stop at the root cause instead of reporting the cases that fail because of it.
  assert(
    not startup_messages:find('E%d+:') and not startup_messages:find('Error '),
    'startup failed:\n' .. startup_messages
  )
  local failures = require('config.pack').config_failures
  assert(#failures == 0, 'plugin config failed:\n' .. table.concat(failures, '\n'))

  -- Added here rather than in lua/plugins, so that the editor never loads it.
  vim.pack.add({ 'https://github.com/nvim-mini/mini.test' }, { confirm = false })
  package.path = vim.fs.dirname(dir) .. '/?.lua;' .. package.path

  local MiniTest = require('mini.test')
  MiniTest.setup({ silent = true })

  local files = vim.fn.globpath(dir, 'test_*.lua', true, true)
  assert(#files > 0, 'no tests found in ' .. dir)
  MiniTest.run({
    collect = {
      emulate_busted = false,
      find_files = function()
        return files
      end,
    },
  })
end, debug.traceback)

-- Cases run after this script returns and the reporter quits; an error before that would leave
-- Neovim waiting.
if not ok then
  io.stderr:write(tostring(err) .. '\n')
  vim.cmd('1cquit')
end
