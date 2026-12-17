Pack.add("https://github.com/ellisonleao/gruvbox.nvim", function()
  vim.o.background = "dark"
  require("gruvbox").setup { contrast = "hard" }
  vim.cmd.colorscheme "gruvbox"
end)

-- LaTeX: the latex highlight query tags \begin, \end, \section, ... as
-- @module, which gruvbox shows as plain text. Make them stand out like
-- vimtex's (Statement). Re-applied whenever the colorscheme changes.
local function tex_highlights()
  vim.api.nvim_set_hl(0, "@module.latex", { link = "Statement" })
end
tex_highlights()
vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("init_tex_highlights", {}),
  desc = "LaTeX: \\begin/\\end/\\section as Statement",
  callback = tex_highlights,
})
