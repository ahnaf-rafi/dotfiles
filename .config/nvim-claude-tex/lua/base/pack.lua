-- A thin collector around vim.pack.
--
-- Files in plugin/ call `Pack.add(specs, config)` to *register* plugins (and
-- an optional config function). Nothing is installed or loaded at that point.
-- after/plugin/pack.lua then calls `Pack.load()`, which:
--
--   1. runs a single vim.pack.add() over every registered spec, with
--      `confirm = false`, so a fresh install never asks y/n per plugin;
--   2. runs the registered config functions in registration order (i.e. the
--      alphabetical order of the files in plugin/).
--
-- Because registration only happens when a plugin/ file is sourced, moving a
-- file out of plugin/ removes that plugin (and its config) from startup. The
-- plugin stays on disk until you run :PackClean.
--
-- Commands:
--   :PackUpdate [name ...]  Fetch updates, review them in a buffer, :w to apply.
--   :PackStatus             Same review buffer, but offline (no fetching).
--   :PackRestore            Reset every plugin to the revision in the lockfile.
--   :PackClean              Delete plugins on disk that no plugin/ file uses.
--   :PackList               List registered plugins and where they came from.
--
-- vim.pack writes nvim-pack-lock.json in the config directory; commit it to
-- pin the exact revisions on every machine.

local M = {}

---@class base.pack.Entry
---@field spec vim.pack.Spec
---@field from string  file that registered it

---@type base.pack.Entry[]
local entries = {}
---@type { fn: fun(), from: string }[]
local configs = {}
local loaded = false

---@param spec string|vim.pack.Spec
---@return vim.pack.Spec
local function normalize(spec)
  if type(spec) == "string" then
    return { src = spec }
  end
  return spec
end

local function caller()
  local info = debug.getinfo(3, "S")
  local src = info and info.source or "?"
  return (src:gsub("^@", ""):gsub("^" .. vim.pesc(vim.fn.stdpath "config") .. "/", ""))
end

--- Register one or more plugins, plus an optional config function that runs
--- after all plugins are on the runtimepath.
---
--- After startup (e.g. when you `:source` a plugin file by hand) the plugins
--- are added and configured immediately instead.
---@param specs string|vim.pack.Spec|(string|vim.pack.Spec)[]
---@param config? fun()
function M.add(specs, config)
  if type(specs) == "string" or (type(specs) == "table" and specs.src) then
    specs = { specs }
  end
  local from = caller()
  local list = vim.tbl_map(normalize, specs)

  if loaded then
    vim.pack.add(list, { confirm = false })
    if config then
      config()
    end
    return
  end

  for _, spec in ipairs(list) do
    table.insert(entries, { spec = spec, from = from })
  end
  if config then
    table.insert(configs, { fn = config, from = from })
  end
end

--- Install (if needed) and load everything registered so far, then run the
--- config functions. Called once from after/plugin/pack.lua.
function M.load()
  if loaded then
    return
  end
  loaded = true

  -- De-duplicate by src: several files may share a dependency (plenary, ...).
  local specs, seen = {}, {}
  for _, e in ipairs(entries) do
    local prev = seen[e.spec.src]
    if not prev then
      seen[e.spec.src] = e
      table.insert(specs, e.spec)
    elseif not vim.deep_equal(prev.spec, e.spec) then
      vim.notify(
        ("pack: %s registered differently in %s and %s; using the first"):format(
          e.spec.src,
          prev.from,
          e.from
        ),
        vim.log.levels.WARN
      )
    end
  end

  -- load = true: we're past init.lua, so :packadd (not :packadd!) is needed
  -- for the plugins' own plugin/ and ftdetect/ files to be sourced.
  vim.pack.add(specs, { load = true, confirm = false })

  -- :packadd sources a plugin's plugin/ files but not its after/plugin/ ones.
  -- vim.pack expects Neovim to pick those up later in startup, but we are
  -- already inside the after/plugin phase, so source them here.
  for _, p in ipairs(vim.pack.get(nil, { info = false })) do
    if p.active then
      for _, f in ipairs(vim.fn.glob(p.path .. "/after/plugin/**/*.{vim,lua}", false, true)) do
        vim.cmd.source { f, magic = { file = false } }
      end
    end
  end

  for _, c in ipairs(configs) do
    local ok, err = pcall(c.fn)
    if not ok then
      vim.notify(
        ("pack: config in %s failed:\n%s"):format(c.from, err),
        vim.log.levels.ERROR
      )
    end
  end
end

--- Names of plugins that vim.pack manages on disk but no plugin/ file added.
---@return string[]
function M.unused()
  local names = {}
  for _, p in ipairs(vim.pack.get(nil, { info = false })) do
    if not p.active then
      table.insert(names, p.spec.name)
    end
  end
  table.sort(names)
  return names
end

-- Commands ------------------------------------------------------------------

local function complete_names(arglead)
  local names = vim.tbl_map(function(p)
    return p.spec.name
  end, vim.pack.get(nil, { info = false }))
  return vim.tbl_filter(function(n)
    return vim.startswith(n, arglead)
  end, names)
end

vim.api.nvim_create_user_command("PackUpdate", function(o)
  vim.pack.update(#o.fargs > 0 and o.fargs or nil)
end, { nargs = "*", complete = complete_names, desc = "Update plugins" })

vim.api.nvim_create_user_command("PackStatus", function()
  vim.pack.update(nil, { offline = true })
end, { desc = "Show plugin state without fetching" })

vim.api.nvim_create_user_command("PackRestore", function()
  vim.pack.update(nil, { target = "lockfile" })
end, { desc = "Reset plugins to the lockfile revisions" })

vim.api.nvim_create_user_command("PackClean", function(o)
  local unused = M.unused()
  if #unused == 0 then
    vim.notify "pack: nothing to clean"
    return
  end
  local msg = "Delete these unused plugins from disk?\n\n  "
    .. table.concat(unused, "\n  ")
  if o.bang or vim.fn.confirm(msg, "&Yes\n&No", 2) == 1 then
    vim.pack.del(unused)
  end
end, { bang = true, desc = "Delete plugins no plugin/ file registers" })

vim.api.nvim_create_user_command("PackList", function()
  local lines = {}
  for _, e in ipairs(entries) do
    table.insert(lines, ("%-45s %s"):format(e.spec.src, e.from))
  end
  vim.notify(table.concat(lines, "\n"))
end, { desc = "List registered plugins" })

return M
