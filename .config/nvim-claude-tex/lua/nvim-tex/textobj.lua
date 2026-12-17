-- Text objects from the tree-sitter tree:
--   ie/ae  environment       ic/ac  command
--   i$/a$  math              id/ad  delimiter (\left..\right, {}, [], ())
--   iP/aP  section           im/am  \item
-- A count picks an outer match: v2ae selects the environment around the
-- current one.
local ts = require "nvim-tex.ts"

local M = {}

---@class nvim-tex.Range
---@field [1] integer start row (0-based)
---@field [2] integer start col (0-based, inclusive)
---@field [3] integer end row (0-based)
---@field [4] integer end col (0-based, exclusive)

--- Select a 0-based end-exclusive range; linewise when `linewise`.
---@param r nvim-tex.Range
---@param linewise? boolean
function M.select(r, linewise)
  local sr, sc, er, ec = r[1], r[2], r[3], r[4]
  if not linewise then
    -- end-exclusive -> inclusive; an end at column 0 means "end of the
    -- previous line".
    if ec == 0 then
      if er <= sr then
        return
      end
      er = er - 1
      ec = #(vim.api.nvim_buf_get_lines(0, er, er + 1, false)[1] or "")
    end
    ec = ec - 1
    if er < sr or (er == sr and ec < sc) then
      return -- empty
    end
  end
  local mode = vim.fn.mode()
  local want = linewise and "V" or "v"
  if mode:match "^[vV\22]" then
    vim.cmd("normal! " .. vim.api.nvim_replace_termcodes("<esc>", true, false, true))
  end
  vim.api.nvim_win_set_cursor(0, { sr + 1, sc })
  vim.cmd("normal! " .. want)
  vim.api.nvim_win_set_cursor(0, { er + 1, math.max(ec, 0) })
end

local function line_text(row)
  return vim.api.nvim_buf_get_lines(0, row, row + 1, false)[1] or ""
end

