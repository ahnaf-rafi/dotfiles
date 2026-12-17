-- 'omnifunc' for LaTeX: labels in \ref-like commands, keys in \cite-like
-- commands, environment names, packages, document classes, and files for
-- \input / \include / \includegraphics. Used as the fallback after texlab.
local root = require "nvim-tex.root"
local config = require "nvim-tex.config"
local bib = require "nvim-tex.bib"

local M = {}

local common_envs = {
  "abstract", "align", "align*", "alignat", "alignat*", "array", "bmatrix",
  "cases", "center", "description", "document", "enumerate", "equation",
  "equation*", "figure", "figure*", "flalign", "flalign*", "flushleft",
  "flushright", "gather", "gather*", "itemize", "matrix", "minipage",
  "multline", "multline*", "pmatrix", "proof", "quotation", "quote", "split",
  "subequations", "table", "table*", "tabular", "tabularx", "thebibliography",
  "tikzpicture", "verbatim", "vmatrix", "Vmatrix", "frame", "columns", "column",
  "lemma", "theorem", "definition", "corollary", "remark", "example",
}

--- Context of the cursor: kind, start column (0-based), base text.
local function context(line)
  local cmd, base = line:match "\\(%a+)%*?[^\\{}]*{([^{}]*)$"
  if not cmd then
    return nil
  end
  local kind
  local lc = cmd:lower()
  if lc:find "cite" then
    kind = "cite"
  elseif lc:match "ref$" or lc:match "refrange$" or lc:match "^%a*ref$" then
    kind = "ref"
  elseif cmd == "begin" or cmd == "end" then
    kind = "env"
  elseif cmd == "usepackage" or cmd == "RequirePackage" then
    kind = "package"
  elseif cmd == "documentclass" then
    kind = "class"
  elseif cmd == "input" or cmd == "include" or cmd == "subfile" or cmd == "includeonly" then
    kind = "tex"
  elseif cmd == "includegraphics" or cmd == "includesvg" or cmd == "includepdf" then
    kind = "graphics"
  elseif cmd == "bibliography" or cmd == "addbibresource" then
    kind = "bibfile"
  else
    return nil
  end
  -- Lists (\cite{a,b|}) complete the last item.
  if kind ~= "tex" and kind ~= "graphics" then
    local last = base:match "[^,]*$"
    local start = #line - #last
    return kind, start + #(last:match "^%s*"), vim.trim(last)
  end
  return kind, #line - #base, base
end

-- Sources -----------------------------------------------------------------------

local function aux_labels(p)
  local out = {}
  local aux = vim.fs.joinpath(root.out_dir(p), p.name .. ".aux")
  local fd = io.open(aux, "r")
  if not fd then
    return out
  end
  for line in fd:lines() do
    local key, num, page = line:match "^\\newlabel{([^}]+)}{{([^}]*)}{([^}]*)}"
    if key then
      out[key] = { num = num, page = page }
    end
  end
  fd:close()
  return out
end

function M.labels(p)
  local nums = aux_labels(p)
  local items = {}
  for _, file in ipairs(root.files(p)) do
    local src = root.read(file)
    if src then
      local lnum = 0
      for line in (src .. "\n"):gmatch "([^\n]*)\n" do
        lnum = lnum + 1
        local code = line:gsub("([^\\])%%.*$", "%1")
        for key in code:gmatch "\\label%s*{([^}]+)}" do
          local n = nums[key]
          items[#items + 1] = {
            word = key,
            kind = "[ref]",
            menu = n and ("(%s) p.%s"):format(n.num, n.page) or vim.fn.fnamemodify(file, ":t") .. ":" .. lnum,
            info = vim.trim(line),
          }
        end
      end
    end
  end
  return items
end

