-- Window picker (cheatsheet: "Window Keys"): Caps+J, or Ctrl+Option+Cmd+J, searches the open windows on every
-- desktop by title, app or desktop number and jumps to the one picked. Omarchy has the same key (private guide
-- ~/guides/omarchy/desktop-keys). A window macOS gives no title for is listed under its app's name.
-- Minimized windows that are on no desktop are not listed: Cmd+Ctrl+U brings those back.

local M = {}

local SWITCH = 1.0 -- s, macOS's slide to another desktop
local SETTLE = 0.1 -- s, for the list to close and hand focus back

-- Every window on every desktop: {id, app, title, space}, front to back, the focused one last (so Enter alone goes
-- back to the previous window).
local function windows(places)
  local byId, order = {}, {}
  for i, w in ipairs(hs.window.list(true) or {}) do byId[w.kCGWindowNumber], order[w.kCGWindowNumber] = w, i end
  local focused = hs.window.focusedWindow()
  local focusedId = focused and focused:id()
  local found = {}
  for _, place in ipairs(places) do
    for _, id in ipairs(hs.spaces.windowsForSpace(place.space) or {}) do
      local w = byId[id]
      local size = w and w.kCGWindowBounds
      -- layer 0: ordinary windows; small ones are tooltips and helpers
      if w and w.kCGWindowLayer == 0 and size.Width > 200 and size.Height > 100 then
        local app = hs.application.applicationForPID(w.kCGWindowOwnerPID)
        if app and app:kind() == 1 then -- an app with a Dock icon
          local win = hs.window.get(id)
          local title = win and win:title() or ""
          if title == "" then title = w.kCGWindowName or "" end
          found[#found + 1] = { id = id, app = app, title = title, place = place, rank = order[id] }
        end
      end
    end
  end
  table.sort(found, function(a, b)
    if (a.id == focusedId) ~= (b.id == focusedId) then return b.id == focusedId end
    return a.rank < b.rank
  end)
  return found
end

-- Every space, screen by screen: {space, screen, label, desktop}. desktop is macOS's global Desktop number (what
-- its "Switch to Desktop N" shortcut takes), nil for a full-screen space.
local function spaces()
  local places, global = {}, 0
  local primary = hs.screen.primaryScreen():getUUID()
  local screens = hs.screen.allScreens()
  for _, display in ipairs(hs.spaces.data_managedDisplaySpaces() or {}) do
    local uuid = display["Display Identifier"]
    if uuid == "Main" then uuid = primary end
    local screen
    for _, s in ipairs(screens) do
      if s:getUUID() == uuid then screen = s end
    end
    local n = 0
    for _, space in ipairs(display.Spaces or {}) do
      local place = { space = space.ManagedSpaceID, uuid = uuid, label = "Full screen" }
      if space.type == 0 then
        n, global = n + 1, global + 1
        place.desktop, place.label = global, "Desktop " .. n -- per screen, as Caps+N counts
      end
      if screen and #screens > 1 then place.screen = screen:name() end
      places[#places + 1] = place
    end
  end
  return places
end

local function focus(entry)
  local win = hs.window.get(entry.id) -- again: a window on another desktop may only be reachable once it shows
  if not win then return entry.app:activate() end
  if win:isMinimized() then win:unminimize() end
  win:focus()
end

local function jump(entry)
  local place = entry.place
  local shown = (hs.spaces.activeSpaces() or {})[place.uuid] == place.space
  local switch = not shown and place.desktop
  if switch then require("window_keys").showDesktop(place.desktop) end
  M.timer = hs.timer.doAfter(switch and SWITCH or SETTLE, function() focus(entry) end)
end

function M.show()
  local found = windows(spaces())
  local choices = {}
  for i, w in ipairs(found) do
    local sub = w.place.label .. " · " .. w.app:name()
    if w.place.screen then sub = sub .. " · " .. w.place.screen end
    choices[#choices + 1] = { text = w.title ~= "" and w.title or w.app:name(), subText = sub, index = i }
  end
  M.chooser = M.chooser or hs.chooser.new(function(choice)
    if choice then jump(M.found[choice.index]) end
  end)
  M.found = found
  M.chooser:searchSubText(true):query(""):choices(choices):show()
end

function M.start()
  local ok, err = require("window_keys").addKey("j", false, M.show)
  if not ok then hs.alert.show("window picker key j: " .. tostring(err)) end
end

return M
