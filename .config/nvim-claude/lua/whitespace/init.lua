-- whitespace-pkg: whitespace highlights, stripping and an Emacs-style fill.
--
--   require("whitespace").setup()     turn everything on (lua/base/whitespace.lua)
--   require("whitespace").disable()   turn everything off again
--
-- Which parts are active is decided by the `whitespace_*` options (see
-- lua/whitespace/config.lua), read from vim.b then vim.g each time they are
-- needed. Commands:
--
--   :[range]WhitespaceStrip      strip trailing whitespace (default: whole file)
--   :[range]WhitespaceFill       Emacs-style fill (default: paragraph at cursor)
--   :WhitespaceToggle[!] {name}  toggle an option; with ! for this buffer only
--                                names: trailing, multispace, strip, fill
--
-- With `fill` on, `gw` and `gq` in the `fill_filetypes` use the same fill as
-- :WhitespaceFill; `gw` (and :WhitespaceFill) keep the cursor on the same
-- text. Elsewhere both are Vim's built-in ones. Whitespace highlights are
-- hidden in the current window while in Insert/Replace mode.

local config = require "whitespace.config"
local fill = require "whitespace.fill"
local highlight = require "whitespace.highlight"
local strip = require "whitespace.strip"

local M = {}

M.strip = strip.strip
M.fill = fill.fill
M.normalize = fill.normalize

-- Short names for :WhitespaceToggle.
local toggles = {
  trailing = "highlight_trailing",
  multispace = "highlight_multispace",
  strip = "strip_on_save",
  fill = "fill",
}

--- Flip a boolean option, globally or for the current buffer.
---@param name string an option name or a short name from :WhitespaceToggle
---@param buffer_local? boolean
function M.toggle(name, buffer_local)
  name = toggles[name] or name
  local value = not config.get(name)
  if buffer_local then
    vim.b["whitespace_" .. name] = value
  else
    vim.g["whitespace_" .. name] = value
    vim.b["whitespace_" .. name] = nil
  end
  vim.cmd.redraw { bang = true }
  vim.notify(("whitespace_%s = %s%s"):format(name, value, buffer_local and " (buffer)" or ""))
end

local commands = {
  WhitespaceStrip = {
    function(ev)
      local n = strip.strip(0, { line1 = ev.line1, line2 = ev.line2 })
      vim.notify(("Stripped trailing whitespace on %d line%s"):format(n, n == 1 and "" or "s"))
    end,
    { range = "%", bar = true, desc = "Strip trailing whitespace" },
  },
  WhitespaceFill = {
    function(ev)
      local line1, line2 = ev.line1, ev.line2
      if ev.range == 0 then
        line1, line2 = fill.paragraph(line1)
      end
      fill.fill_keep_cursor(line1, line2)
    end,
    { range = true, bar = true, desc = "Emacs-style fill, keeping indentation" },
  },
  WhitespaceToggle = {
    function(ev)
      M.toggle(ev.args, ev.bang)
    end,
    {
      nargs = 1,
      bang = true,
      desc = "Toggle a whitespace-pkg option (! = buffer-local)",
      complete = function()
        return vim.tbl_keys(toggles)
      end,
    },
  },
}

function M.setup()
  highlight.enable()
  strip.enable()
  fill.enable()
  for name, c in pairs(commands) do
    vim.api.nvim_create_user_command(name, c[1], c[2])
  end
end

function M.disable()
  highlight.disable()
  strip.disable()
  fill.disable()
  for name in pairs(commands) do
    pcall(vim.api.nvim_del_user_command, name)
  end
end

return M
