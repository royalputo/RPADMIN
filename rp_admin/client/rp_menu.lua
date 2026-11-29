--[[
  RpAdmin — Dev By Royalputo
  In-game quick menu (txAdmin style): dark overlay panel with MAIN / PLAYERS /
  WEB tabs. Toggle with F5 or /rp. Staff-only (ACL groups checked server side).
]]

local allow = false
local visible = false
local collapsed = false
local activeTab = "main"
local webUrl = ""
local connectorOnline = false

local noclip = false
local playerIds = false
local searchText = ""
local scrollOffset = 0
local selIndex = 0
local vehicleIndex = 1
local selectedPlayer = nil
local hitZones = {}
local keyIndex = 0
local keyItems = {}

local TAB_ORDER = { "main", "players", "web" }

local VEHICLES = {
  { name = "Infernus", model = 411 },
  { name = "Rhino", model = 432 },
  { name = "Hydra", model = 520 },
  { name = "Sultan", model = 560 },
  { name = "Turismo", model = 515 },
}

local timeHour = 12
local WEATHERS = {
  { name = "Clear", id = 0 },
  { name = "Sunny", id = 1 },
  { name = "Cloudy", id = 3 },
  { name = "Rain", id = 8 },
  { name = "Fog", id = 9 },
}
local weatherIndex = 1

local function setTimeArrows(dir)
  timeHour = ((timeHour + dir) % 24 + 24) % 24
  triggerServerEvent("rpMenu:serverAction", localPlayer, "time", tostring(timeHour))
end

