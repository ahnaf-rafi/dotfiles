-- 'formatexpr' for gq / gw (vimtex's rules): paragraphs are rewrapped with
-- the built-in formatter, but these lines are never joined with others:
--   * blank lines, lines with a % comment (as in vimtex: rewrapping could
--     push text into or out of the comment), lines in verbatim-like
--     environments;
--   * \begin / \end, \[ / \], \section-like and \label lines;
--   * a line starting with \item starts a new paragraph;
--   * a line ending in \\ ends one;
--   * lines that are entirely math are left alone, unless `format.math` is
--     on: then they are rewrapped like text (only never joined with text
--     lines); & and \\ get no special treatment.
local ts = require "nvim-tex.ts"

local M = {}

local api = vim.api

local standalone = {
  "^%s*\\begin%s*{",
  "^%s*\\end%s*{",
  "^%s*\\%[%s*$",
  "^%s*\\%]",
  "^%s*\\%a*section%*?%s*[%[{]",
  "^%s*\\chapter%*?%s*[%[{]",
  "^%s*\\part%*?%s*[%[{]",
  "^%s*\\paragraph%*?%s*[%[{]",
  "^%s*\\label%s*{[^}]*}%s*$",
  "^%s*\\maketitle",
  "^%s*\\usepackage",
  "^%s*\\documentclass",
  "^%s*\\newcommand",
  "^%s*\\renewcommand",
  "^%s*\\def\\",
  "^%s*\\%a+%s*$",
}

local verbatim = { verbatim = true, ["verbatim*"] = true, lstlisting = true, minted = true, comment = true }

local function is_standalone(line)
  for _, pat in ipairs(standalone) do
    if line:match(pat) then
      return true
    end
  end
  return false
end

local function in_verbatim(buf, row)
  local node = ts.node_at(buf, row, 0)
  while node do
    local t = node:type()
    if t == "verbatim_environment" or t == "comment_environment" or t == "listing_environment" or t == "minted_environment" then
      local b = ts.field(node, "begin")
      local br = b and select(1, b:range())
      local e = ts.field(node, "end")
      local er = e and select(1, e:range())
      return row ~= br and row ~= er
    end
    if ts.is_env(node) and verbatim[ts.env_name(node, buf) or ""] then
      return true
    end
    node = node:parent()
  end
  return false
end

local function all_math(buf, row, line)
  if line:match "^%s*$" then
    return false
  end
  local first = #line:match "^%s*"
  return ts.in_math(buf, row, first) and ts.in_math(buf, row, #line - 1)
end

--- Lines `l1`..`l2` (1-based) split into runs that may be joined.
---@return { [1]: integer, [2]: integer }[]
function M.runs(buf, l1, l2)
  local wrap_math = require("nvim-tex.config").format.math
  local lines = api.nvim_buf_get_lines(buf, l1 - 1, l2, false)
  local runs, cur = {}, nil
  local function close()
    if cur then
      runs[#runs + 1] = cur
      cur = nil
    end
  end
  for i, line in ipairs(lines) do
    local lnum = l1 + i - 1
    local row = lnum - 1
    local skip = line:match "^%s*$"
      or line:match "^%%"
      or line:match "[^\\]%%"
      or is_standalone(line)
      or in_verbatim(buf, row)
    local math = not skip and all_math(buf, row, line)
    if math and not wrap_math then
      skip = true
    end
    if skip then
      close()
    else
      if line:match "^%s*\\item" or line:match "^%s*\\bibitem" then
        close()
      end
      -- Math and text lines are never joined.
      if cur and cur.math ~= math then
        close()
      end
      if cur then
        cur[2] = lnum
      else
        cur = { lnum, lnum, math = math }
      end
      -- A line ending in \\ ends a text paragraph (in math, & and \\ are
      -- just text: math is wrapped like anything else).
      if not math and (line:match "\\\\%s*$" or line:match "\\\\%s*%b[]%s*$") then
        close()
      end
    end
  end
  close()
  return runs
end

--- Format lines with the built-in formatter ('formatexpr' empty).
local function builtin_gq(l1, l2)
  local saved = vim.bo.formatexpr
  vim.bo.formatexpr = ""
  local ok, err = pcall(vim.cmd, ("silent keepjumps normal! %dGgq%dG"):format(l1, l2))
  vim.bo.formatexpr = saved
  if not ok then
    error(err)
  end
end

function M.formatexpr()
  -- Insert-mode auto-wrap: let Vim do it.
  if vim.fn.mode():match "^[iR]" then
    return 1
  end
  local buf = api.nvim_get_current_buf()
  local l1 = vim.v.lnum
  local l2 = l1 + vim.v.count - 1
  local before = api.nvim_buf_line_count(buf)
  local runs = M.runs(buf, l1, l2)
  -- Bottom-up so earlier line numbers stay valid.
  for i = #runs, 1, -1 do
    builtin_gq(runs[i][1], runs[i][2])
  end
  -- Like gq: leave the cursor on the last line of the (reformatted) range.
  local endl = l2 + api.nvim_buf_line_count(buf) - before
  pcall(api.nvim_win_set_cursor, 0, { math.max(1, endl), 0 })
  return 0
end

--- Is the line all math (used by the whitespace fill)?
function M.line_in_math(buf, lnum)
  local line = api.nvim_buf_get_lines(buf, lnum - 1, lnum, false)[1] or ""
  return all_math(buf, lnum - 1, line)
end

return M
