-- Default options for nvim-tex. Override with require("nvim-tex").setup(opts).
local M = {}

---@class nvim-tex.Config
M.defaults = {
  -- "echo": messages in the command line, like vimtex. "notify": through
  -- vim.notify (popups with mini.notify, nvim-notify, ...).
  messages = "echo",

  -- Map the default keys (vimtex's layout) in TeX buffers. Set to false to
  -- map nothing, or list lhs strings in `mappings_disable` per mode.
  mappings = true,
  ---@type table<string, string[]>
  mappings_disable = {},
  mappings_prefix = "<localleader>",

  compiler = {
    -- Only latexmk for now.
    method = "latexmk",
    executable = "latexmk",
    -- Engine flag passed to latexmk (-pdf, -lualatex, -xelatex, ...).
    engine = "-pdf",
    options = {
      "-verbose",
      "-file-line-error",
      "-synctex=1",
      "-interaction=nonstopmode",
    },
    -- Passed as -outdir / -auxdir when set (relative to the main file's dir).
    out_dir = nil,
    aux_dir = nil,
    -- Save every modified buffer of the project before a compile.
    save_before = false,
  },

  quickfix = {
    -- Open the quickfix window after a failed compile.
    open_on_error = true,
    -- Also open it when there are only warnings.
    open_on_warning = false,
    -- Don't move the cursor into the quickfix window.
    keep_focus = true,
    -- Lua patterns; matching warnings/errors are dropped.
    ignore_filters = {},
  },

  view = {
    method = "zathura",
    executable = "zathura",
    -- Extra arguments for zathura.
    args = {},
    -- Clear Zathura's forward-search highlight after this many ms (0 = never).
    highlight_timeout = 1500,
    -- Focus the Zathura window after a forward search. true uses the
    -- compositor's IPC (sway or Hyprland, detected from the environment); a
    -- function(pid) does it your way.
    ---@type boolean|fun(pid: integer)
    focus = false,
    -- Forward search after each successful compile (only when Zathura is open).
    forward_after_compile = false,
  },

  indent = {
    enabled = true,
    -- Environments whose content is not indented.
    ignored_envs = { "document", "verbatim", "verbatim*", "filecontents", "filecontents*" },
    -- List-like environments: \item lines get one level, their bodies two.
    lists = { "itemize", "enumerate", "description", "thebibliography", "list" },
    -- Environments whose lines are never reindented.
    keep_envs = { "verbatim", "verbatim*", "lstlisting", "minted", "comment", "filecontents", "filecontents*" },
  },

  -- Highlight the matching delimiter (\( \), \begin/\end, \left/\right,
  -- brackets) instead of the built-in matchparen.
  matchparen = {
    enabled = true,
  },

  format = {
    -- Set 'formatexpr' so gq/gw know about \item, environments and comments.
    enabled = true,
    -- Also rewrap lines that are entirely math (vimtex never does), like
    -- text: & and \\ get no special treatment.
    math = false,
  },

  toc = {
    -- Depth shown: 0 part, 1 chapter, 2 section, 3 subsection, ...
    depth = 3,
    -- Show \label entries under their section.
    show_labels = false,
    -- Extra fzf-lua options merged into the picker call.
    fzf_opts = {},
  },

  complete = {
    -- Set 'omnifunc' in TeX buffers.
    enabled = true,
    -- Format of the menu text for citations (@key @year @author @author_short
    -- @title @type).
    bib_menu_fmt = "@year, @author_short, @title",
  },

  -- texdoc for package documentation.
  doc = { executable = "texdoc" },
}

---@type nvim-tex.Config
M.options = vim.deepcopy(M.defaults)

function M.set(opts)
  M.options = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), opts or {})
  return M.options
end

return setmetatable(M, {
  __index = function(_, k)
    return M.options[k]
  end,
})
