-- Basic options and keybindings.
require("base")

vim.pack.add({
  -- Files
  { src = "https://github.com/stevearc/oil.nvim" },

  {src = "https://github.com/nvim-mini/mini.pairs"},

  {
      src = "https://github.com/nvim-mini/mini.surround",
      -- version = false,
      -- event = "VeryLazy",
      -- config = function()
      --   -- Set up mini.surround to emulate tpope/vim-surround.
      --   require('mini.surround').setup({
      --     mappings = {
      --       add = 'ys',
      --       delete = 'ds',
      --       find = '',
      --       find_left = '',
      --       highlight = '',
      --       replace = 'cs',
      --       update_n_lines = '',
      --       -- Add this to avoid extended mappings.
      --       -- suffix_last = '',
      --       -- suffix_next = '',
      --     },
      --     search_method = 'cover_or_next',
      --   })


      --  -- Remap adding surrounding to Visual mode selection
      --  vim.keymap.del('v', 'ys')
      --  vim.keymap.set(
	      --    'v', 'S', [[:<C-u>lua MiniSurround.add('visual')<CR>]], { silent = true }
	      --  )

	      --  -- Make special mapping for "add surrounding for line"
	      --  vim.keymap.set('n', 'yss', 'ys_', { remap = true })
	      --end
      },


  -- Git
  -- { src = "" },
  -- Snippets
  { src = "https://github.com/L3MON4D3/LuaSnip" },

  -- Julia
  { src = "https://github.com/JuliaEditorSupport/julia-vim" },

  -- REPLs
  { src = "https://github.com/jpalardy/vim-slime"},
  -- vim.g.slime_target = "tmux"

  -- Maybe
  -- { src = "https://github.com/folke/which-key.nvim"}
})
