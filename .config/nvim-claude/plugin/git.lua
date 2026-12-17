-- Git.
--
--   Neogit     Magit-style status buffer: stage/unstage hunks, commit, push,
--              rebase, log, stash... (<leader>gg). Press ? inside for help.
--   diffview   side-by-side diffs and file history, used by Neogit's `d`.
--   mini.diff  hunk signs in the gutter, stage/reset hunks from the buffer
--              (replaces gitsigns).
--   mini.git   :Git command and blame.

Pack.add({
  "https://github.com/nvim-lua/plenary.nvim",
  -- Maintained fork of sindrets/diffview.nvim (same module name).
  "https://github.com/dlyongemallo/diffview.nvim",
  "https://github.com/NeogitOrg/neogit",
  "https://github.com/nvim-mini/mini.diff",
  "https://github.com/nvim-mini/mini-git", -- (repo is "mini-git": a ".git" name breaks URLs)
}, function()
  local keymap = vim.keymap.set

  require("neogit").setup {
    graph_style = "unicode",
    integrations = { diffview = true, fzf_lua = true },
  }
  keymap("n", "<leader>gg", "<cmd>Neogit<cr>", { desc = "Neogit status" })
  keymap("n", "<leader>gc", "<cmd>Neogit commit<cr>", { desc = "Commit" })
  keymap("n", "<leader>gl", "<cmd>Neogit log<cr>", { desc = "Log" })
  keymap("n", "<leader>gh", "<cmd>DiffviewFileHistory %<cr>", { desc = "File history" })
  keymap("n", "<leader>gv", "<cmd>DiffviewOpen<cr>", { desc = "Diff view (working tree)" })

  -- mini.diff: `gh{motion}` stages ("applies") hunks, `gH{motion}` resets
  -- them, and `gh` is also a hunk text object, so `ghgh` stages the hunk
  -- under the cursor. [h ]h [H ]H jump between hunks.
  local MiniDiff = require "mini.diff"
  -- Gitsigns look: thin coloured bars in the sign column instead of
  -- colouring the line numbers ('number' is the default when 'number' is on).
  MiniDiff.setup {
    view = {
      style = "sign",
      signs = { add = "▎", change = "▎", delete = "▁" },
    },
  }
  require("mini.git").setup()

  -- Keys carried over from the gitsigns setup.
  keymap("n", "]c", function()
    if vim.wo.diff then
      vim.cmd.normal { "]c", bang = true }
    else
      MiniDiff.goto_hunk "next"
    end
  end, { desc = "Next git change" })
  keymap("n", "[c", function()
    if vim.wo.diff then
      vim.cmd.normal { "[c", bang = true }
    else
      MiniDiff.goto_hunk "prev"
    end
  end, { desc = "Previous git change" })

  keymap("n", "<leader>gs", "ghgh", { remap = true, desc = "Stage hunk" })
  keymap("x", "<leader>gs", "gh", { remap = true, desc = "Stage selection" })
  keymap("n", "<leader>gr", "gHgh", { remap = true, desc = "Reset hunk" })
  keymap("x", "<leader>gr", "gH", { remap = true, desc = "Reset selection" })
  keymap("n", "<leader>gS", function()
    MiniDiff.do_hunks(0, "apply")
  end, { desc = "Stage buffer" })
  keymap("n", "<leader>gR", function()
    MiniDiff.do_hunks(0, "reset")
  end, { desc = "Reset buffer" })
  keymap("n", "<leader>gp", function()
    MiniDiff.toggle_overlay(0)
  end, { desc = "Toggle inline diff overlay" })
  keymap("n", "<leader>gb", "<cmd>vertical Git blame -- %<cr>", { desc = "Blame" })
  keymap({ "n", "x" }, "<leader>gi", MiniGit.show_at_cursor, { desc = "Git info at cursor" })
end)
