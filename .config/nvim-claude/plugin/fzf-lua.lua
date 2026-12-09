Pack.add("https://github.com/ibhagwan/fzf-lua", function()
  local FzfLua = require "fzf-lua"
  local keymap = vim.keymap.set
  local nv = { "n", "v" }

  -- Returns a function so it can be passed straight to keymap.
  local function files(opts)
    return function()
      FzfLua.files(opts)
    end
  end

  FzfLua.setup()
  -- Use fzf-lua for vim.ui.select (code actions, Neogit prompts, ...).
  FzfLua.register_ui_select()

  local function map(lhs, rhs, desc)
    keymap(nv, lhs, rhs, { silent = true, desc = desc })
  end

  -- Files and buffers (same keys as the main config).
  map("<leader><leader>", FzfLua.files, "Find file")
  map("<leader>ff", files { no_ignore = true }, "Find file (incl. ignored)")
  map("<leader>fp", files { cwd = "~/dotfiles/" }, "Find file in dotfiles")
  map("<leader>fH", files { cwd = "~/" }, "Find file in home")
  map("<leader>fr", FzfLua.oldfiles, "Recent files")
  map("<leader>bb", FzfLua.buffers, "Buffers")

  -- Search
  map("<leader>sg", FzfLua.live_grep, "Live grep")
  map("<leader>sw", FzfLua.grep_cword, "Grep word under cursor")
  map("<leader>sh", FzfLua.helptags, "Help tags")
  map("<leader>sk", FzfLua.keymaps, "Keymaps")
  map("<leader>sr", FzfLua.resume, "Resume last picker")
  map("<leader>sd", FzfLua.diagnostics_document, "Diagnostics (buffer)")
  map("<leader>sD", FzfLua.diagnostics_workspace, "Diagnostics (workspace)")
  map("<leader>ss", FzfLua.lsp_document_symbols, "LSP symbols (buffer)")
  map("<leader>sS", FzfLua.lsp_live_workspace_symbols, "LSP symbols (workspace)")
end)
