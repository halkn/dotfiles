-- Loaded in this order, each from lua/plugins/<name>.lua.
local names = {
  'kanagawa',
  'web-devicons',
  'treesitter',
  'dial',
  'gitsigns',
  'atlas',
  'kago',
}

---@class config.pack.Spec
---@field src string GitHub owner/repo
---@field config fun()?
---@field on_changed fun()? runs after the plugin is installed or updated

---@type config.pack.Spec[]
local specs = vim.tbl_map(function(name)
  return require('plugins.' .. name)
end, names)

local on_pack_changed = function(ev)
  if ev.data.kind ~= 'install' and ev.data.kind ~= 'update' then
    return
  end
  for _, spec in ipairs(specs) do
    if spec.on_changed and vim.fs.basename(spec.src) == ev.data.spec.name then
      if not ev.data.active then
        vim.cmd.packadd(ev.data.spec.name)
      end
      spec.on_changed()
    end
  end
end

local add_plugins = function()
  vim.pack.add(vim.tbl_map(function(spec)
    return { src = 'https://github.com/' .. spec.src }
  end, specs))
end

local configure_plugins = function()
  -- A failing config may have already swapped vim.notify for its own half-initialized one.
  local notify = vim.notify
  ---@type string[]
  local failures = {}
  for _, spec in ipairs(specs) do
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

return { config_failures = config_failures }
