local M = {}

function M.check()
  local h = vim.health
  local config = require "nvim-tex.config"
  h.start "nvim-tex"

  if vim.fn.has "nvim-0.12" == 1 then
    h.ok("Neovim " .. tostring(vim.version()))
  else
    h.warn "Neovim 0.12+ is expected"
  end

  if require("nvim-tex.ts").available() then
    h.ok "tree-sitter parser: latex"
  else
    h.error("tree-sitter parser `latex` missing", "Run :TSInstall latex (needs the tree-sitter CLI)")
  end
  if pcall(vim.treesitter.language.add, "bibtex") then
    h.ok "tree-sitter parser: bibtex"
  end

  local function exe(name, what, required)
    if vim.fn.executable(name) == 1 then
      h.ok(("%s: %s"):format(what, vim.fn.exepath(name)))
      return true
    end
    local f = required and h.error or h.warn
    f(("%s: `%s` not found"):format(what, name))
    return false
  end

  h.start "nvim-tex: compiler"
  exe(config.compiler.executable, "compiler", true)

  h.start "nvim-tex: viewer"
  if exe(config.view.executable, "viewer", true) then
    local r = vim.system({ config.view.executable, "--help" }, { text = true }):wait(3000)
    local help = (r.stdout or "") .. (r.stderr or "")
    if help:find "synctex%-forward" then
      h.ok "zathura has SyncTeX support"
    else
      h.warn "zathura --help doesn't mention --synctex-forward; SyncTeX may not work"
    end
  end
  local tool = require("nvim-tex.dbus").tool()
  if tool then
    h.ok("D-Bus tool: " .. tool .. " (forward search, highlight timeout)")
  else
    h.warn("no busctl/gdbus/dbus-send", "Forward search falls back to `zathura --synctex-forward`; the highlight won't clear itself")
  end
  if vim.env.WAYLAND_DISPLAY then
    h.info("Wayland session (" .. vim.env.WAYLAND_DISPLAY .. "); no xdotool needed")
  end
  if config.view.focus == true then
    if vim.env.SWAYSOCK then
      exe("swaymsg", "focus via sway", false)
    elseif vim.env.HYPRLAND_INSTANCE_SIGNATURE then
      exe("hyprctl", "focus via Hyprland", false)
    else
      h.warn "view.focus = true but neither sway nor Hyprland was detected"
    end
  end
  h.info("inverse search server: " .. (vim.v.servername ~= "" and vim.v.servername or "(none yet)"))

  h.start "nvim-tex: extras"
  exe("kpsewhich", "kpsewhich (package completion, bib lookup)", false)
  exe(config.doc.executable, "texdoc", false)
  if pcall(require, "fzf-lua") then
    h.ok "fzf-lua (TOC picker)"
  else
    h.warn "fzf-lua not found; the TOC uses the location list"
  end
end

return M