local function bib_files(p)
  local out = {}
  for _, file in ipairs(root.files(p)) do
    local src = root.read(file) or ""
    for line in (src .. "\n"):gmatch "([^\n]*)\n" do
      local code = line:gsub("([^\\])%%.*$", "%1"):gsub("^%%.*", "")
      for list in code:gmatch "\\bibliography%s*{([^}]*)}" do
        for name in list:gmatch "[^,%s]+" do
          out[#out + 1] = name:match "%.bib$" and name or name .. ".bib"
        end
      end
      for name in code:gmatch "\\addbibresource%s*%b[]%s*{([^}]*)}" do
        out[#out + 1] = name
      end
      for name in code:gmatch "\\addbibresource%s*{([^}]*)}" do
        out[#out + 1] = name
      end
    end
  end
  local paths = {}
  for _, name in ipairs(out) do
    local path = name:match "^/" and name or vim.fs.joinpath(p.dir, name)
    if not vim.uv.fs_stat(path) and vim.fn.executable "kpsewhich" == 1 then
      local r = vim.system({ "kpsewhich", name }, { text = true, cwd = p.dir }):wait(2000)
      if r.code == 0 and r.stdout ~= "" then
        path = vim.trim(r.stdout)
      end
    end
    paths[#paths + 1] = path
  end
  return paths
end

function M.citations(p)
  local items = {}
  local fmt = config.complete.bib_menu_fmt
  for _, path in ipairs(bib_files(p)) do
    for _, e in ipairs(bib.read(path)) do
      items[#items + 1] = {
        word = e.key,
        kind = "[cite]",
        menu = bib.format(e, fmt),
        info = bib.format(e, "@author (@year)\n@title"),
      }
    end
  end
  return items
end

local function envs(p)
  local seen, items = {}, {}
  local function add(name)
    if not seen[name] then
      seen[name] = true
      items[#items + 1] = { word = name, kind = "[env]" }
    end
  end
  for _, file in ipairs(root.files(p)) do
    for name in (root.read(file) or ""):gmatch "\\begin%s*{([^}]+)}" do
      add(name)
    end
    for name in (root.read(file) or ""):gmatch "\\newtheorem%*?%s*{([^}]+)}" do
      add(name)
    end
    for name in (root.read(file) or ""):gmatch "\\newenvironment%*?%s*{([^}]+)}" do
      add(name)
    end
  end
  for _, name in ipairs(common_envs) do
    add(name)
  end
  return items
end

local texmf = nil ---@type { sty: string[], cls: string[] }?
local function texmf_files()
  if texmf then
    return texmf
  end
  texmf = { sty = {}, cls = {} }
  if vim.fn.executable "kpsewhich" == 0 then
    return texmf
  end
  local seen = {}
  for _, var in ipairs { "TEXMFDIST", "TEXMFMAIN", "TEXMFLOCAL", "TEXMFHOME" } do
    local r = vim.system({ "kpsewhich", "-var-value", var }, { text = true }):wait(2000)
    local dir = r.code == 0 and vim.trim(r.stdout or "") or ""
    local lsr = dir ~= "" and vim.fs.joinpath(dir, "ls-R") or nil
    local fd = lsr and io.open(lsr, "r")
    if fd then
      for line in fd:lines() do
        local name, ext = line:match "^([%w%-_%.]+)%.(sty)$"
        if not name then
          name, ext = line:match "^([%w%-_%.]+)%.(cls)$"
        end
        if name and not seen[ext .. name] then
          seen[ext .. name] = true
          table.insert(texmf[ext], name)
        end
      end
      fd:close()
    end
  end
  table.sort(texmf.sty)
  table.sort(texmf.cls)
  return texmf
end

local function files(p, base, exts, strip)
  local items = {}
  local dir = vim.fs.joinpath(p.dir, vim.fs.dirname(base) ~= "." and vim.fs.dirname(base) or "")
  local prefix = base:match "^(.*/)" or ""
  for name, kind in vim.fs.dir(dir) do
    local rel = prefix .. name
    if kind == "directory" and not name:match "^%." then
      items[#items + 1] = { word = rel .. "/", kind = "[dir]" }
    elseif kind == "file" then
      local ext = name:match "%.([%w]+)$"
      if ext and exts[ext:lower()] then
        items[#items + 1] = { word = strip and rel:gsub("%.tex$", "") or rel, kind = "[file]" }
      end
    end
  end
  return items
end

-- omnifunc ----------------------------------------------------------------------

local function filter(items, base)
  if base == "" then
    return items
  end
  local lb = base:lower()
  local prefix, other = {}, {}
  for _, it in ipairs(items) do
    if vim.startswith(it.word, base) then
      prefix[#prefix + 1] = it
    elseif (it.word .. " " .. (it.menu or "")):lower():find(lb, 1, true) then
      other[#other + 1] = it
    end
  end
  return vim.list_extend(prefix, other)
end

local last = {}

function M.omnifunc(findstart, base)
  if findstart == 1 then
    local line = vim.api.nvim_get_current_line():sub(1, vim.fn.col "." - 1)
    local kind, start = context(line)
    if not kind then
      return -3
    end
    last.kind = kind
    return start
  end
  local p = root.project()
  local kind = last.kind
  local items = {}
  if kind == "ref" then
    items = M.labels(p)
  elseif kind == "cite" then
    -- Matches on the key first, then anywhere in author/year/title.
    items = M.citations(p)
  elseif kind == "env" then
    items = envs(p)
  elseif kind == "package" then
    items = vim.tbl_map(function(n)
      return { word = n, kind = "[pkg]" }
    end, texmf_files().sty)
  elseif kind == "class" then
    items = vim.tbl_map(function(n)
      return { word = n, kind = "[cls]" }
    end, texmf_files().cls)
  elseif kind == "tex" then
    items = files(p, base, { tex = true }, true)
  elseif kind == "graphics" then
    items = files(p, base, { pdf = true, png = true, jpg = true, jpeg = true, eps = true, svg = true }, false)
  elseif kind == "bibfile" then
    items = files(p, base, { bib = true }, false)
  end
  return filter(items, base)
end

M.context = context

return M
