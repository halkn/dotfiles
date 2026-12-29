require('config.options')
require('config.diagnostics')
require('config.keymaps')
require('config.autocmds')
require('config.lsp')

require('config.pack')

pcall(require, 'local')