--- Inner range between two nodes (after `a`, before `b`). When `a` ends its
--- line and `b` starts its line the result is linewise.
---@return nvim-tex.Range, boolean
local function between(a, b)
  local _, _, aer, aec = a:range()
  local bsr, bsc = b:range()
  local after = line_text(aer):sub(aec + 1)
  local before = line_text(bsr):sub(1, bsc)
  if after:match "^%s*$" and before:match "^%s*$" and bsr > aer + 1 then
    return { aer + 1, 0, bsr - 1, #line_text(bsr - 1) }, true
  end
  return { aer, aec, bsr, bsc }, false
end

--- The `count`-th node (from the inside) that `pred` accepts.
local function nth(pred, count)
  local list = ts.ancestors(ts.cursor_node(), pred)
  return list[math.min(count, #list)]
end

local function count()
  return math.max(vim.v.count1, 1)
end

-- Environments --------------------------------------------------------------

function M.env(inner)
  local node = nth(ts.is_env, count())
  if not node then
    return
  end
  if inner then
    local r, lw = between(ts.field(node, "begin"), ts.field(node, "end"))
    return M.select(r, lw)
  end
  local sr, sc, er, ec = node:range()
  -- A whole-line environment is selected linewise, as in vimtex.
  if line_text(sr):sub(1, sc):match "^%s*$" and line_text(er):sub(ec + 1):match "^%s*$" then
    return M.select({ sr, 0, er, 0 }, true)
  end
  M.select { sr, sc, er, ec }
end

-- Math ------------------------------------------------------------------------

function M.math(inner)
  local node = nth(function(n)
    return ts.math_types[n:type()] ~= nil
  end, count())
  if not node then
    return
  end
  if not inner then
    return M.select { node:range() }
  end
  if node:type() == "math_environment" then
    local r, lw = between(ts.field(node, "begin"), ts.field(node, "end"))
    return M.select(r, lw)
  end
  -- $..$, \(..\), \[..\], $$..$$: first and last children are the delimiters.
  local first, last = node:child(0), node:child(node:child_count() - 1)
  local r, lw = between(first, last)
  -- Trim surrounding blanks inside the delimiters for charwise selections.
  if not lw then
    local text = vim.api.nvim_buf_get_text(0, r[1], r[2], r[3], r[4], {})
    local s = table.concat(text, "\n")
    local lead = #(s:match "^%s*")
    local trail = #(s:match "%s*$")
    if lead < #s then
      r = { r[1], r[2], r[3], r[4] }
      if r[1] == r[3] then
        r[2], r[4] = r[2] + lead, r[4] - trail
      end
    end
  end
  M.select(r, lw)
end

-- Commands ------------------------------------------------------------------

local not_commands = {
  source_file = true,
  text = true,
  word = true,
  begin = true,
  ["end"] = true,
}

local function is_group(t)
  return t:match "group" ~= nil
end

--- Is `node` a command: it starts with a "\name" token and isn't an
--- environment/math/group/text node.
local function is_command(node)
  local t = node:type()
  if not_commands[t] or ts.is_env(node) or ts.math_types[t] or is_group(t) then
    return false
  end
  if t == "command_name" then
    return node:parent() == nil or node:parent():type() ~= "generic_command"
  end
  local first = node:child(0)
  if not first then
    return false
  end
  return first:type() == "command_name" or first:type():match "^\\" ~= nil
end

--- Extent of a command: its name plus the argument groups that follow
--- (so \section{..} doesn't swallow the whole section body).
local function command_extent(node)
  local sr, sc = node:range()
  local _, _, er, ec = node:child(0):range()
  local last_arg
  for i = 1, node:child_count() - 1 do
    local ch = node:child(i)
    local t = ch:type()
    if is_group(t) or t == "*" or t:match "^\\" then
      _, _, er, ec = ch:range()
      if is_group(t) then
        last_arg = ch
      end
    else
      break
    end
  end
  return { sr, sc, er, ec }, last_arg
end

function M.command(inner)
  local node = nth(is_command, count())
  if not node then
    return
  end
  local r, last_arg = command_extent(node)
  if not inner then
    return M.select(r)
  end
  -- Inner: the arguments without the command name (vimtex: from the first
  -- argument's content to the last one's).
  local first_arg
  for i = 1, node:child_count() - 1 do
    if is_group(node:child(i):type()) then
      first_arg = node:child(i)
      break
    end
  end
  if not first_arg then
    return
  end
  local fsr, fsc = first_arg:range()
  local _, _, ler, lec = last_arg:range()
  M.select { fsr, fsc + 1, ler, lec - 1 }
end

-- Delimiters ------------------------------------------------------------------

local function is_delim_node(n)
  local t = n:type()
  return t == "math_delimiter" or is_group(t)
end

--- Plain ( ) / [ ] pairs around the cursor that the grammar doesn't model.
local function plain_pair(open, close)
  local save = vim.api.nvim_win_get_cursor(0)
  local o = vim.fn.searchpairpos(vim.fn.escape(open, "["), "", vim.fn.escape(close, "]"), "bcnW", "", 0, 50)
  local c = vim.fn.searchpairpos(vim.fn.escape(open, "["), "", vim.fn.escape(close, "]"), "nW", "", 0, 50)
  vim.api.nvim_win_set_cursor(0, save)
  if o[1] == 0 or c[1] == 0 then
    return nil
  end
  -- 0-based range covering both delimiters.
  local r = { o[1] - 1, o[2] - 1, c[1] - 1, c[2] }
  -- Skip \[ \] display math, \( \), and \left( / \bigl( (the tree has
  -- those as math_delimiter).
  local pre = line_text(r[1]):sub(1, r[2])
  if pre:match "\\$" or pre:match "\\%a+%s*$" then
    return nil
  end
  return r, { r[1], r[2] + 1, r[3], r[4] - 1 }
end

local function contains(outer, inner)
  local a = outer[1] < inner[1] or (outer[1] == inner[1] and outer[2] <= inner[2])
  local b = outer[3] > inner[3] or (outer[3] == inner[3] and outer[4] >= inner[4])
  return a and b
end

---@return { outer: nvim-tex.Range, inner: nvim-tex.Range }[]
function M.delimiters()
  local out = {}
  for _, n in ipairs(ts.ancestors(ts.cursor_node(), is_delim_node)) do
    local sr, sc, er, ec = n:range()
    if n:type() == "math_delimiter" then
      local l = ts.field(n, "left_delimiter")
      local rr = ts.field(n, "right_command")
      local _, _, ler, lec = l:range()
      local rsr, rsc = rr:range()
      out[#out + 1] = { outer = { sr, sc, er, ec }, inner = { ler, lec, rsr, rsc }, node = n }
    else
      out[#out + 1] = { outer = { sr, sc, er, ec }, inner = { sr, sc + 1, er, ec - 1 }, node = n }
    end
  end
  for _, pair in ipairs { { "(", ")" }, { "[", "]" } } do
    local outer, inner = plain_pair(pair[1], pair[2])
    if outer then
      out[#out + 1] = { outer = outer, inner = inner, plain = pair }
    end
  end
  -- Innermost first.
  table.sort(out, function(a, b)
    if contains(a.outer, b.outer) and not contains(b.outer, a.outer) then
      return false
    end
    if contains(b.outer, a.outer) and not contains(a.outer, b.outer) then
      return true
    end
    return a.outer[1] > b.outer[1] or (a.outer[1] == b.outer[1] and a.outer[2] > b.outer[2])
  end)
  return out
end

function M.delim(inner)
  local list = M.delimiters()
  local d = list[math.min(count(), #list)]
  if not d then
    return
  end
  M.select(inner and d.inner or d.outer)
end

-- Sections ------------------------------------------------------------------

function M.section(inner)
  local node = nth(function(n)
    return ts.section_types[n:type()] ~= nil
  end, count())
  if not node then
    return
  end
  local sr, _, er, ec = node:range()
  if ec == 0 then
    er = er - 1
  end
  -- Trailing blank lines belong to the next section's spacing; keep them.
  while er > sr and line_text(er):match "^%s*$" do
    er = er - 1
  end
  if inner then
    local title = ts.field(node, "text") or node:child(0)
    local _, _, ter = title:range()
    if ter + 1 > er then
      return
    end
    return M.select({ ter + 1, 0, er, 0 }, true)
  end
  M.select({ sr, 0, er, 0 }, true)
end

-- Items -----------------------------------------------------------------------

function M.item(inner)
  local node = nth(function(n)
    return n:type() == "enum_item"
  end, count())
  if not node then
    return
  end
  local sr, sc, er, ec = node:range()
  -- Drop trailing whitespace/newlines that the grammar includes.
  local text = vim.api.nvim_buf_get_text(0, sr, sc, er, ec, {})
  while #text > 1 and text[#text]:match "^%s*$" do
    table.remove(text)
    er = er - 1
    ec = #line_text(er)
  end
  if inner then
    local cmd = ts.field(node, "label") or node:child(0)
    local _, _, cer, cec = cmd:range()
    local rest = line_text(cer):sub(cec + 1)
    cec = cec + #(rest:match "^%s*")
    return M.select { cer, cec, er, ec }
  end
  M.select { sr, sc, er, ec }
end

M.is_command = is_command
M.command_extent = command_extent

return M
