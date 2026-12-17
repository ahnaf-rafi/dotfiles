-- Snippets with mini.snippets. The collection in snippets/<lang>.json was
-- converted from the Emacs yasnippet files in ~/.config/emacs/snippets.
--
-- Keys (insert mode):
--   <Tab>          expand if the word before the cursor is exactly a snippet
--                  prefix, else jump to the next tabstop, else a plain <Tab>
--   <S-Tab>        previous tabstop
--   <C-j>          expand; with no exact match, pick from fuzzy matches
--   <C-l> / <C-h>  next / previous tabstop
--   <C-c>          stop the snippet session
--
-- Wrapping a selection (yasnippet's `%`): select text, press <C-j>. The
-- selection is cut and you're in insert mode; type a prefix (eq, bb, frac,
-- ...) and press <C-j>. The cut text lands where $TM_SELECTED_TEXT is.

Pack.add("https://github.com/nvim-mini/mini.snippets", function()
  local snippets = require "mini.snippets"

  -- Text cut by the visual <C-j> below, used once by the next expansion.
  -- mini.snippets' default reads $TM_SELECTED_TEXT from the unnamed register,
  -- which would paste the last yank into every snippet; this keeps it empty
  -- unless you expanded from a selection.
  local selected = nil

  local function insert(snippet)
    local text = selected or ""
    selected = nil
    return snippets.default_insert(snippet, { lookup = { TM_SELECTED_TEXT = text } })
  end

  -- TeX snippets live in tex.json. Treesitter may report the language as
  -- "latex", and org files reuse them (as yasnippet's org-mode did).
  local tex = { "**/tex.json", "**/tex.lua" }
  local lang_patterns = {
    latex = tex,
    plaintex = tex,
    org = { "**/tex.json", "**/org.json" },
  }

  snippets.setup {
    snippets = {
      snippets.gen_loader.from_lang { lang_patterns = lang_patterns },
    },
    expand = { insert = insert },
  }

  -- Supertab-style <Tab>: exact prefixes only, so a <Tab> after ordinary
  -- text never opens a fuzzy picker.
  local function match_exact(snips)
    return snippets.default_match(snips, { pattern_fuzzy = "" })
  end
  -- (Not an <expr> mapping: snippet expansion edits the buffer, which
  -- isn't allowed while an <expr> mapping is evaluated.)
  -- Defined as a <Plug> so <Tab> has a plain-text right-hand side, which
  -- julia-vim needs to chain its LaTeX-to-Unicode <Tab> to this one.
  vim.keymap.set("i", "<Plug>(snippet-tab)", function()
    if #snippets.expand { match = match_exact, insert = false } > 0 then
      snippets.expand { match = match_exact }
    elseif snippets.session.get() then
      snippets.session.jump "next"
    else
      vim.api.nvim_feedkeys(vim.keycode "<Tab>", "ni", false)
    end
  end)
  vim.keymap.set("i", "<Tab>", "<Plug>(snippet-tab)", {
    desc = "Expand snippet, next tabstop, or <Tab>",
  })
  vim.keymap.set("i", "<S-Tab>", function()
    if snippets.session.get() then
      snippets.session.jump "prev"
    end
  end, { desc = "Previous snippet tabstop" })

  vim.keymap.set("x", "<C-j>", function()
    selected = nil
    vim.api.nvim_create_autocmd("TextYankPost", {
      once = true,
      callback = function()
        -- For whole lines, drop their common indent; the snippet sets its own.
        local lines = vim.v.event.regcontents
        local indent = vim.v.event.regtype == "V" and math.huge or 0
        for _, l in ipairs(lines) do
          if indent > 0 and l:find "%S" then
            indent = math.min(indent, #l:match "^%s*")
          end
        end
        if indent == math.huge then
          indent = 0
        end
        selected = table.concat(
          vim.tbl_map(function(l)
            return l:sub(indent + 1)
          end, lines),
          "\n"
        )
      end,
    })
    return '"sc'
  end, { expr = true, desc = "Cut selection for a snippet" })

  -- Forget a cut selection if you leave insert mode without expanding.
  vim.api.nvim_create_autocmd("InsertLeave", {
    callback = function()
      if not snippets.session.get() then
        selected = nil
      end
    end,
  })
end)
