-- Minimal async D-Bus method calls on the session bus, through whichever of
-- busctl (systemd), gdbus (glib) or dbus-send is installed. No X11 involved.
local M = {}

local tool ---@type string|false|nil

function M.tool()
  if tool == nil then
    tool = false
    for _, t in ipairs { "busctl", "gdbus", "dbus-send" } do
      if vim.fn.executable(t) == 1 then
        tool = t
        break
      end
    end
  end
  return tool
end

local function gvariant_string(s)
  return "'" .. s:gsub("\\", "\\\\"):gsub("'", "\\'") .. "'"
end

---@alias nvim-tex.DBusArg { [1]: "s"|"u"|"i", [2]: string|integer }

--- Call `iface.method` on `dest` at `path` with typed args.
---@param dest string
---@param path string
---@param iface string
---@param method string
---@param args nvim-tex.DBusArg[]
---@param cb? fun(ok: boolean, out: string)
---@return boolean started  false when no D-Bus tool is installed
function M.call(dest, path, iface, method, args, cb)
  local t = M.tool()
  if not t then
    return false
  end
  local cmd
  if t == "busctl" then
    local sig = table.concat(vim.tbl_map(function(a)
      return a[1]
    end, args))
    cmd = { "busctl", "--user", "call", dest, path, iface, method }
    if sig ~= "" then
      cmd[#cmd + 1] = sig
    end
    for _, a in ipairs(args) do
      cmd[#cmd + 1] = tostring(a[2])
    end
  elseif t == "gdbus" then
    cmd = { "gdbus", "call", "--session", "--dest", dest, "--object-path", path, "--method", iface .. "." .. method }
    for _, a in ipairs(args) do
      cmd[#cmd + 1] = a[1] == "s" and gvariant_string(a[2]) or tostring(a[2])
    end
  else
    cmd = { "dbus-send", "--session", "--print-reply", "--dest=" .. dest, path, iface .. "." .. method }
    local names = { s = "string", u = "uint32", i = "int32" }
    for _, a in ipairs(args) do
      cmd[#cmd + 1] = names[a[1]] .. ":" .. tostring(a[2])
    end
  end
  vim.system(cmd, { text = true }, function(r)
    if cb then
      -- zathura returns a boolean; treat "false" replies as failure too.
      local out = (r.stdout or "") .. (r.stderr or "")
      local ok = r.code == 0 and not out:match "^%s*b false" and not out:match "%(false,%)" and not out:match "boolean false"
      vim.schedule(function()
        cb(ok, out)
      end)
    end
  end)
  return true
end

return M
