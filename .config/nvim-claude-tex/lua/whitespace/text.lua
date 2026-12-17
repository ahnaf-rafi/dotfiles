-- Shared text helpers: where a line's "prefix" (indentation, plus any comment
-- leader and the blanks after it) ends, and what counts as a sentence end.

local M = {}

-- Lua pattern for the end of a sentence: . ? or ! followed by any closing
-- quotes or brackets.
M.sentence_end = "[.?!][\"')%]]*$"

--- Comment leaders from 'comments' that can start a line, longest first.
--- Three-piece comment start/end parts (flags s and e) are left out.
---@param buf integer
---@return { str: string, blank: boolean }[]
function M.leaders(buf)
  local out = {}
  for part in vim.gsplit(vim.bo[buf].comments, ",", { plain = true }) do
    local flags, str = part:match "^([^:]*):(.+)$"
    if str and not flags:find "[se]" then
      out[#out + 1] = { str = str, blank = flags:find "b" ~= nil }
    end
  end
  table.sort(out, function(a, b)
    return #a.str > #b.str
  end)
  return out
end

--- Byte length of the prefix of `line`: its indentation, then (repeatedly)
--- a comment leader and the blanks after it. Nothing in the prefix is ever
--- highlighted as multispace or changed by the fill.
---@param line string
---@param leaders { str: string, blank: boolean }[]
---@return integer
function M.prefix_len(line, leaders)
  local n = #line:match "^[ \t]*"
  local again = true
  while again do
    again = false
    for _, l in ipairs(leaders) do
      if line:sub(n + 1, n + #l.str) == l.str then
        local after = line:sub(n + #l.str + 1, n + #l.str + 1)
        if not l.blank or after == "" or after == " " or after == "\t" then
          n = n + #l.str
          n = n + #line:sub(n + 1):match "^[ \t]*"
          again = true
          break
        end
      end
    end
  end
  return n
end

return M
