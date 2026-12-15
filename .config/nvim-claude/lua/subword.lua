-- Subword motions: `_` counts as whitespace for `w`, `e`, `b`, `ge` and the
-- `iw`/`aw` text objects. From `|foo_bar`, `w` goes to the `b` of `bar`; `e`
-- stops on the last `o` of `foo`; `dw` deletes `foo_`; `diw` on `bar`
-- deletes just `bar`. `W`/`E`/`B`/`iW`/`aW`, `*`/`#`, completion and syntax
-- still see `foo_bar` as one keyword ('iskeyword' is not changed).
--
--   require("subword").setup()     map the keys (lua/base/keybinds.lua)
--   require("subword").disable()   unmap them again
--
-- Otherwise these work like Vim's: a "word" is a run of keyword characters
-- ('iskeyword' minus `_`) or a run of other non-blank characters, counts
-- work, `w`/`b` stop at empty lines, `cw` on a word changes to its end (like
-- `ce`), `dw` on a line's last word stops at the end of the line. With an
-- operator the range is selected from the mapping itself, so `.` repeats
-- the subword version.

local M = {}

local api = vim.api

-- Character classes: 0 blank (space, tab, `_`), 1 keyword, 2 other.
local keyword = vim.regex [[\k]]

local function class(ch)
  if ch == " " or ch == "\t" or ch == "_" then
    return 0
  end
  return keyword:match_str(ch) and 1 or 2
end

-- Characters of line `lnum`: { col = 0-based byte start, cls = class },
-- cached for the duration of one command.
local cache = {}

