require('config.options')
require('config.diagnostics')
require('config.keymaps')
require('config.autocmds')
require('config.lsp')

require('config.statusline').setup()

require('config.pack')

-- machine-local overrides (not tracked in git)
pcall(require, 'local')
