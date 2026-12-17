-- Motions over the tree:
--   ]] [[   next/previous section start      ][ []   next/previous section end
--   ]m [m   next/previous \begin             ]M [M   next/previous \end
--   ]n [n   next/previous math start         ]N [N   next/previous math end
--   ]/ [/   next/previous comment start
--   %       \begin <-> \end, \left <-> \right, math delimiters; else built-in %
local ts = require "nvim-tex.ts"

local M = {}

--- Collect 0-based {row, col} targets from the whole buffer.
---@param kind "section_start"|"section_end"|"env_start"|"env_end"|"math_start"|"math_end"|"comment"
local function targets(kind)
  local root = ts.root(0)
  if not root then
    ts.warn_missing()
    return {}
  end
  local out = {}
  local function add(row, col)
    out[#out + 1] = { row, col }
  end
  ts.walk(root, function(n)
    local t = n:type()
    if kind == "section_start" and ts.section_types[t] then
      local r, c = n:range()
      add(r, c)
    elseif kind == "section_end" and ts.section_types[t] then
      local _, _, er, ec = n:range()
      if ec == 0 then
        er = er - 1
      end
      -- Skip back over trailing blank lines.
      while er > 0 and (vim.api.nvim_buf_get_lines(0, er, er + 1, false)[1] or ""):match "^%s*$" do
        er = er - 1
      end
      add(er, 0)
    elseif (kind == "env_start" or kind == "env_end") and ts.is_env(n) then
      local node = ts.field(n, kind == "env_start" and "begin" or "end")
      if node then
        local r, c = node:range()
        add(r, c)
      end
    elseif kind == "math_start" and ts.math_types[t] then
      local r, c = n:range()
      add(r, c)
    elseif kind == "math_end" and ts.math_types[t] then
      local _, _, er, ec = n:range()
      add(er, math.max(ec - 1, 0))
    elseif kind == "comment" and (t == "line_comment" or t == "block_comment" or t == "comment_environment") then
      local r, c = n:range()
      add(r, c)
    end
  end)
  table.sort(out, function(a, b)
    return a[1] < b[1] or (a[1] == b[1] and a[2] < b[2])
  end)
  if kind == "comment" then
    -- Consecutive comment lines form one block; keep only block starts.
    local blocks, prev = {}, -2
    for _, t in ipairs(out) do
      if t[1] > prev + 1 then
        blocks[#blocks + 1] = t
      end
      prev = t[1]
    end
    out = blocks
  end
  return out
end

--- Jump to the next/previous target, `count` times.
---@param kind string
---@param forward boolean
function M.jump(kind, forward)
  local list = targets(kind)
  local pos = vim.api.nvim_win_get_cursor(0)
  local row, col = pos[1] - 1, pos[2]
  local n = vim.v.count1
  local found
  if forward then
    for _, t in ipairs(list) do
      if t[1] > row or (t[1] == row and t[2] > col) then
        found = t
        n = n - 1
        if n == 0 then
          break
        end
        row, col = t[1], t[2]
      end
    end
  else
    for i = #list, 1, -1 do
      local t = list[i]
      if t[1] < row or (t[1] == row and t[2] < col) then
        found = t
        n = n - 1
        if n == 0 then
          break
        end
        row, col = t[1], t[2]
      end
    end
  end
  if not found then
    return
  end
  if vim.fn.mode() == "n" then
    vim.cmd "normal! m'"
  end
  vim.api.nvim_win_set_cursor(0, { found[1] + 1, found[2] })
end

--- % : jump to the other side of the pair under the cursor (see pairs.lua):
--- \begin/\end, \( \), \[ \], $ $, \left/\right, groups, plain brackets.
--- On the last character of a delimiter it lands on the last character of
--- the other one, otherwise on its first.
function M.percent()
  local pairs_ = require "nvim-tex.pairs"
  local opending = vim.fn.mode(true):match "^no" ~= nil
  local pos = vim.api.nvim_win_get_cursor(0)
  local r, c = pos[1] - 1, pos[2]
  local p = pairs_.at(0, r, c)
  if not p then
    -- Not on a delimiter: like the built-in %, use the next one on the line.
    local line = vim.api.nvim_get_current_line()
    for col = c + 1, #line - 1 do
      p = pairs_.at(0, r, col)
      if p then
        c = col
        break
      end
    end
    if not p then
      return
    end
  end
  local here = p.on_open and p.open or p.close
  local there = p.on_open and p.close or p.open
  local on_last = r == here[3] and c == here[4] - 1
  local target = on_last and { there[3] + 1, there[4] - 1 } or { there[1] + 1, there[2] }
  if opending then
    -- d% etc. are inclusive: from the cursor (or the opening delimiter, if
    -- that comes first) to the end of the closing one.
    local a = { p.open[1] + 1, p.open[2] }
    if pos[1] < a[1] or (pos[1] == a[1] and pos[2] < a[2]) then
      a = pos
    end
    vim.api.nvim_win_set_cursor(0, a)
    vim.cmd "normal! v"
    vim.api.nvim_win_set_cursor(0, { p.close[3] + 1, p.close[4] - 1 })
    return
  end
  if vim.fn.mode() == "n" then
    vim.cmd "normal! m'"
  end
  vim.api.nvim_win_set_cursor(0, target)
end

return M
