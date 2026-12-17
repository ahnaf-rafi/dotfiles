-- REPLs for Julia, Python and R with vim-slime, sending to a Neovim terminal.
--
--   <localleader>r   open a REPL for this filetype in a split (and connect)
--   <localleader>l   send line            <localleader>p  send paragraph
--   <localleader>c   send cell (# %%)     <localleader>s  send motion/selection
--   <C-c><C-c>       slime's default: send paragraph / selection
--   <C-c>v           pick a different terminal (e.g. one you opened yourself)
--
-- Cells are delimited by lines starting with `# %%` (works in all three).
-- To use tmux instead, set vim.g.slime_target = "tmux".

vim.g.slime_target = "neovim"
vim.g.slime_bracketed_paste = 1
vim.g.slime_cell_delimiter = [[^\s*#\s*%%]]
vim.g.slime_suggest_default = 1

Pack.add("https://github.com/jpalardy/vim-slime", function()
  vim.api.nvim_create_autocmd("FileType", {
    group = vim.api.nvim_create_augroup("init_repl", {}),
    pattern = { "julia", "python", "r" },
    desc = "REPL mappings",
    callback = function(ev)
      local function map(mode, lhs, rhs, desc)
        vim.keymap.set(mode, lhs, rhs, { buffer = ev.buf, desc = desc })
      end
      map("n", "<localleader>r", function()
        require("base.repl").open()
      end, "Open REPL")
      map("n", "<localleader>l", "<Plug>SlimeLineSend", "Send line")
      map("n", "<localleader>p", "<Plug>SlimeParagraphSend", "Send paragraph")
      map("n", "<localleader>c", "<Plug>SlimeSendCell", "Send cell")
      map("n", "<localleader>s", "<Plug>SlimeMotionSend", "Send motion")
      map("x", "<localleader>s", "<Plug>SlimeRegionSend", "Send selection")
      map("n", "]x", function()
        vim.fn.search(vim.g.slime_cell_delimiter, "W")
      end, "Next cell")
      map("n", "[x", function()
        vim.fn.search(vim.g.slime_cell_delimiter, "bW")
      end, "Previous cell")
    end,
  })
end)
