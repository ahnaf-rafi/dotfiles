-- 3. Strip trailing whitespace. 4. Do it before every write.

local config = require "whitespace.config"

local M = {}

---@class whitespace.StripOpts
---@field line1? integer first line, 1-based (default 1)
---@field line2? integer last line, inclusive (default last line)
---@field undojoin? boolean merge into the previous undo block (default true)

--- Remove trailing whitespace from lines `line1`..`line2` of `buf`.
---
--- Only the trailing blanks themselves are deleted, one line at a time, so
--- nothing changes (no undo entry, no 'modified') when there is nothing to
--- strip, and marks, folds and extmarks elsewhere are untouched. The change
--- is joined to the previous undo block, so `u` never stops at a "strip"
--- step. The view (cursor, scroll) of the window is restored; the search
--- register and history are not touched.
---@param buf? integer buffer (default current)
---@param opts? whitespace.StripOpts
---@return integer count number of lines changed
function M.strip(buf, opts)
  buf = (buf == nil or buf == 0) and vim.api.nvim_get_current_buf() or buf
  opts = opts or {}
  if not vim.bo[buf].modifiable then
    return 0
  end

  local line1 = opts.line1 or 1
  local lines = vim.api.nvim_buf_get_lines(buf, line1 - 1, opts.line2 or -1, false)
  local changes = {}
  for i, line in ipairs(lines) do
    local s = line:find "[ \t]+$"
    if s then
      changes[#changes + 1] = { line1 + i - 2, s - 1, #line }
    end
  end
  if #changes == 0 then
    return 0
  end

  vim.api.nvim_buf_call(buf, function()
    local view = vim.fn.winsaveview()
    if opts.undojoin ~= false then
      -- Fails right after an undo (E790) or with no undo history; then
      -- the strip simply becomes its own undo step.
      pcall(vim.cmd.undojoin)
    end
    for _, c in ipairs(changes) do
      vim.api.nvim_buf_set_text(buf, c[1], c[2], c[1], c[3], {})
    end
    vim.fn.winrestview(view)
  end)
  return #changes
end

function M.enable()
  vim.api.nvim_create_autocmd("BufWritePre", {
    group = vim.api.nvim_create_augroup("whitespace.strip", {}),
    desc = "whitespace-pkg: strip trailing whitespace before writing",
    callback = function(ev)
      local buf = ev.buf
      if
        config.get("strip_on_save", buf)
        and vim.bo[buf].buftype == ""
        and not vim.bo[buf].binary
        and not config.ft_in("strip_exclude_filetypes", buf)
      then
        M.strip(buf)
      end
    end,
  })
end

function M.disable()
  pcall(vim.api.nvim_del_augroup_by_name, "whitespace.strip")
end

return M
