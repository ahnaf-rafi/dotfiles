-- 'indentexpr' for LaTeX, following vimtex's rules:
--   * the body of an environment is indented one level, except for
--     `indent.ignored_envs` (document, proof, theorem-like, ...);
--   * in list environments \item lines are one level in and the lines that
--     continue an item two levels;
--   * \end{..} lines line up with their \begin{..};
--   * brackets/delimiters don't indent (as with your vimtex setup);
--   * lines inside `indent.keep_envs` (verbatim, ...) are never touched.
-- It scans the text above the line instead of the syntax tree, so it also
-- works while you type an unfinished \begin.
local config = require "nvim-tex.config"

local M = {}

local api = vim.api

local function set(list)
  local s = {}
  for _, v in ipairs(list or {}) do
    s[v] = true
  end
  return s
end

local function strip(line)
  -- Remove comments (but not \%).
  return (line:gsub("\\%%", "  "):gsub("%%.*$", ""))
end

--- Innermost environment still open before line `lnum` (1-based).
---@return { name: string, lnum: integer, item: boolean }?
local function open_env(buf, lnum)
  local first = math.max(1, lnum - 2000)
  local lines = api.nvim_buf_get_lines(buf, first - 1, lnum - 1, false)
  local stack = {}
  for i, raw in ipairs(lines) do
    local l = strip(raw)
    for kind, name in l:gmatch "\\(%a+)%s*{([^}]*)}" do
      if kind == "begin" then
        stack[#stack + 1] = { name = name, lnum = first + i - 1, item = false }
      elseif kind == "end" then
        -- Pop up to the matching begin (tolerates unbalanced input).
        for j = #stack, 1, -1 do
          if stack[j].name == name then
            for _ = j, #stack do
              stack[#stack] = nil
            end
            break
          end
        end
      end
    end
    if #stack > 0 and l:match "^%s*\\item" and first + i - 1 > stack[#stack].lnum then
      stack[#stack].item = true
    end
  end
  return stack
end

function M.indentexpr(lnum)
  lnum = lnum or vim.v.lnum
  local buf = api.nvim_get_current_buf()
  local cfg = config.indent
  local ignored = set(cfg.ignored_envs)
  local lists = set(cfg.lists)
  local keep = set(cfg.keep_envs)
  local sw = vim.fn.shiftwidth()
  local line = api.nvim_buf_get_lines(buf, lnum - 1, lnum, false)[1] or ""

  local stack = open_env(buf, lnum)
  local env = stack[#stack]
  if not env then
    return 0
  end

  -- Never reindent verbatim-like content (or its \end line).
  for _, e in ipairs(stack) do
    if keep[e.name] then
      local endname = line:match "^%s*\\end%s*{([^}]*)}"
      if endname ~= e.name or e ~= env then
        return -1
      end
    end
  end

  local base = vim.fn.indent(env.lnum)
  local endname = line:match "^%s*\\end%s*{([^}]*)}"
  if endname and endname == env.name then
    return base
  end

  local ind = base + (ignored[env.name] and 0 or sw)
  -- Inside a list, everything after the first \item except the next \item
  -- belongs to an item's body.
  if lists[env.name] and env.item and not line:match "^%s*\\item" then
    ind = ind + sw
  end
  return ind
end

function M.setup_buffer(buf)
  vim.bo[buf].indentexpr = "v:lua.require'nvim-tex.indent'.indentexpr()"
  vim.bo[buf].indentkeys = "!^F,o,O,0=\\end,0=\\item,0=\\bibitem,0}"
  vim.bo[buf].cindent = false
  vim.bo[buf].smartindent = false
  vim.bo[buf].lisp = false
end

return M