local function setWeatherArrows(dir)
  weatherIndex = ((weatherIndex - 1 + dir) % #WEATHERS + #WEATHERS) % #WEATHERS + 1
  triggerServerEvent("rpMenu:serverAction", localPlayer, "weather", tostring(WEATHERS[weatherIndex].id))
end

local function applyServerTime()
  triggerServerEvent("rpMenu:serverAction", localPlayer, "time", tostring(timeHour))
end

local function applyServerWeather()
  triggerServerEvent("rpMenu:serverAction", localPlayer, "weather", tostring(WEATHERS[weatherIndex].id))
end

-- ------------------------------------------------------------------
-- helpers
-- ------------------------------------------------------------------

local function setVisible(state)
  visible = state and allow
  if visible then
    showCursor(true)
  else
    showCursor(false)
    collapsed = false
    selectedPlayer = nil
    searchText = ""
    scrollOffset = 0
    selIndex = 0
    keyIndex = 0
    keyItems = {}
  end
end

local function toggleVisible()
  setVisible(not visible)
end

local function setNoclip(state)
  noclip = state
  setElementFrozen(localPlayer, state)
end

local function teleportSpawn()
  triggerServerEvent("rpMenu:teleport", localPlayer)
end

local function spawnVehicle()
  triggerServerEvent("rpMenu:vehicle", localPlayer, tostring(VEHICLES[vehicleIndex].model))
end

local function toggleNoclip()
  setNoclip(not noclip)
end

local function togglePlayerIds()
  playerIds = not playerIds
end

local function openAnnounceDialog()
  local sw, sh = guiGetScreenSize()
  local win = guiCreateWindow((sw - 420) / 2, (sh - 200) / 2, 420, 200, "RpAdmin — Send Announcement", false)
  guiWindowSetSizable(win, false)
  local edit = guiCreateEdit(10, 34, 400, 34, "", false, win)
  local btn = guiCreateButton(10, 80, 400, 36, "Send to all players", false, win)
  local cancel = guiCreateButton(10, 124, 400, 28, "Cancel", false, win)
  addEventHandler("onClientGUIClick", btn, function()
    local text = guiGetText(edit)
    if text and text ~= "" then
      triggerServerEvent("rpMenu:announce", localPlayer, text)
    end
    destroyElement(win)
  end, false)
  addEventHandler("onClientGUIClick", cancel, function()
    destroyElement(win)
  end, false)
  guiFocus(edit)
end

-- status from the server: staff permission, web url, connector state
local pendingToggle = false

local function requestToggle()
  if not allow then
    -- permission not known yet (e.g. logged in after the resource started):
    -- ask the server, and open the menu if the answer says staff.
    pendingToggle = true
    triggerServerEvent("rpMenu:requestStatus", localPlayer)
    return
  end
  setVisible(not visible)
end

addEvent("rpMenu:status", true)
addEventHandler("rpMenu:status", root, function(staff, url, online)
  allow = staff and true or false
  webUrl = url or ""
  connectorOnline = online and true or false
  if not allow and visible then setVisible(false) end
  if pendingToggle then
    pendingToggle = false
    if allow then
      setVisible(not visible)
    else
      outputChatBox("RpAdmin menu is for staff only", 255, 120, 120)
    end
  end
end)

addEventHandler("onClientResourceStart", resourceRoot, function()
  triggerServerEvent("rpMenu:requestStatus", localPlayer)
end)

-- ------------------------------------------------------------------
-- noclip + player id rendering
-- ------------------------------------------------------------------

local function moveNoclip()
  if not isElement(localPlayer) then return end
  local px, py, pz = getElementPosition(localPlayer)
  local cx, cy, cz, tx, ty, tz = getCameraMatrix()
  local dx, dy = tx - cx, ty - cy
  local len = math.sqrt(dx * dx + dy * dy)
  if len == 0 then return end
  local fx, fy = dx / len, dy / len
  local rx, ry = -fy, fx
  local speed = getKeyState("lshift") and 1.8 or 0.6
  local mx, my, mz = 0, 0, 0
  if getKeyState("w") then mx, my = mx + fx, my + fy end
  if getKeyState("s") then mx, my = mx - fx, my - fy end
  if getKeyState("a") then mx, my = mx - rx, my - ry end
  if getKeyState("d") then mx, my = mx + rx, my + ry end
  if getKeyState("space") then mz = mz + 0.9 end
  if getKeyState("lctrl") then mz = mz - 0.9 end
  if mx ~= 0 or my ~= 0 or mz ~= 0 then
    setElementPosition(localPlayer, px + mx * speed, py + my * speed, math.max(1, pz + mz * speed))
  end
end

local function drawPlayerIds()
  for _, player in ipairs(getElementsByType("player")) do
    if player ~= localPlayer then
      local px, py, pz = getElementPosition(player)
      if getDistanceBetweenPoints3D(px, py, pz, getElementPosition(localPlayer)) < 120 then
        local sx, sy = getScreenFromWorldPosition(px, py, pz + 1.15)
        if sx then
          dxDrawText("#" .. tostring(getElementID(player)) .. " " .. getPlayerName(player),
            sx, sy, sx, sy, tocolor(231, 235, 245, 220), 1, "default-bold")
        end
      end
    end
  end
end

-- players list filtered by the search box
local function filteredPlayers()
  local list = {}
  local q = searchText:lower()
  for _, player in ipairs(getElementsByType("player")) do
    if player ~= localPlayer then
      local name = getPlayerName(player)
      if q == "" or name:lower():find(q, 1, true) then
        list[#list + 1] = { name = name, id = getElementID(player), ping = getPlayerPing(player), you = player == localPlayer }
      end
    end
  end
  return list
end

-- ------------------------------------------------------------------
-- player detail dialog
-- ------------------------------------------------------------------

local detailFor = nil
local detailTab = "actions"
local detailInfo = nil
local dmMode = false
local dmText = ""

local function openDetail(name)
  detailFor = name
  detailTab = "actions"
  detailInfo = nil
  dmMode = false
  dmText = ""
  triggerServerEvent("rpMenu:playerInfo", localPlayer, name)
end

local function closeDetail()
  detailFor = nil
  detailInfo = nil
  detailTab = "actions"
  dmMode = false
  dmText = ""
end

addEvent("rpMenu:playerInfoData", true)
addEventHandler("rpMenu:playerInfoData", root, function(data)
  if data and detailFor and data.name == detailFor then
    detailInfo = data
  end
end)

-- ------------------------------------------------------------------
-- menu drawing
-- ------------------------------------------------------------------

local drawDetail -- forward declaration: drawMenu renders the dialog on top

local function inRect(px, py, x, y, w, h)
  return px >= x and px <= x + w and py >= y and py <= y + h
end

local function drawRow(x, y, w, h, icon, label, value, valueColor, onClick, arrows, isSelected, arrowsFn)
  local px, py = getCursorPosition()
  local hovered = px and py and inRect(px, py, x, y, w, h)
  local bg = isSelected and tocolor(35, 45, 72, 245) or (hovered and tocolor(30, 38, 56, 235) or tocolor(18, 22, 32, 220))
  dxDrawRectangle(x, y, w, h, bg)
  dxDrawRectangle(x, y + 3, 4, h - 6, isSelected and tocolor(122, 162, 255, 255) or tocolor(79, 124, 255, 200))
  dxDrawRectangle(x + 14, y + (h - 14) / 2, 10, 14, tocolor(79, 124, 255, 230))
  dxDrawText(icon, x + 14, y + (h - 14) / 2, x + 24, y + (h + 14) / 2, tocolor(255, 255, 255, 255), 1, "default-bold", "center", "center")
  dxDrawText(label, x + 34, y, x + w - 120, y + h, tocolor(231, 235, 245, 255), 1.05, "default-bold", "left", "center")
  if value then
    dxDrawText(value, x + 34, y, x + w - (arrows and 74 or 34), y + h, valueColor or tocolor(139, 147, 167, 255), 1, "default", "right", "center")
  end
  if arrows then
    dxDrawText("<", x + w - 66, y, x + w - 46, y + h, tocolor(122, 162, 255, 255), 1.1, "default-bold", "center", "center")
    dxDrawText(">", x + w - 36, y, x + w - 16, y + h, tocolor(122, 162, 255, 255), 1.1, "default-bold", "center", "center")
    hitZones[#hitZones + 1] = { x = x + w - 72, y = y, w = 28, h = h, act = "prev", arrowsFn = arrowsFn }
    hitZones[#hitZones + 1] = { x = x + w - 44, y = y, w = 28, h = h, act = "next", arrowsFn = arrowsFn }
  end
  if onClick then
    hitZones[#hitZones + 1] = { x = x, y = y, w = w, h = h, act = "click", onClick = onClick }
  end
end

local function drawMenu()
  hitZones = {}
  local sw, sh = guiGetScreenSize()
  local scale = math.max(0.8, math.min(1.4, sh / 900))
  local w = math.floor(360 * scale)
  local rowH = math.floor(40 * scale)
  local headerH = math.floor(56 * scale)
  local tabsH = math.floor(34 * scale)
  local footH = math.floor(24 * scale)
  local x = math.floor(24 * scale)

  local rows = 0
  if not collapsed then
    if activeTab == "main" then rows = 9 end
    if activeTab == "players" then rows = 0 end
    if activeTab == "web" then rows = 4 end
  end
  local h = headerH + tabsH + (collapsed and 0 or rows * rowH) + footH
  -- Anchored bottom-left, raised above the chat area.
  -- Move the panel by changing this line (bigger number = higher up).
  local y = math.floor(sh - h - 190 * scale)

  -- panel + top accent
  dxDrawRectangle(x, y, w, h, tocolor(10, 12, 18, 238))
  dxDrawRectangle(x, y, w / 2, 3, tocolor(79, 124, 255, 255))
  dxDrawRectangle(x + w / 2, y, w / 2, 3, tocolor(109, 91, 255, 255))

  -- header
  dxDrawText("RpAdmin", x + 16, y + 8, x + w - 120, y + 40, tocolor(231, 235, 245, 255), 1.35 * scale, "default-bold", "left", "center")
  dxDrawText("in-game · royalputo", x + 16, y + 38, x + w - 120, y + 52, tocolor(139, 147, 167, 255), 1 * scale, "default", "left", "center")
  dxDrawText("web panel", x + w - 110, y + 8, x + w - 16, y + 40, tocolor(122, 162, 255, 255), 1 * scale, "default-bold", "right", "center")
  dxDrawRectangle(x + 12, y + 46, w - 24, 1, tocolor(45, 52, 70, 255))

  -- tabs
  local tabs = { { id = "main", label = "MAIN" }, { id = "players", label = "PLAYERS" }, { id = "web", label = "WEB" } }
  local ty = y + headerH
  local tw = w / #tabs
  for i, t in ipairs(tabs) do
    local tx = x + (i - 1) * tw
    local active = activeTab == t.id
    dxDrawText(t.label, tx, ty, tx + tw, ty + tabsH, active and tocolor(122, 162, 255, 255) or tocolor(139, 147, 167, 255), 1 * scale, "default-bold", "center", "center")
    if active then
      dxDrawRectangle(tx + tw * 0.2, ty + tabsH - 3, tw * 0.6, 2, tocolor(79, 124, 255, 255))
    end
    hitZones[#hitZones + 1] = { x = tx, y = ty, w = tw, h = tabsH, act = "tab", tab = t.id }
  end
  dxDrawRectangle(x, ty + tabsH, w, 1, tocolor(45, 52, 70, 255))

  if collapsed then
    dxDrawText(collapsed and "▲" or "▼", x, y + h - footH, x + w, y + h, tocolor(139, 147, 167, 255), 1, "default-bold", "center", "center")
    hitZones[#hitZones + 1] = { x = x, y = y + h - footH, w = w, h = footH, act = "collapse" }
    return
  end

  local rowX = x + 8
  local rowW = w - 16
  local ry = ty + tabsH + 4

  -- keyboard navigation: clickable rows register here in draw order; the
  -- selected one is highlighted and Enter activates it.
  keyItems = {}
  local function addKeyItem(onClick, arrows, arrowsFn)
    local isSel = keyIndex == #keyItems + 1
    keyItems[#keyItems + 1] = { onClick = onClick, arrows = arrows or false, arrowsFn = arrowsFn }
    return isSel
  end

  if activeTab == "main" then
    drawRow(rowX, ry, rowW, rowH, "+", "Player Mode", noclip and "NoClip" or "Standard", noclip and tocolor(110, 231, 160, 255) or nil, toggleNoclip, false, addKeyItem(toggleNoclip))
    ry = ry + rowH
    drawRow(rowX, ry, rowW, rowH, ">", "Teleport", "Spawn", nil, teleportSpawn, false, addKeyItem(teleportSpawn))
    ry = ry + rowH
    drawRow(rowX, ry, rowW, rowH, "V", "Vehicle", VEHICLES[vehicleIndex].name, tocolor(122, 162, 255, 255), spawnVehicle, true, addKeyItem(spawnVehicle, true, function(dir)
      vehicleIndex = ((vehicleIndex - 1 + dir) % #VEHICLES + #VEHICLES) % #VEHICLES + 1
    end))
    ry = ry + rowH
    drawRow(rowX, ry, rowW, rowH, "+", "Heal", "Myself", nil, function() triggerServerEvent("rpMenu:heal", localPlayer) end, false, addKeyItem(function() triggerServerEvent("rpMenu:heal", localPlayer) end))
    ry = ry + rowH
    drawRow(rowX, ry, rowW, rowH, "@", "Send Announcement", nil, nil, openAnnounceDialog, false, addKeyItem(openAnnounceDialog))
    ry = ry + rowH
    drawRow(rowX, ry, rowW, rowH, "R", "Respawn Vehicles", nil, nil, function() triggerServerEvent("rpMenu:respawnVehicles", localPlayer) end, false, addKeyItem(function() triggerServerEvent("rpMenu:respawnVehicles", localPlayer) end))
    ry = ry + rowH
    drawRow(rowX, ry, rowW, rowH, "#", "Player IDs", playerIds and "On" or "Off", playerIds and tocolor(110, 231, 160, 255) or nil, togglePlayerIds, false, addKeyItem(togglePlayerIds))
    ry = ry + rowH
    drawRow(rowX, ry, rowW, rowH, "T", "Server Time", string.format("%02d:00", timeHour), tocolor(122, 162, 255, 255), applyServerTime, true, addKeyItem(applyServerTime, true, setTimeArrows))
    ry = ry + rowH
    drawRow(rowX, ry, rowW, rowH, "W", "Weather", WEATHERS[weatherIndex].name, tocolor(122, 162, 255, 255), applyServerWeather, true, addKeyItem(applyServerWeather, true, setWeatherArrows))
  elseif activeTab == "players" then
    -- txAdmin style: dimmed full-screen overlay with the player list
    dxDrawRectangle(0, 0, sw, sh, tocolor(5, 7, 12, 200))
    local px = math.floor(40 * scale)
    local pw = sw - px * 2
    local py = y + headerH + tabsH + 12
    local ph = sh - py - math.floor(60 * scale)
    dxDrawRectangle(px, py, pw, ph, tocolor(13, 16, 24, 238))
    dxDrawRectangle(px, py, pw, 2, tocolor(79, 124, 255, 255))

    local list = filteredPlayers()
    local total = #list

    dxDrawText("Online Players", px + 28, py + 16, px + pw, py + 60, tocolor(110, 231, 160, 255), 1.7 * scale, "default-bold", "left", "top")
    dxDrawText(total .. " players online", px + 30, py + 62, px + pw, py + 86, tocolor(139, 147, 167, 255), 1 * scale, "default", "left", "top")

    -- search box
    dxDrawRectangle(px + pw - 340, py + 24, 312, 34, tocolor(10, 12, 18, 220))
    dxDrawText("Search: " .. searchText .. "_", px + pw - 330, py + 24, px + pw - 40, py + 58,
      searchText == "" and tocolor(139, 147, 167, 255) or tocolor(231, 235, 245, 255), 1, "default", "left", "center")
    dxDrawText("type to search · wheel scroll · enter select", px + pw - 340, py + 64, px + pw - 28, py + 86,
      tocolor(98, 107, 128, 255), 0.95, "default", "right", "top")

    -- cards
    local cardH = math.floor(56 * scale)
    local cardW = pw - 56
    local cx = px + 28
    local cy0 = py + 100
    local visRows = math.max(1, math.floor((ph - (cy0 - py) - 16) / (cardH + 8)))
    local maxScroll = math.max(0, total - visRows)
    scrollOffset = math.max(0, math.min(scrollOffset, maxScroll))
    selIndex = math.max(0, math.min(selIndex, math.max(0, total - 1)))
    if selIndex >= scrollOffset + visRows then scrollOffset = selIndex - visRows + 1 end
    if selIndex < scrollOffset then scrollOffset = selIndex end

    if total == 0 then
      dxDrawText(searchText ~= "" and "No players match your search" or "No other players online",
        cx, cy0 + 10, cx + cardW, cy0 + 10 + cardH, tocolor(139, 147, 167, 255), 1.1, "default-bold", "left", "center")
    else
      local cy = cy0
      local drawn = 0
      for i = scrollOffset + 1, total do
        local p = list[i]
        local isSel = (selIndex + 1) == i
        if cy + cardH > py + ph - 8 and drawn >= visRows then break end
        -- card
        dxDrawRectangle(cx, cy, cardW, cardH, tocolor(17, 21, 31, 235))
        local bc = isSel and tocolor(110, 231, 160, 255) or tocolor(35, 90, 70, 255)
        dxDrawRectangle(cx, cy, 2, cardH, bc)
        dxDrawRectangle(cx, cy + cardH - 2, math.floor(cardW * 0.55), 2, bc)
        dxDrawRectangle(cx + 14, cy + (cardH - 24) / 2, 24, 24, tocolor(35, 90, 70, 235))
        dxDrawText(tostring(p.id or "?"), cx + 14, cy + (cardH - 24) / 2, cx + 38, cy + (cardH + 24) / 2,
          tocolor(110, 231, 160, 255), 0.95, "default-bold", "center", "center")
        dxDrawText(p.name .. (p.you and " (you)" or ""), cx + 50, cy, cx + cardW - 190, cy + cardH, tocolor(231, 235, 245, 255), 1.15, "default-bold", "left", "center")
        dxDrawText(p.ping .. " ms", cx + cardW - 170, cy, cx + cardW - 20, cy + cardH, tocolor(139, 147, 167, 255), 1, "default", "right", "center")
        hitZones[#hitZones + 1] = { x = cx, y = cy, w = cardW, h = cardH, act = "click",
          onClick = function() openDetail(p.name) end }
        drawn = drawn + 1
        cy = cy + cardH + 8
        if cy + cardH > py + ph - 8 then break end
      end

      -- scrollbar
      if total > visRows then
        local trackH = ph - 16
        local thumbH = math.max(30, math.floor(trackH * visRows / total))
        local thumbY = py + 8 + math.floor((trackH - thumbH) * (scrollOffset / math.max(1, maxScroll)))
        dxDrawRectangle(px + pw - 10, py + 8, 4, trackH, tocolor(30, 38, 56, 200))
        dxDrawRectangle(px + pw - 10, thumbY, 4, thumbH, tocolor(110, 231, 160, 200))
      end
    end
  elseif activeTab == "web" then
    drawRow(rowX, ry, rowW, rowH, "W", "Panel", webUrl ~= "" and webUrl or "not configured", tocolor(122, 162, 255, 255))
    ry = ry + rowH
    drawRow(rowX, ry, rowW, rowH, "o", "Connector", connectorOnline and "online" or "offline", connectorOnline and tocolor(110, 231, 160, 255) or tocolor(255, 154, 154, 255))
    ry = ry + rowH
    drawRow(rowX, ry, rowW, rowH, "@", "Announcement", nil, nil, openAnnounceDialog, false, addKeyItem(openAnnounceDialog))
    ry = ry + rowH
    dxDrawText("Open the web panel on your phone or PC to manage players,\nresources, bans, staff and script errors.",
      rowX + 14, ry, rowX + rowW - 8, ry + rowH * 2, tocolor(139, 147, 167, 255), 1, "default", "left", "top")
  end

  -- footer collapse arrow
  local fy = y + h - footH
  dxDrawRectangle(x, fy, w, 1, tocolor(45, 52, 70, 255))
  dxDrawText(collapsed and "▲" or "▼", x, fy, x + w, y + h, tocolor(139, 147, 167, 255), 1, "default-bold", "center", "center")
  hitZones[#hitZones + 1] = { x = x, y = fy, w = w, h = footH, act = "collapse" }

  -- keep the keyboard selection within the registered rows
  if keyIndex > #keyItems then keyIndex = #keyItems end

  drawDetail(scale)
end

-- ------------------------------------------------------------------
-- detail dialog drawing
-- ------------------------------------------------------------------

local function drawButton(x, y, w, h, label, color, onClick)
  dxDrawRectangle(x, y, w, h, tocolor(16, 20, 30, 235))
  dxDrawRectangle(x, y, w, 1, tocolor(110, 231, 160, 220))
  dxDrawRectangle(x, y + h - 1, w, 1, tocolor(110, 231, 160, 220))
  dxDrawRectangle(x, y, 1, h, tocolor(110, 231, 160, 220))
  dxDrawRectangle(x + w - 1, y, 1, h, tocolor(110, 231, 160, 220))
  dxDrawText(label, x, y, x + w, y + h, color, 0.95, "default-bold", "center", "center")
  hitZones[#hitZones + 1] = { x = x, y = y, w = w, h = h, act = "click", onClick = onClick }
end

function drawDetail(scale)
  if not detailFor then return end
  local sw, sh = guiGetScreenSize()
  dxDrawRectangle(0, 0, sw, sh, tocolor(5, 7, 12, 170))
  local w = math.floor(640 * scale)
  local h = math.floor(430 * scale)
  local x = math.floor((sw - w) / 2)
  local y = math.floor((sh - h) / 2)
  dxDrawRectangle(x, y, w, h, tocolor(13, 16, 24, 248))
  dxDrawRectangle(x, y, w, 2, tocolor(79, 124, 255, 255))

  -- title + close
  local infoId = (detailInfo and detailInfo.id) or "?"
  dxDrawText("[" .. tostring(infoId) .. "] " .. detailFor, x + 20, y + 14, x + w - 60, y + 50,
    tocolor(231, 235, 245, 255), 1.3 * scale, "default-bold", "left", "center")
  dxDrawText("x", x + w - 48, y + 10, x + w - 14, y + 50, tocolor(255, 154, 154, 255), 1.4, "default-bold", "center", "center")
  hitZones[#hitZones + 1] = { x = x + w - 52, y = y + 10, w = 42, h = 44, act = "click", onClick = closeDetail }
  dxDrawRectangle(x + 12, y + 52, w - 24, 1, tocolor(45, 52, 70, 255))

  -- sidebar
  local sx = x + 12
  local sy = y + 64
  local sw2 = math.floor(150 * scale)
  local tabs = { { id = "actions", label = "Actions" }, { id = "info", label = "Info" } }
  for _, t in ipairs(tabs) do
    local selected = detailTab == t.id
    dxDrawRectangle(sx, sy, sw2, math.floor(38 * scale), selected and tocolor(35, 45, 72, 245) or tocolor(16, 20, 30, 200))
    dxDrawText(t.label, sx + 12, sy, sx + sw2, sy + math.floor(38 * scale),
      selected and tocolor(231, 235, 245, 255) or tocolor(139, 147, 167, 255), 1.05 * scale, "default-bold", "left", "center")
    hitZones[#hitZones + 1] = { x = sx, y = sy, w = sw2, h = math.floor(38 * scale), act = "click",
      onClick = function() detailTab = t.id end }
    sy = sy + math.floor(44 * scale)
  end

  -- content
  local cx = sx + sw2 + 16
  local cw = x + w - cx - 16
  local cy = y + 64

  local function doAction(id)
    if id == "dm" then
      dmMode = true
      dmText = ""
      return
    end
    triggerServerEvent("rpMenu:playerAction", localPlayer, id, detailFor)
  end

  if detailTab == "actions" then
    dxDrawText("Player Actions", cx, cy, cx + cw, cy + 32, tocolor(231, 235, 245, 255), 1.25 * scale, "default-bold", "left", "top")
    cy = cy + 46
    local function group(title, items)
      dxDrawText(title, cx, cy, cx + cw, cy + 24, tocolor(139, 147, 167, 255), 1, "default", "left", "top")
      cy = cy + 30
      local bw = math.floor((cw - 3 * 10) / #items)
      local bh = math.floor(36 * scale)
      for i, it in ipairs(items) do
        local bx = cx + (i - 1) * (bw + 10)
        drawButton(bx, cy, bw, bh, it.label, tocolor(110, 231, 160, 255), function() doAction(it.id) end)
      end
      cy = cy + bh + 16
    end
    group("Moderation", {
      { id = "dm", label = "DM" },
      { id = "warn", label = "WARN" },
      { id = "kick", label = "KICK" },
      { id = "freeze", label = "FREEZE" },
    })
    group("Interaction", {
      { id = "heal", label = "HEAL" },
      { id = "goto", label = "GO TO" },
      { id = "bring", label = "BRING" },
      { id = "spectate", label = "SPECTATE" },
    })
    group("Troll", {
      { id = "slap", label = "SLAP" },
    })
    if dmMode then
      dxDrawRectangle(cx, y + h - 64, cw, 40, tocolor(10, 12, 18, 220))
      dxDrawText("DM to " .. detailFor .. ": " .. dmText .. "_", cx + 10, y + h - 64, cx + cw - 10, y + h - 24,
        tocolor(231, 235, 245, 255), 1, "default", "left", "center")
    end
  elseif detailTab == "info" then
    dxDrawText("Player Info", cx, cy, cx + cw, cy + 32, tocolor(231, 235, 245, 255), 1.25 * scale, "default-bold", "left", "top")
    cy = cy + 46
    if not detailInfo then
      dxDrawText("Loading info...", cx, cy, cx + cw, cy + 30, tocolor(139, 147, 167, 255), 1, "default", "left", "top")
      return
    end
    local rows = {
      { "Name", detailInfo.name },
      { "Element ID", tostring(detailInfo.id) },
      { "Ping", tostring(detailInfo.ping) .. " ms" },
      { "Health", tostring(detailInfo.health) .. " / 100" },
      { "Armor", tostring(detailInfo.armor) .. " / 100" },
      { "Account", detailInfo.account or "guest" },
      { "Serial", detailInfo.serial or "-" },
      { "IP", detailInfo.ip ~= "" and detailInfo.ip or "-" },
    }
    for _, r in ipairs(rows) do
      dxDrawText(r[1], cx, cy, cx + 130, cy + 26, tocolor(139, 147, 167, 255), 1, "default-bold", "left", "center")
      dxDrawText(r[2], cx + 140, cy, cx + cw, cy + 26, tocolor(231, 235, 245, 255), 1, "default", "left", "center")
      cy = cy + 30
    end
  end
end

-- ------------------------------------------------------------------
-- input
-- ------------------------------------------------------------------

local function handleClick(px, py)
  for _, zone in ipairs(hitZones) do
    if inRect(px, py, zone.x, zone.y, zone.w, zone.h) then
      if zone.act == "tab" then
        activeTab = zone.tab
        selectedPlayer = nil
        keyIndex = 0
        keyItems = {}
      elseif zone.act == "collapse" then
        collapsed = not collapsed
        keyIndex = 0
        keyItems = {}
      elseif zone.act == "prev" and zone.arrowsFn then
        zone.arrowsFn(-1)
      elseif zone.act == "next" and zone.arrowsFn then
        zone.arrowsFn(1)
      elseif zone.act == "click" and zone.onClick then
        zone.onClick()
      end
      return
    end
  end
end

-- keyboard navigation: arrows + enter, backspace closes
local function switchTab(dir)
  local current = 1
  for i, t in ipairs(TAB_ORDER) do
    if activeTab == t then current = i end
  end
  current = ((current - 1 + dir) % #TAB_ORDER) + 1
  activeTab = TAB_ORDER[current]
  selectedPlayer = nil
  searchText = ""
  scrollOffset = 0
  selIndex = 0
  keyIndex = 0
  keyItems = {}
end

local function menuKey(key)
  if not visible or not allow or collapsed then return end
  if detailFor then
    if key == "enter" and dmMode and dmText ~= "" then
      triggerServerEvent("rpMenu:playerAction", localPlayer, "dm", detailFor, dmText)
      dmText = ""
    end
    return
  end
  if activeTab == "players" then
    local list = filteredPlayers()
    local total = #list
    if total == 0 then return end
    if key == "arrow_u" then
      selIndex = math.max(0, selIndex - 1)
    elseif key == "arrow_d" then
      selIndex = math.min(total - 1, selIndex + 1)
    elseif key == "enter" then
      local p = list[selIndex + 1]
      if p then openDetail(p.name) end
    end
    return
  end
  local n = #keyItems
  if n == 0 then return end
  keyIndex = math.max(0, math.min(n, keyIndex))
  local item = keyItems[keyIndex]
  if key == "arrow_u" then
    keyIndex = keyIndex <= 1 and n or keyIndex - 1
  elseif key == "arrow_d" then
    keyIndex = keyIndex >= n and 1 or keyIndex + 1
  elseif key == "enter" then
    if item and item.onClick then item.onClick() end
  elseif key == "arrow_l" then
    if item and item.arrows and item.arrowsFn then
      item.arrowsFn(-1)
    else
      switchTab(-1)
    end
  elseif key == "arrow_r" then
    if item and item.arrows and item.arrowsFn then
      item.arrowsFn(1)
    else
      switchTab(1)
    end
  end
end

bindKey("arrow_u", "down", function() menuKey("arrow_u") end)
bindKey("arrow_d", "down", function() menuKey("arrow_d") end)
bindKey("arrow_l", "down", function() menuKey("arrow_l") end)
bindKey("arrow_r", "down", function() menuKey("arrow_r") end)
bindKey("enter", "down", function() menuKey("enter") end)
bindKey("backspace", "down", function()
  if visible and allow and detailFor then
    if dmMode and dmText ~= "" then
      dmText = dmText:sub(1, -2)
    else
      closeDetail()
    end
    return
  end
  if visible and allow and activeTab == "players" then
    if searchText ~= "" then
      searchText = searchText:sub(1, -2)
      selIndex = 0
      scrollOffset = 0
    else
      setVisible(false)
    end
    return
  end
  if visible and allow then setVisible(false) end
end)

-- typed characters feed the players search box
addEventHandler("onClientCharacter", root, function(ch)
  if visible and allow and detailFor and dmMode and ch and string.byte(ch) and string.byte(ch) >= 32 then
    dmText = dmText .. ch
    return
  end
  if visible and allow and activeTab == "players" and ch and string.byte(ch) and string.byte(ch) >= 32 then
    searchText = searchText .. ch
    selIndex = 0
    scrollOffset = 0
  end
end)

-- mouse wheel scrolls the players overlay
bindKey("mouse_wheel_up", "down", function()
  if visible and allow and activeTab == "players" then
    scrollOffset = math.max(0, scrollOffset - 2)
  end
end)
bindKey("mouse_wheel_down", "down", function()
  if visible and allow and activeTab == "players" then
    scrollOffset = scrollOffset + 2
  end
end)

addEventHandler("onClientRender", root, function()
  if visible and allow then
    drawMenu()
  end
  if noclip then
    moveNoclip()
  end
  if playerIds then
    drawPlayerIds()
  end
end)

addEventHandler("onClientClick", root, function(button, state, absoluteX, absoluteY)
  if button ~= "left" or state ~= "down" or not visible or not allow then return end
  handleClick(absoluteX, absoluteY)
end)

bindKey("F5", "down", requestToggle)
addCommandHandler("rp", requestToggle)
