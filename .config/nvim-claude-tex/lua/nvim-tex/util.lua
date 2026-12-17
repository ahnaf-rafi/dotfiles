-- Messages. By default they are echoed in the command line, like vimtex,
-- instead of going through vim.notify (which may be a popup, e.g.
-- mini.notify). Set `messages = "notify"` to use vim.notify.
local M = {}

local levels = vim.log.levels

local hl = {
  [levels.ERROR] = "ErrorMsg",
  [levels.WARN] = "WarningMsg",
}

---@param msg string
---@param level? integer vim.log.levels
function M.notify(msg, level)
  level = level or levels.INFO
  if require("nvim-tex.config").messages == "notify" then
    return vim.notify("nvim-tex: " .. msg, level)
  end
  local function echo()
    -- Keep warnings and errors in :messages; plain info is just shown.
    vim.api.nvim_echo({ { "nvim-tex: ", "Title" }, { msg, hl[level] or "None" } }, level >= levels.WARN, {})
  end
  if vim.in_fast_event() then
    vim.schedule(echo)
  else
    echo()
  end
end

return M
