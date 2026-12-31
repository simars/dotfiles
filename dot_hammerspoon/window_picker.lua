-- Window picker (cheatsheet: "Window Keys"): Caps+J, or Ctrl+Option+Cmd+J, searches the open windows on every
-- desktop by title, app or desktop number and jumps to the one picked. Omarchy has the same key (private guide
-- ~/guides/omarchy/desktop-keys). A window macOS gives no title for is listed under its app's name.
-- Minimized windows that are on no desktop are not listed: Cmd+Ctrl+U brings those back.

local M = {}

local STEP = 0.05 -- s, between looks for the desktop being slid to
local LOOKS = 30 -- the most looks: 1.5 s, then the app is just activated
local SETTLE = 0.1 -- s, for the list to close and hand focus back

-- macOS's list of every window on every desktop, front to back. hs.window.list has only what is on screen, whatever
-- it is asked for, so CoreGraphics is read directly (titles need Hammerspoon to have Screen Recording). The list is
-- mostly invisible surfaces (1,614 entries on one Mac, 2 s to decode), so only what is used comes back.
local CG_LIST = [[
  ObjC.import('CoreGraphics');
  var list = ObjC.deepUnwrap(ObjC.castRefToObject($.CGWindowListCopyWindowInfo(0, 0)));
  JSON.stringify(list.filter(function (w) {
    var size = w.kCGWindowBounds; // ordinary windows; smaller ones are tooltips and helpers
    return w.kCGWindowLayer === 0 && size.Width > 200 && size.Height > 100;
  }).map(function (w) { return { id: w.kCGWindowNumber, pid: w.kCGWindowOwnerPID, name: w.kCGWindowName || "" }; }));
]]

local function allWindows()
  local ok, json = hs.osascript.javascript(CG_LIST)
  if not ok then error("could not read macOS's window list") end
  return hs.json.decode(json)
end

-- The app's windows by id: only those on a shown desktop. Never hs.window.get, which asks every running app each
-- time it is called.
local function handles(app)
  local byId = {}
  for _, win in ipairs(app:allWindows()) do
    local id = win:id()
    if id then byId[id] = win end
  end
  return byId
end

-- Every app window: {id, app, title, place}, grouped by desktop, the shown desktops first, then in desktop order.
-- Front to back within one, the focused window last (so Enter alone goes to the other window here).
local function windows(places)
  local byId, order = {}, {}
  for i, w in ipairs(allWindows()) do byId[w.id], order[w.id] = w, i end
  local focused = hs.window.focusedWindow()
  local focusedId = focused and focused:id()
  local active = hs.spaces.activeSpaces() or {}
  local found, asked = {}, {} -- asked: each app's windows, by pid
  local listed = {} -- by id: a window on every desktop comes up once for each, and is listed once
  for n, place in ipairs(places) do
    local group = active[place.uuid] == place.space and 0 or n
    for _, id in ipairs(hs.spaces.windowsForSpace(place.space) or {}) do
      local w = byId[id]
      local app = w and hs.application.applicationForPID(w.pid)
      if app and app:kind() == 1 then -- an app with a Dock icon
        local entry = listed[id]
        if entry then
          entry.everywhere = true
          if group == 0 then entry.place, entry.group = place, group end -- no switch needed to reach it
        else
          asked[w.pid] = asked[w.pid] or handles(app)
          local win = asked[w.pid][id]
          local title = win and win:title() or ""
          if title == "" then title = w.name end
          entry = { id = id, app = app, title = title, place = place, group = group, rank = order[id],
            reported = win ~= nil }
          found[#found + 1], listed[id] = entry, entry
        end
      end
    end
  end
  -- An app answers for its windows on a shown desktop. One on every desktop that it leaves out there is a hidden
  -- panel (Claude has two): nothing to jump to.
  for i = #found, 1, -1 do
    local e = found[i]
    if e.everywhere and e.group == 0 and not e.reported then table.remove(found, i) end
  end
  table.sort(found, function(a, b)
    if a.group ~= b.group then return a.group < b.group end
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
  local win = handles(entry.app)[entry.id] -- again: a window on another desktop is only reachable once it shows
  if not win then return entry.app:activate() end
  if win:isMinimized() then win:unminimize() end
  win:focus()
end

local function shown(place)
  return (hs.spaces.activeSpaces() or {})[place.uuid] == place.space
end

local function after(seconds, fn)
  M.timer = hs.timer.doAfter(seconds, fn)
end

-- Focus once macOS shows the desktop and the app answers for the window there.
local function focusWhenShown(entry, looks)
  after(STEP, function()
    if looks <= 1 or (shown(entry.place) and handles(entry.app)[entry.id]) then
      after(SETTLE, function() focus(entry) end)
    else
      focusWhenShown(entry, looks - 1)
    end
  end)
end

local function jump(entry)
  local place = entry.place
  if shown(place) or not place.desktop then return after(SETTLE, function() focus(entry) end) end
  require("window_keys").showDesktop(place.desktop)
  focusWhenShown(entry, LOOKS)
end

function M.show()
  local found = windows(spaces())
  local choices = {}
  for i, w in ipairs(found) do
    local sub = (w.everywhere and "All desktops" or w.place.label) .. " · " .. w.app:name()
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
