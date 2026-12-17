-- Zathura viewer with SyncTeX, Wayland friendly (no xdotool, no X11 window
-- ids). Everything goes through Zathura's D-Bus interface:
--
--   forward search   org.pwmt.zathura.SynctexView(input, line, column) on the
--                    instance we started (bus name org.pwmt.zathura.PID-<pid>)
--   clear highlight  ExecuteCommand("nohlsearch") after view.highlight_timeout
--   inverse search   zathura -x '<nvim> -l inverse.lua <server> %{input} ...'
--                    which calls back into this Neovim over its RPC socket.
--
-- Focusing Zathura after a forward search is optional (view.focus) and uses
-- the compositor's IPC (swaymsg / hyprctl) since Wayland doesn't let one
-- client raise another.
local root = require "nvim-tex.root"
local config = require "nvim-tex.config"
local dbus = require "nvim-tex.dbus"

local M = {}

local IFACE = "org.pwmt.zathura"
local OBJ = "/org/pwmt/zathura"

local function notify(msg, level)
  require("nvim-tex.util").notify(msg, level)
end

local function state(p)
  p.viewer = p.viewer or {}
  return p.viewer
end

local function alive(pid)
  return pid and vim.uv.kill(pid, 0) == 0
end

---@param p nvim-tex.Project
function M.is_open(p)
  local v = state(p)
  return v.pid ~= nil and alive(v.pid)
end

local function dest(pid)
  return IFACE .. ".PID-" .. pid
end

local script = vim.fs.joinpath(vim.fs.dirname(debug.getinfo(1, "S").source:sub(2)), "inverse.lua")

--- The command Zathura runs on Ctrl+click (inverse search).
function M.editor_cmd()
  local server = vim.v.servername
  if server == nil or server == "" then
    server = vim.fn.serverstart()
  end
  return table.concat({
    vim.fn.shellescape(vim.v.progpath),
    "--clean --headless -l",
    vim.fn.shellescape(script),
    vim.fn.shellescape(server),
    "%{input} %{line} %{column}",
  }, " ")
end

local function focus(pid)
  local f = config.view.focus
  if not f then
    return
  end
  if type(f) == "function" then
    f(pid)
  elseif vim.env.SWAYSOCK and vim.fn.executable "swaymsg" == 1 then
    vim.system { "swaymsg", ("[pid=%d] focus"):format(pid) }
  elseif vim.env.HYPRLAND_INSTANCE_SIGNATURE and vim.fn.executable "hyprctl" == 1 then
    vim.system { "hyprctl", "dispatch", "focuswindow", "pid:" .. pid }
  end
end

local function schedule_clear(v)
  local ms = config.view.highlight_timeout or 0
  if ms <= 0 then
    return
  end
  if not v.timer then
    v.timer = vim.uv.new_timer()
  end
  local pid = v.pid
  v.timer:stop()
  v.timer:start(ms, 0, function()
    if alive(pid) then
      dbus.call(dest(pid), OBJ, IFACE, "ExecuteCommand", { { "s", "nohlsearch" } })
    end
  end)
end

local function cursor_position()
  local file = vim.fs.normalize(vim.fn.expand "%:p")
  local pos = vim.api.nvim_win_get_cursor(0)
  return file, pos[1], pos[2] + 1
end

--- Forward search via D-Bus; cb(ok) when done.
local function synctex_view(p, file, line, col, cb)
  local v = state(p)
  local started = dbus.call(dest(v.pid), OBJ, IFACE, "SynctexView", {
    { "s", file },
    { "u", line },
    { "u", col },
  }, function(ok)
    if ok then
      schedule_clear(v)
      focus(v.pid)
    end
    if cb then
      cb(ok)
    end
  end)
  if not started then
    -- No D-Bus tool: let zathura's own client do it.
    vim.system({
      config.view.executable,
      "--synctex-forward",
      ("%d:%d:%s"):format(line, col, file),
      "--synctex-pid",
      tostring(v.pid),
      root.pdf(p),
    }, {}, function(r)
      vim.schedule(function()
        if cb then
          cb(r.code == 0)
        end
      end)
    end)
  end
