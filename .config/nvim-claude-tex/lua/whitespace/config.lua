-- whitespace-pkg options.
--
-- Every option is a variable named `whitespace_<name>`. It is read when it is
-- needed (on redraw, on save, on `gq`), from `vim.b` first and then `vim.g`,
-- so a buffer can override the global value and changes apply immediately:
--
--   vim.g.whitespace_strip_on_save = false   -- everywhere
--   vim.b.whitespace_strip_on_save = false   -- this buffer only
--
-- Set the global values in lua/base/whitespace.lua.

local M = {}

---@class whitespace.Options
M.defaults = {
  -- 1. Highlight trailing whitespace (WhitespaceTrailing, dark red).
  highlight_trailing = true,
  -- 2. Highlight runs of 2+ spaces after the first non-blank character of a
  --    line (WhitespaceMultispace, dark green). Indentation is never marked.
  highlight_multispace = true,
  -- Filetypes where neither highlight is drawn. Only normal file buffers
  -- (buftype "") are ever highlighted, so help, terminals, pickers etc. are
  -- already skipped.
  highlight_exclude_filetypes = { "diff", "git" },
  -- 4. Strip trailing whitespace before every write.
  strip_on_save = true,
  -- Filetypes never stripped on save. Markdown uses two trailing spaces as
  -- a hard line break.
  strip_exclude_filetypes = { "diff", "git", "markdown" },
  -- 5. Make `gw` and `gq` use the Emacs-style fill in these filetypes. The
  --    rewrap uses the buffer's own 'formatexpr' when it has one (VimTeX's).
  fill = true,
  fill_filetypes = {
    "text", "tex", "plaintex", "bib", "markdown", "typst", "rst",
    "gitcommit", "mail",
  },
  -- Like Emacs' `sentence-end-double-space`: after . ? or ! (plus closing
  -- quotes/brackets), 2+ spaces become exactly two and the multispace
  -- highlight leaves such a pair alone. With false, every run becomes one
  -- space.
  sentence_end_double_space = true,
}

--- Read option `name` for buffer `buf` (0 or nil: current buffer).
---@param name string
---@param buf? integer
---@return any
function M.get(name, buf)
  local key = "whitespace_" .. name
  local value = vim.b[buf or 0][key]
  if value == nil then
    value = vim.g[key]
  end
  if value == nil then
    value = M.defaults[name]
  end
  return value
end

--- Is buffer `buf`'s filetype in the list option `name`?
---@param name string
---@param buf integer
---@return boolean
function M.ft_in(name, buf)
  return vim.list_contains(M.get(name, buf) or {}, vim.bo[buf].filetype)
end

return M
