-- Open a REPL for the current filetype in a terminal split and point
-- vim-slime at it, so sending code works without the job-id prompt.

local M = {}

---@type table<string, fun(): string>
M.commands = {
  julia = function()
    -- Activate the nearest project (same as the `julia` shell alias).
    return "julia --project=@."
  end,
  python = function()
    if vim.fn.executable "ipython" == 1 then
      return "ipython --no-autoindent"
    end
    return "python3"
  end,
  r = function()
    return "R --no-save --quiet"
  end,
}

--- Open (or reuse) the REPL for the current buffer.
---@param opts? { vertical?: boolean }
function M.open(opts)
  opts = vim.tbl_extend("keep", opts or {}, { vertical = true })
  local src = vim.api.nvim_get_current_buf()
  local ft = vim.bo[src].filetype
  local cmd = vim.b[src].repl_cmd or (M.commands[ft] and M.commands[ft]())
  if not cmd then
    vim.notify("No REPL configured for filetype " .. ft, vim.log.levels.WARN)
    return
  end

  -- Reuse this buffer's REPL if it's still running.
  local cfg = vim.b[src].slime_config
  if cfg and cfg.jobid and pcall(vim.fn.jobpid, cfg.jobid) then
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      if vim.bo[buf].channel == cfg.jobid then
        if vim.fn.bufwinid(buf) == -1 then
          vim.cmd((opts.vertical and "vertical " or "") .. "sbuffer " .. buf)
          vim.cmd "wincmd p"
        end
        return
      end
    end
  end

  local src_win = vim.api.nvim_get_current_win()
  vim.cmd(opts.vertical and "vnew" or "new")
  local job = vim.fn.jobstart(cmd, { term = true })
  local pid = vim.fn.jobpid(job)
  vim.cmd "normal! G"
  vim.api.nvim_set_current_win(src_win)

  vim.b[src].slime_config = { jobid = job, pid = pid }

  -- The plain python REPL (3.13+) waits for another <CR> after a bracketed
  -- paste; vim-slime's own python handling (strip blank lines, dedent) works
  -- better there. IPython and Julia handle bracketed paste fine.
  if ft == "python" and cmd:match "^python" then
    vim.b[src].slime_bracketed_paste = 0
  end
end

return M
