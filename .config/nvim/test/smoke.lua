-- Exercises the code paths that only run on real editing events. `nvim --headless
-- '+quitall'` reaches none of them, and emmylua cannot type-check `vim.<module>`
-- fields because they are deferred requires, so a call to a non-existent or
-- deprecated API stays invisible to both until it is triggered by hand.

local failures = {}

-- Errors inside autocmd and keymap callbacks are caught by Neovim and reported
-- through :messages instead of propagating, so pcall alone is not enough.
local function check(name, fn)
  vim.cmd('silent! messages clear')
  local ok, err = pcall(fn)
  if not ok then
    table.insert(failures, name .. ': ' .. tostring(err))
    return
  end
  vim.wait(50)
  local msgs = vim.api.nvim_exec2('messages', { output = true }).output
  if msgs:match('E%d+:') or msgs:lower():match('error') or msgs:match('is deprecated') then
    table.insert(failures, name .. ': ' .. msgs)
  end
end

local function scratch(lines)
  vim.cmd('enew!')
  vim.bo.buftype = 'nofile'
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
end

local function feed(keys)
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), 'x', false)
end

-- The register provider is irrelevant here and fails without a system clipboard.
vim.o.clipboard = ''

-- Stop at the root cause instead of reporting secondary failures from a
-- partially configured plugin set.
do
  local config_failures = require('vimrc.pack').config_failures
  if #config_failures > 0 then
    for _, msg in ipairs(config_failures) do
      table.insert(failures, 'plugin config: ' .. msg)
    end
    io.stderr:write('smoke test failed:\n' .. table.concat(failures, '\n') .. '\n')
    os.exit(1)
  end
end

check('yank highlight', function()
  scratch({ 'alpha', 'beta', 'gamma' })
  vim.cmd('normal! yy')
end)

check('provider wiring', function()
  local input = require('kago.input')
  local notify = require('kago.notify')
  local picker = require('kago.picker')
  assert(vim.ui.input == input.input)
  assert(vim.ui.select == picker.ui_select)
  assert(vim.notify == notify.notify)
  assert(vim.api.nvim_get_commands({}).NotifyHistory ~= nil)
end)

-- Mapping values are dotfiles configuration; kago.nvim owns none of them, so
-- their presence has no equivalent regression on the kago.nvim side. Wiring to
-- the wrong kago function (e.g. <Leader>g and <Leader>G swapped) reports
-- 'wired' without checking the callback, so compare identity where dotfiles
-- passes a named function directly. Surround/pairs/replace/yankring bind
-- anonymous closures inside kago itself and can only be checked for presence
-- here.
check('personal mappings wired', function()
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

  for _, lhs in ipairs({ 'sa', 'sd', 'sr', 'R', 'RR' }) do
    assert(vim.fn.maparg(lhs, 'n') ~= '', 'missing mapping: ' .. lhs)
  end
end)

-- This is a dotfiles integration boundary: kago.replace owns the R operator,
-- while the personal RR mapping must still enter builtin Replace mode.
check('RR enters Replace mode', function()
  scratch({ 'abcdef' })
  feed('RRxyz<Esc>')
  assert(vim.api.nvim_get_current_line() == 'xyzdef')
end)

-- Since 0.13 ins-repeat replays cursor keys, so <C-b>/<C-f>/<C-e> have to end
-- the repeated insert the way <Left>/<Right>/<End> did up to 0.12.
check('. after an insert-mode motion repeats only the text after it', function()
  local cases = {
    { name = '<C-b> at end of line', line = '', keys = 'ifoo<C-b>X<Esc>.', want = 'foXXo' },
    { name = '<C-f>', line = 'ab', keys = 'iX<C-f>Y<Esc>.', want = 'XaYYb' },
    { name = '<C-f> onto end of line', line = 'ab', keys = 'aX<C-f>Y<Esc>.', want = 'aXbYY' },
    { name = '<C-e>', line = 'ab', keys = 'iX<C-e>Y<Esc>.', want = 'XabYY' },
  }
  for _, c in ipairs(cases) do
    scratch({ c.line })
    feed(c.keys)
    local got = vim.api.nvim_get_current_line()
    assert(got == c.want, ('%s: got %q, want %q'):format(c.name, got, c.want))
  end
end)

