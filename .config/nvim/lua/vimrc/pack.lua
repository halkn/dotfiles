local ts_parsers = {
  'bash',
  'go',
  'gomod',
  'gosum',
  'gowork',
  'gotmpl',
  'json',
  'python',
  'toml',
  'yaml',
}

-- install() reloads the parser table and fires `User TSUpdate` even when every
-- parser is installed, so it is only called for the missing ones.
local ensure_ts_parsers = function()
  local ts = require('nvim-treesitter')
  local installed = ts.get_installed()
  local missing = vim.tbl_filter(function(lang)
    return not vim.tbl_contains(installed, lang)
  end, ts_parsers)
  if #missing > 0 then
    ts.install(missing)
  end
end

local on_pack_changed = function(ev)
  local name, kind = ev.data.spec.name, ev.data.kind
  if name == 'nvim-treesitter' and (kind == 'install' or kind == 'update') then
    if not ev.data.active then
      vim.cmd.packadd('nvim-treesitter')
    end
    vim.cmd('TSUpdate')
    ensure_ts_parsers()
  end
end

---@class vimrc.pack.Spec
---@field src string
---@field config fun()?

---@type vimrc.pack.Spec[]
local plugs = {
  {
    src = 'rebelot/kanagawa.nvim',
    config = function()
      vim.cmd.colorscheme('kanagawa')
    end,
  },
  { src = 'nvim-tree/nvim-web-devicons' },
  {
    src = 'nvim-treesitter/nvim-treesitter',
    config = function()
      vim.api.nvim_create_autocmd('FileType', {
        group = vim.api.nvim_create_augroup('vim-treesitter-start', {}),
        callback = function()
          pcall(vim.treesitter.start)
        end,
      })
      if #vim.api.nvim_list_uis() > 0 then
        vim.schedule(ensure_ts_parsers)
      end
    end,
  },
  {
    src = 'monaqa/dial.nvim',
    config = function()
      local augend = require('dial.augend')
      require('dial.config').augends:register_group({
        default = {
          augend.integer.alias.decimal,
          augend.integer.alias.hex,
          augend.constant.alias.bool,
          augend.date.alias['%Y/%m/%d'],
          augend.date.alias['%Y-%m-%d'],
          augend.date.alias['%H:%M'],
          augend.date.alias['%Y年%-m月%-d日'],
          augend.date.alias['%Y年%-m月%-d日(%ja)'],
          augend.constant.alias.ja_weekday,
          augend.constant.alias.ja_weekday_full,
        },
      })
      vim.keymap.set({ 'n', 'x' }, '<C-a>', '<Plug>(dial-increment)')
      vim.keymap.set({ 'n', 'x' }, '<C-x>', '<Plug>(dial-decrement)')
      vim.keymap.set({ 'n', 'x' }, 'g<C-a>', 'g<Plug>(dial-increment)')
      vim.keymap.set({ 'n', 'x' }, 'g<C-x>', 'g<Plug>(dial-decrement)')
    end,
  },
  {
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
  },
  {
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
  },
  {
    src = 'halkn/kago.nvim',
    config = function()
      local input = require('kago.input')
      local notify = require('kago.notify')
      local pairs_module = require('kago.pairs')
      local picker = require('kago.picker')
      local explorer = require('kago.explorer')
      local replace = require('kago.replace')
      local surround = require('kago.surround')
      local terminal = require('kago.terminal')
      local yankring = require('kago.yankring')

      ---@diagnostic disable-next-line: duplicate-set-field
      vim.ui.input = input.input
      ---@diagnostic disable-next-line: duplicate-set-field
      vim.ui.select = picker.ui_select
      ---@diagnostic disable-next-line: duplicate-set-field
      vim.notify = notify.notify

      notify.setup()
      pairs_module.setup({
        mappings = {
          pairs = {
            ['('] = ')',
            ['['] = ']',
            ['{'] = '}',
          },
          quotes = { '"', "'", '`' },
          backspace = { '<BS>', '<C-h>' },
          cr = '<CR>',
        },
      })
      picker.setup()
      explorer.setup()
      replace.setup({ mappings = { replace = 'R' } })
      surround.setup({ mappings = { add = 'sa', delete = 'sd', replace = 'sr' } })
      terminal.setup()
      yankring.setup({
        mappings = {
          paste_after = 'p',
          paste_before = 'P',
          paste_after_end = 'gp',
          paste_before_end = 'gP',
          cycle_prev = '<C-p>',
          cycle_next = '<C-n>',
          show = '<Leader>y',
        },
      })

      -- Personal mappings for module actions stay in the configuration layer.
      vim.keymap.set('n', '<Leader>e', explorer.toggle, { desc = 'explorer: toggle' })
      vim.keymap.set('n', '<Leader>f', picker.files, { desc = 'picker: files' })
      vim.keymap.set('n', '<Leader>b', picker.buffers, { desc = 'picker: buffers' })
      vim.keymap.set('n', '<Leader>G', picker.grep, { desc = 'picker: grep' })
      vim.keymap.set('n', '<Leader>g', picker.git, { desc = 'picker: git' })
      vim.keymap.set('n', '<Leader>l', picker.buf_lines, { desc = 'picker: buf_lines' })
      vim.keymap.set({ 'n', 't' }, '<C-t>', terminal.toggle, { desc = 'Toggle Terminal' })
      -- noremap: kago.replace also maps plain 'R', which `remap = true` would send this through.
      vim.keymap.set('n', 'RR', 'R', { desc = 'Replace mode' })

      vim.api.nvim_create_user_command('NotifyHistory', notify.show_history, {
        desc = 'Show notification history',
      })
    end,
  },
}

local add_plugins = function()
  vim.pack.add(vim.tbl_map(function(spec)
    return { src = 'https://github.com/' .. spec.src }
  end, plugs))
end

local configure_plugins = function()
  -- A failing config may have already swapped vim.notify for its own half-initialized one.
  local notify = vim.notify
  ---@type string[]
  local failures = {}
  for _, spec in ipairs(plugs) do
    if spec.config then
      local ok, err = pcall(spec.config)
      if not ok then
        table.insert(failures, spec.src .. ': ' .. tostring(err))
      end
    end
  end
  if #failures > 0 then
    notify('[plugins] failed to configure:\n' .. table.concat(failures, '\n'), vim.log.levels.ERROR)
  end
  return failures
end

vim.api.nvim_create_autocmd('PackChanged', { callback = on_pack_changed })
add_plugins()
local config_failures = configure_plugins()

return {
  ts_parsers = ts_parsers,
  config_failures = config_failures,
}
