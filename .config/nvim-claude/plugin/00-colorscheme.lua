Pack.add("https://github.com/ellisonleao/gruvbox.nvim", function()
  vim.o.background = "dark"
  require("gruvbox").setup { contrast = "hard" }
  vim.cmd.colorscheme "gruvbox"
end)
