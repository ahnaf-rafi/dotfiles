-- 5. Emacs-style fill that keeps the paragraph's own indentation.
--
-- Emacs' fill-paragraph does two things: it collapses runs of blanks between
-- words to one space (two after a sentence end, with sentence-end-double-
-- space), and it rewraps the lines. Here the first part is done by
-- `normalize()`, which never touches a line's prefix (indentation, comment
-- leader). The rewrap is then done by one of:
--
-- * the buffer's own 'formatexpr', when it has one (nvim-tex's in this
--   config, or VimTeX's with g:vimtex_format_enabled), so its rules (\item,
--   environments, comments, math) still apply;
-- * otherwise Vim's own `gq`, so comment leaders, 'textwidth' and
--   'formatoptions' work as usual, but run with 'indentexpr', 'cindent',
--   'smartindent' and 'lisp' off and 'autoindent' on: the wrapped lines take
--   the indentation of the paragraph's first line (or of its second line,
--   with 'formatoptions' flag 2), not whatever the filetype's indent rules
--   compute.
--
-- `gw` (and `gq`, through 'formatexpr') use it in the `fill_filetypes`; `gw`
-- puts the cursor back on the same character of the text.

local config = require "whitespace.config"
local text = require "whitespace.text"

local api = vim.api

local M = {}

M.expr = "v:lua.require'whitespace.fill'.formatexpr()"

--- The whitespace part of the fill, for one line.
---@param line string
---@param prefix integer byte length of the part to keep as is
---@param double boolean sentence-end-double-space
---@return string
function M.normalize_line(line, prefix, double)
  local head, body = line:sub(1, prefix), line:sub(prefix + 1)
  body = body:gsub("[ \t]+$", "")
  if double then
    -- \1 is a placeholder for a kept double space.
    body = body:gsub("([.?!][\"')%]]*)[ \t][ \t]+", "%1\1")
  end
  body = body:gsub("[ \t]+", " "):gsub("\1", "  ")
  if body == "" then
    head = head:gsub("[ \t]+$", "")
  end
  return head .. body
end

