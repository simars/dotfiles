-- Read the docs: https://www.lunarvim.org/docs/configuration
-- Example configs: https://github.com/LunarVim/starter.lvim
-- Video Tutorials: https://www.youtube.com/watch?v=sFA9kX-Ud_c&list=PLhoH5vyxr6QqGu0i7tt_XoVK9v-KvZ3m6
-- Forum: https://www.reddit.com/r/lunarvim/
-- Discord: https://discord.com/invite/Xb9B4Ny

-- Clipboard in tmux, Herdr and over SSH, as in Neovim: this loads the helper Neovim's config loads, which is Omarchy's
-- own on Omarchy and chezmoi's copy with macOS added elsewhere (~/.config/nvim/lua/config/remote_clipboard.lua).
-- Yanks still go to the system clipboard (LunarVim's clipboard=unnamedplus); see docs/reference/editors.md.
local clipboard_helper = vim.fn.expand("~/.config/nvim/lua/config/remote_clipboard.lua")
if vim.fn.filereadable(clipboard_helper) == 1 then
  local ok, helper = pcall(dofile, clipboard_helper)
  if ok and type(helper) == "table" and type(helper.setup) == "function" then
    helper.setup()
  end
end

-- Pane navigation: Ctrl+h/j/k/l and Ctrl+Alt+arrows move between windows and, at LunarVim's edge, on into the next
-- tmux or Herdr pane (the script Vim and Neovim share). LunarVim maps lvim.keys right after this file runs, so its own
-- Normal-mode Ctrl+h/j/k/l are taken out of that table; its Terminal-mode ones stay.
local pane_navigate = vim.fn.expand("~/.vim/plugin/pane-navigate.vim")
if vim.fn.filereadable(pane_navigate) == 1 then
  vim.cmd.source(pane_navigate)
  vim.fn.PaneNavigateMap()
  for _, key in ipairs({ "<C-h>", "<C-j>", "<C-k>", "<C-l>" }) do
    lvim.keys.normal_mode[key] = nil
  end
end

-- Line endings: the script Vim and Neovim share warns when a CRLF or mixed file is opened and adds :Lf, which saves
-- the file with LF. lualine shows its label (CRLF or mixed, nothing for LF) first in section x. LunarVim fills the
-- sections from its style only when lualine is set up, after this file runs, so the component is added afterwards.
local line_endings = vim.fn.expand("~/.vim/plugin/line-endings.vim")
if vim.fn.filereadable(line_endings) == 1 then
  vim.cmd.source(line_endings)
  lvim.builtin.lualine.on_config_done = function(lualine)
    local config = lualine.get_config()
    table.insert(config.sections.lualine_x, 1, {
      function()
        return vim.b.line_endings or ""
      end,
      cond = function()
        return (vim.b.line_endings or "") ~= ""
      end,
      color = "WarningMsg",
    })
    lualine.setup(config)
  end
end
