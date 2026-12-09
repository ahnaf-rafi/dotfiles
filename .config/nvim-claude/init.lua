-- Neovim config (NVIM_APPNAME=nvim-claude, alias `nvc`).
--
-- Layout:
--   lua/base/       options, keymaps, the vim.pack collector, small helpers
--   plugin/*.lua    one file per plugin or feature; each registers its plugins
--                   with Pack.add(specs, config). Move a file out to disable
--                   it.
--   after/plugin/pack.lua   installs + loads everything in one vim.pack.add()
--   after/ftplugin/ per-language settings

vim.loader.enable()

-- Leader keys must be set before any mapping is defined.
require "base"

-- Global so plugin/ files can call Pack.add without a require.
Pack = require "base.pack"
