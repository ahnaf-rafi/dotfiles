-- Surround-style edits (vimtex's cs*/ds*/ts* family) and closing the current
-- environment from insert mode.
--
--   cse dse tse   change / delete / toggle-star the surrounding environment
--   csc dsc tsc   change / delete / toggle-star the surrounding command
--   cs$ ds$ ts$   change / delete / toggle inline<->display the surrounding math
--   csd dsd tsd   change / delete / toggle \left..\right the surrounding delimiter
--   tsf           toggle \frac{a}{b} <-> a/b
--   ]] (insert)   close the innermost open environment or math
local ts = require "nvim-tex.ts"
local textobj = require "nvim-tex.textobj"

local M = {}

local api = vim.api

local function notify(msg, level)
  require("nvim-tex.util").notify(msg, level)
end

--- Apply replacements { sr, sc, er, ec, text } last-to-first.
local function apply(edits)
  table.sort(edits, function(a, b)
    return a[1] > b[1] or (a[1] == b[1] and a[2] > b[2])
  end)
  for _, e in ipairs(edits) do
    local lines = type(e[5]) == "table" and e[5] or vim.split(e[5], "\n", { plain = true })
    api.nvim_buf_set_text(0, e[1], e[2], e[3], e[4], lines)
  end
end

local function line(row)
  return api.nvim_buf_get_lines(0, row, row + 1, false)[1] or ""
end

local function node_edit(node, text)
  local sr, sc, er, ec = node:range()
  return { sr, sc, er, ec, text }
end

--- Range to delete for `node`: the whole line when it's alone on it.
local function delete_edit(node)
  local sr, sc, er, ec = node:range()
  if line(sr):sub(1, sc):match "^%s*$" and line(er):sub(ec + 1):match "^%s*$" then
    return { sr, 0, er + 1, 0, "" }, true
  end
  return { sr, sc, er, ec, "" }, false
end

local function input(prompt, default, cb)
  vim.ui.input({ prompt = prompt, default = default }, function(s)
    if s and s ~= "" then
      cb(s)
    end
  end)
end

local function nearest(pred)
  return ts.ancestor(ts.cursor_node(), pred)
end

local function env_name_node(env, which)
  local n = ts.field(env, which)
  n = n and ts.field(n, "name")
  return n and ts.field(n, "text")
end

-- Environments ------------------------------------------------------------------

local function is_math(n)
  return ts.math_types[n:type()] ~= nil
end

local function env_or_display(n)
  return ts.is_env(n) or n:type() == "displayed_equation"
end

--- Rewrite the delimiters of an environment / display math node.
---@param node TSNode
---@param name string  environment name, or "\[" / "\(" / "$"
local function set_env(node, name)
  local open, close
  if name == "\\[" or name == "[" then
    open, close = "\\[", "\\]"
  elseif name == "\\(" or name == "(" then
    open, close = "\\(", "\\)"
  elseif name == "$" then
    open, close = "$", "$"
  end
  local first, last
  if ts.is_env(node) then
    first, last = ts.field(node, "begin"), ts.field(node, "end")
    if not open then
      -- Only the names change; keep options like \begin{x}[opt].
      return apply {
        node_edit(env_name_node(node, "end"), name),
        node_edit(env_name_node(node, "begin"), name),
      }
    end
  else
    first, last = node:child(0), node:child(node:child_count() - 1)
  end
  open = open or ("\\begin{" .. name .. "}")
  close = close or ("\\end{" .. name .. "}")
  apply { node_edit(last, close), node_edit(first, open) }
end

function M.change_env()
  local node = nearest(env_or_display)
  if not node then
    return notify "not inside an environment"
  end
  local cur = ts.is_env(node) and ts.env_name(node) or "\\["
  input("Change environment: ", cur, function(name)
    set_env(node, name)
  end)
end

function M.delete_env()
  local node = nearest(env_or_display)
  if not node then
    return notify "not inside an environment"
  end
  local first, last
  if ts.is_env(node) then
    first, last = ts.field(node, "begin"), ts.field(node, "end")
  else
    first, last = node:child(0), node:child(node:child_count() - 1)
  end
  -- Also remove an optional [..] directly after \begin{..} (part of `begin`).
  local e1 = delete_edit(last)
  local e2 = delete_edit(first)
  apply { e1, e2 }
end