local function chars(lnum)
  if not cache[lnum] then
    local line = api.nvim_buf_get_lines(0, lnum - 1, lnum, false)[1] or ""
    local list = {}
    for _, s in ipairs(vim.str_utf_pos(line)) do
      local ch = line:sub(s, s + vim.str_utf_end(line, s))
      list[#list + 1] = { col = s - 1, cls = class(ch) }
    end
    cache[lnum] = list
  end
  return cache[lnum]
end

-- A cursor over the buffer, one character at a time. An empty line is one
-- position with class 0.
local Cur = {}
Cur.__index = Cur

local function at(lnum, idx)
  return setmetatable({ lnum = lnum, idx = idx }, Cur)
end

--- Cursor on the character under (or just before) `pos`.
local function cursor_at(pos)
  local idx = 1
  for i, ch in ipairs(chars(pos[1])) do
    if ch.col <= pos[2] then
      idx = i
    end
  end
  return at(pos[1], idx)
end

function Cur:empty()
  return #chars(self.lnum) == 0
end

function Cur:cls()
  local c = chars(self.lnum)[self.idx]
  return c and c.cls or 0
end

function Cur:pos()
  local c = chars(self.lnum)[self.idx]
  return { self.lnum, c and c.col or 0 }
end

function Cur:save()
  return { self.lnum, self.idx }
end

function Cur:restore(s)
  self.lnum, self.idx = s[1], s[2]
end

--- Step one character forward. Returns ok (false at the end of the buffer)
--- and whether a line end was crossed.
function Cur:next()
  if self.idx < #chars(self.lnum) then
    self.idx = self.idx + 1
    return true, false
  end
  if self.lnum >= api.nvim_buf_line_count(0) then
    return false, false
  end
  self.lnum, self.idx = self.lnum + 1, 1
  return true, true
end

function Cur:prev()
  if self.idx > 1 then
    self.idx = self.idx - 1
    return true, false
  end
  if self.lnum <= 1 then
    return false, false
  end
  self.lnum = self.lnum - 1
  self.idx = math.max(#chars(self.lnum), 1)
  return true, true
end

-- One step of each motion, moving cursor `c` in place.

local function w(c)
  if c:empty() then
    if not c:next() then
      return
    end
  elseif c:cls() ~= 0 then
    local cls = c:cls()
    repeat
      local ok, crossed = c:next()
      if not ok then
        return
      end
    until crossed or c:cls() ~= cls
  end
  while c:cls() == 0 and not c:empty() do
    if not c:next() then
      return
    end
  end
end

local function e(c)
  if not c:next() then
    return
  end
  while c:cls() == 0 do
    if not c:next() then
      return
    end
  end
  local cls = c:cls()
  while true do
    local s = c:save()
    local ok, crossed = c:next()
    if not ok or crossed or c:cls() ~= cls then
      return c:restore(s)
    end
  end
end

local function b(c)
  if not c:prev() then
    return
  end
  while c:cls() == 0 and not c:empty() do
    if not c:prev() then
      return
    end
  end
  if c:empty() then
    return
  end
  local cls = c:cls()
  while true do
    local s = c:save()
    local ok, crossed = c:prev()
    if not ok or crossed or c:cls() ~= cls then
      return c:restore(s)
    end
  end
end

local function ge(c)
  local cls = c:cls()
  if cls ~= 0 and not c:empty() then
    repeat
      local ok, crossed = c:prev()
      if not ok then
        return
      end
    until crossed or c:cls() ~= cls
  elseif not c:prev() then
    return
  end
  while c:cls() == 0 and not c:empty() do
    if not c:prev() then
      return
    end
  end
end

local steps = { w = w, e = e, b = b, ge = ge }

--- Where `count` times `key` goes from the cursor.
local function target(key, count)
  local c = cursor_at(api.nvim_win_get_cursor(0))
  for _ = 1, count do
    steps[key](c)
  end
  return c:pos()
end

local function before(x, y)
  return x[1] < y[1] or (x[1] == y[1] and x[2] < y[2])
end

--- Position of the character just before `p`.
local function prev_char(p)
  local c = cursor_at(p)
  c:prev()
  return c:pos()
end

--- Select [s, t] (inclusive) so the pending operator applies to it.
local function select(s, t)
  api.nvim_win_set_cursor(0, s)
  vim.cmd "normal! v"
  api.nvim_win_set_cursor(0, t)
end

-- Normal and Visual mode: just the motion.
local function move(key)
  cache = {}
  api.nvim_win_set_cursor(0, target(key, vim.v.count1))
end

-- Operator-pending mode: work out the range, then select it.
local function operate(key)
  cache = {}
  local count = vim.v.count1
  local s = api.nvim_win_get_cursor(0)
  local here = cursor_at(s)
  if key == "w" and vim.v.operator == "c" and here:cls() ~= 0 then
    key = "e" -- `cw` is `ce` on a word
  end
  local t = target(key, count)

  if key == "e" then -- inclusive, forward
    select(s, t)
  elseif key == "ge" then -- inclusive, backward
    select(t, s)
  elseif key == "b" then -- exclusive, backward
    if before(t, s) then
      select(t, prev_char(s))
    end
  elseif key == "w" then -- exclusive, forward
    if not before(s, t) then
      return
    end
    if t[1] > s[1] then
      -- Stop at the end of the last word moved over, not on the next line.
      local c = at(t[1], 1)
      while c:prev() and not before(c:pos(), s) do
        if c:cls() ~= 0 then
          return select(s, c:pos())
        end
      end
    end
    select(s, prev_char(t))
  end
end

-- Text objects: `iw` is the run (a word, or blanks with `_` counted as a
-- blank) under the cursor; `aw` adds the blanks after it (or before it, if
-- there are none after). A count takes that many runs / words.
local function object(key)
  cache = {}
  local count = vim.v.count1
  local p = api.nvim_win_get_cursor(0)
  local line = chars(p[1])
  if #line == 0 then
    return
  end
  local idx = cursor_at(p).idx
  local function run_end(i)
    while i < #line and line[i + 1].cls == line[i].cls do
      i = i + 1
    end
    return i
  end
  local first = idx
  while first > 1 and line[first - 1].cls == line[idx].cls do
    first = first - 1
  end
  local last
  if key == "iw" then
    last = run_end(idx)
    for _ = 2, count do
      if last < #line then
        last = run_end(last + 1)
      end
    end
  else
    last = idx - 1
    for _ = 1, count do
      if last >= #line then
        break
      end
      last = run_end(last + 1)
      if last < #line then
        last = run_end(last + 1) -- the blanks after the word (or the word after the blanks)
      end
    end
    if line[last].cls ~= 0 and line[first].cls ~= 0 then
      -- No blanks after the word: take the ones before it instead.
      while first > 1 and line[first - 1].cls == 0 do
        first = first - 1
      end
    end
  end

  local s, t = { p[1], line[first].col }, { p[1], line[last].col }
  if api.nvim_get_mode().mode:find "^no" then
    return select(s, t)
  end
  -- Visual mode: a fresh one-character selection becomes the object; a
  -- larger one is extended to the object's end.
  local v = vim.fn.getpos "v"
  if v[2] == p[1] and v[3] - 1 == p[2] then
    api.nvim_win_set_cursor(0, s)
    vim.cmd "normal! o"
  end
  api.nvim_win_set_cursor(0, t)
end

local motions = { "w", "e", "b", "ge" }
local objects = { "iw", "aw" }

function M.setup()
  local map = vim.keymap.set
  for _, key in ipairs(motions) do
    local desc = "Subword " .. key
    map({ "n", "x" }, key, function()
      move(key)
    end, { desc = desc })
    map("o", key, function()
      operate(key)
    end, { desc = desc })
  end
  for _, key in ipairs(objects) do
    map({ "x", "o" }, key, function()
      object(key)
    end, { desc = "Subword " .. key })
  end
end

function M.disable()
  for _, key in ipairs(motions) do
    pcall(vim.keymap.del, { "n", "x", "o" }, key)
  end
  for _, key in ipairs(objects) do
    pcall(vim.keymap.del, { "x", "o" }, key)
  end
end

return M
