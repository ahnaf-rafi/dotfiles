-- nvim-tex: a Lua + tree-sitter take on vimtex.
--
--   require("nvim-tex").setup { ... }   -- options: lua/nvim-tex/config.lua
--
-- Modules
--   root      main-file detection (%! TEX root, \documentclass, includes)
--   compiler  latexmk, single shot and continuous; quickfix from the .log
--   view      Zathura with SyncTeX over D-Bus (Wayland friendly)
--   textobj   ie/ae ic/ac i$/a$ id/ad iP/aP im/am
--   motion    ]] [[ ][ [] ]m [m ]M [M ]n [n ]N [N ]/ [/ %
--   pairs     delimiter pairs for % and the matching-pair highlight
--   edit      cse dse tse csc dsc tsc cs$ ds$ ts$ csd dsd tsd tsf, i_]]
--   toc       fzf-lua table of contents
--   complete  omnifunc: \ref, \cite, environments, packages, files
--   indent    indentexpr        format  formatexpr (gq/gw)
--   doc       texdoc            health  :checkhealth nvim-tex
--
-- User events (autocmd User <pattern>): NvimTexCompileStarted,
-- NvimTexCompiling, NvimTexCompileSuccess, NvimTexCompileFailed,
-- NvimTexCompileStopped, NvimTexInverseSearch.
local config = require "nvim-tex.config"

local M = {}

local function lazy(mod, fn, ...)
  local args = { ... }
  return function()
    return require("nvim-tex." .. mod)[fn](unpack(args))
  end
end

---@class nvim-tex.Map
---@field [1] string|string[]  modes
---@field [2] string           lhs (after prefix substitution)
---@field [3] function|string  rhs
---@field [4] string           desc
---@field expr? boolean
---@field plug string          <Plug>(nvim-tex-<plug>)

