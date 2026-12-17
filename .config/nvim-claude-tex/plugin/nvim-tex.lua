-- nvim-tex: this config's own LaTeX plugin (lua/nvim-tex), a Lua +
-- tree-sitter take on vimtex. It replaces vimtex here; nvim-claude keeps
-- vimtex. Buffer-local settings and extra mappings are in
-- after/ftplugin/tex.lua. All options: lua/nvim-tex/config.lua.
--
-- It needs the tree-sitter `latex` parser (installed by
-- plugin/20-treesitter.lua). :checkhealth nvim-tex checks the rest.
--
-- Keys (vimtex's layout, <localleader> = " m"):
--   <localleader>ll  continuous compile (toggle)  <localleader>lL  compile once
--   <localleader>lk  stop                         <localleader>le  quickfix
--   <localleader>lo  compiler output              <localleader>lg  status
--   <localleader>lc  clean (lC: full clean)       <localleader>lv  view (also <localleader>v)
--   <localleader>lt  TOC (fzf-lua)                <localleader>li  info
--   ie/ae ic/ac i$/a$ id/ad iP/aP im/am           text objects
--   ]] [[ ][ [] ]m [m ]M [M ]n [n ]N [N ]/ [/ %   motions
--   cse dse tse csc dsc tsc cs$ ds$ ts$ csd dsd tsd tsf, insert ]]

require("nvim-tex").setup {
  -- K stays LSP hover; texdoc is on <localleader>K.
  mappings_prefix = "<localleader>",

  compiler = {
    engine = "-pdf",
  },

  -- From the old vimtex setup: don't open the quickfix window for warnings
  -- (errors still open it), and drop "Generic hook" warnings.
  quickfix = {
    open_on_error = true,
    open_on_warning = false,
    ignore_filters = { "Generic hook" },
  },

  view = {
    -- Clear Zathura's forward-search highlight after 1.5 s (0 = keep it).
    highlight_timeout = 1500,
    -- true: focus Zathura after a forward search (swaymsg on sway).
    focus = false,
  },

  indent = {
    -- Same list as g:vimtex_indent_ignored_envs had. Delimiters never indent.
    ignored_envs = {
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
    },
  },

  -- gq/gw also rewrap lines that are all math, like text (& and \\ get no
  -- special treatment). vimtex has no such option; it always skips math.
  format = {
    math = true,
  },

  toc = {
    depth = 3,
  },

  complete = {
    -- Same citation menu as the vimtex setup.
    bib_menu_fmt = "@year, @author_short, @title",
  },
}

-- After an inverse search (Ctrl+click in Zathura) nvim-tex already centers
-- the line (zvzz). Hook more onto it here if you like:
-- vim.api.nvim_create_autocmd("User", { pattern = "NvimTexInverseSearch", ... })
