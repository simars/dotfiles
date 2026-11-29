-- Dictation keys (cheatsheet: "Dictation (macOS and Omarchy)"): hold Right Option alone for 0.3 s to dictate (release
-- stops), Caps+Space toggles. Right Option plus any key within 0.3 s types as usual: the event tap never consumes
-- events. The backend is Superwhisper or Apple's dictation, read at each press from ~/.local/state/dictation/backend
-- (`apple` or `superwhisper`; missing means Superwhisper when it is installed, else Apple), switched by
-- ~/.local/bin/dictation-switch, which opens hammerspoon://dictation-changed so the menu bar item refreshes.
-- Superwhisper is driven by its own links (superwhisper://record, /record/start, /record/stop) opened with `open -g`,
-- so it stays in the background and types into the app that has the cursor. Its CLI (`superwhisper start`) runs a
-- plain `open`, which brings Superwhisper to the front: the text then went to Superwhisper itself.
-- Caps+Space is added to window_keys's Caps layer with its addKey.

local M = {}

local HOME = os.getenv("HOME") or ""
local STATE = HOME .. "/.local/state/dictation/backend"
local APP = "/Applications/superwhisper.app"
local HOLD = 0.3
local RIGHT_OPTION = 61

-- Right Option hold state. kind: "down", "up", "key" (another key pressed while held), "tick" (timer check).
-- Returns "start", "stop" or nil.
local armedAt, started = nil, false
function M.rightOption(kind, now)
  if kind == "down" then
    armedAt, started = now, false
  elseif kind == "tick" then
    if armedAt and not started and now - armedAt >= HOLD then
      started = true
      return "start"
    end
  elseif kind == "key" then
    if armedAt and not started then armedAt = nil end
  elseif kind == "up" then
    local wasStarted = started
    armedAt, started = nil, false
    if wasStarted then return "stop" end
  end
  return nil
end

-- Is Right Option down after a keyCode-61 flagsChanged event? The alt flag is also set by Left Option, so prefer the
-- device flag NX_DEVICERALTKEYMASK (0x40) from the raw event flags (raw, nil when unavailable). Without it: alt unset
-- means Right is up; otherwise the event toggles the state. Self-correcting. Returns the kind for rightOption and the
-- new state.
local rightDown = false
function M.rightEvent(isDown, alt, raw)
  local down
  if raw then down = (raw & 0x40) ~= 0
  elseif not alt then down = false
  else down = not isDown end
  return down and "down" or "up", down
end

-- Right Option arms dictation only when no other modifier is already held (Ctrl, Cmd, Shift, Fn): that is a shortcut
-- or a gesture, not a dictation press. flags is the table from event:getFlags().
function M.mayArm(flags)
  flags = flags or {}
  return not (flags.ctrl or flags.cmd or flags.shift or flags.fn)
end

-- argv lists for op = toggle|start|stop; Apple's is the single entry "menu" (see M.appleDictation). -g: Superwhisper
-- stays in the background (see the top).
local SW_LINKS = { toggle = "superwhisper://record", start = "superwhisper://record/start", stop = "superwhisper://record/stop" }
function M.commands(backend, op)
  if backend == "apple" then return { "menu" } end
  return { "/usr/bin/open", "-g", SW_LINKS[op] or SW_LINKS.toggle }
end

local function fileExists(path)
  local f = io.open(path, "r")
  if f then f:close() return true end
  return false
end

function M.backend()
  local f = io.open(STATE, "r")
  if f then
    local v = (f:read("*l") or ""):gsub("%s+", "")
    f:close()
    if v == "apple" or v == "superwhisper" then return v end
  end
  return fileExists(APP .. "/Contents/Info.plist") and "superwhisper" or "apple"
end

-- The Edit menu's label differs by macOS version: with or without the ellipsis.
local APPLE_START = { { "Edit", "Start Dictation…" }, { "Edit", "Start Dictation" } }
local APPLE_STOP = { { "Edit", "Stop Dictation…" }, { "Edit", "Stop Dictation" } }

local function findItem(app, labels)
  for _, path in ipairs(labels) do
    if app:findMenuItem(path) then return path end
  end
end

function M.appleDictation(op)
  local app = hs.application.frontmostApplication()
  local ok = false
  if app then
    if op == "toggle" then
      op = findItem(app, APPLE_STOP) and "stop" or "start"
    end
    local path = findItem(app, op == "stop" and APPLE_STOP or APPLE_START)
    ok = path and app:selectMenuItem(path) or false
  end
  if not ok then hs.alert.show("Apple dictation: use its own key (System Settings > Keyboard > Dictation)") end
end

function M.run(op)
  local backend = M.backend()
  if backend == "apple" then return M.appleDictation(op) end
  if not fileExists(APP .. "/Contents/Info.plist") then
    hs.alert.show("Superwhisper is not installed")
    return
  end
  local argv = M.commands(backend, op)
  local path = table.remove(argv, 1)
  hs.task.new(path, nil, argv):start()
end

local function refreshMenu()
  if not M.menubar then return end
  local current = M.backend()
  M.menubar:setTitle(current == "apple" and "🎙 Apple" or "🎙 SW")
  local items = {}
  for _, b in ipairs({ { "superwhisper", "Superwhisper" }, { "apple", "Apple dictation" } }) do
    items[#items + 1] = {
      title = b[2],
      checked = (current == b[1]),
      fn = function()
        hs.task.new(HOME .. "/.local/bin/dictation-switch", nil, { b[1] }):start()
      end,
    }
  end
  M.menubar:setMenu(items)
end

function M.start()
  M.menubar = hs.menubar.new()
  refreshMenu()
  M.urlEvent = hs.urlevent.bind("dictation-changed", refreshMenu)

  local ok, err = require("window_keys").addKey("space", false, function() M.run("toggle") end)
  if not ok then hs.alert.show("dictation key space: " .. tostring(err)) end

  -- Never consumes events: typing, accents and shortcuts pass through unchanged.
  local types = hs.eventtap.event.types
  M.timer = nil
  local function tick()
    if M.rightOption("tick", hs.timer.secondsSinceEpoch()) == "start" then M.run("start") end
    if M.timer and not M.armed() then M.timer:stop() end
  end
  M.timer = hs.timer.new(0.05, tick)
  M.tap = hs.eventtap.new({ types.flagsChanged, types.keyDown, types.leftMouseDown, types.rightMouseDown, types.otherMouseDown }, function(event)
    local now = hs.timer.secondsSinceEpoch()
    if event:getType() == types.flagsChanged then
      if event:getKeyCode() == RIGHT_OPTION then
        local flags = event:getFlags()
        local okRaw, raw = pcall(function() return event:rawFlags() & hs.eventtap.event.rawFlagMasks.deviceRightAlternate end)
        local kind
        kind, rightDown = M.rightEvent(rightDown, flags.alt, okRaw and tonumber(raw) or nil)
        if kind == "down" then
          if M.mayArm(flags) then
            M.rightOption("down", now)
            M.timer:start()
          end
        else
          if M.rightOption("up", now) == "stop" then M.run("stop") end
          M.timer:stop()
        end
      else
        M.rightOption("key", now)
      end
    else
      M.rightOption("key", now)
    end
    return false
  end):start()
  -- macOS turns an event tap off when a callback is slow, and the Right Option release may be lost then: restart the
  -- tap, and stop a recording that Right Option started.
  M.watch = hs.timer.doEvery(5, function()
    if M.tap:isEnabled() then return end
    local wasStarted = started
    M.rightOption("up", hs.timer.secondsSinceEpoch())
    rightDown = false
    M.timer:stop()
    if wasStarted then M.run("stop") end
    M.tap:start()
  end)
end

function M.armed() return armedAt ~= nil end

return M
