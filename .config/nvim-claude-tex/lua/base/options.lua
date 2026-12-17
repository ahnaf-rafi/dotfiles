local o = vim.o
local g = vim.g

-- Line numbers, make them relative.
o.number = true
o.relativenumber = true

-- Adjust splitting behavior
o.splitbelow = true
o.splitright = true

-- Set highlight on search
o.hlsearch = false

-- Case-insensitive searching UNLESS \C or capital in search
o.incsearch = true
o.ignorecase = true
o.smartcase = true

-- Tabs and indentation
o.cindent = false
o.autoindent = true
o.smartindent = true
o.tabstop = 2
o.softtabstop = 2
o.shiftwidth = 2
o.expandtab = true

-- Enable mouse mode
o.mouse = 'a'

-- Sync clipboard between OS and Neovim. See `:help 'clipboard'`
o.clipboard = 'unnamedplus'

-- Save undo history
o.undofile = true

-- Keep signcolumn on by default
o.signcolumn = 'yes'

-- Enable break indent
o.breakindent = true

-- Break lines at
o.linebreak = true

-- Column indicators
o.colorcolumn = '81,101,121'

-- Highlight current line
o.cursorline = true

-- Disable vim folds
o.foldenable = false

-- Window borders
o.winborder = "rounded"

-- Completion options
o.completeopt = { 'menuone', 'noselect', 'popup' }

-- Some globals
g.tex_flavor = 'latex'
g.tex_comment_nospell = 1
-- g.tex_nospell = 1

-- Faster CursorHold (diagnostic floats, mini.diff refresh, ...)
o.updatetime = 300
