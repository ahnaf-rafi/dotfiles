-- 1. Trailing whitespace (dark red) and 2. multispace (dark green).
--
-- Drawn by a decoration provider: only the lines on screen are looked at, on
-- each redraw, and the marks are ephemeral (never stored in the buffer). So
-- the options take effect on the next redraw and there is no state to clean
-- up when a buffer or window changes.

local config = require "whitespace.config"
local text = require "whitespace.text"

local M = {}

M.ns = vim.api.nvim_create_namespace "whitespace.highlight"

local function set_groups()
  local set = vim.api.nvim_set_hl
  set(0, "WhitespaceTrailing", { default = true, bg = "#5f0000", ctermbg = 52 })
  set(0, "WhitespaceMultispace", { default = true, bg = "#005f00", ctermbg = 22 })
end

-- Per-window state for the redraw in progress, filled in by on_win.
---@type table<integer, { trailing: boolean, multi: boolean, double: boolean, leaders: table }>
local state = {}

-- Insert or Replace mode (not Normal, Visual, Operator-pending, ...).
local function typing()
  return vim.api.nvim_get_mode().mode:find "^[iR]" ~= nil
end

local function on_win(_, win, buf)
  state[win] = nil
  if vim.bo[buf].buftype ~= "" or config.ft_in("highlight_exclude_filetypes", buf) then
    return false
  end
  -- Hidden in the window being typed in, while in Insert/Replace mode.
  if win == vim.api.nvim_get_current_win() and typing() then
    return false
  end
  local trailing = config.get("highlight_trailing", buf)
  local multi = config.get("highlight_multispace", buf)
  if not (trailing or multi) then
    return false
  end
  state[win] = {
    trailing = trailing,
    multi = multi,
    double = config.get("sentence_end_double_space", buf),
    leaders = multi and text.leaders(buf) or {},
  }
end

local function mark(buf, row, s, e, group)
  vim.api.nvim_buf_set_extmark(buf, M.ns, row, s, {
    end_col = e,
    hl_group = group,
    ephemeral = true,
    priority = 150,
  })
end

local function on_line(_, win, buf, row)
  local st = state[win]
  if not st then
    return
  end
  local line = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ""

  -- Start of trailing whitespace (1-based), or one past the end.
  local tail = line:find "[ \t]+$" or #line + 1
  if st.trailing and tail <= #line then
    mark(buf, row, tail - 1, #line, "WhitespaceTrailing")
  end

  if st.multi then
    -- Search only between the prefix (indentation, comment leader) and the
    -- trailing whitespace.
    local stop = tail - 1
    local init = text.prefix_len(line, st.leaders) + 1
    while true do
      local s, e = line:find("  +", init)
      if not s or e > stop then
        break
      end
      local pair_after_sentence = st.double
        and e - s == 1
        and line:sub(1, s - 1):find(text.sentence_end)
      if not pair_after_sentence then
        mark(buf, row, s - 1, e, "WhitespaceMultispace")
      end
      init = e + 1
    end
  end
end

function M.enable()
  set_groups()
  local group = vim.api.nvim_create_augroup("whitespace.highlight", {})
  vim.api.nvim_create_autocmd("ColorScheme", {
    group = group,
    desc = "whitespace-pkg: define highlight groups",
    callback = set_groups,
  })
  -- Entering or leaving Insert/Replace mode: redraw so the marks go/return.
  vim.api.nvim_create_autocmd("ModeChanged", {
    group = group,
    pattern = { "*:[iR]*", "[iR]*:*" },
    desc = "whitespace-pkg: hide highlights while typing",
    callback = function()
      vim.api.nvim__redraw { win = 0, valid = false }
    end,
  })
  vim.api.nvim_set_decoration_provider(M.ns, { on_win = on_win, on_line = on_line })
end

function M.disable()
  pcall(vim.api.nvim_del_augroup_by_name, "whitespace.highlight")
  vim.api.nvim_set_decoration_provider(M.ns, {})
  state = {}
end

return M
