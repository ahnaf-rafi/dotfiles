# nvim-claude-tex

Copy of nvim-claude where vimtex is replaced by this config's own LaTeX
plugin, `lua/nvim-tex` (Lua + tree-sitter). Run with `nvct`
(`NVIM_APPNAME=nvim-claude-tex nvim`). See "TeX" below.

Neovim 0.12+ config.
Languages, in priority order: LaTeX, BibTeX, Julia, Python, R.

## Layout

```
init.lua                  leader keys, options, makes `Pack` global
lua/base/                 options, keymaps, diagnostics, pack.lua, repl.lua
plugin/*.lua              one file per plugin/feature; each calls Pack.add()
after/plugin/pack.lua     Pack.load(): one vim.pack.add() for everything
after/ftplugin/*.lua      per-filetype settings
nvim-pack-lock.json       exact plugin revisions (written by vim.pack)
```

## Plugins via `Pack.add`

In a `plugin/` file:

```lua
vim.g.some_plugin_option = 1            -- globals: set before the plugin loads
Pack.add("https://github.com/owner/repo", function()
  require("repo").setup {}              -- runs after every plugin is loaded
end)
```

`specs` can be a string, a `vim.pack.Spec` (`{ src = ..., version = ... }`)
or a list of them. Nothing installs until `after/plugin/pack.lua` runs one
`vim.pack.add(..., { confirm = false })`, so a fresh machine installs all
plugins without asking. Config functions then run in file order, which is
why some files have number prefixes.

To disable something, move its file out of `plugin/`. The plugin stays on
disk until `:PackClean`.

| Command | What it does |
| --- | --- |
| `:PackUpdate [names]` | fetch updates, review, `:w` to apply |
| `:PackStatus` | review buffer without fetching |
| `:PackRestore` | reset all plugins to the lockfile |
| `:PackClean[!]` | delete plugins no `plugin/` file registers |
| `:PackList` | which file registered which plugin |

## Language servers

| Language | Server | Install |
| --- | --- | --- |
| LaTeX, BibTeX | texlab | system package (`pacman -S texlab`, `brew install texlab`) |
| Julia | LanguageServer.jl | `:LspInstallExtras` |
| Python | basedpyright + ruff | mason.nvim, automatically |
| R | languageserver | `:LspInstallExtras` |
| Lua (this config) | lua-language-server | mason.nvim, automatically |

## Keys worth knowing

Leader is `<Space>`, local leader is `<Space>m`.

- Find: `<leader><leader>` files, `<leader>sg` grep, `<leader>bb` buffers, `<leader>fr` recent
- LSP: `K` hover, `gd` definition, `grr` references, `grn`/`<leader>lr` rename, `gra`/`<leader>la` actions, `<leader>lf` format
- Git: `<leader>gg` Neogit, `]c`/`[c` hunks, `<leader>gs`/`gr` stage/reset hunk, `<leader>gp` inline diff, `<leader>gb` blame
- REPL (Julia/Python/R): `<localleader>r` open, `l` line, `p` paragraph, `c` cell (`# %%`), `s` motion/selection
- TeX: nvim-tex with vimtex's `<localleader>l*` maps (`ll` continuous, `lL` once, `lv` view, `lt` TOC), `<localleader>a` compile once, `<localleader>v` view, `<localleader>K` package docs
- Files: `-` mini.files; `<leader>tt` toggle tree-sitter highlighting
- Snippets (mini.snippets, `snippets/*.json`): `<Tab>` expands an exact prefix, else jumps to the next tabstop, else is a normal `<Tab>`; `<S-Tab>` previous tabstop; `<C-j>` expand with a fuzzy picker, `<C-c>` stop; `<C-j>` on a selection cuts it, then type a prefix and `<Tab>` to wrap it

## TeX (nvim-tex)

`lua/nvim-tex` is a vimtex replacement built on the tree-sitter `latex`
parser; it is configured in `plugin/nvim-tex.lua` (all options:
`lua/nvim-tex/config.lua`). `:checkhealth nvim-tex` checks the tools.

- Compile: latexmk, `<localleader>ll` continuous (toggle), `<localleader>lL`
  or `<localleader>a` once, errors/warnings in the quickfix list.
- View (`<localleader>v`): Zathura, Wayland friendly (no xdotool). Forward search goes over
  D-Bus to the Zathura we started; its highlight clears itself after
  `view.highlight_timeout` ms. Ctrl+click in Zathura jumps back here.
  `view.focus = true` focuses Zathura after a forward search (sway/Hyprland).
- TOC: `<localleader>lt` in fzf-lua.
- Text objects `ie ae ic ac i$ a$ id ad iP aP im am`; motions `]] [[ ][ []
  ]m [m ]M [M ]n [n ]N [N ]/ [/ %`; edits `cse dse tse csc dsc tsc cs$ ds$
  ts$ csd dsd tsd tsf`, insert-mode `]]` closes the environment.
- Indent and `gq`/`gw` follow the old vimtex rules (ignored environments,
  no delimiter indent, `\item` handling).
- Not yet: macOS/Skim, the `<CR>` context menu, folding, BibTeX/biber log
  parsing.
