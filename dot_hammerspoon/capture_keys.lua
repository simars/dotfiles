-- Capture keys on the Caps layer (cheatsheet: "Captures"): Caps+C area, Caps+Shift+C full screen, Caps+X text, Caps+V
-- record, Caps+M menu, Caps+P colour picker. CleanShot X does C, Shift+C, X and M when installed (checked at each
-- press, through its cleanshot:// links, which need no setting), else macOS's own tools: X runs ~/.local/bin/screen-text
-- (macOS's text recognition, ocr-image). V is macOS's own recording on every Mac: the screenshot toolbar in video mode
-- (as Cmd+Shift+5), with -p: saved where macOS's own settings say (its toolbar's Options > Save to; without -p or a file
-- it fails with "No screen capture file specified"); pressed again while that toolbar's task still runs, it presses Cmd+Ctrl+Esc, macOS's stop-recording
-- key. Nothing in CleanShot has to be set. The keys are added to window_keys's Caps layer and prefix with its addKey.
-- Omarchy has the same keys (private guide ~/guides/omarchy/desktop-keys).

local M = {}

local BUNDLES = { "com.getcleanshot.app-setapp", "pl.maketheweb.cleanshotx" }
local HOME = os.getenv("HOME") or ""
local SCREEN_TEXT = HOME .. "/.local/bin/screen-text"
local RECORD = { "/usr/sbin/screencapture", "-i", "-U", "-J", "video", "-p" }

local function hasCleanShot()
  for _, id in ipairs(BUNDLES) do
    if hs.application.pathForBundleID(id) then return true end
  end
  return false
end

-- key-id -> { kind = "url"|"cmd"|"text"|"record"|"color", value = string }
function M.actions(clean)
  local function pick(a, b) return clean and a or b end
  return {
    ["c"] = pick({ kind = "url", value = "cleanshot://capture-area" }, { kind = "cmd", value = "/usr/sbin/screencapture -i -c" }),
    ["shift+c"] = pick({ kind = "url", value = "cleanshot://capture-fullscreen" }, { kind = "cmd", value = "/usr/sbin/screencapture -c" }),
    ["x"] = pick({ kind = "url", value = "cleanshot://capture-text" }, { kind = "text", value = SCREEN_TEXT }),
    ["v"] = { kind = "record", value = table.concat(RECORD, " ") },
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

-- Caps+V: "start" opens the toolbar; "stop" while the toolbar task started here still runs (a recording, or the
-- toolbar still open).
function M.recordStep(running) return running and "stop" or "start" end
local recorder = nil
local function record()
  if M.recordStep(recorder ~= nil and recorder:isRunning()) == "stop" then
    require("window_keys").postKey({ "cmd", "ctrl" }, "escape")
    return
  end
  local args = { table.unpack(RECORD, 2) }
  local task
  task = hs.task.new(RECORD[1], function(code, _, err)
    if recorder == task then recorder = nil end
    local line = M.lastLine(err)
    if code ~= 0 and line then hs.alert.show("Screen recording: " .. line) end
  end, args)
  recorder = task
  if not task:start() then
    recorder = nil
    hs.alert.show("Screen recording: could not start screencapture; use Cmd+Shift+5")
  end
end

-- Caps+X without CleanShot: screen-text's last line says what happened ("Copied 42 characters", "No text found").
function M.lastLine(text)
  local last
  for line in (text or ""):gmatch("[^\n]+") do
    if line:match("%S") then last = line end
  end
  return last
end
local function screenText(path)
  local f = io.open(path, "r")
  if not f then
    hs.alert.show("Text from screen: ~/.local/bin/screen-text is missing (chezmoi apply)")
    return
  end
  f:close()
  hs.task.new(path, function(code, out, err)
    local line
    if code ~= 0 then line = M.lastLine(err) or M.lastLine(out) else line = M.lastLine(out) end
    if line and line ~= "Cancelled" then hs.alert.show(line) end
  end, {}):start()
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
  elseif action.kind == "text" then
    screenText(action.value)
  elseif action.kind == "record" then
    record()
  elseif action.kind == "color" then
    pickColor()
  end
end

function M.start()
  local keys = require("window_keys")
  for _, spec in ipairs({ { "c", false }, { "c", true }, { "x", false }, { "v", false }, { "m", false }, { "p", false } }) do
    local key, shift = spec[1], spec[2]
    local id = (shift and "shift+" or "") .. key
    local fn = function() M.run(id) end
    local ok, err = keys.addKey(key, shift, fn)
    if not ok then
      -- Another app holds Ctrl+Option+Cmd+key (CleanShot's own Record shortcut was Ctrl+Option+Cmd+V): Caps+key still works.
      ok = keys.addKey(key, shift, fn, { hotkey = false })
      hs.alert.show("capture key " .. id .. ": " .. tostring(err) .. (ok and " (another app has the Ctrl+Option+Cmd key; Caps works)" or ""))
    end
  end
end

return M