check('statusline shows a running progress message once escaped', function()
  scratch({ 'alpha' })
  local statusline = require('vimrc.statusline')
  local function rendered()
    return vim.api.nvim_eval_statusline(statusline.render(), { maxwidth = 200 }).str
  end
  vim.ui.progress_status() -- registers the Progress tracker before the first message
  local id = vim.api.nvim_echo({ { 'smoke' } }, false, {
    kind = 'progress',
    source = 'smoke',
    status = 'running',
    percent = 40,
  })
  local text = rendered()
  vim.api.nvim_echo({ { 'smoke' } }, false, {
    id = id,
    kind = 'progress',
    source = 'smoke',
    status = 'success',
    percent = 100,
  })
  -- Plugin and parser installs on a fresh machine add their own progress to the count.
  assert(text:find('%d+%%%(%d+%) |'), 'progress not rendered: ' .. text)
end)

check('statusline right side keeps its items on a bare buffer', function()
  scratch({ 'alpha' })
  vim.bo.filetype = ''
  vim.bo.fileencoding = ''
  local statusline = require('vimrc.statusline')
  local text = vim.api.nvim_eval_statusline(statusline.render(), { maxwidth = 200 }).str
  local right = assert(text:match('noft.*$'), 'filetype dropped: ' .. text)
  for _, want in ipairs({ ' | ' .. vim.o.encoding .. ' | ', ' | ' .. vim.bo.fileformat .. ' | ' }) do
    assert(right:find(want, 1, true), ('%q dropped: %s'):format(want, text))
  end
  assert(right:find('| %d+%% | %d+:%d+ $'), 'position dropped: ' .. text)
end)

check('quickfix autocmd and ftplugin', function()
  vim.fn.setqflist({ { filename = 'init.lua', lnum = 1, text = 'smoke' } })
  vim.api.nvim_exec_autocmds('QuickFixCmdPost', { pattern = 'vimgrep' })
  assert(vim.bo.buftype == 'quickfix', 'quickfix window did not open')
  local map = vim.fn.maparg('q', 'n', false, true)
  assert(map.buffer == 1, 'missing buffer-local q mapping')
  vim.cmd('cclose')
end)

-- After an operator, <Leader>c has to end at the comment block: a trailing
-- key left over from the mapping would start a second command on the next
-- motion.
check('<Leader>c after an operator', function()
  scratch({ '-- a', '-- b', 'x = 1', 'y = 2' })
  vim.bo.filetype = 'lua'
  vim.cmd('execute "normal d\\<Space>cj"')
  assert(
    vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), { 'x = 1', 'y = 2' }),
    'd<Leader>c deleted beyond the comment block'
  )
end)

check('help ftplugin', function()
  vim.cmd('help help')
  for _, lhs in ipairs({ '<CR>', '<BS>', 'q' }) do
    local map = vim.fn.maparg(lhs, 'n', false, true)
    assert(map.buffer == 1, 'missing buffer-local mapping: ' .. lhs)
  end
  assert(vim.fn.winlayout()[1] == 'row', 'help did not open in a vertical split')
  vim.cmd('helpclose')
end)

check('gitcommit ftplugin', function()
  scratch({ 'smoke: message' })
  vim.bo.filetype = 'gitcommit'
  assert(vim.wo.spell, 'spell is disabled')
  assert(vim.bo.spelllang == 'cjk,en', 'wrong spelllang: ' .. vim.bo.spelllang)
end)

