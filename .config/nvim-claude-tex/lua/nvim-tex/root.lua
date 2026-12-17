-- Finding the main file of a LaTeX project, and per-project state.
--
-- The main file of a buffer is, in order:
--   1. a `%! TEX root = path` (or `% !TeX root = path`) magic comment in the
--      first 10 lines;
--   2. the file itself, if it contains \documentclass (or \begin{document});
--   3. a file in this or up to 3 parent directories that has \documentclass
--      and \input / \include / \subfile / \import's this one, directly or
--      through other files;
--   4. the file itself.
local M = {}

local uv = vim.uv

---@class nvim-tex.Project
---@field main string      absolute path of the main .tex file
---@field dir string       its directory
---@field name string      main file name without extension
---@field compiler? table  nvim-tex.compiler state
---@field viewer? table    nvim-tex.view state

---@type table<string, nvim-tex.Project>
M.projects = {}

local function read(path)
  local buf = vim.fn.bufnr(path)
  if buf > 0 and vim.api.nvim_buf_is_loaded(buf) then
    return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
  end
  local fd = io.open(path, "r")
  if not fd then
    return nil
  end
  local s = fd:read "*a"
  fd:close()
  return s
end
M.read = read

local function abs(path, base)
  path = vim.fs.normalize(path)
  if not path:match "^/" then
    path = vim.fs.joinpath(base, path)
  end
  return vim.fs.normalize(vim.fn.fnamemodify(path, ":p"))
end

--- Resolve a TeX include path (adds .tex when needed).
function M.resolve_tex(path, base)
  local p = abs(path, base)
  if uv.fs_stat(p) and vim.fn.isdirectory(p) == 0 then
    return p
  end
  if not p:match "%.tex$" and uv.fs_stat(p .. ".tex") then
    return p .. ".tex"
  end
  if uv.fs_stat(p) then
    return p
  end
  return p:match "%.tex$" and p or p .. ".tex"
end

local function magic_root(lines, dir)
  for i = 1, math.min(#lines, 10) do
    local r = lines[i]:match "^%s*%%%s*!%s*[Tt][Ee][Xx]%s+root%s*=%s*(.-)%s*$"
    if r and r ~= "" then
      return abs(r, dir)
    end
  end
end

local function is_main(src)
  -- Ignore commented-out lines.
  for line in src:gmatch "[^\n]*" do
    if not line:match "^%s*%%" and (line:match "\\documentclass" or line:match "\\begin%s*{document}") then
      return true
    end
  end
  return false
end

--- Paths a file includes, as written (regex: it runs on unloaded files too).
local function includes(src, dir)
  local out = {}
  for line in src:gmatch "[^\n]*" do
    local code = line:gsub("([^\\])%%.*$", "%1"):gsub("^%%.*$", "")
    for cmd, arg in code:gmatch "\\(%a+)%s*{([^}]*)}" do
      if cmd == "input" or cmd == "include" or cmd == "subfile" or cmd == "subfileinclude" then
        out[#out + 1] = M.resolve_tex(arg, dir)
      end
    end
    for cmd, d, f in code:gmatch "\\(%a*import%a*)%s*{([^}]*)}%s*{([^}]*)}" do
      if cmd:match "import" then
        out[#out + 1] = M.resolve_tex(vim.fs.joinpath(d, f), dir)
      end
    end
  end
  return out
end
M.includes = includes

--- Does `main` include `target`, directly or transitively?
local function reaches(main, target, seen, depth, base)
  base = base or vim.fs.dirname(main)
  if depth > 8 or seen[main] then
    return false
  end
  seen[main] = true
  local src = read(main)
  if not src then
    return false
  end
  for _, inc in ipairs(includes(src, base)) do
    if inc == target or reaches(inc, target, seen, depth + 1, base) then
      return true
    end
  end
  return false
end

local function search_parents(file)
  local dir = vim.fs.dirname(file)
  for _ = 0, 3 do
    for name, kind in vim.fs.dir(dir) do
      if kind == "file" and name:match "%.tex$" then
        local cand = vim.fs.joinpath(dir, name)
        if cand ~= file then
          local src = read(cand)
          if src and is_main(src) and reaches(cand, file, {}, 0) then
            return cand
          end
        end
      end
    end
    local parent = vim.fs.dirname(dir)
    if parent == dir then
      break
    end
    dir = parent
  end
end

--- Main file for buffer `buf` (cached in b:nvimtex_main).
---@param buf? integer
---@param force? boolean  ignore the cache
---@return string
function M.main(buf, force)
  buf = buf or vim.api.nvim_get_current_buf()
  if not force and vim.b[buf].nvimtex_main then
    return vim.b[buf].nvimtex_main
  end
  local file = vim.api.nvim_buf_get_name(buf)
  file = file ~= "" and vim.fs.normalize(vim.fn.fnamemodify(file, ":p")) or vim.fn.getcwd() .. "/texput.tex"
  local dir = vim.fs.dirname(file)
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local main = magic_root(lines, dir)
    or (is_main(table.concat(lines, "\n")) and file)
    or search_parents(file)
    or file
  vim.b[buf].nvimtex_main = main
  return main
end

--- Project state for a buffer's main file.
---@param buf? integer
---@return nvim-tex.Project
function M.project(buf)
  local main = M.main(buf)
  local p = M.projects[main]
  if not p then
    p = {
      main = main,
      dir = vim.fs.dirname(main),
      name = vim.fn.fnamemodify(main, ":t:r"),
    }
    M.projects[main] = p
  end
  return p
end

--- Output directory of a project (absolute).
function M.out_dir(p)
  local cfg = require("nvim-tex.config").compiler
  local o = cfg.out_dir or vim.env.VIMTEX_OUTPUT_DIRECTORY
  if o and o ~= "" then
    return abs(o, p.dir)
  end
  return p.dir
end

--- Absolute path of the project's PDF.
function M.pdf(p)
  return vim.fs.joinpath(M.out_dir(p), p.name .. ".pdf")
end

--- Absolute path of the project's .log.
function M.log(p)
  local cfg = require("nvim-tex.config").compiler
  local dir = cfg.aux_dir and abs(cfg.aux_dir, p.dir) or M.out_dir(p)
  return vim.fs.joinpath(dir, p.name .. ".log")
end

--- All .tex files of the project, main first, in include order.
---@return string[]
function M.files(p)
  local out, seen = {}, {}
  local function visit(f, depth)
    if seen[f] or depth > 10 then
      return
    end
    seen[f] = true
    out[#out + 1] = f
    local src = read(f)
    if src then
      -- \input paths are relative to the main file's directory (where
      -- LaTeX runs); fall back to the including file's directory.
      local here = includes(src, vim.fs.dirname(f))
      for i, inc in ipairs(includes(src, p.dir)) do
        visit((uv.fs_stat(inc) or not uv.fs_stat(here[i])) and inc or here[i], depth + 1)
      end
    end
  end
  visit(p.main, 0)
  return out
end

return M