function M.toggle_env_star()
  local node = nearest(ts.is_env)
  if not node then
    return notify "not inside an environment"
  end
  local name = ts.env_name(node)
  local new = name:sub(-1) == "*" and name:sub(1, -2) or name .. "*"
  set_env(node, new)
end

-- Commands --------------------------------------------------------------------

local function command_name_node(node)
  return node:type() == "generic_command" and ts.field(node, "command") or node:child(0)
end

function M.change_command()
  local node = nearest(textobj.is_command)
  if not node then
    return notify "not inside a command"
  end
  local nn = command_name_node(node)
  local cur = ts.text(nn):gsub("^\\", "")
  input("Change command: \\", cur, function(name)
    apply { node_edit(nn, "\\" .. name:gsub("^\\", "")) }
  end)
end

function M.delete_command()
  local node = nearest(textobj.is_command)
  if not node then
    return notify "not inside a command"
  end
  local r, last = textobj.command_extent(node)
  local keep = ""
  if last then
    local sr, sc, er, ec = last:range()
    keep = table.concat(api.nvim_buf_get_text(0, sr, sc + 1, er, ec - 1, {}), "\n")
  end
  apply { { r[1], r[2], r[3], r[4], keep } }
end

function M.toggle_command_star()
  local node = nearest(textobj.is_command)
  if not node then
    return notify "not inside a command"
  end
  local nn = command_name_node(node)
  local text = ts.text(nn)
  local nxt = nn:next_sibling()
  if text:sub(-1) == "*" then
    apply { node_edit(nn, text:sub(1, -2)) }
  elseif nxt and nxt:type() == "*" then
    apply { node_edit(nxt, "") }
  else
    apply { node_edit(nn, text .. "*") }
  end
end

-- Math ------------------------------------------------------------------------

function M.change_math()
  local node = nearest(is_math)
  if not node then
    return notify "not inside math"
  end
  local cur = node:type() == "math_environment" and ts.env_name(node) or ts.text(node:child(0))
  input("Change math (\\(, \\[, $, or an environment): ", cur, function(name)
    set_env(node, name)
  end)
end

function M.delete_math()
  local node = nearest(is_math)
  if not node then
    return notify "not inside math"
  end
  if node:type() == "math_environment" then
    return apply { delete_edit(ts.field(node, "end")), delete_edit(ts.field(node, "begin")) }
  end
  apply {
    node_edit(node:child(node:child_count() - 1), ""),
    node_edit(node:child(0), ""),
  }
end

--- Inline \(..\) / $..$ <-> display \[..\] (environments become inline).
function M.toggle_math()
  local node = nearest(is_math)
  if not node then
    return notify "not inside math"
  end
  if node:type() == "inline_formula" then
    return set_env(node, "\\[")
  end
  -- Display -> inline: the content on one line.
  local first, last
  if node:type() == "math_environment" then
    first, last = ts.field(node, "begin"), ts.field(node, "end")
  else
    first, last = node:child(0), node:child(node:child_count() - 1)
  end
  local _, _, fer, fec = first:range()
  local lsr, lsc = last:range()
  local body = table.concat(api.nvim_buf_get_text(0, fer, fec, lsr, lsc, {}), " ")
  body = vim.trim(body:gsub("%s+", " "))
  local sr, sc, er, ec = node:range()
  apply { { sr, sc, er, ec, "\\(" .. body .. "\\)" } }
end

-- Delimiters ------------------------------------------------------------------

local pairs_ = {
  ["("] = ")",
  ["["] = "]",
  ["\\{"] = "\\}",
  ["{"] = "}",
  ["\\langle"] = "\\rangle",
  ["|"] = "|",
  ["\\|"] = "\\|",
  ["\\lvert"] = "\\rvert",
  ["\\lVert"] = "\\rVert",
  ["\\lfloor"] = "\\rfloor",
  ["\\lceil"] = "\\rceil",
  ["."] = ".",
}

local function delim_parts(d)
  -- Returns the ranges of the opening and closing delimiter text.
  if d.node and d.node:type() == "math_delimiter" then
    local lc, ld = ts.field(d.node, "left_command"), ts.field(d.node, "left_delimiter")
    local rc, rd = ts.field(d.node, "right_command"), ts.field(d.node, "right_delimiter")
    local lsr, lsc = lc:range()
    local _, _, ler, lec = ld:range()
    local rsr, rsc = rc:range()
    local _, _, rer, rec = rd:range()
    return { lsr, lsc, ler, lec }, { rsr, rsc, rer, rec }, lc, ld, rc, rd
  end
  local o, i = d.outer, d.inner
  return { o[1], o[2], i[1], i[2] }, { i[3], i[4], o[3], o[4] }