--- Is line `lnum` all math (nvim-tex's / VimTeX's own test for lines its formatter
--- skips)? Alignment spaces in math are left alone.
local function in_math(buf, lnum, line)
  if vim.b[buf].nvimtex then
    local ok, fmt = pcall(require, "nvim-tex.format")
    return ok and fmt.line_in_math(buf, lnum) or false
  end
  if vim.b[buf].vimtex == nil then
    return false
  end
  local ok, a = pcall(vim.fn["vimtex#syntax#in_mathzone"], lnum, 1)
  local ok2, b = pcall(vim.fn["vimtex#syntax#in_mathzone"], lnum, #line + 1)
  return ok and ok2 and a == 1 and b == 1
end

--- Normalize the blanks in lines `line1`..`line2` (1-based, inclusive).
---@param buf integer
---@param line1 integer
---@param line2 integer
function M.normalize(buf, line1, line2)
  local leaders = text.leaders(buf)
  local double = config.get("sentence_end_double_space", buf)
  local lines = api.nvim_buf_get_lines(buf, line1 - 1, line2, false)
  for i, line in ipairs(lines) do
    local lnum = line1 + i - 1
    if not in_math(buf, lnum, line) then
      local new = M.normalize_line(line, text.prefix_len(line, leaders), double)
      if new ~= line then
        api.nvim_buf_set_lines(buf, lnum - 1, lnum, false, { new })
      end
    end
  end
end

--- The 'formatexpr' the buffer would have without us ("" if none). LSP's is
--- skipped: it formats the whole range with the language server.
local function own_formatexpr(buf)
  local fe = vim.bo[buf].formatexpr
  if fe == M.expr then
    fe = vim.b[buf].whitespace_prev_formatexpr or ""
  end
  return fe:find "lsp" and "" or fe
end

--- Rewrap with the buffer's own 'formatexpr'. Its joins put one space
--- between lines, so for sentence-end-double-space a line ending a sentence
--- gets a trailing blank first (and leftover trailing blanks are removed).
local function wrap_with(buf, fe, line1, line2)
  local double = config.get("sentence_end_double_space", buf)
  if double then
    local lines = api.nvim_buf_get_lines(buf, line1 - 1, line2 - 1, false)
    for i, line in ipairs(lines) do
      if line:find(text.sentence_end) then
        api.nvim_buf_set_text(buf, line1 + i - 2, #line, line1 + i - 2, #line, { " " })
      end
    end
  end
  local total = api.nvim_buf_line_count(buf)
  local bo = vim.bo[buf]
  local saved = bo.formatexpr
  bo.formatexpr = fe
  local ok, err = pcall(vim.cmd, ("keepjumps normal! %dGgq%dG"):format(line1, line2))
  bo.formatexpr = saved
  if double then
    local new2 = line2 + api.nvim_buf_line_count(buf) - total
    require("whitespace.strip").strip(buf, { line1 = line1, line2 = new2, undojoin = false })
  end
  if not ok then
    error(err, 0)
  end
end

--- Rewrap with Vim's own `gq`, keeping the paragraph's indentation.
local function wrap_builtin(buf, line1, line2)
  local bo = vim.bo[buf]
  local saved = {
    formatexpr = bo.formatexpr,
    indentexpr = bo.indentexpr,
    cindent = bo.cindent,
    smartindent = bo.smartindent,
    lisp = bo.lisp,
    autoindent = bo.autoindent,
  }
  local joinspaces = vim.o.joinspaces
  bo.formatexpr = ""
  bo.indentexpr = ""
  bo.cindent = false
  bo.smartindent = false
  bo.lisp = false
  bo.autoindent = true
  -- When gq joins lines, two spaces after a line-ending sentence.
  vim.o.joinspaces = config.get("sentence_end_double_space", buf)

  local ok, err = pcall(vim.cmd, ("keepjumps normal! %dGgq%dG"):format(line1, line2))

  for k, v in pairs(saved) do
    bo[k] = v
  end
  vim.o.joinspaces = joinspaces
  if not ok then
    error(err, 0)
  end
end

--- Byte index of the `%` that starts a comment after some text on a LaTeX
--- line (not `\%`), or nil. Whole-line comments are not counted.
---@param line string
---@return integer?
function M.tex_comment_start(line)
  local first = line:find "%S"
  if not first or line:sub(first, first) == "%" then
    return nil
  end
  local i = first
  while true do
    i = line:find("%", i + 1, true)
    if not i then
      return nil
    end
    local slashes = #line:sub(1, i - 1):match "\\*$"
    if slashes % 2 == 0 then
      return i
    end
  end
end

--- Wrap one line that ends in a comment (`text % note`) at 'textwidth'.
--- Lines continuing the text part keep the line's indentation; once the
--- comment has started, continuation lines start with indentation + `% `.
--- Blanks between words are kept as they are (already normalized).
---@param buf integer
---@param lnum integer
function M.wrap_trailing(buf, lnum)
  local line = api.nvim_buf_get_lines(buf, lnum - 1, lnum, false)[1]
  local width = vim.bo[buf].textwidth
  width = width > 0 and width or 79
  if vim.fn.strdisplaywidth(line) <= width then
    return
  end
  local indent = line:match "^[ \t]*"
  local pct = M.tex_comment_start(line)
  -- Words with the blanks after each, and whether each is in the comment.
  local words = {}
  local pos = #indent + 1
  for word, gap in line:sub(pos):gmatch "(%S+)(%s*)" do
    local s = pos
    pos = pos + #word + #gap
    if s < pct and s + #word > pct then -- `text%comment`: split at the %
      words[#words + 1] = { word = word:sub(1, pct - s), gap = "", comment = false }
      words[#words + 1] = { word = word:sub(pct - s + 1), gap = gap, comment = true }
    else
      words[#words + 1] = { word = word, gap = gap, comment = s >= pct }
    end
  end

  local out, cur = {}, indent
  local fresh = true -- nothing but a prefix on `cur` yet
  for i, w in ipairs(words) do
    local sep = i > 1 and words[i - 1].gap or ""
    local try = fresh and cur .. w.word or cur .. sep .. w.word
    if not fresh and vim.fn.strdisplaywidth(try) > width then
      out[#out + 1] = cur
      cur = w.comment and indent .. (w.word:sub(1, 1) == "%" and "" or "% ") or indent
      try = cur .. w.word
    end
    cur, fresh = try, false
  end
  out[#out + 1] = cur
  if #out > 1 then
    api.nvim_buf_set_lines(buf, lnum - 1, lnum, false, out)
  end
end

--- Fill lines `line1`..`line2` of the current buffer: normalize blanks, then
--- rewrap. Like `gq`, the cursor ends on the last formatted line.
---@param line1 integer
---@param line2 integer
---@return integer line2 the last line of the filled text afterwards
function M.fill(line1, line2)
  local buf = api.nvim_get_current_buf()
  local total = api.nvim_buf_line_count(buf)
  M.normalize(buf, line1, line2)
  local fe = own_formatexpr(buf)
  if fe == "" then
    wrap_builtin(buf, line1, line2)
  elseif not (fe:find "vimtex" or fe:find "nvim%-tex") then
    wrap_with(buf, fe, line1, line2)
  else
    -- VimTeX's formatter skips every line with a `%`. Give runs of whole-line
    -- comments to the built-in rewrap (which knows the `%` leader) and the
    -- rest to VimTeX, bottom-up so earlier line numbers stay valid. Lines
    -- with a trailing comment stay with VimTeX (left alone): breaking them
    -- could push comment text out of the comment.
    local leaders = text.leaders(buf)
    local function kind(lnum, line)
      local indent = #line:match "^[ \t]*"
      if line:find "%S" and text.prefix_len(line, leaders) > indent then
        return "comment"
      elseif M.tex_comment_start(line) and not in_math(buf, lnum, line) then
        return "trailing"
      end
      return "text"
    end
    local runs = {}
    local lines = api.nvim_buf_get_lines(buf, line1 - 1, line2, false)
    for i, line in ipairs(lines) do
      local lnum = line1 + i - 1
      local k = kind(lnum, line)
      local last = runs[#runs]
      -- A trailing-comment line is always a run of its own: nothing may be
      -- joined after it (that text would end up inside the comment).
      if last and last.kind == k and k ~= "trailing" then
        last.e = lnum
      else
        runs[#runs + 1] = { kind = k, s = lnum, e = lnum }
      end
    end
    for i = #runs, 1, -1 do
      local r = runs[i]
      if r.kind == "comment" then
        wrap_builtin(buf, r.s, r.e)
      elseif r.kind == "trailing" then
        M.wrap_trailing(buf, r.s)
      else
        wrap_with(buf, fe, r.s, r.e)
      end
    end
  end
  return line2 + api.nvim_buf_line_count(buf) - total
end

-- Cursor tracking for `gw`. The fill only changes blanks and line prefixes
-- (indentation, comment leaders), so the cursor's place in the text is "after
-- the n-th non-blank character outside a prefix".

local function countable(line, leaders)
  return text.prefix_len(line, leaders) + 1
end

local function anchor(buf, line1, line2, cur)
  if cur[1] < line1 or cur[1] > line2 then
    return { row = cur[1], col = cur[2] }
  end
  local leaders = text.leaders(buf)
  local n = 0
  for lnum = line1, cur[1] do
    local line = api.nvim_buf_get_lines(buf, lnum - 1, lnum, false)[1]
    local stop = lnum == cur[1] and cur[2] or #line
    for i = countable(line, leaders), stop do
      if line:sub(i, i):find "%S" then
        n = n + 1
      end
    end
  end
  return { n = n }
end

local function resolve(buf, a, line1, line2, new2)
  if not a.n then
    return { a.row > line2 and a.row + new2 - line2 or a.row, a.col }
  end
  local leaders = text.leaders(buf)
  local n = a.n
  local last
  for lnum = line1, new2 do
    local line = api.nvim_buf_get_lines(buf, lnum - 1, lnum, false)[1]
    for i = countable(line, leaders), #line do
      if line:sub(i, i):find "%S" then
        if n == 0 then
          return { lnum, i - 1 }
        end
        n = n - 1
      end
    end
    last = { lnum, math.max(#line - 1, 0) }
  end
  return last or { line1, 0 }
end

--- Fill lines `line1`..`line2` and keep the cursor on the same text, like
--- `gw`.
---@param line1 integer
---@param line2 integer
function M.fill_keep_cursor(line1, line2)
  local buf = api.nvim_get_current_buf()
  local view = vim.fn.winsaveview()
  local a = anchor(buf, line1, line2, { view.lnum, view.col })
  local new2 = M.fill(line1, line2)
  local pos = resolve(buf, a, line1, line2, new2)
  view.lnum, view.col, view.curswant = pos[1], pos[2], pos[2]
  vim.fn.winrestview(view)
end

--- Paragraph around line `lnum`: the non-blank lines next to it.
---@param lnum integer
---@return integer line1, integer line2
function M.paragraph(lnum)
  local blank = function(l)
    return vim.fn.getline(l):match "^%s*$" ~= nil
  end
  local last = vim.fn.line "$"
  local line1, line2 = lnum, lnum
  while line1 > 1 and not blank(line1 - 1) do
    line1 = line1 - 1
  end
  while line2 < last and not blank(line2 + 1) do
    line2 = line2 + 1
  end
  return line1, line2
end

--- Is the fill on for buffer `buf`?
---@param buf? integer
function M.active(buf)
  buf = buf or api.nvim_get_current_buf()
  return config.get("fill", buf) and config.ft_in("fill_filetypes", buf)
end

--- For 'formatexpr' (`gq`). For auto-wrap while typing, or when the `fill`
--- option is off, hands over to the buffer's own 'formatexpr' (VimTeX's), or
--- to Vim's own formatting (returns 1).
---@return integer
function M.formatexpr()
  if vim.v.char ~= "" or vim.fn.mode():find "^[iR]" or not config.get "fill" then
    local fe = own_formatexpr(api.nvim_get_current_buf())
    return fe ~= "" and vim.fn.eval(fe) or 1
  end
  M.fill(vim.v.lnum, vim.v.lnum + vim.v.count - 1)
  return 0
end

--- 'operatorfunc' for `gw`.
function M.operator()
  local line1 = api.nvim_buf_get_mark(0, "[")[1]
  local line2 = api.nvim_buf_get_mark(0, "]")[1]
  local view = M._gw_view
  M._gw_view = nil
  if view then
    vim.fn.winrestview(view) -- g@ moved the cursor to the start
  end
  M.fill_keep_cursor(line1, line2)
end

--- `gw` mapping: the fill where it is active, else the built-in `gw`.
---@param suffix string "" for gw{motion}, "_" for gww
local function gw(suffix)
  return function()
    if not M.active() then
      return "gw" .. (suffix == "_" and "w" or "")
    end
    M._gw_view = vim.fn.winsaveview()
    vim.o.operatorfunc = "v:lua.require'whitespace.fill'.operator"
    return "g@" .. suffix
  end
end

local function attach(buf)
  if config.ft_in("fill_filetypes", buf) and vim.bo[buf].formatexpr ~= M.expr then
    vim.b[buf].whitespace_prev_formatexpr = vim.bo[buf].formatexpr
    vim.bo[buf].formatexpr = M.expr
  end
end

local function detach(buf)
  if vim.bo[buf].formatexpr == M.expr then
    vim.bo[buf].formatexpr = vim.b[buf].whitespace_prev_formatexpr or ""
  end
  vim.b[buf].whitespace_prev_formatexpr = nil
end

function M.enable()
  vim.api.nvim_create_autocmd("FileType", {
    group = vim.api.nvim_create_augroup("whitespace.fill", {}),
    desc = "whitespace-pkg: Emacs-style fill for gq",
    callback = function(ev)
      -- After the ftplugin (and VimTeX), which run later and may set
      -- 'formatexpr'; theirs is kept for the rewrap.
      vim.schedule(function()
        if api.nvim_buf_is_valid(ev.buf) then
          attach(ev.buf)
        end
      end)
    end,
  })
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_is_loaded(buf) then
      attach(buf)
    end
  end
  local map = vim.keymap.set
  map({ "n", "x" }, "gw", gw "", { expr = true, desc = "Fill (keep cursor)" })
  map("n", "gww", gw "_", { expr = true, desc = "Fill line (keep cursor)" })
  map("n", "gwgw", gw "_", { expr = true, desc = "Fill line (keep cursor)" })
end

function M.disable()
  pcall(api.nvim_del_augroup_by_name, "whitespace.fill")
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_is_loaded(buf) then
      detach(buf)
    end
  end
  pcall(vim.keymap.del, { "n", "x" }, "gw")
  pcall(vim.keymap.del, "n", "gww")
  pcall(vim.keymap.del, "n", "gwgw")
end

return M
