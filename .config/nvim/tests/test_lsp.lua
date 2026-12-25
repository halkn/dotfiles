local helpers = require('tests.helpers')
local scratch = helpers.scratch
local feed = helpers.feed

local function load_lsp(name)
  return dofile(vim.api.nvim_get_runtime_file('lsp/' .. name .. '.lua', false)[1])
end

local T = helpers.new_set()

-- vim.lsp.enable() loads lsp/<name>.lua only once a matching filetype appears,
-- so an error inside one stays hidden until that language is opened. Loading
-- them here surfaces it. The servers are not started; that needs their binaries.
T['lsp configs load'] = function()
  local files = vim.api.nvim_get_runtime_file('lsp/*.lua', true)
  assert(#files > 0, 'no lsp/*.lua found')
  for _, path in ipairs(files) do
    local config = dofile(path)
    assert(type(config) == 'table', path .. ' did not return a table')
    assert(config.cmd, path .. ' has no cmd')
    local name = vim.fn.fnamemodify(path, ':t:r')
    assert(vim.lsp.is_enabled(name), name .. ' is not in servers')
  end
end

T['gopls leaves formatting to others'] = function()
  ---@type { server_capabilities: lsp.ServerCapabilities }
  local client = {
    server_capabilities = {
      documentFormattingProvider = true,
      documentRangeFormattingProvider = true,
    },
  }
  load_lsp('gopls').on_init(client --[[@as vim.lsp.Client]], {})
  assert(not client.server_capabilities.documentFormattingProvider, 'gopls formats')
  assert(not client.server_capabilities.documentRangeFormattingProvider, 'gopls range-formats')
end

-- An in-process server stands in for a real one, recording which code action
-- kinds the format path asks for.
T['lsp format applies the server-declared code actions'] = function()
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
end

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

T["lsp completion replaces 'autocomplete' outside markdown"] = function()
  for filetype, want in pairs({ lua = false, markdown = true }) do
    local client_id = start_completion_stub(filetype)
    -- Read the effective value each time; LspDetach can change it via an autocmd.
    local attached = vim.api.nvim_get_option_value('autocomplete', {})
    stop_completion_stub(client_id)
    local detached = vim.api.nvim_get_option_value('autocomplete', {})
    assert(attached == want, ("%s: 'autocomplete' while attached: %s"):format(filetype, attached))
    assert(detached, ("%s: 'autocomplete' after detach: %s"):format(filetype, detached))
  end
end

-- Accepting through <Tab> has to reach vim.lsp.completion's CompleteDone
-- handler, which is what expands the snippet a plain insert would leave raw.
T['lsp completion accepted with <Tab> expands the snippet'] = function()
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
end

return T
