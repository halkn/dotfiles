local g, o, map = vim.g, vim.o, vim.keymap.set

-- Environment
vim.env.LANG = 'C.UTF-8'
vim.cmd.language(vim.env.LANG)
vim.env.RIPGREP_CONFIG_PATH = vim.env.RIPGREP_CONFIG_PATH
  or vim.fs.joinpath(vim.env.XDG_CONFIG_HOME or vim.fs.normalize('~/.config'), 'ripgrep/config')
o.langmenu = vim.env.LANG
o.clipboard = 'unnamedplus'

-- Preferences: plain values only. Anything that needs a test belongs to kago.distro.
g.mapleader = ' '
g.maplocalleader = ','

g.loaded_python3_provider = 0
g.loaded_node_provider = 0
g.loaded_perl_provider = 0
g.loaded_ruby_provider = 0
g.loaded_gzip = 1
g.loaded_matchparen = 1
g.loaded_tarPlugin = 1
g.loaded_nvim_zip_plugin = 1

o.fileencodings = 'utf-8,sjis,iso-2022-jp,cp932,euc-jp'
o.number = true
o.relativenumber = true
o.signcolumn = 'yes'
o.laststatus = 3
o.wrap = false
o.list = true
o.listchars = 'tab:»-,extends:»,precedes:«,nbsp:%,eol:↲,trail:~'
o.fillchars =
  'horiz:━,horizup:┻,horizdown:┳,vert:┃,vertleft:┫,vertright:┣,verthoriz:╋'
o.scrolloff = 8
o.synmaxcol = 512
o.foldenable = false
o.switchbuf = 'useopen'
o.undofile = true
o.swapfile = false
o.expandtab = true
o.shiftwidth = 2
o.tabstop = 2
o.splitbelow = true
o.splitright = true
o.equalalways = false
o.winwidth = 30
o.winborder = 'rounded'
o.pumheight = 10
o.pumblend = 10
o.pumborder = 'rounded'
o.previewheight = 10
o.cmdwinheight = 5
o.wildoptions = 'pum'
o.ignorecase = true
o.smartcase = true
o.inccommand = 'split'
vim.opt.diffopt:append('vertical')

local S = vim.diagnostic.severity
local sign_hl = {
  [S.ERROR] = 'DiagnosticSignError',
  [S.WARN] = 'DiagnosticSignWarn',
  [S.HINT] = 'DiagnosticSignHint',
  [S.INFO] = 'DiagnosticSignInfo',
}
vim.diagnostic.config({
  virtual_lines = { current_line = true, overflow = 'wrap', source = 'if_many' },
  float = { source = 'if_many' },
  severity_sort = true,
  signs = {
    text = { [S.ERROR] = '󰅚', [S.WARN] = '󰀪', [S.HINT] = '󰌶', [S.INFO] = '󰋽' },
    linehl = sign_hl,
    numhl = sign_hl,
  },
})

map('n', 'k', 'gk')
map('n', 'j', 'gj')
map('n', 'gj', 'j')
map('n', 'gk', 'k')
map({ 'n', 'v' }, 'H', '^')
map({ 'n', 'v' }, 'L', '$')
map('n', '*', '*N')
map({ 'n', 'x' }, 'x', '"_x')
map({ 'n', 'x' }, 'X', '"_X')
map('v', '>', '>gv')
map('v', '<', '<gv')
map('n', 'ZZ', '<Nop>')
map('n', 'ZQ', '<Nop>')
map('n', '<Esc><Esc>', '<cmd>nohlsearch<CR><Esc>')
map('i', '<C-a>', '<C-o>^')
map('i', '<C-d>', '<Del>')
map('c', '<C-b>', '<Left>')
map('c', '<C-f>', '<Right>')
map('c', '<C-a>', '<HOME>')
map('c', '<C-e>', '<END>')
map('n', '<Left>', '5<C-w><')
map('n', '<Right>', '5<C-w>>')
map('n', '<Up>', '2<C-w>+')
map('n', '<Down>', '2<C-w>-')
map('n', '<C-q>', '<cmd>q<CR>')
map('i', '<C-q>', '<cmd>q<CR><Esc>')
map('t', '<C-q>', '<cmd>q!<CR>')
map('t', '<Esc>', '<C-\\><C-n>')
map('t', '<C-y>', '<C-\\><C-n>')
map('n', '<Leader>on', '<cmd>setlocal number! number?<CR>')
map('n', '<Leader>or', '<cmd>setlocal relativenumber! relativenumber?<CR>')
map('n', '<Leader>oc', '<cmd>setlocal cursorline! cursorcolumn!<CR>')
map('n', '<Leader>ow', '<cmd>setlocal wrap! wrap?<CR>')
map('n', '<Leader>ts', '<cmd>horizontal terminal<CR>')
map('n', '<Leader>tv', '<cmd>vertical terminal<CR>')
map('n', '<Leader>tt', '<cmd>tab terminal<CR>')
map('n', '<Leader>tw', '<cmd>terminal<CR>')

-- KAGO_DEV points at a working clone and skips the pinned revision.
local ok, err = pcall(function()
  if vim.env.KAGO_DEV then
    vim.opt.runtimepath:prepend(vim.env.KAGO_DEV)
  else
    vim.pack.add({ 'https://github.com/halkn/kago.nvim' })
  end
  require('kago.distro').setup()
end)
if not ok then
  vim.schedule(function()
    vim.notify('kago.distro: ' .. err, vim.log.levels.ERROR)
  end)
end

vim.cmd.runtime('lua/local.lua')
