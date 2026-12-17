-- Run by Zathura on Ctrl+click (see view.lua):
--   nvim --clean --headless -l inverse.lua <server> <file> <line> <column>
-- Forwards the position to the Neovim that started Zathura.
local server, file, line, col = arg[1], arg[2], arg[3], arg[4]

local ok, chan = pcall(vim.fn.sockconnect, "pipe", server, { rpc = true })
if not ok or not chan or chan == 0 then
  io.stderr:write("nvim-tex: cannot reach Neovim at " .. tostring(server) .. "\n")
  os.exit(1)
end

local rok, err = pcall(
  vim.rpcrequest,
  chan,
  "nvim_exec_lua",
  "return require('nvim-tex.view').inverse(...)",
  { file, tonumber(line) or 1, tonumber(col) or 0 }
)
if not rok then
  io.stderr:write("nvim-tex: inverse search failed: " .. tostring(err) .. "\n")
  os.exit(1)
end
