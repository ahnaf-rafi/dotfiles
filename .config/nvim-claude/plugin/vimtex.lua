-- vimtex. Buffer-local settings and mappings are in after/ftplugin/tex.lua.
-- All g:vimtex_* options must be set before vimtex loads, which happens in
-- after/plugin/pack.lua, so plain assignments here are fine.

local g = vim.g

-- Viewer ---------------------------------------------------------------------
--
-- Linux: zathura. The full `zathura` method needs xdotool (X11 only), so on
--   Wayland or without xdotool use `zathura_simple`.
-- macOS: zathura by default; Skim when NVIM_TEX_VIEWER=skim (or set
--   `mac_viewer` below). Example: `NVIM_TEX_VIEWER=skim nvc paper.tex`
local mac_viewer = "zathura"

local function viewer()
  local choice = vim.env.NVIM_TEX_VIEWER
  local sysname = vim.uv.os_uname().sysname

  if sysname == "Darwin" then
    choice = choice or mac_viewer
    if choice == "skim" then
      g.vimtex_view_skim_sync = 1 -- forward search after each compile
      g.vimtex_view_skim_activate = 1 -- bring Skim to front
      return "skim"
    end
    return "zathura_simple"
  end

  -- Linux and everything else.
  local x11 = vim.env.DISPLAY and not vim.env.WAYLAND_DISPLAY
  if x11 and vim.fn.executable "xdotool" == 1 then
    return "zathura"
  end
  return "zathura_simple"
end

g.vimtex_view_method = viewer()

-- Mappings -------------------------------------------------------------------
g.vimtex_mappings_prefix = "<localleader>"
-- Keep K for LSP hover; vimtex's package docs are on <localleader>K instead.
g.vimtex_mappings_disable = { n = { "K" } }

-- Indentation ----------------------------------------------------------------
g.vimtex_indent_ignored_envs = {
  "document",
  "frame",
  "theorem", "thm",
  "corollary", "cor",
  "lemma", "lem",
  "definition", "def",
  "assumption", "asm",
  "remark", "rem",
  "example", "eg",
  "notation", "note",
  "problem",
  "solution",
  "proof",
  "subappendices",
  "verbatim", "verbatim*",
  "filecontents", "filecontents*",
}
-- Don't indent inside delimiters.
g.vimtex_indent_delims = {
  open = {},
  close = {},
  close_indented = 0,
  include_modified_math = 0,
}

-- Syntax, folding, formatting ------------------------------------------------
g.vimtex_syntax_conceal_disable = 1
g.vimtex_fold_enabled = 0
-- gq uses vimtex's formatter, which knows not to join \item lines, etc.
g.vimtex_format_enabled = 1

-- Compiler / quickfix (from lervag's setup) ----------------------------------
-- Don't pop open the quickfix window for warnings; errors still open it.
g.vimtex_quickfix_open_on_warning = 0
g.vimtex_quickfix_ignore_filters = { "Generic hook" }

-- Completion and docs (from lervag's setup) ----------------------------------
-- Nicer citation menu: year, short author list, title.
g.vimtex_complete_bib = { simple = 1, menu_fmt = "@year, @author_short, @title" }
-- <localleader>K opens package docs with texdoc.
g.vimtex_doc_handlers = { "vimtex#doc#handlers#texdoc" }

-- Table of contents (<localleader>lt) ----------------------------------------
g.vimtex_toc_config = {
  split_pos = "vert leftabove",
  split_width = 50,
  show_help = 0,
}

-- After an inverse search (click in the PDF) center the cursor line.
vim.api.nvim_create_autocmd("User", {
  group = vim.api.nvim_create_augroup("init_vimtex", {}),
  pattern = "VimtexEventViewReverse",
  desc = "vimtex: center view after inverse search",
  command = "normal! zvzz",
})

Pack.add "https://github.com/lervag/vimtex"