-- gitsigns maps ]c / [c globally; in a diff they must still jump between
-- changes and honour the count.
check('gitsigns ]c [c keep the diff jump in diff mode', function()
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
end)

-- The window options come from nvim's own TermOpen autocmd (nvim.terminal); only
-- the config's part is checked. A real terminal is not opened because it needs a
-- pty, which the Claude Code sandbox refuses.
check('terminal autocmd', function()
  scratch({ '' })
  local called = false
  vim.cmd.startinsert = function()
    called = true
  end
  local ok, err = pcall(vim.api.nvim_exec_autocmds, 'TermOpen', { buf = 0 })
  vim.cmd.startinsert = nil
  assert(ok, err)
  assert(called, 'TermOpen did not start insert mode')
end)

-- vim.lsp.enable() loads lsp/<name>.lua only once a matching filetype appears,
-- so an error inside one stays hidden until that language is opened. Loading
-- them here surfaces it. The servers are not started; that needs their binaries.
check('lsp configs load', function()
  local files = vim.api.nvim_get_runtime_file('lsp/*.lua', true)
  assert(#files > 0, 'no lsp/*.lua found')
  for _, path in ipairs(files) do
    local config = dofile(path)
    assert(type(config) == 'table', path .. ' did not return a table')
    assert(config.cmd, path .. ' has no cmd')
    local name = vim.fn.fnamemodify(path, ':t:r')
    assert(vim.lsp.is_enabled(name), name .. ' is not in servers')
  end
end)

check('each filetype has one formatter', function()
  local function load(name)
    return dofile(vim.api.nvim_get_runtime_file('lsp/' .. name .. '.lua', false)[1])
  end
  for _, name in ipairs({ 'gopls', 'tsc' }) do
    ---@type { server_capabilities: lsp.ServerCapabilities }
    local client = {
      server_capabilities = {
        documentFormattingProvider = true,
        documentRangeFormattingProvider = true,
      },
    }
    load(name).on_init(client --[[@as vim.lsp.Client]], {})
    assert(not client.server_capabilities.documentFormattingProvider, name .. ' formats')
    assert(not client.server_capabilities.documentRangeFormattingProvider, name .. ' range-formats')
  end
  for _, ft in ipairs(load('oxfmt').filetypes) do
    assert(ft ~= 'markdown' and ft ~= 'yaml', 'oxfmt takes ' .. ft .. ' from rumdl / ryl')
  end
end)

check('tsc attaches only where the project has TypeScript 7+', function()
  local tsc = dofile(vim.api.nvim_get_runtime_file('lsp/tsc.lua', false)[1])
  local root = vim.fn.tempname()
  vim.fn.mkdir(vim.fs.joinpath(root, 'node_modules', 'typescript'), 'p')
  vim.fn.writefile({}, vim.fs.joinpath(root, 'bun.lock'))
  -- vim.fs.root() ignores the name of a 'nofile' buffer, so this one stays a normal buffer.
  vim.cmd('enew!')
  vim.api.nvim_buf_set_name(0, vim.fs.joinpath(root, 'index.ts'))
  -- The buffer name resolves symlinks (macOS /tmp -> /private/tmp).
  root = assert(vim.uv.fs_realpath(root))
  local function attached_root(version)
    local pkg = vim.fs.joinpath(root, 'node_modules', 'typescript', 'package.json')
    vim.fn.writefile({ vim.json.encode({ version = version }) }, pkg)
    local got
    tsc.root_dir(0, function(dir)
      got = dir
    end)
    return got
  end
  assert(attached_root('5.9.3') == nil, 'attached to TypeScript 5')
  assert(attached_root('7.0.2') == root, 'did not attach to TypeScript 7')
end)

-- An in-process server stands in for a real one, recording which code action
-- kinds the format path asks for.
check('lsp format applies the server-declared code actions', function()
  local requested = {}
  scratch({ 'alpha' })
  vim.api.nvim_buf_set_name(0, vim.fn.tempname())
  local client_id = vim.lsp.start({
    name = 'smoke-format',
    cmd = function()
      return {
        request = function(method, params, callback)
          local results = {
            initialize = {
              capabilities = { codeActionProvider = true, documentFormattingProvider = true },
            },
            ['textDocument/codeAction'] = {},
            ['textDocument/formatting'] = {},
          }
          if method == 'textDocument/codeAction' then
            table.insert(requested, params.context.only[1])
          end
          callback(nil, results[method])
          return true, 1
        end,
        notify = function()
          return true
        end,
        is_closing = function()
          return false
        end,
        terminate = function() end,
      } --[[@as vim.lsp.rpc.Client]]
    end,
    format_code_actions = { 'source.smoke.a', 'source.smoke.b' },
  })
  local client = assert(vim.lsp.get_client_by_id(assert(client_id)), 'fake server did not start')
  vim.wait(1000, function()
    return #vim.lsp.get_clients({ id = client_id, bufnr = 0 }) > 0
  end)
  feed(',f')
  client:stop(true)
  assert(
    vim.deep_equal(requested, { 'source.smoke.a', 'source.smoke.b' }),
    'wrong kinds: ' .. vim.inspect(requested)
  )
end)

local completion_results = {
  initialize = { capabilities = { completionProvider = {} } },
  ['textDocument/completion'] = {
    { label = 'smoke_fn', insertTextFormat = 2, insertText = 'smoke_fn(${1:arg})' },
  },
}

local completion_stubs = 0

-- Attaches a stub completion server to a new buffer of `filetype`.
---@param filetype string
---@return integer client_id
local function start_completion_stub(filetype)
  -- A fresh name each time: the stub's is_closing() never turns true, so
  -- vim.lsp.start() would reuse a stopped stub of the same name.
  completion_stubs = completion_stubs + 1
  scratch({ '' })
  vim.api.nvim_buf_set_name(0, vim.fn.tempname())
  -- Without autocmds, so the configured servers for the filetype stay out.
  vim.cmd('noautocmd setlocal filetype=' .. filetype)
  local client_id = assert(
    vim.lsp.start({
      name = ('smoke-completion-%d'):format(completion_stubs),
      cmd = function()
        return {
          request = function(method, _, callback)
            -- A real server answers later; a synchronous answer reaches complete()
            -- while the completion function still holds the textlock (E565).
            vim.schedule(function()
              callback(nil, completion_results[method])
            end)
            return true, 1
          end,
          notify = function()
            return true
          end,
          is_closing = function()
            return false
          end,
          terminate = function() end,
        } --[[@as vim.lsp.rpc.Client]]
      end,
    }),
    'stub server did not start'
  )
  assert(
    vim.wait(1000, function()
      return #vim.lsp.get_clients({ id = client_id, bufnr = 0 }) > 0
    end),
    'stub server did not attach'
  )
  return client_id
end

-- The stub's terminate() never reports an exit, so stopping alone would not
-- fire LspDetach.
---@param client_id integer
local function stop_completion_stub(client_id)
  vim.lsp.buf_detach_client(0, client_id)
  assert(vim.lsp.get_client_by_id(client_id)):stop(true)
end

check("lsp completion replaces 'autocomplete' outside markdown", function()
  for filetype, want in pairs({ lua = false, markdown = true }) do
    local client_id = start_completion_stub(filetype)
    -- vim.o reads the effective value; vim.bo is nil while no local value is set.
    local attached = vim.o.autocomplete
    stop_completion_stub(client_id)
    local detached = vim.o.autocomplete
    assert(attached == want, ("%s: 'autocomplete' while attached: %s"):format(filetype, attached))
    assert(detached, ("%s: 'autocomplete' after detach: %s"):format(filetype, detached))
  end
end)

-- Accepting through <Tab> has to reach vim.lsp.completion's CompleteDone
-- handler, which is what expands the snippet a plain insert would leave raw.
check('lsp completion accepted with <Tab> expands the snippet', function()
  local client_id = start_completion_stub('lua')
  -- The wait sits inside the key sequence: the menu only opens once the
  -- scheduled response is processed, still in Insert mode.
  -- The asynchronous answer starts its own complete() call, which must not
  -- insert an item before <Tab> accepts one.
  local shown
  vim.keymap.set('i', '<Plug>(smoke-wait-pum)', function()
    vim.wait(1000, function()
      return vim.fn.pumvisible() == 1
    end)
    shown = vim.api.nvim_get_current_line()
  end)
  -- The server declares no trigger characters, so the menu has to come from
  -- the identifier characters added on attach.
  feed('Asmo<Plug>(smoke-wait-pum)<Tab><Esc>')
  vim.keymap.del('i', '<Plug>(smoke-wait-pum)')
  stop_completion_stub(client_id)
  assert(shown == 'smo', 'item inserted before accepting: ' .. tostring(shown))
  local line = vim.api.nvim_get_current_line()
  assert(line == 'smoke_fn(arg)', 'wrong line: ' .. line)
end)

check('treesitter parsers declared are installable', function()
  local ts_parsers = require('vimrc.pack').ts_parsers
  local available = require('nvim-treesitter').get_available()
  for _, lang in ipairs(ts_parsers) do
    assert(vim.tbl_contains(available, lang), lang .. ' has no nvim-treesitter parser')
  end
end)

if #failures > 0 then
  io.stderr:write('smoke test failed:\n' .. table.concat(failures, '\n') .. '\n')
  os.exit(1)
end

io.write('smoke test passed\n')
os.exit(0)
