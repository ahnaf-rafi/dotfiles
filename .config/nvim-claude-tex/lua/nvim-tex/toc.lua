-- Table of contents, collected with tree-sitter from the main file and every
-- file it \input's / \include's, shown with fzf-lua (falls back to the
-- location list when fzf-lua isn't installed).
local ts = require "nvim-tex.ts"
local root = require "nvim-tex.root"
local config = require "nvim-tex.config"

local M = {}

local include_types = {
  latex_include = "path",
  import_include = "file",
}

---@class nvim-tex.TocEntry
---@field file string
---@field lnum integer   1-based
---@field col integer    0-based
---@field level integer  0 part ... 6 subparagraph, 7 label
---@field number string
---@field title string

local function clean(s)
  s = s:gsub("^{", ""):gsub("}$", "")
  return vim.trim(s:gsub("%s+", " "))
end

--- Collect raw entries in document order.
---@param p nvim-tex.Project
---@return nvim-tex.TocEntry[]
function M.collect(p)
  local entries = {}
  local seen = {}

  local function visit(file, depth)
    if seen[file] or depth > 10 then
      return
    end
    seen[file] = true
    local src = root.read(file)
    if not src then
      return
    end
    local tree = ts.string_root(src)
    if not tree then
      ts.warn_missing()
      return
    end
    ts.walk(tree, function(n)
      local t = n:type()
      local level = ts.section_types[t]
      if level then
        local r, c = n:range()
        local cmd = ts.text(n:child(0), src)
        local title = ts.field(n, "text")
        entries[#entries + 1] = {
          file = file,
          lnum = r + 1,
          col = c,
          level = level,
          starred = cmd:sub(-1) == "*" or cmd:match "^\\add" ~= nil,
          title = title and clean(ts.text(title, src)) or "",
        }
      elseif t == "generic_command" and ts.text(ts.field(n, "command"), src) == "\\appendix" then
        entries[#entries + 1] = { appendix = true, file = file, lnum = select(1, n:range()) + 1, col = 0 }
      elseif t == "label_definition" and config.toc.show_labels then
        local r, c = n:range()
        local name = ts.field(n, "name")
        entries[#entries + 1] = {
          file = file,
          lnum = r + 1,
          col = c,
          level = 7,
          label = true,
          title = name and clean(ts.text(name, src)) or "",
        }
      elseif include_types[t] then
        local field = ts.field(n, include_types[t])
        if field then
          local path = clean(ts.text(field, src))
          if t == "import_include" then
            local dir = ts.field(n, "directory")
            path = vim.fs.joinpath(dir and clean(ts.text(dir, src)) or "", path)
          end
          local inc = root.resolve_tex(path, p.dir)
          if not vim.uv.fs_stat(inc) then
            inc = root.resolve_tex(path, vim.fs.dirname(file))
          end
          visit(inc, depth + 1)
        end
        return false
      end
    end)
  end

  visit(p.main, 0)
  return M.number(entries)
end

local function alpha(n)
  local s = ""
  while n > 0 do
    local r = (n - 1) % 26
    s = string.char(65 + r) .. s
    n = math.floor((n - 1) / 26)
  end
  return s
end

local function roman(n)
  local vals = { { 1000, "M" }, { 900, "CM" }, { 500, "D" }, { 400, "CD" }, { 100, "C" }, { 90, "XC" }, { 50, "L" }, { 40, "XL" }, { 10, "X" }, { 9, "IX" }, { 5, "V" }, { 4, "IV" }, { 1, "I" } }
  local s = ""
  for _, v in ipairs(vals) do
    while n >= v[1] do
      s = s .. v[2]
      n = n - v[1]
    end
  end
  return s
end

--- Number the entries like LaTeX would (approximately).
function M.number(entries)
  -- Top numbered level: chapter when there are chapters, else section.
  local top = 2
  for _, e in ipairs(entries) do
    if e.level == 1 then
      top = 1
      break
    end
  end
  local counters = { [0] = 0, 0, 0, 0, 0, 0, 0 }
  local appendix = false
  local out = {}
  for _, e in ipairs(entries) do
    if e.appendix then
      appendix = true
      counters[top] = 0
    elseif e.label then
      e.number = ""
      out[#out + 1] = e
    else
      local lvl = e.level
      if not e.starred then
        counters[lvl] = counters[lvl] + 1
        for l = lvl + 1, 6 do
          counters[l] = 0
        end
      end
      if e.starred or lvl > 4 then
        e.number = ""
      elseif lvl == 0 then
        e.number = roman(counters[0])
      else
        local parts = {}
        for l = top, lvl do
          local v = counters[l]
          if l == top and appendix then
            parts[#parts + 1] = alpha(v)
          else
            parts[#parts + 1] = tostring(v)
          end
        end
        e.number = lvl >= top and table.concat(parts, ".") or ""
      end
      out[#out + 1] = e
    end
  end
  return out
end

local function filter_depth(entries)
  local depth = config.toc.depth
  return vim.tbl_filter(function(e)
    return e.label or e.level <= depth
  end, entries)
end

--- Index (1-based) of the entry the cursor is in.
local function current_index(entries)
  local file = vim.fs.normalize(vim.fn.expand "%:p")
  local lnum = vim.fn.line "."
  local idx = 1
  for i, e in ipairs(entries) do
    if e.file == file and e.lnum <= lnum then
      idx = i
    end
  end
  return idx
end

local function jump(file, lnum, col)
  if vim.fs.normalize(vim.fn.expand "%:p") ~= file then
    vim.cmd.edit(vim.fn.fnameescape(file))
  end
  vim.cmd "normal! m'"
  vim.api.nvim_win_set_cursor(0, { lnum, col })
  vim.cmd "normal! zvzt"
end

function M.open()
  local p = root.project()
  local entries = filter_depth(M.collect(p))
  if #entries == 0 then
    return require("nvim-tex.util").notify "no sections found"
  end
  local ok, fzf = pcall(require, "fzf-lua")
  if not ok then
    return M.loclist(entries)
  end
  local ansi = fzf.utils.ansi_codes
  local min = math.huge
  for _, e in ipairs(entries) do
    if not e.label then
      min = math.min(min, e.level)
    end
  end
  local lines = {}
  local last = min
  for _, e in ipairs(entries) do
    if not e.label then
      last = e.level
    end
    local indent = string.rep("  ", (e.label and last + 1 or e.level) - min)
    local label
    if e.label then
      label = indent .. ansi.magenta("label: " .. e.title)
    else
      label = indent .. (e.number ~= "" and ansi.blue(e.number) .. " " or "") .. e.title
    end
    lines[#lines + 1] = ("%s:%d:%d:%s"):format(e.file, e.lnum, e.col + 1, label)
  end
  local opts = vim.tbl_deep_extend("force", {
    prompt = "TOC> ",
    previewer = "builtin",
    winopts = { title = " " .. vim.fs.basename(p.main) .. " " },
    fzf_opts = {
      ["--delimiter"] = ":",
      ["--with-nth"] = "4..",
      ["--no-sort"] = true,
      ["--tiebreak"] = "index",
    },
    keymap = { fzf = { load = ("pos(%d)"):format(current_index(entries)) } },
    actions = {
      ["default"] = function(selected)
        local s = selected and selected[1]
        if not s then
          return
        end
        local file, lnum, col = s:match "^(.-):(%d+):(%d+):"
        if file then
          jump(file, tonumber(lnum), tonumber(col) - 1)
        end
      end,
    },
  }, config.toc.fzf_opts or {})
  fzf.fzf_exec(lines, opts)
end

function M.loclist(entries)
  local items = {}
  for _, e in ipairs(entries) do
    items[#items + 1] = {
      filename = e.file,
      lnum = e.lnum,
      col = e.col + 1,
      text = string.rep("  ", e.level) .. (e.number ~= "" and e.number .. " " or "") .. e.title,
    }
  end
  vim.fn.setloclist(0, {}, " ", { title = "TOC", items = items })
  vim.cmd "lopen"
end

return M
