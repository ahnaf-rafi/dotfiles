-- mini.nvim modules, each installed from its own standalone repo so only the
-- modules in use are on disk. Git hunks (mini.diff, mini.git) are added in
-- plugin/git.lua and completion (mini.completion) in plugin/35-completion.lua.
-- To try another module, add its repo here and call its setup() below.

Pack.add({
  "https://github.com/nvim-mini/mini.icons",
  "https://github.com/nvim-mini/mini.notify",
  "https://github.com/nvim-mini/mini.statusline",
  "https://github.com/nvim-mini/mini.ai",
  "https://github.com/nvim-mini/mini.pairs",
  "https://github.com/nvim-mini/mini.surround",
  "https://github.com/nvim-mini/mini.files",
  "https://github.com/nvim-mini/mini.clue",
}, function()
  local keymap = vim.keymap.set

  -- Icons (also used by fzf-lua and the statusline).
  require("mini.icons").setup()
  MiniIcons.mock_nvim_web_devicons()

  -- Notifications + LSP progress in the corner.
  require("mini.notify").setup()
  vim.notify = MiniNotify.make_notify()
  keymap("n", "<leader>nh", MiniNotify.show_history, { desc = "Notification history" })

  require("mini.statusline").setup()

  -- Extra text objects: a/i + ( [ { q (quotes) f (function call) a (argument) ...
  require("mini.ai").setup()

  -- Auto pairs. Disabled in TeX buffers, which use their own pairing
  -- (after/ftplugin/tex.lua sets vim.b.minipairs_disable).
  require("mini.pairs").setup()

  -- Surround with tpope/vim-surround style keys: ys, ds, cs, and S in visual.
  require("mini.surround").setup {
    mappings = {
      add = "ys",
      delete = "ds",
      find = "",
      find_left = "",
      highlight = "",
      replace = "cs",
      suffix_last = "",
      suffix_next = "",
    },
    search_method = "cover_or_next",
  }
  vim.keymap.del("x", "ys")
  keymap("x", "S", [[:<C-u>lua MiniSurround.add('visual')<CR>]], { silent = true })
  keymap("n", "yss", "ys_", { remap = true })

  -- File explorer (replaces oil.nvim). `-` opens it at the current file.
  require("mini.files").setup { windows = { preview = true } }
  keymap("n", "-", function()
    local path = vim.api.nvim_buf_get_name(0)
    MiniFiles.open(vim.uv.fs_stat(path) and path or nil)
  end, { desc = "File explorer" })

  -- Key hints after a pause (which-key style).
  local miniclue = require "mini.clue"
  miniclue.setup {
    triggers = {
      { mode = "n", keys = "<Leader>" },
      { mode = "x", keys = "<Leader>" },
      { mode = "n", keys = "g" },
      { mode = "x", keys = "g" },
      { mode = "n", keys = "[" },
      { mode = "n", keys = "]" },
      { mode = "n", keys = "z" },
      { mode = "n", keys = "<C-w>" },
      { mode = "n", keys = "'" },
      { mode = "n", keys = "`" },
      { mode = "n", keys = '"' },
      { mode = "i", keys = "<C-r>" },
    },
    clues = {
      { mode = "n", keys = "<Leader>b", desc = "+buffer" },
      { mode = "n", keys = "<Leader>f", desc = "+file/find" },
      { mode = "n", keys = "<Leader>g", desc = "+git" },
      { mode = "n", keys = "<Leader>l", desc = "+lsp" },
      { mode = "n", keys = "<Leader>m", desc = "+local (filetype)" },
      { mode = "n", keys = "<Leader>s", desc = "+search" },
      { mode = "n", keys = "<Leader>t", desc = "+toggle" },
      { mode = "n", keys = "<Leader>w", desc = "+window" },
      miniclue.gen_clues.builtin_completion(),
      miniclue.gen_clues.g(),
      miniclue.gen_clues.marks(),
      miniclue.gen_clues.registers(),
      miniclue.gen_clues.windows(),
      miniclue.gen_clues.z(),
    },
    window = { delay = 400 },
  }
end)
