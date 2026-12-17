-- Language servers. Server definitions (cmd, filetypes, root markers) come
-- from nvim-lspconfig's lsp/ directory; this file only adds settings and
-- enables them with vim.lsp.enable().
--
--   LaTeX/BibTeX  texlab                 system package (pacman/brew)
--   Julia         LanguageServer.jl      :LspInstallExtras
--   Python        basedpyright + ruff    installed by mason.nvim on startup
--   R             languageserver         :LspInstallExtras
--   Lua           lua-language-server    installed by mason.nvim on startup
--
-- Neovim 0.12 already maps K (hover), grn (rename), gra (code action),
-- grr (references), gri (implementation), grt (type definition),
-- gO (document symbols) and <C-s> (signature help, insert mode).

local servers = { "texlab", "julials", "basedpyright", "ruff", "r_language_server", "lua_ls" }

-- mason.nvim installs these into stdpath("data")/mason/bin and puts that on
-- PATH. Only tools that are awkward to get otherwise go here.
local mason_tools = { "basedpyright", "ruff", "lua-language-server" }

Pack.add({
  "https://github.com/neovim/nvim-lspconfig",
  "https://github.com/mason-org/mason.nvim",
}, function()
  -- mason: install missing tools in the background -------------------------
  require("mason").setup()
  local registry = require "mason-registry"
  registry.refresh(function()
    for _, name in ipairs(mason_tools) do
      local ok, pkg = pcall(registry.get_package, name)
      if ok and not pkg:is_installed() and not pkg:is_installing() then
        vim.notify("mason: installing " .. name)
        pkg:install()
      end
    end
  end)

  -- Server settings ---------------------------------------------------------
  vim.lsp.config("texlab", {
    settings = {
      texlab = {
        -- nvim-tex owns compiling and the viewer.
        build = { onSave = false, forwardSearchAfter = false },
        chktex = { onOpenAndSave = false, onEdit = false },
        bibtexFormatter = "texlab",
      },
    },
  })

  vim.lsp.config("basedpyright", {
    settings = {
      basedpyright = {
        analysis = {
          -- basedpyright's default ("recommended") is very strict.
          typeCheckingMode = "standard",
        },
      },
    },
  })

  -- Lua, for editing this config. Knows the vim.* API through $VIMRUNTIME;
  -- plugin sources are left out of the library to keep the server fast.
  vim.lsp.config("lua_ls", {
    settings = {
      Lua = {
        runtime = { version = "LuaJIT" },
        workspace = {
          library = { vim.env.VIMRUNTIME },
          checkThirdParty = false,
        },
        -- `Pack` is the global defined in init.lua.
        diagnostics = { globals = { "vim", "Pack" } },
        telemetry = { enable = false },
      },
    },
  })

  vim.lsp.config("ruff", {
    -- ruff logs INFO lines to stderr, which end up as errors in lsp.log.
    init_options = { settings = { logLevel = "warn" } },
    on_attach = function(client)
      -- Let basedpyright answer hover requests.
      client.server_capabilities.hoverProvider = false
    end,
  })

  vim.lsp.enable(servers)

  -- Buffer-local extras on attach ------------------------------------------
  vim.api.nvim_create_autocmd("LspAttach", {
    group = vim.api.nvim_create_augroup("init_lsp", {}),
    callback = function(args)
      local function map(mode, lhs, rhs, desc)
        vim.keymap.set(mode, lhs, rhs, { buffer = args.buf, desc = desc })
      end
      map("n", "gd", vim.lsp.buf.definition, "Go to definition")
      map("n", "gD", vim.lsp.buf.declaration, "Go to declaration")
      map({ "n", "x" }, "<leader>lf", function()
        vim.lsp.buf.format { async = true }
      end, "Format")
      map("n", "<leader>la", vim.lsp.buf.code_action, "Code action")
      map("n", "<leader>lr", vim.lsp.buf.rename, "Rename")
      map("n", "<leader>ld", vim.diagnostic.open_float, "Line diagnostics")
      map("n", "<leader>lh", function()
        vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled { bufnr = 0 }, { bufnr = 0 })
      end, "Toggle inlay hints")
    end,
  })

  vim.keymap.set("n", "<leader>lq", "<cmd>checkhealth vim.lsp<cr>", { desc = "LSP status" })
end)

-- One-time installs that mason doesn't cover well --------------------------
--
-- LanguageServer.jl goes into the shared environment @nvim-lspconfig, which
-- is where lspconfig's julials looks for it. The R languageserver package
-- goes into your user library.
vim.api.nvim_create_user_command("LspInstallExtras", function()
  local script = table.concat({
    "echo '==> Julia: LanguageServer.jl (@nvim-lspconfig)'",
    [[julia --project=@nvim-lspconfig -e 'using Pkg; Pkg.add(["LanguageServer", "SymbolServer", "StaticLint"]); Pkg.instantiate()']],
    "echo '==> R: languageserver'",
    [[Rscript -e 'dir.create(Sys.getenv("R_LIBS_USER"), recursive = TRUE, showWarnings = FALSE); install.packages("languageserver", lib = Sys.getenv("R_LIBS_USER"), repos = "https://cloud.r-project.org")']],
    "echo '==> done'",
  }, " && ")
  vim.cmd "botright new"
  vim.fn.jobstart({ "sh", "-c", script }, { term = true })
end, { desc = "Install the Julia and R language servers" })
