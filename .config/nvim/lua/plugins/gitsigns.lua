---@type config.pack.Spec
return {
  src = 'lewis6991/gitsigns.nvim',
  config = function()
    local gs = require('gitsigns')
    gs.setup({
      signs = {
        add = { text = '│' },
        change = { text = '│' },
        delete = { text = '_' },
        topdelete = { text = '‾' },
      },
      attach_to_untracked = true,
    })
    -- In diff mode ]c / [c keep their built-in jump between changes.
    vim.keymap.set('n', ']c', function()
      if vim.wo.diff then
        vim.cmd.normal({ vim.v.count1 .. ']c', bang = true })
      else
        gs.nav_hunk('next')
      end
    end, { desc = 'Next hunk' })
    vim.keymap.set('n', '[c', function()
      if vim.wo.diff then
        vim.cmd.normal({ vim.v.count1 .. '[c', bang = true })
      else
        gs.nav_hunk('prev')
      end
    end, { desc = 'Prev hunk' })
    vim.keymap.set('n', ']C', function()
      gs.nav_hunk('last')
    end, { desc = 'Last hunk' })
    vim.keymap.set('n', '[C', function()
      gs.nav_hunk('first')
    end, { desc = 'First hunk' })
    vim.keymap.set('n', '<Leader>hs', gs.stage_hunk, { desc = 'Stage hunk' })
    vim.keymap.set('n', '<Leader>hr', gs.reset_hunk, { desc = 'Reset hunk' })
    vim.keymap.set('n', '<Leader>hp', gs.preview_hunk, { desc = 'Preview hunk' })
  end,
}
