-- Whitespace: built-in options, then whitespace-pkg (lua/whitespace/).
local o = vim.o
local g = vim.g

-- Enable the list mode to show special characters.
o.list = true
-- Define the characters to use for specific whitespace types
o.listchars = {
  -- Tabs shown as a double arrow followed by a dot.
  tab = '»·',
  -- Leading spaces shown as a middle dot.
  lead = '·',
  -- Trailing spaces shown as a bullet point.
  trail = '•',
  -- End of line marker.
  eol = '↵',
  -- Non-breaking space marker.
  nbsp = '␣',
  -- Runs of spaces (not leading ones, `lead` wins there).
  multispace = '␣␣',
}

-- whitespace.lua options. Each can also be set per buffer through vim.b (e.g.
-- in an after/ftplugin file), or flipped with :WhitespaceToggle[!].

-- 1. Dark red background on trailing whitespace.
g.whitespace_highlight_trailing = true
-- 2. Dark green background on runs of 2+ spaces, never on indentation.
g.whitespace_highlight_multispace = true
g.whitespace_highlight_exclude_filetypes = { 'diff', 'git' }
-- 4. Strip trailing whitespace before writing.
g.whitespace_strip_on_save = true
g.whitespace_strip_exclude_filetypes = { 'diff', 'git', 'markdown' }
-- 5. `gw`/`gq` do an Emacs-style fill that keeps the indentation (in tex,
--    nvim-tex's formatexpr does the rewrap).
g.whitespace_fill = true
g.whitespace_fill_filetypes = {
  'text', 'tex', 'plaintex', 'bib', 'markdown', 'typst', 'rst', 'gitcommit',
  'mail',
}
-- Two spaces after a sentence end are kept (fill) and not highlighted (2.).
g.whitespace_sentence_end_double_space = true

-- Turn whitespace-pkg on. Remove this line to turn all of it off.
require("whitespace").setup()