--- The default mappings (vimtex's layout). `P` is the prefix.
local function default_maps(P)
  local nxo = { "n", "x", "o" }
  local xo = { "x", "o" }
  return {
    -- Compiler, viewer, TOC (<localleader>l*)
    { "n", P .. "ll", lazy("compiler", "toggle"), "Compile (continuous, toggle)", plug = "compile" },
    { "n", P .. "lL", lazy("compiler", "compile_ss"), "Compile once", plug = "compile-ss" },
    { "n", P .. "lk", lazy("compiler", "stop"), "Stop compiler", plug = "stop" },
    { "n", P .. "lK", lazy("compiler", "stop_all"), "Stop all compilers", plug = "stop-all" },
    { "n", P .. "le", lazy("compiler", "errors"), "Errors/warnings (quickfix)", plug = "errors" },
    { "n", P .. "lo", lazy("compiler", "output"), "Compiler output", plug = "compile-output" },
    { "n", P .. "lg", lazy("compiler", "status"), "Compiler status", plug = "status" },
    { "n", P .. "lc", lazy("compiler", "clean", false), "Clean auxiliary files", plug = "clean" },
    { "n", P .. "lC", lazy("compiler", "clean", true), "Clean all output", plug = "clean-full" },
    { "n", P .. "lv", lazy("view", "view"), "View PDF / forward search", plug = "view" },
    { "n", P .. "lt", lazy("toc", "open"), "Table of contents", plug = "toc" },
    { "n", P .. "li", M.info, "Project info", plug = "info" },
    { "n", P .. "lx", M.reload, "Re-detect main file", plug = "reload" },

    -- Text objects
    { xo, "ie", lazy("textobj", "env", true), "Inner environment", plug = "ie" },
    { xo, "ae", lazy("textobj", "env", false), "Around environment", plug = "ae" },
    { xo, "ic", lazy("textobj", "command", true), "Inner command", plug = "ic" },
    { xo, "ac", lazy("textobj", "command", false), "Around command", plug = "ac" },
    { xo, "i$", lazy("textobj", "math", true), "Inner math", plug = "i$" },
    { xo, "a$", lazy("textobj", "math", false), "Around math", plug = "a$" },
    { xo, "id", lazy("textobj", "delim", true), "Inner delimiter", plug = "id" },
    { xo, "ad", lazy("textobj", "delim", false), "Around delimiter", plug = "ad" },
    { xo, "iP", lazy("textobj", "section", true), "Inner section", plug = "iP" },
    { xo, "aP", lazy("textobj", "section", false), "Around section", plug = "aP" },
    { xo, "im", lazy("textobj", "item", true), "Inner item", plug = "im" },
    { xo, "am", lazy("textobj", "item", false), "Around item", plug = "am" },

    -- Motions
    { nxo, "]]", lazy("motion", "jump", "section_start", true), "Next section", plug = "]]" },
    { nxo, "[[", lazy("motion", "jump", "section_start", false), "Previous section", plug = "[[" },
    { nxo, "][", lazy("motion", "jump", "section_end", true), "Next section end", plug = "][" },
    { nxo, "[]", lazy("motion", "jump", "section_end", false), "Previous section end", plug = "[]" },
    { nxo, "]m", lazy("motion", "jump", "env_start", true), "Next \\begin", plug = "]m" },
    { nxo, "[m", lazy("motion", "jump", "env_start", false), "Previous \\begin", plug = "[m" },
    { nxo, "]M", lazy("motion", "jump", "env_end", true), "Next \\end", plug = "]M" },
    { nxo, "[M", lazy("motion", "jump", "env_end", false), "Previous \\end", plug = "[M" },
    { nxo, "]n", lazy("motion", "jump", "math_start", true), "Next math", plug = "]n" },
    { nxo, "[n", lazy("motion", "jump", "math_start", false), "Previous math", plug = "[n" },
    { nxo, "]N", lazy("motion", "jump", "math_end", true), "Next math end", plug = "]N" },
    { nxo, "[N", lazy("motion", "jump", "math_end", false), "Previous math end", plug = "[N" },
    { nxo, "]/", lazy("motion", "jump", "comment", true), "Next comment", plug = "]/" },
    { nxo, "[/", lazy("motion", "jump", "comment", false), "Previous comment", plug = "[/" },
    { nxo, "%", lazy("motion", "percent"), "Matching \\begin/\\end, delimiter", plug = "%" },

    -- Surround-style edits
    { "n", "cse", lazy("edit", "change_env"), "Change environment", plug = "cse" },
    { "n", "dse", lazy("edit", "delete_env"), "Delete environment", plug = "dse" },
    { "n", "tse", lazy("edit", "toggle_env_star"), "Toggle environment star", plug = "tse" },
    { "n", "csc", lazy("edit", "change_command"), "Change command", plug = "csc" },
    { "n", "dsc", lazy("edit", "delete_command"), "Delete command", plug = "dsc" },
    { "n", "tsc", lazy("edit", "toggle_command_star"), "Toggle command star", plug = "tsc" },
    { "n", "cs$", lazy("edit", "change_math"), "Change math", plug = "cs$" },
    { "n", "ds$", lazy("edit", "delete_math"), "Delete math", plug = "ds$" },
    { "n", "ts$", lazy("edit", "toggle_math"), "Toggle inline/display math", plug = "ts$" },
    { "n", "csd", lazy("edit", "change_delim"), "Change delimiter", plug = "csd" },
    { "n", "dsd", lazy("edit", "delete_delim"), "Delete delimiter", plug = "dsd" },
    { "n", "tsd", lazy("edit", "toggle_delim"), "Toggle \\left/\\right", plug = "tsd" },
    { "n", "tsf", lazy("edit", "toggle_frac"), "Toggle \\frac", plug = "tsf" },
    { "i", "]]", lazy("edit", "close_env"), "Close environment", expr = true, plug = "delim-close" },

    -- Docs (vimtex has it on K; K stays LSP hover here)
    { "n", P .. "K", lazy("doc", "open"), "texdoc", plug = "doc" },
  }
end

local function disabled(mode, lhs)
  local list = config.mappings_disable[mode]
  return list and vim.list_contains(list, lhs)
end

local function map_buffer(buf)
  local P = config.mappings_prefix
  for _, m in ipairs(default_maps(P)) do
    local modes = type(m[1]) == "table" and m[1] or { m[1] }
    local opts = { buffer = buf, desc = "TeX: " .. m[4], expr = m.expr, silent = true }
    -- <Plug> mappings are always there, for your own keys.
    vim.keymap.set(modes, "<Plug>(nvim-tex-" .. m.plug .. ")", m[3], opts)
    if config.mappings then
      for _, mode in ipairs(modes) do
        if not disabled(mode, m[2]) then
          vim.keymap.set(mode, m[2], m[3], opts)
        end
      end
    end
  end
end

local function commands(buf)
  local cmd = function(name, fn, opts)
    vim.api.nvim_buf_create_user_command(buf, name, fn, opts or {})
  end
  cmd("NvimTexCompile", lazy("compiler", "toggle"), { desc = "Toggle continuous compilation" })
  cmd("NvimTexCompileSS", lazy("compiler", "compile_ss"), { desc = "Compile once" })
  cmd("NvimTexStop", lazy("compiler", "stop"))
  cmd("NvimTexStopAll", lazy("compiler", "stop_all"))
  cmd("NvimTexClean", function(o)
    require("nvim-tex.compiler").clean(o.bang)
  end, { bang = true, desc = "latexmk -c (-C with !)" })
  cmd("NvimTexErrors", lazy("compiler", "errors"))
  cmd("NvimTexOutput", lazy("compiler", "output"))
  cmd("NvimTexStatus", lazy("compiler", "status"))
  cmd("NvimTexView", lazy("view", "view"))
  cmd("NvimTexToc", lazy("toc", "open"))
  cmd("NvimTexInfo", M.info)
  cmd("NvimTexReload", M.reload)
  cmd("NvimTexDoc", function(o)
    require("nvim-tex.doc").open(o.args)
  end, { nargs = "?" })
end

function M.info()
  local root = require "nvim-tex.root"
  local p = root.project()
  local view = require "nvim-tex.view"
  local lines = {
    "main:     " .. p.main,
    "pdf:      " .. root.pdf(p),
    "log:      " .. root.log(p),
    "files:    " .. #root.files(p),
    "compiler: " .. (require("nvim-tex.compiler").is_running() and "running" or "idle"),
    "zathura:  " .. (view.is_open(p) and ("pid " .. p.viewer.pid) or "closed"),
    "server:   " .. vim.v.servername,
  }
  require("nvim-tex.util").notify("\n" .. table.concat(lines, "\n"))
end

function M.reload()
  local root = require "nvim-tex.root"
  local main = root.main(0, true)
  require("nvim-tex.util").notify("main file " .. vim.fn.fnamemodify(main, ":~:."))
end

--- Set up a TeX buffer.
function M.attach(buf)
  buf = (buf == nil or buf == 0) and vim.api.nvim_get_current_buf() or buf
  if vim.b[buf].nvimtex_attached then
    return
  end
  vim.b[buf].nvimtex_attached = true
  vim.b[buf].nvimtex = true

  if config.indent.enabled then
    require("nvim-tex.indent").setup_buffer(buf)
  end
  if config.format.enabled then
    vim.bo[buf].formatexpr = "v:lua.require'nvim-tex.format'.formatexpr()"
  end
  if config.complete.enabled then
    vim.bo[buf].omnifunc = "v:lua.require'nvim-tex.complete'.omnifunc"
  end
  if config.matchparen.enabled then
    require("nvim-tex.pairs").attach(buf)
  end
  map_buffer(buf)
  commands(buf)
end

function M.setup(opts)
  config.set(opts)
  local group = vim.api.nvim_create_augroup("nvim-tex", {})
  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = "tex",
    desc = "nvim-tex: set up TeX buffer",
    callback = function(ev)
      M.attach(ev.buf)
    end,
  })
  -- Re-assert our options after the runtime's indent/tex.vim and friends
  -- (FileType autocmds from :filetype indent on may run after ours).
  vim.api.nvim_create_autocmd("BufWinEnter", {
    group = group,
    callback = function(ev)
      if vim.bo[ev.buf].filetype == "tex" and vim.b[ev.buf].nvimtex_attached then
        if config.indent.enabled and not vim.bo[ev.buf].indentexpr:find "nvim%-tex" then
          require("nvim-tex.indent").setup_buffer(ev.buf)
        end
        if config.format.enabled and vim.bo[ev.buf].formatexpr == "" then
          vim.bo[ev.buf].formatexpr = "v:lua.require'nvim-tex.format'.formatexpr()"
        end
      end
    end,
  })
  vim.api.nvim_create_autocmd("VimLeavePre", {
    group = group,
    desc = "nvim-tex: stop continuous compilers",
    callback = function()
      require("nvim-tex.compiler").stop_all()
    end,
  })
  -- Buffers that were opened before setup().
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].filetype == "tex" then
      M.attach(buf)
    end
  end
end

return M
