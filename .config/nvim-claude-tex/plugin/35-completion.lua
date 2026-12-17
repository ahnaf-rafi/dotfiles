-- Completion with mini.completion: LSP items as you type, with docs and
-- signature help in floating windows. When no LSP item fits, it falls back
-- to <C-n> (buffer words), or to nvim-tex's omnifunc in TeX buffers
-- (see after/ftplugin/tex.lua).
--
-- Keys: <C-n>/<C-p> move, <C-y> accept, <C-e> cancel; <C-Space> forces it.

Pack.add("https://github.com/nvim-mini/mini.completion", function()
  -- Defaults: LSP items via 'completefunc' (set in every buffer), so each
  -- buffer's 'omnifunc' stays free for the fallback (nvim-tex in TeX buffers).
  require("mini.completion").setup()

  -- Advertise mini.completion's capabilities to every server.
  vim.lsp.config("*", { capabilities = MiniCompletion.get_lsp_capabilities() })

  vim.keymap.set("i", "<C-Space>", MiniCompletion.complete_twostage, { desc = "Complete" })
end)
