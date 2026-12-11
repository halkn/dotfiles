local g = vim.g
local o = vim.o
local opt = vim.opt

-- Don't use Japanese in neovim
vim.env.LANG = 'C.UTF-8'
vim.cmd.language(vim.env.LANG)
o.langmenu = vim.env.LANG

-- disable built-in plugin and remote provider
g.loaded_python3_provider = 0
g.loaded_node_provider = 0
g.loaded_perl_provider = 0
g.loaded_ruby_provider = 0
g.loaded_gzip = 1
g.loaded_netrwPlugin = 1
g.loaded_matchparen = 1
g.loaded_tarPlugin = 1
g.loaded_nvim_zip_plugin = 1

o.fileencodings = 'utf-8,sjis,iso-2022-jp,cp932,euc-jp'

-- Appearance
o.number = true
o.relativenumber = true
o.signcolumn = 'yes'
o.wrap = false
o.showmode = false
o.list = true
o.listchars = 'tab:»-,extends:»,precedes:«,nbsp:%,eol:↲,trail:~'
o.scrolloff = 8
o.termguicolors = true
-- Matches the headless default, but the TUI asks the terminal and would follow its background.
o.background = 'dark'
o.synmaxcol = 512
o.foldenable = false
o.fillchars =
  'horiz:━,horizup:┻,horizdown:┳,vert:┃,vertleft:┫,vertright:┣,verthoriz:╋'

-- buffer
o.switchbuf = 'useopen'

o.undofile = true
o.swapfile = false

opt.diffopt:append('vertical')

-- edit
o.expandtab = true
o.shiftwidth = 2
o.tabstop = 2
o.virtualedit = 'block,onemore'
o.whichwrap = 'b,s,[,],<,>'

-- window
o.splitbelow = true
o.splitright = true
o.laststatus = 3
o.cmdheight = 0
-- The default 'cmd' target keeps messages in a cmdline that is hidden at
-- cmdheight=0; 'msg' shows them in a window that outlives the startup redraws.
require('vim._core.ui2').enable({ msg = { targets = 'msg' } })
o.pumheight = 10
o.previewheight = 10
o.winwidth = 30
o.winborder = 'rounded'
o.cmdwinheight = 5
o.equalalways = false

-- search and replace
o.ignorecase = true
o.smartcase = true
o.inccommand = 'split'

o.wildoptions = 'pum'
o.pumblend = 10
o.pumborder = 'rounded'

-- completion: buffer words as you type, until an LSP server with completion
-- attaches and vim.lsp.completion takes over (lua/vimrc/lsp.lua).
o.autocomplete = true
o.complete = '.,w'
-- Without "menuone" a single match shows no menu, and <Tab> (lua/vimrc/keymaps.lua)
-- cannot accept it. "noselect" keeps an LSP answer, which opens the menu by its
-- own complete() call, from inserting its first item.
o.completeopt = 'menu,menuone,noselect,popup,fuzzy'
-- "match 1 of N" would pop up as a message on every <Tab> accept.
opt.shortmess:append('c')

o.clipboard = 'unnamedplus'
o.updatetime = 250

if vim.fn.executable('rg') == 1 then
  -- bash_profile sets this, but nvim is not always started from a login shell. Pointing rg at
  -- the same config keeps :grep and the shell's rg from drifting apart.
  if not vim.env.RIPGREP_CONFIG_PATH then
    vim.env.RIPGREP_CONFIG_PATH =
      vim.fs.joinpath(vim.env.XDG_CONFIG_HOME or vim.fs.normalize('~/.config'), 'ripgrep/config')
  end
  -- The default appends -uu, which overrides the config's ignore rules.
  o.grepprg = 'rg --vimgrep'
end

-- lsp/gopls.lua only attaches under the 'gotmpl' filetype.
vim.filetype.add({
  extension = {
    gotmpl = 'gotmpl',
    gohtml = 'gotmpl',
  },
})
