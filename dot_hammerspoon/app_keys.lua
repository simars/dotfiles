-- App keys on the Caps layer (cheatsheet: "Open or Switch to an App"): Caps+O, then a letter, opens that app or switches to it.
-- A hint lists the letters while the next key is awaited (3 s); Esc, any other key, or 3 s of nothing cancels. Works
-- whether Caps is still held or already released, and with the Ctrl+Option+Cmd+O prefix. Built on window_keys's
-- addKey and awaitNext. Omarchy has the same keys (private guide ~/guides/omarchy/desktop-keys).

local M = {}

-- letter -> app (display name and bundle ID)
M.APPS = {
  a = { name = "Claude", bundle = "com.anthropic.claudefordesktop" },
  b = { name = "Chrome", bundle = "com.google.Chrome" },
  c = { name = "Cursor", bundle = "com.todesktop.230313mzl4w4u92" },
  e = { name = "VS Code", bundle = "com.microsoft.VSCode" },
  g = { name = "Ghostty", bundle = "com.mitchellh.ghostty" },
  h = { name = "Herdr", bundle = "dev.herdr.app" },
  i = { name = "Antigravity", bundle = "com.google.antigravity-ide" },
  m = { name = "Gemini", bundle = "com.google.GeminiMacOS" },
  o = { name = "Outlook", bundle = "com.microsoft.Outlook" },
  p = { name = "1Password", bundle = "com.1password.1password" },
  s = { name = "Slack", bundle = "com.tinyspeck.slackmacgap" },
  t = { name = "Teams", bundle = "com.microsoft.teams2" },
  z = { name = "Zoom", bundle = "us.zoom.xos" },
}

local ORDER = { "a", "b", "c", "e", "g", "h", "i", "m", "o", "p", "s", "t", "z" }

-- Bundle ID for a letter, nil for any other key.
function M.pick(letter)
  local app = letter and M.APPS[letter]
  return app and app.bundle or nil
end

function M.hint()
  local parts = {}
  for _, k in ipairs(ORDER) do parts[#parts + 1] = k:upper() .. " " .. M.APPS[k].name end
  return table.concat(parts, "  ")
end

function M.start()
  local keys = require("window_keys")
  local ok, err = keys.addKey("o", false, function()
    local alertId = hs.alert.show(M.hint(), 3)
    keys.awaitNext(function(key)
      hs.alert.closeSpecific(alertId)
      local app = key and M.APPS[key]
      if not app then return end
      if not hs.application.launchOrFocusByBundleID(app.bundle) then
        hs.alert.show(app.name .. " is not installed")
      end
    end, 3)
  end, nil)
  if not ok then hs.alert.show("app key o: " .. tostring(err)) end
end

return M
