-- Delimiter pairs for % and the matching-pair highlight, tree first:
--   \( .. \)   \[ .. \]   $ .. $   $$ .. $$      (inline_formula, displayed_equation)
--   \begin{x} .. \end{x}                          (environments)
--   \left( .. \right)  \bigl[ .. \bigr] ...       (math_delimiter)
--   { .. }  [ .. ] of command arguments           (curly/brack groups)
-- then plain ( ) [ ] { } that the grammar doesn't model, ignoring \( \[ \{
-- \left( etc. So in \([a, b)\) the "(" of "\(" pairs with "\)", not with the
-- ")" after b.
local ts = require "nvim-tex.ts"

local M = {}

local api = vim.api

---@alias nvim-tex.Span { [1]: integer, [2]: integer, [3]: integer, [4]: integer } 0-based, end-exclusive

---@class nvim-tex.Pair
---@field open nvim-tex.Span
---@field close nvim-tex.Span
---@field on_open boolean  cursor is on the opening side

local function within(span, r, c)
  local sr, sc, er, ec = span[1], span[2], span[3], span[4]
  if r < sr or r > er then
    return false
  end
  if r == sr and c < sc then
    return false
  end
  if r == er and c >= ec then
    return false
  end
  return true
end

local function span(a, b)
  local sr, sc = a:range()
  local _, _, er, ec = (b or a):range()
  return { sr, sc, er, ec }
end

--- \begin{name} without the [options] after it.
local function head_span(node)
  local cmd = ts.field(node, "command") or node:child(0)
  local name = ts.field(node, "name")
  return span(cmd, name or cmd)
end

local group_open = { ["{"] = "}", ["["] = "]" }

--- Pair from the syntax tree, if the cursor (r, c) is on a delimiter.
---@return nvim-tex.Pair?
local function tree_pair(buf, r, c)
  local root = ts.root(buf)
  if not root then
    return nil
  end
  local node = root:descendant_for_range(r, c, r, c)
  while node do
    local t = node:type()
    if t == "inline_formula" or t == "displayed_equation" then
      local n = node:child_count()
      if n >= 2 then
        local o, cl = span(node:child(0)), span(node:child(n - 1))
        if within(o, r, c) or within(cl, r, c) then
          return { open = o, close = cl, on_open = within(o, r, c) }
        end
      end
    elseif ts.is_env(node) then
      local b, e = ts.field(node, "begin"), ts.field(node, "end")
      if b and e then
        local o, cl = head_span(b), head_span(e)
        if within(o, r, c) or within(cl, r, c) then
          return { open = o, close = cl, on_open = within(o, r, c) }
        end
      end
    elseif t == "math_delimiter" then
      local lc, ld = ts.field(node, "left_command"), ts.field(node, "left_delimiter")
      local rc, rd = ts.field(node, "right_command"), ts.field(node, "right_delimiter")
      if lc and ld and rc and rd then
        local o, cl = span(lc, ld), span(rc, rd)
        if within(o, r, c) or within(cl, r, c) then
          return { open = o, close = cl, on_open = within(o, r, c) }
        end
      end
    elseif (t:match "^curly_group" or t:match "^brack_group")
      and not (node:parent() and (node:parent():type() == "begin" or node:parent():type() == "end"))
    then
      local sr, sc, er, ec = node:range()
      local first = (api.nvim_buf_get_text(buf, sr, sc, sr, sc + 1, {})[1] or "")
      if group_open[first] and ec > 0 then
        local last = (api.nvim_buf_get_text(buf, er, ec - 1, er, ec, {})[1] or "")
        if last == group_open[first] then
          local o, cl = { sr, sc, sr, sc + 1 }, { er, ec - 1, er, ec }
          if within(o, r, c) or within(cl, r, c) then
            return { open = o, close = cl, on_open = within(o, r, c) }
          end
        end
      end
    end
    node = node:parent()
  end
end

local plain = {
  ["("] = { "(", ")", true },
  [")"] = { "(", ")", false },
  ["["] = { "\\[", "\\]", true },
  ["]"] = { "\\[", "\\]", false },
  ["{"] = { "{", "}", true },
  ["}"] = { "{", "}", false },
}

-- Not part of \( \[ \{ \left( \bigr] ... : no backslash-word right before.
local NOT_CMD = [[\%(\\\a*\)\@<!]]

local function in_comment(line, col)
  local before = line:sub(1, col)
  return before:gsub("\\\\", ""):gsub("\\%%", ""):find "%%" ~= nil
end

--- Plain bracket pair by searching (cursor must be on the bracket).
---@return nvim-tex.Pair?
local function plain_pair(win, r, c)
  local buf = api.nvim_win_get_buf(win)
  local line = api.nvim_buf_get_lines(buf, r, r + 1, false)[1] or ""
  local ch = line:sub(c + 1, c + 1)
  local p = plain[ch]
  if not p then
    return nil
  end
  -- Escaped or command-attached bracket: not a plain one.
  if line:sub(1, c):match "\\%a*$" or in_comment(line, c) then
    return nil
  end
  local open, close, is_open = p[1], p[2], p[3]
  local res
  api.nvim_win_call(win, function()
    local save = api.nvim_win_get_cursor(0)
    api.nvim_win_set_cursor(0, { r + 1, c })
    local flags = is_open and "nW" or "bnW"
    local stop = is_open and math.min(r + 1 + 300, api.nvim_buf_line_count(buf)) or math.max(r + 1 - 300, 1)
    local skip = function()
      local l = vim.fn.getline "."
      return in_comment(l, vim.fn.col "." - 1)
    end
    local pos = vim.fn.searchpairpos(NOT_CMD .. open, "", NOT_CMD .. close, flags, skip, stop, 50)
    api.nvim_win_set_cursor(0, save)
    if pos[1] > 0 then
      local other = { pos[1] - 1, pos[2] - 1, pos[1] - 1, pos[2] }
      local here = { r, c, r, c + 1 }
      res = is_open and { open = here, close = other, on_open = true }
        or { open = other, close = here, on_open = false }
    end
  end)
  return res
end

--- \{ .. \} (escaped braces, e.g. sets in math).
---@return nvim-tex.Pair?
local function escaped_brace_pair(win, r, c)
  local buf = api.nvim_win_get_buf(win)
  local line = api.nvim_buf_get_lines(buf, r, r + 1, false)[1] or ""
  local start
  if line:sub(c + 1, c + 2):match "^\\[{}]$" then
    start = c
  elseif c > 0 and line:sub(c, c + 1):match "^\\[{}]$" then
    start = c - 1
  end
  -- Not "\\{" (a line break followed by a group).
  if not start or (start > 0 and line:sub(start, start) == "\\") or in_comment(line, start) then
    return nil
  end
  local is_open = line:sub(start + 2, start + 2) == "{"
  local res
  api.nvim_win_call(win, function()
    local save = api.nvim_win_get_cursor(0)
    api.nvim_win_set_cursor(0, { r + 1, start })
    local stop = is_open and math.min(r + 1 + 300, api.nvim_buf_line_count(buf)) or math.max(r + 1 - 300, 1)
    local pos = vim.fn.searchpairpos([[\\\@<!\\{]], "", [[\\\@<!\\}]], is_open and "nW" or "bnW", "", stop, 50)
    api.nvim_win_set_cursor(0, save)
    if pos[1] > 0 then
      local other = { pos[1] - 1, pos[2] - 1, pos[1] - 1, pos[2] + 1 }
      local here = { r, start, r, start + 2 }
      res = is_open and { open = here, close = other, on_open = true }
        or { open = other, close = here, on_open = false }
    end
  end)
  return res
end

--- Pair at (row, col) of window `win` (0-based col).
---@return nvim-tex.Pair?
function M.at(win, r, c)
  local buf = api.nvim_win_get_buf(win)
  return tree_pair(buf, r, c) or escaped_brace_pair(win, r, c) or plain_pair(win, r, c)
end

--- Pair at the cursor (in insert mode also just before it).
function M.at_cursor(win)
  win = win or api.nvim_get_current_win()
  local pos = api.nvim_win_get_cursor(win)
  local r, c = pos[1] - 1, pos[2]
  local p = M.at(win, r, c)
  if not p and c > 0 and api.nvim_get_mode().mode:match "^[iR]" then
    p = M.at(win, r, c - 1)
  end
  return p
end

-- Matching-pair highlight ---------------------------------------------------------

local ns = api.nvim_create_namespace "nvim-tex.matchparen"

local function clear(buf)
  if api.nvim_buf_is_valid(buf) then
    api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  end
end

local function mark(buf, s)
  pcall(api.nvim_buf_set_extmark, buf, ns, s[1], s[2], {
    end_row = s[3],
    end_col = s[4],
    hl_group = "MatchParen",
    priority = 200,
  })
end

function M.highlight()
  local buf = api.nvim_get_current_buf()
  clear(buf)
  local ok, p = pcall(M.at_cursor)
  if ok and p then
    mark(buf, p.open)
    mark(buf, p.close)
  end
end

--- Use our highlight instead of the built-in matchparen in `buf`.
function M.attach(buf)
  -- The built-in matchparen only looks at 'matchpairs'; with it empty it
  -- leaves this buffer to us (and % is ours too).
  vim.bo[buf].matchpairs = ""
  local group = api.nvim_create_augroup("nvim-tex.matchparen." .. buf, {})
  api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI", "WinEnter", "BufWinEnter", "TextChanged", "TextChangedI" }, {
    group = group,
    buffer = buf,
    callback = M.highlight,
  })
  api.nvim_create_autocmd({ "BufLeave", "WinLeave", "InsertLeave" }, {
    group = group,
    buffer = buf,
    callback = function(ev)
      clear(ev.buf)
    end,
  })
end

return M
