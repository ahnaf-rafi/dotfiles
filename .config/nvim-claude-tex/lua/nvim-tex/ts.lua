-- Small tree-sitter helpers shared by the other modules.
local M = {}

M.lang = "latex"

--- Parsed latex tree for `buf`, or nil when the parser is missing.
---@param buf? integer
---@return TSNode?, vim.treesitter.LanguageTree?
function M.root(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  local ok, parser = pcall(vim.treesitter.get_parser, buf, M.lang, { error = false })
  if not ok or not parser then
    return nil
  end
  local tree = parser:parse()[1]
  return tree and tree:root(), parser
end

--- Root of `src` (a string) parsed as LaTeX.
---@param src string
---@return TSNode?
function M.string_root(src)
  local ok, parser = pcall(vim.treesitter.get_string_parser, src, M.lang)
  if not ok or not parser then
    return nil
  end
  local tree = parser:parse()[1]
  return tree and tree:root()
end

function M.available()
  local ok, res = pcall(vim.treesitter.language.add, M.lang)
  return ok and res ~= false and res ~= nil
end

local warned = false
function M.warn_missing()
  if not warned then
    warned = true
    require("nvim-tex.util").notify("the tree-sitter `latex` parser is not installed (:TSInstall latex)", vim.log.levels.WARN)
  end
end

--- Smallest named node covering the 0-based (row, col).
---@param buf integer
---@param row integer
---@param col integer
---@return TSNode?
function M.node_at(buf, row, col)
  local root = M.root(buf)
  if not root then
    M.warn_missing()
    return nil
  end
  return root:named_descendant_for_range(row, col, row, col)
end

--- Node at the cursor of the current window.
function M.cursor_node()
  local pos = vim.api.nvim_win_get_cursor(0)
  return M.node_at(0, pos[1] - 1, pos[2])
end

--- Walk up from `node` (inclusive) to the first node `pred` accepts.
---@param node TSNode?
---@param pred fun(n: TSNode): boolean
---@return TSNode?
function M.ancestor(node, pred)
  while node do
    if pred(node) then
      return node
    end
    node = node:parent()
  end
end

--- Every ancestor (innermost first) that `pred` accepts.
function M.ancestors(node, pred)
  local out = {}
  while node do
    if pred(node) then
      out[#out + 1] = node
    end
    node = node:parent()
  end
  return out
end

---@param node TSNode
---@param src integer|string
function M.text(node, src)
  return vim.treesitter.get_node_text(node, src or 0)
end

function M.field(node, name)
  local f = node:field(name)
  return f and f[1]
end

-- Environment nodes all have `begin` and `end` fields.
M.env_types = {
  generic_environment = true,
  math_environment = true,
  verbatim_environment = true,
  comment_environment = true,
  listing_environment = true,
  minted_environment = true,
  luacode_environment = true,
  pycode_environment = true,
  sageblock_environment = true,
  sagesilent_environment = true,
  asy_environment = true,
  asydef_environment = true,
}

function M.is_env(node)
  return M.env_types[node:type()] == true and M.field(node, "begin") ~= nil
end

--- Name of an environment node ("align*").
function M.env_name(node, src)
  local b = M.field(node, "begin")
  local name = b and M.field(b, "name")
  local t = name and M.field(name, "text")
  return t and M.text(t, src) or nil
end

M.math_types = {
  inline_formula = true,
  displayed_equation = true,
  math_environment = true,
}

M.section_types = {
  part = 0,
  chapter = 1,
  section = 2,
  subsection = 3,
  subsubsection = 4,
  paragraph = 5,
  subparagraph = 6,
}

--- Is (row, col) inside math (and not inside \text{} etc.)?
function M.in_math(buf, row, col)
  local node = M.node_at(buf, row, col)
  while node do
    local t = node:type()
    if t == "text_mode" then
      return false
    end
    if M.math_types[t] then
      return true
    end
    node = node:parent()
  end
  return false
end

--- Iterate the descendants of `node` in document order.
function M.walk(node, fn)
  for child in node:iter_children() do
    if child:named() then
      if fn(child) ~= false then
        M.walk(child, fn)
      end
    end
  end
end

return M