end

--- Forward search from the cursor (opens Zathura when needed).
function M.forward(buf)
  local p = root.project(buf)
  if not M.is_open(p) then
    return M.view(buf)
  end
  local file, line, col = cursor_position()
  synctex_view(p, file, line, col)
end

local function launch(p)
  local v = state(p)
  local pdf = root.pdf(p)
  local args = { config.view.executable, "-x", M.editor_cmd() }
  vim.list_extend(args, config.view.args or {})
  args[#args + 1] = pdf
  local job = vim.fn.jobstart(args, {
    detach = true,
    on_exit = function()
      vim.schedule(function()
        if v.timer then
          v.timer:stop()
        end
        v.pid = nil
      end)
    end,
  })
  if job <= 0 then
    notify("could not start " .. args[1], vim.log.levels.ERROR)
    return
  end
  v.job = job
  v.pid = vim.fn.jobpid(job)

  -- Forward search once the document is open (D-Bus name registered).
  local file, line, col = cursor_position()
  local tries = 0
  local function try()
    tries = tries + 1
    if not alive(v.pid) or tries > 40 then
      return
    end
    synctex_view(p, file, line, col, function(ok)
      if not ok then
        vim.defer_fn(try, 150)
      end
    end)
  end
  if dbus.tool() then
    vim.defer_fn(try, 200)
  end
end

--- vimtex's \lv: open Zathura, or forward search if it is open.
function M.view(buf)
  local p = root.project(buf)
  local pdf = root.pdf(p)
  if not vim.uv.fs_stat(pdf) then
    notify("no PDF yet: " .. vim.fn.fnamemodify(pdf, ":~:."), vim.log.levels.WARN)
    return
  end
  if vim.fn.executable(config.view.executable) == 0 then
    notify(config.view.executable .. " not found", vim.log.levels.ERROR)
    return
  end
  if M.is_open(p) then
    return M.forward(buf)
  end
  launch(p)
end

--- Called by inverse.lua over RPC when you Ctrl+click in Zathura.
---@param file string
---@param line integer
---@param col? integer
function M.inverse(file, line, col)
  file = vim.fs.normalize(vim.fn.fnamemodify(file, ":p"))
  local lnum = math.max(1, tonumber(line) or 1)

  -- Prefer a window that already shows the file (this tab, then any tab).
  local target
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local name = vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win))
    if name ~= "" and vim.fs.normalize(name) == file then
      target = win
      break
    end
  end
  if not target then
    local wins = vim.fn.win_findbuf(vim.fn.bufnr(file))
    target = wins[1]
  end

  if vim.fn.mode():match "^[iR]" then
    vim.cmd "stopinsert"
  end
  if target then
    vim.api.nvim_set_current_win(target)
  else
    vim.cmd.edit(vim.fn.fnameescape(file))
  end
  local last = vim.api.nvim_buf_line_count(0)
  lnum = math.min(lnum, last)
  local c = tonumber(col) or 0
  if c < 1 then
    c = 1
  end
  local text = vim.api.nvim_buf_get_lines(0, lnum - 1, lnum, false)[1] or ""
  vim.api.nvim_win_set_cursor(0, { lnum, math.min(c - 1, math.max(#text - 1, 0)) })
  vim.cmd "normal! zvzz"
  vim.api.nvim_exec_autocmds("User", { pattern = "NvimTexInverseSearch", data = { file = file, line = lnum } })
  vim.cmd "redraw"
  return true
end

--- Close the Zathura instance of this project.
function M.close(buf)
  local p = root.project(buf)
  local v = state(p)
  if v.pid and alive(v.pid) then
    vim.uv.kill(v.pid, "sigterm")
  end
  v.pid = nil
end

return M