end

local function delims()
  return textobj.delimiters()
end

function M.delete_delim()
  local d = delims()[1]
  if not d then
    return notify "not inside a delimiter"
  end
  local open, close = delim_parts(d)
  apply { { close[1], close[2], close[3], close[4], "" }, { open[1], open[2], open[3], open[4], "" } }
end

function M.change_delim()
  local d = delims()[1]
  if not d then
    return notify "not inside a delimiter"
  end
  input("Change delimiter to: ", nil, function(new)
    local close = pairs_[new]
    if not close then
      return notify("unknown delimiter " .. new, vim.log.levels.WARN)
    end
    local o, c, lc, ld, rc, rd = delim_parts(d)
    if lc then
      apply { node_edit(rd, close), node_edit(ld, new) }
    else
      apply { { c[1], c[2], c[3], c[4], close }, { o[1], o[2], o[3], o[4], new } }
    end
  end)
end

--- ( .. ) <-> \left( .. \right), also for mixed pairs like [a, b) and
--- \{ .. \}. Braces of command arguments are not delimiters here.
function M.toggle_delim()
  local d
  for _, cand in ipairs(delims()) do
    if cand.plain or (cand.node and cand.node:type() == "math_delimiter") then
      d = cand
      break
    end
  end
  if not d then
    return notify "not inside a delimiter"
  end
  local _, _, lc, _, rc = delim_parts(d)
  if lc then
    return apply { node_edit(rc, ""), node_edit(lc, "") }
  end
  local o, c = d.outer, d.inner
  local open = table.concat(api.nvim_buf_get_text(0, o[1], o[2], c[1], c[2], {}), "")
  if open == "{" then
    -- {..} is a group, not a delimiter: use \{..\}.
    return apply {
      { c[3], c[4], o[3], o[4], "\\right\\}" },
      { o[1], o[2], c[1], c[2], "\\left\\{" },
    }
  end
  apply {
    { c[3], c[4], c[3], c[4], "\\right" },
    { o[1], o[2], o[1], o[2], "\\left" },
  }
end

-- Fractions -------------------------------------------------------------------

local frac_cmds = { ["\\frac"] = true, ["\\dfrac"] = true, ["\\tfrac"] = true, ["\\cfrac"] = true }

local function needs_parens(s)
  return not (s:match "^[%w%.]+$" or s:match "^\\%a+$" or s:match "^\\%a+%b{}$")
end

local function strip_parens(s)
  local inner = s:match "^%((.*)%)$"
  if inner and not inner:find "[()]" then
    return inner
  end
  return s
end

--- Find the operand ending just before `col` (exclusive) on `s`.
local function operand_before(s, col)
  local i = col
  while i > 0 and s:sub(i, i) == " " do
    i = i - 1
  end
  local stop = i
  local c = s:sub(i, i)
  if c == ")" or c == "}" or c == "]" then
    local open = ({ [")"] = "(", ["}"] = "{", ["]"] = "[" })[c]
    local depth = 0
    while i > 0 do
      local ch = s:sub(i, i)
      if ch == c then
        depth = depth + 1
      elseif ch == open then
        depth = depth - 1
        if depth == 0 then
          break
        end
      end
      i = i - 1
    end
    -- \cmd{...} or \cmd(...)
    local j = i - 1
    while j > 0 and s:sub(j, j):match "%a" do
      j = j - 1
    end
    if j > 0 and s:sub(j, j) == "\\" and j < i - 1 then
      i = j
    end
    return i, stop
  end
  while i > 0 and s:sub(i, i):match "[%w%.\\]" do
    if s:sub(i, i) == "\\" then
      break
    end
    i = i - 1
  end
  if s:sub(i, i) ~= "\\" then
    i = i + 1
  end
  return i, stop
end

