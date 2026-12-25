---@type config.pack.Spec
return {
  src = 'emrearmagan/atlas.nvim',
  config = function()
    local azure_url = vim.env.AZURE_DEVOPS_ORG_URL
    -- emmylua_check intermittently rejects AtlasConfig's nested keymaps.
    ---@type table
    local opts = {
      providers = {
        github = {},
        azure = azure_url and azure_url ~= '' and { base_url = azure_url } or nil,
      },
      keymaps = {
        -- Leave Tab and Shift-Tab to the window mappings in keymaps.lua.
        ui = { next_panel_tab = ']t', previous_panel_tab = '[t' },
        picker = { toggle = '<C-l>' },
        pulls = {
          pipelines = { next_job = ']j', previous_job = '[j' },
          review = {
            next_comment = ']h',
            prev_comment = '[h',
            atlas = {
              next_hunk = ']c',
              prev_hunk = '[c',
              next_file = ']f',
              prev_file = '[f',
            },
          },
        },
      },
      pulls = {
        diff = { layout = 'side-by-side', explorer = { preview = true } },
      },
    }
    require('atlas').setup(opts)
    vim.keymap.set(
      'n',
      '<Leader>ad',
      '<cmd>Atlas diff<CR>',
      { desc = '未コミットの差分を開く' }
    )
    vim.keymap.set('n', '<Leader>aD', function()
      -- Atlas compares a single ref with the working tree. A range stops at HEAD.
      local cwd = require('atlas.core.git').default_cwd()
      local base = vim
        .system({ 'git', 'merge-base', 'origin/HEAD', 'HEAD' }, { cwd = cwd, text = true })
        :wait()
      if base.code ~= 0 then
        vim.notify(
          'origin/HEAD と HEAD の分岐点を取得できません',
          vim.log.levels.ERROR
        )
        return
      end
      vim.cmd('Atlas diff ' .. vim.trim(base.stdout))
    end, { desc = '分岐点から作業ツリーまでの差分を開く' })
    vim.keymap.set(
      'n',
      '<Leader>ar',
      '<cmd>Atlas review .<CR>',
      { desc = '現在のブランチの PR を開く' }
    )
  end,
}
