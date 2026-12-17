-- texdoc for the package/class under the cursor (vimtex's <localleader>K).
local ts = require "nvim-tex.ts"
local config = require "nvim-tex.config"

local M = {}

local function under_cursor()
  local node = ts.cursor_node()
  local inc = ts.ancestor(node, function(n)
    return n:type() == "package_include" or n:type() == "class_include"
  end)
  if inc then
    -- With several packages, take the word under the cursor if it's one.
    local word = vim.fn.expand "<cword>"
    local text = ts.text(inc)
    local list = text:match "{([^}]*)}" or ""
    for name in list:gmatch "[^,%s]+" do
      if name == word then
        return name
      end
    end
    return list:match "[^,%s]+"
  end
  -- \cmd under the cursor: let texdoc search for it.
  local cmd = ts.ancestor(node, function(n)
    return n:type() == "command_name"
  end)
  if cmd then
    return ts.text(cmd):gsub("^\\", "")
  end
  return vim.fn.expand "<cword>"
end

function M.open(name)
  name = (name and name ~= "") and name or under_cursor()
  if not name or name == "" then
    return
  end
  local exe = config.doc.executable
  if vim.fn.executable(exe) == 0 then
    return require("nvim-tex.util").notify(exe .. " not found", vim.log.levels.ERROR)
  end
  vim.system({ exe, name }, { detach = true }, function(r)
    if r.code ~= 0 then
      vim.schedule(function()
        require("nvim-tex.util").notify("no documentation for " .. name, vim.log.levels.WARN)
      end)
    end
  end)
end

return M
