-- A small BibTeX reader for citation completion (no external tools).
local M = {}

local cache = {} ---@type table<string, { mtime: integer, entries: table[] }>

--- Read a balanced {...} or "..." value starting at s[i]; returns value, next index.
local function read_value(s, i)
  local c = s:sub(i, i)
  if c == "{" then
    local depth, j = 0, i
    while j <= #s do
      local ch = s:sub(j, j)
      if ch == "{" then
        depth = depth + 1
      elseif ch == "}" then
        depth = depth - 1
        if depth == 0 then
          return s:sub(i + 1, j - 1), j + 1
        end
      end
      j = j + 1
    end
    return s:sub(i + 1), #s + 1
  elseif c == '"' then
    local j = i + 1
    local depth = 0
    while j <= #s do
      local ch = s:sub(j, j)
      if ch == "{" then
        depth = depth + 1
      elseif ch == "}" then
        depth = depth - 1
      elseif ch == '"' and depth == 0 then
        return s:sub(i + 1, j - 1), j + 1
      end
      j = j + 1
    end
    return s:sub(i + 1), #s + 1
  end
  local v, e = s:match("^([^,}%s]*)()", i)
  return v, e
end

local function clean(v)
  v = v:gsub("[{}]", ""):gsub("%s+", " ")
  return vim.trim(v)
end

---@param src string
---@return { key: string, type: string, fields: table<string, string> }[]
function M.parse(src)
  local out = {}
  local i = 1
  while true do
    local s, e, typ = src:find("@(%a+)%s*[{(]", i)
    if not s then
      break
    end
    typ = typ:lower()
    i = e + 1
    if typ ~= "comment" and typ ~= "string" and typ ~= "preamble" then
      local key, after = src:match("^%s*([^,%s]+)%s*,()", i)
      if key then
        local fields = {}
        local j = after
        while true do
          local name, vstart = src:match("^%s*([%w_%-:]+)%s*=%s*()", j)
          if not name then
            break
          end
          local value
          value, j = read_value(src, vstart)
          -- "a" # "b" concatenation: keep the first part only.
          fields[name:lower()] = clean(value or "")
          local comma = src:match("^%s*,()", j)
          if comma then
            j = comma
          else
            break
          end
        end
        out[#out + 1] = { key = key, type = typ, fields = fields }
        i = j
      end
    end
  end
  return out
end

--- Entries of a .bib file, cached by mtime.
function M.read(path)
  local st = vim.uv.fs_stat(path)
  if not st then
    return {}
  end
  local c = cache[path]
  if c and c.mtime == st.mtime.sec then
    return c.entries
  end
  local fd = io.open(path, "r")
  if not fd then
    return {}
  end
  local entries = M.parse(fd:read "*a")
  fd:close()
  cache[path] = { mtime = st.mtime.sec, entries = entries }
  return entries
end

local function last_name(a)
  a = vim.trim(a)
  local last = a:match "^([^,]+)," -- "Last, First"
  if last then
    return vim.trim(last)
  end
  return a:match "(%S+)$" or a
end

function M.author_short(authors)
  if not authors or authors == "" then
    return ""
  end
  local list = vim.split(authors, "%s+and%s+")
  if #list == 1 then
    return last_name(list[1])
  elseif #list == 2 then
    return last_name(list[1]) .. " & " .. last_name(list[2])
  end
  return last_name(list[1]) .. " et al."
end

--- Format an entry with @key/@year/@author/@author_short/@title/@type.
function M.format(entry, fmt)
  local f = entry.fields
  local vals = {
    key = entry.key,
    type = entry.type,
    year = f.year or (f.date and f.date:match "%d%d%d%d") or "",
    author = f.author or f.editor or "",
    author_short = M.author_short(f.author or f.editor),
    title = f.title or "",
  }
  return (fmt:gsub("@([%w_]+)", function(k)
    return vals[k] or ""
  end))
end

return M
