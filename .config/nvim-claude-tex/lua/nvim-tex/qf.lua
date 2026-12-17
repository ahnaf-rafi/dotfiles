-- Parse a LaTeX .log into quickfix items.
local M = {}

local function exists(path)
  return path and vim.uv.fs_stat(path) ~= nil
end

--- Track which file the log is in: TeX prints "(./file.tex" when it opens a
--- file and ")" when it closes it.
local function update_stack(line, stack, dir)
  local i = 1
  while i <= #line do
    local c = line:sub(i, i)
    if c == "(" then
      local path = line:match("^([^%s()]+)", i + 1)
      if path then
        local full = path:match "^/" and path or vim.fs.joinpath(dir, path)
        if exists(full) then
          stack[#stack + 1] = vim.fs.normalize(full)
          i = i + #path
        else
          stack[#stack + 1] = false -- some other "(": keep parens balanced
        end
      else
        stack[#stack + 1] = false
      end
    elseif c == ")" then
      stack[#stack] = nil
    end
    i = i + 1
  end
end

local function current(stack)
  for i = #stack, 1, -1 do
    if stack[i] then
      return stack[i]
    end
  end
end

local function ignored(text, filters)
  for _, pat in ipairs(filters or {}) do
    if text:find(pat) then
      return true
    end
  end
  return false
end

--- Parse log lines.
---@param lines string[]
---@param dir string  directory LaTeX ran in
---@param filters? string[]  Lua patterns to drop
---@return vim.quickfix.entry[]
function M.parse(lines, dir, filters)
  local items, stack = {}, {}
  local i = 1
  local function add(item)
    if not ignored(item.text, filters) then
      items[#items + 1] = item
    end
  end

  while i <= #lines do
    local line = lines[i]

    -- -file-line-error style: ./file.tex:12: Undefined control sequence.
    local file, lnum, msg = line:match "^(.-%.%a+):(%d+): (.*)$"
    if file and exists(file:match "^/" and file or vim.fs.joinpath(dir, file)) then
      local full = file:match "^/" and file or vim.fs.joinpath(dir, file)
      -- Messages are wrapped at 79 columns; join until a blank line or the
      -- context line ("l.12 ...").
      local j = i + 1
      while j <= #lines and lines[j] ~= "" and not lines[j]:match "^l%.%d+" and #lines[j - 1] >= 79 do
        msg = msg .. lines[j]
        j = j + 1
      end
      add {
        filename = vim.fs.normalize(full),
        lnum = tonumber(lnum),
        text = msg,
        type = "E",
      }
      i = j
    elseif line:match "^! " then
      -- Classic style: "! Message" ... "l.12 context".
      local text = line:sub(3)
      local l
      for j = i + 1, math.min(i + 30, #lines) do
        l = lines[j]:match "^l%.(%d+)"
        if l then
          break
        end
      end
      add {
        filename = current(stack),
        lnum = tonumber(l) or 0,
        text = text,
        type = "E",
      }
      i = i + 1
    else
      local kind, wmsg = line:match "^(%u[%w ]-) Warning: (.*)$"
      if kind then
        local pkg = kind:match "^Package (%S+)" or kind:match "^Class (%S+)"
        local j = i + 1
        -- Continuations: indented, or "(pkg)   ..." for packages.
        while j <= #lines and lines[j] ~= "" do
          local cont = lines[j]:match "^%(%S+%)%s+(.*)$" or lines[j]:match "^%s%s+(.*)$"
          if not cont and #lines[j - 1] < 79 then
            break
          end
          wmsg = wmsg .. " " .. (cont or lines[j])
          j = j + 1
        end
        local wl = wmsg:match "on input line (%d+)"
        add {
          filename = current(stack),
          lnum = tonumber(wl) or 0,
          text = (pkg and (pkg .. ": ") or "") .. wmsg,
          type = "W",
        }
        update_stack(line, stack, dir)
        i = j
      else
        local box, l1 = line:match "^(%a+full \\[hv]box.-)at lines? (%d+)"
        if not box then
          box, l1 = line:match "^(%a+full \\[hv]box.-)detected at line (%d+)"
        end
        if box then
          add {
            filename = current(stack),
            lnum = tonumber(l1),
            text = line,
            type = "W",
          }
          i = i + 1
        else
          update_stack(line, stack, dir)
          i = i + 1
        end
      end
    end
  end

  -- Entries without a known file can't be jumped to; keep them as plain
  -- text so they still show up.
  for _, it in ipairs(items) do
    if not it.filename then
      it.filename = nil
      it.valid = 0
    end
  end
  return items
end

--- Read a log file and fill the quickfix list. Returns #errors, #warnings.
---@param p nvim-tex.Project
---@param opts? { open?: boolean }
function M.update(p, opts)
  local root = require "nvim-tex.root"
  local cfg = require("nvim-tex.config").quickfix
  local log = root.log(p)
  local fd = io.open(log, "r")
  local items = {}
  if fd then
    local lines = vim.split(fd:read "*a", "\n", { plain = true })
    fd:close()
    items = M.parse(lines, p.dir, cfg.ignore_filters)
  end
  local nerr, nwarn = 0, 0
  for _, it in ipairs(items) do
    if it.type == "E" then
      nerr = nerr + 1
    else
      nwarn = nwarn + 1
    end
  end
  vim.fn.setqflist({}, " ", { title = "nvim-tex: " .. p.name, items = items })
  p.qf = { errors = nerr, warnings = nwarn }

  opts = opts or {}
  local want = opts.open
    or (nerr > 0 and cfg.open_on_error)
    or (nerr == 0 and nwarn > 0 and cfg.open_on_warning)
  if want and #items > 0 then
    local win = vim.api.nvim_get_current_win()
    vim.cmd "botright copen"
    if cfg.keep_focus and not opts.open then
      vim.api.nvim_set_current_win(win)
    end
  elseif #items == 0 then
    vim.cmd "cclose"
  end
  return nerr, nwarn
end

return M
