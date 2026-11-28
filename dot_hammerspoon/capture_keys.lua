-- Capture keys on the Caps layer (cheatsheet: "Captures"): Caps+C area, Caps+Shift+C full screen, Caps+X text, Caps+V
-- record, Caps+M menu, Caps+P colour picker. CleanShot X does them when installed (checked at each press), else macOS's
-- own tools. Caps+V only types CleanShot's own Record Screen shortcut, Ctrl+Option+Cmd+V (set once by hand, which the
-- apply's to-do says when it is not), so V has no Hammerspoon hotkey of its own. The keys are added to window_keys's
-- Caps layer and prefix with its addKey. Omarchy has the same keys (private guide ~/guides/omarchy/desktop-keys).

local M = {}

local BUNDLES = { "com.getcleanshot.app-setapp", "pl.maketheweb.cleanshotx" }

local function hasCleanShot()
  for _, id in ipairs(BUNDLES) do
    if hs.application.pathForBundleID(id) then return true end
  end
  return false
end

-- key-id -> { kind = "url"|"cmd"|"post"|"color"|"alert", value = string }
function M.actions(clean)
  local function pick(a, b) return clean and a or b end
  return {
    ["c"] = pick({ kind = "url", value = "cleanshot://capture-area" }, { kind = "cmd", value = "/usr/sbin/screencapture -i -c" }),
    ["shift+c"] = pick({ kind = "url", value = "cleanshot://capture-fullscreen" }, { kind = "cmd", value = "/usr/sbin/screencapture -c" }),
    ["x"] = pick({ kind = "url", value = "cleanshot://capture-text" }, { kind = "alert", value = "Text from screen needs CleanShot X" }),
    ["v"] = pick({ kind = "post", value = "v" }, { kind = "alert", value = "Screen recording: use Cmd+Shift+5 (CleanShot X not installed)" }),
    ["m"] = pick({ kind = "url", value = "cleanshot://all-in-one" }, { kind = "cmd", value = "/usr/bin/open -a Screenshot" }),
    ["p"] = { kind = "color", value = "" },
  }
end

local function pickColor()
  hs.dialog.color.callback(function(color, closed)
    if not closed then return end
    if type(color) ~= "table" or type(color.red) ~= "number" then
      hs.alert.show("Colour not in RGB")
      return
    end
    local function byte(x) return math.floor((x or 0) * 255 + 0.5) end
    hs.pasteboard.setContents(string.format("#%02X%02X%02X", byte(color.red), byte(color.green), byte(color.blue)))
  end)
  hs.dialog.color.show()
end

function M.run(id)
  local action = M.actions(hasCleanShot())[id]
  if not action then error("capture_keys: no action for " .. tostring(id)) end
  if action.kind == "url" then
    hs.task.new("/usr/bin/open", nil, { "-g", action.value }):start()
  elseif action.kind == "cmd" then
    local words = {}
    for word in action.value:gmatch("%S+") do words[#words + 1] = word end
    local path = table.remove(words, 1)
    hs.task.new(path, nil, words):start()
  elseif action.kind == "post" then
    require("window_keys").postPrefixKey(action.value)
  elseif action.kind == "color" then
    pickColor()
  elseif action.kind == "alert" then
    hs.alert.show(action.value)
  end
end

function M.start()
  local keys = require("window_keys")
  for _, spec in ipairs({ { "c", false }, { "c", true }, { "x", false }, { "v", false }, { "m", false }, { "p", false } }) do
    local key, shift = spec[1], spec[2]
    local id = (shift and "shift+" or "") .. key
    local ok, err = keys.addKey(key, shift, function() M.run(id) end, key == "v" and { hotkey = false } or nil)
    if not ok then hs.alert.show("capture key " .. id .. ": " .. tostring(err)) end
  end
end

return M
