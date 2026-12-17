-- latexmk, single shot or continuous (-pvc).
--
-- Continuous mode adds markers to latexmk's $compiling_cmd, $success_cmd and
-- $failure_cmd (appended to whatever your latexmkrc sets), so we know when
-- each run starts and ends and can refresh the quickfix list.
local root = require "nvim-tex.root"
local config = require "nvim-tex.config"

local M = {}

local MARK = {
  compiling = "NVIMTEX_COMPILING",
  success = "NVIMTEX_SUCCESS",
  failure = "NVIMTEX_FAILURE",
}

local MAX_OUTPUT = 5000

local function event(name, p)
  vim.api.nvim_exec_autocmds("User", { pattern = "NvimTex" .. name, data = { main = p.main } })
end

local function notify(msg, level)
  require("nvim-tex.util").notify(msg, level)
end

local function state(p)
  p.compiler = p.compiler or { output = {}, job = nil, continuous = false, status = "idle" }
  return p.compiler
end

local function running(c)
  return c.job ~= nil and vim.fn.jobwait({ c.job }, 0)[1] == -1
end

---@param p nvim-tex.Project
---@param continuous boolean
local function cmd(p, continuous)
  local cfg = config.compiler
  local args = { cfg.executable, cfg.engine }
  vim.list_extend(args, cfg.options)
  if cfg.out_dir then
    args[#args + 1] = "-outdir=" .. cfg.out_dir
  end
  if cfg.aux_dir then
    args[#args + 1] = "-auxdir=" .. cfg.aux_dir
  end
  if continuous then
    vim.list_extend(args, { "-pvc", "-view=none" })
    for var, mark in pairs { compiling_cmd = MARK.compiling, success_cmd = MARK.success, failure_cmd = MARK.failure } do
      args[#args + 1] = "-e"
      args[#args + 1] = ('$%s = ($%s ? $%s . " ; " : "") . "echo %s"'):format(var, var, var, mark)
    end
  end
  args[#args + 1] = vim.fs.basename(p.main)
  return args
end

local function on_done(p, ok)
  local c = state(p)
  c.status = ok and "success" or "failure"
  local qf = require "nvim-tex.qf"
  local nerr, nwarn = qf.update(p)
  if ok then
    local extra = nwarn > 0 and (" (%d warning%s)"):format(nwarn, nwarn == 1 and "" or "s") or ""
    notify("compiled " .. vim.fs.basename(p.main) .. extra)
    event("CompileSuccess", p)
    if config.view.forward_after_compile then
      local v = require "nvim-tex.view"
      if v.is_open(p) then
        v.forward()
      end
    end
  else
    notify(("compilation failed (%d error%s)"):format(nerr, nerr == 1 and "" or "s"), vim.log.levels.ERROR)
    event("CompileFailed", p)
  end
end

local function append_output(p, data)
  local c = state(p)
  for _, l in ipairs(data) do
    l = l:gsub("\r$", "")
    if l ~= "" then
      c.output[#c.output + 1] = l
      -- Exact lines only: latexmk also prints "Running 'echo MARK'".
      if l == MARK.compiling then
        c.status = "running"
        event("Compiling", p)
      elseif l == MARK.success then
        vim.schedule(function()
          on_done(p, true)
        end)
      elseif l == MARK.failure then
        vim.schedule(function()
          on_done(p, false)
        end)
      end
    end
  end
  if #c.output > MAX_OUTPUT then
    c.output = vim.list_slice(c.output, #c.output - MAX_OUTPUT + 1)
  end
  if c.outbuf and vim.api.nvim_buf_is_valid(c.outbuf) then
    vim.schedule(function()
      M.refresh_output(p)
    end)
  end
end

local function save_project(p)
  if config.compiler.save_before then
    vim.cmd "silent! wall"
  elseif vim.bo.modified and vim.bo.buftype == "" then
    vim.cmd "silent update"
  end
end

--- Start a compile.
---@param opts? { continuous?: boolean, buf?: integer }
function M.start(opts)
  opts = opts or {}
  local p = root.project(opts.buf)
  local c = state(p)
  if running(c) then
    notify(c.continuous and "continuous compile already running" or "already compiling")
    return
  end
  if vim.fn.executable(config.compiler.executable) == 0 then
    notify(config.compiler.executable .. " not found", vim.log.levels.ERROR)
    return
  end
  save_project(p)

  c.output = {}
  c.continuous = opts.continuous == true
  c.status = "running"
  local args = cmd(p, c.continuous)
  c.cmd = args
  c.job = vim.fn.jobstart(args, {
    cwd = p.dir,
    on_stdout = function(_, data)
      append_output(p, data)
    end,
    on_stderr = function(_, data)
      append_output(p, data)
    end,
    on_exit = function(_, code)
      vim.schedule(function()
        c.job = nil
        if c.stopping then
          c.stopping = false
          c.status = "stopped"
          return
        end
        if not c.continuous then
          on_done(p, code == 0)
        else
          c.status = "stopped"
          notify("continuous compile exited (code " .. code .. ")", vim.log.levels.WARN)
        end
      end)
    end,
  })
  if c.job <= 0 then
    c.job = nil
    c.status = "failure"
    notify("could not start " .. args[1], vim.log.levels.ERROR)
    return
  end
  event("CompileStarted", p)
  notify((c.continuous and "continuous compile started: " or "compiling ") .. vim.fs.basename(p.main))
end

function M.compile_ss(buf)
  M.start { continuous = false, buf = buf }
end

--- vimtex's \ll: toggle continuous compilation.
function M.toggle(buf)
  local p = root.project(buf)
  local c = state(p)
  if running(c) then
    M.stop(buf)
  else
    M.start { continuous = true, buf = buf }
  end
end

function M.stop(buf)
  local p = root.project(buf)
  local c = state(p)
  if not running(c) then
    notify "no compiler running"
    return
  end
  c.stopping = true
  vim.fn.jobstop(c.job)
  notify "compiler stopped"
  event("CompileStopped", p)
end

function M.stop_all()
  for _, p in pairs(root.projects) do
    local c = p.compiler
    if c and running(c) then
      c.stopping = true
      vim.fn.jobstop(c.job)
    end
  end
end

--- latexmk -c (or -C with full = true).
function M.clean(full, buf)
  local p = root.project(buf)
  if running(state(p)) then
    notify("stop the compiler first", vim.log.levels.WARN)
    return
  end
  local cfg = config.compiler
  local args = { cfg.executable, full and "-C" or "-c" }
  if cfg.out_dir then
    args[#args + 1] = "-outdir=" .. cfg.out_dir
  end
  if cfg.aux_dir then
    args[#args + 1] = "-auxdir=" .. cfg.aux_dir
  end
  args[#args + 1] = vim.fs.basename(p.main)
  vim.system(args, { cwd = p.dir }, function(r)
    vim.schedule(function()
      if r.code == 0 then
        notify(full and "removed auxiliary and output files" or "removed auxiliary files")
      else
        notify("clean failed: " .. (r.stderr or ""), vim.log.levels.ERROR)
      end
    end)
  end)
end

function M.status(buf)
  local p = root.project(buf)
  local c = state(p)
  local s = running(c) and (c.continuous and "continuous, " .. c.status or "running") or c.status
  local qf = p.qf and (" | %d errors, %d warnings"):format(p.qf.errors, p.qf.warnings) or ""
  notify(vim.fs.basename(p.main) .. ": " .. s .. qf)
end

function M.is_running(buf)
  return running(state(root.project(buf)))
end

function M.refresh_output(p)
  local c = state(p)
  if c.outbuf and vim.api.nvim_buf_is_valid(c.outbuf) then
    vim.bo[c.outbuf].modifiable = true
    vim.api.nvim_buf_set_lines(c.outbuf, 0, -1, false, c.output)
    vim.bo[c.outbuf].modifiable = false
    for _, win in ipairs(vim.fn.win_findbuf(c.outbuf)) do
      vim.api.nvim_win_set_cursor(win, { math.max(1, #c.output), 0 })
    end
  end
end

--- Show the compiler output in a split.
function M.output(buf)
  local p = root.project(buf)
  local c = state(p)
  if not c.outbuf or not vim.api.nvim_buf_is_valid(c.outbuf) then
    c.outbuf = vim.api.nvim_create_buf(false, true)
    vim.bo[c.outbuf].bufhidden = "hide"
    vim.api.nvim_buf_set_name(c.outbuf, "nvim-tex://output/" .. p.name)
    vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = c.outbuf })
  end
  local wins = vim.fn.win_findbuf(c.outbuf)
  if #wins == 0 then
    vim.cmd("botright sbuffer " .. c.outbuf)
    vim.cmd "resize 15"
  else
    vim.api.nvim_set_current_win(wins[1])
  end
  M.refresh_output(p)
end

--- Refresh the quickfix list from the log and open it.
function M.errors(buf)
  local p = root.project(buf)
  local nerr, nwarn = require("nvim-tex.qf").update(p, { open = true })
  if nerr + nwarn == 0 then
    notify "no errors or warnings"
  end
end

return M
