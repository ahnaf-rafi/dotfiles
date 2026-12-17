# nvim-claude

Neovim 0.12+ config, run with `nvc` (`NVIM_APPNAME=nvim-claude nvim`).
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
- TeX: vimtex's `<localleader>l*` maps, `<localleader>a` compile once, `<localleader>v` view, `<CR>` context menu, `<localleader>K` package docs
- Files: `-` mini.files; `<leader>tt` toggle tree-sitter highlighting
- Snippets (mini.snippets, `snippets/*.json`): `<Tab>` expands an exact prefix, else jumps to the next tabstop, else is a normal `<Tab>`; `<S-Tab>` previous tabstop; `<C-j>` expand with a fuzzy picker, `<C-c>` stop; `<C-j>` on a selection cuts it, then type a prefix and `<Tab>` to wrap it

## TeX viewer

Linux uses zathura (`zathura_simple` on Wayland or without xdotool). macOS
uses zathura by default and Skim with `NVIM_TEX_VIEWER=skim nvc file.tex`,
or set `mac_viewer = "skim"` in `plugin/vimtex.lua`.