local function operand_after(s, col)
  local i = col
  while i <= #s and s:sub(i, i) == " " do
    i = i + 1
  end
  local start = i
  local c = s:sub(i, i)
  if c == "(" or c == "{" or c == "[" then
    local close = ({ ["("] = ")", ["{"] = "}", ["["] = "]" })[c]
    local depth = 0
    while i <= #s do
      local ch = s:sub(i, i)
      if ch == c then
        depth = depth + 1
      elseif ch == close then
        depth = depth - 1
        if depth == 0 then
          break
        end
      end
      i = i + 1
    end
    return start, i
  end
  if c == "\\" then
    i = i + 1
    while i <= #s and s:sub(i, i):match "%a" do
      i = i + 1
    end
    if s:sub(i, i) == "{" then
      local _, e = s:find("%b{}", i)
      return start, e or i - 1
    end
    return start, i - 1
  end
  while i <= #s and s:sub(i, i):match "[%w%.]" do
    i = i + 1
  end
  return start, i - 1
end

function M.toggle_frac()
  local node = nearest(function(n)
    return n:type() == "generic_command" and frac_cmds[ts.text(ts.field(n, "command"))] == true
  end)
  if node then
    local args = node:field "arg"
    if #args < 2 then
      return
    end
    local num = ts.text(args[1]):sub(2, -2)
    local den = ts.text(args[2]):sub(2, -2)
    if needs_parens(num) then
      num = "(" .. num .. ")"
    end
    if needs_parens(den) then
      den = "(" .. den .. ")"
    end
    local sr, sc, _, _ = node:range()
    local _, _, er, ec = args[2]:range()
    return apply { { sr, sc, er, ec, num .. "/" .. den } }
  end
  -- a/b -> \frac{a}{b}: the "/" nearest the cursor on this line.
  local row, col = unpack(api.nvim_win_get_cursor(0))
  local s = line(row - 1)
  local best, bestd
  for i = 1, #s do
    if s:sub(i, i) == "/" then
      local d = math.abs(i - 1 - col)
      if not bestd or d < bestd then
        best, bestd = i, d
      end
    end
  end
  if not best then
    return notify "no fraction here"
  end
  local ns, ne = operand_before(s, best - 1)
  local ds, de = operand_after(s, best + 1)
  if ne < ns or de < ds then
    return notify "no fraction here"
  end
  local num = strip_parens(s:sub(ns, ne))
  local den = strip_parens(s:sub(ds, de))
  apply { { row - 1, ns - 1, row - 1, de, ("\\frac{%s}{%s}"):format(num, den) } }
end

-- Closing environments ----------------------------------------------------------

--- What closes the innermost open environment/math before the cursor
--- (text-based, so it works while the tree has errors).
function M.closing_text()
  local row, col = unpack(api.nvim_win_get_cursor(0))
  local lines = api.nvim_buf_get_lines(0, math.max(0, row - 400), row, false)
  lines[#lines] = lines[#lines]:sub(1, col)
  local stack = {}
  for _, l in ipairs(lines) do
    l = l:gsub("\\%%", "  "):gsub("%%.*$", "")
    local i = 1
    while i <= #l do
      local s, e, kind, name = l:find("\\(%a+)%s*{([^}]*)}", i)
      local ms, me, md = l:find("(\\[%[%]%(%)])", i)
      if ms and (not s or ms < s) then
        if md == "\\[" or md == "\\(" then
          stack[#stack + 1] = md == "\\[" and "\\]" or "\\)"
        elseif stack[#stack] == (md == "\\]" and "\\]" or "\\)") then
          stack[#stack] = nil
        end
        i = me + 1
      elseif s then
        if kind == "begin" then
          stack[#stack + 1] = "\\end{" .. name .. "}"
        elseif kind == "end" and stack[#stack] == "\\end{" .. name .. "}" then
          stack[#stack] = nil
        end
        i = e + 1
      else
        break
      end
    end
  end
  return stack[#stack]
end

--- Insert-mode ]]: insert the closing text, or "]]" when nothing is open.
function M.close_env()
  local close = M.closing_text()
  if not close then
    return "]]"
  end
  local row, col = unpack(api.nvim_win_get_cursor(0))
  local before = line(row - 1):sub(1, col)
  if close:match "^\\end" and before:match "^%s*$" then
    -- On an empty line, \end{} goes at the \begin's indent.
    vim.schedule(function()
      local r = api.nvim_win_get_cursor(0)[1]
      if vim.bo.indentexpr ~= "" then
        vim.cmd(r .. "normal! ==")
        api.nvim_win_set_cursor(0, { r, #line(r - 1) })
      end
    end)
  end
  return close
end

return M
