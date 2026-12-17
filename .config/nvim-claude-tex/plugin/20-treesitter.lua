-- Tree-sitter via nvim-treesitter (main branch: it only installs parsers and
-- queries; highlighting is Neovim's own vim.treesitter.start()).
--
-- Per-filetype switches live in `ft_options` below. In nvim-claude-tex LaTeX
-- is highlighted by tree-sitter too (there is no vimtex syntax here), and
-- nvim-tex (lua/nvim-tex) uses the same `latex` parser for its motions, text
-- objects, TOC, ... :TSToggle toggles highlighting in one buffer.

-- Rebuild parsers whenever :PackUpdate updates nvim-treesitter. This must be
-- defined before the plugin is installed/updated, so it's at the top level.
vim.api.nvim_create_autocmd("PackChanged", {
  group = vim.api.nvim_create_augroup("init_treesitter_update", {}),
  callback = function(ev)
    if ev.data.spec.name == "nvim-treesitter" and ev.data.kind == "update" then
      if not ev.data.active then
        vim.cmd.packadd "nvim-treesitter"
      end
      vim.cmd "TSUpdate"
    end
  end,
})

---@type table<string, { highlight?: boolean, indent?: boolean }>
local ft_options = {
  tex = { highlight = true }, -- no vimtex here; nvim-tex uses the parser too
  python = { indent = true },
}

-- Parsers to install up front. Others install on first use of a filetype.
-- `latex` is required by nvim-tex.
local parsers = {
  "bash",
  "bibtex",
  "julia",
  "latex",
  "lua",
  "markdown",
  "markdown_inline",
  "python",
  "query",
  "r",
  "regex",
  "toml",
  "vim",
  "vimdoc",
  "yaml",
}

Pack.add({ src = "https://github.com/nvim-treesitter/nvim-treesitter", version = "main" }, function()
  local ts = require "nvim-treesitter"

  -- Async; returns immediately. Already-installed parsers are skipped.
  ts.install(parsers)

  local function start(buf, lang, opts)
    if not pcall(vim.treesitter.start, buf, lang) then
      return false
    end
    if opts.indent then
      vim.bo[buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
    end
    return true
  end

  vim.api.nvim_create_autocmd("FileType", {
    group = vim.api.nvim_create_augroup("init_treesitter", {}),
    desc = "Start tree-sitter highlighting (installing the parser if needed)",
    callback = function(ev)
      local opts = vim.tbl_extend("keep", ft_options[ev.match] or {}, {
        highlight = true,
        indent = false,
      })
      if not opts.highlight then
        return
      end
      local lang = vim.treesitter.language.get_lang(ev.match) or ev.match
      if start(ev.buf, lang, opts) then
        return
      end
      if vim.list_contains(ts.get_available(), lang) then
        ts.install(lang):await(function()
          vim.schedule(function()
            if vim.api.nvim_buf_is_valid(ev.buf) then
              start(ev.buf, lang, opts)
            end
          end)
        end)
      end
    end,
  })

  vim.api.nvim_create_user_command("TSToggle", function()
    local buf = vim.api.nvim_get_current_buf()
    if vim.treesitter.highlighter.active[buf] then
      vim.treesitter.stop(buf)
      vim.notify "Tree-sitter highlighting off (buffer)"
    else
      start(buf, vim.treesitter.language.get_lang(vim.bo.filetype) or vim.bo.filetype, {})
      vim.notify "Tree-sitter highlighting on (buffer)"
    end
  end, { desc = "Toggle tree-sitter highlighting in this buffer" })
  vim.keymap.set("n", "<leader>tt", "<cmd>TSToggle<cr>", { desc = "Toggle tree-sitter" })
end)
