local MiniTest = require('mini.test')

local M = {}

---@return string
function M.messages()
  return vim.api.nvim_exec2('messages', { output = true }).output
end

-- Errors inside autocmd and keymap callbacks are caught by Neovim and reported
-- through :messages instead of propagating, so every case checks them too.
function M.new_set()
  return MiniTest.new_set({
    hooks = {
      pre_case = function()
        vim.cmd('silent! messages clear')
      end,
      post_case = function()
        vim.wait(50)
        local msgs = M.messages()
        if msgs:match('E%d+:') or msgs:lower():match('error') or msgs:match('is deprecated') then
          error(msgs, 0)
        end
      end,
    },
  })
end

---@param lines string[]
function M.scratch(lines)
  vim.cmd('enew!')
  vim.bo.buftype = 'nofile'
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
end

---@param keys string
function M.feed(keys)
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), 'x', false)
end

return M
