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

-- ------------------------------------------------------------------
-- menu drawing
-- ------------------------------------------------------------------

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
    if activeTab == "players" then rows = math.min(8, math.max(3, math.floor((sh - headerH - tabsH - footH - 100 * scale) / rowH) - 1)) end
    if activeTab == "web" then rows = 4 end
  end
  local h = headerH + tabsH + (collapsed and 0 or rows * rowH) + footH
  -- Anchored bottom-left so the panel sits below the chat area.
  -- Move the panel by changing this line (smaller y = higher up).
  local y = math.floor(sh - h - 24 * scale)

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
  if keyIndex > #keyItems + 1 then keyIndex = 0 end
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
    local listed = 0
    for _, player in ipairs(getElementsByType("player")) do
      if player ~= localPlayer and listed < rows - 1 then
        local name = getPlayerName(player)
        local selected = selectedPlayer == name
        drawRow(rowX, ry, rowW, rowH, "o", name, selected and "close" or nil, selected and tocolor(122, 162, 255, 255) or nil, function()
          selectedPlayer = selected and nil or name
        end, false, addKeyItem(function()
          selectedPlayer = selected and nil or name
        end))
        ry = ry + rowH
        if selected then
          local actions = {
            { id = "kick", label = "KICK", color = tocolor(255, 154, 154, 255) },
            { id = "ban", label = "BAN", color = tocolor(255, 154, 154, 255) },
            { id = "mute", label = "MUTE", color = tocolor(251, 191, 92, 255) },
            { id = "freeze", label = "FRZ", color = tocolor(251, 191, 92, 255) },
            { id = "heal", label = "HEAL", color = tocolor(110, 231, 160, 255) },
            { id = "bring", label = "BRING", color = tocolor(122, 162, 255, 255) },
            { id = "slap", label = "SLAP", color = tocolor(251, 191, 92, 255) },
            { id = "goto", label = "GOTO", color = tocolor(122, 162, 255, 255) },
          }
          local bw = math.floor((rowW - 24) / 4)
          local bh = math.floor(rowH * 0.65)
          for ai, a in ipairs(actions) do
            local col = (ai - 1) % 4
            local rowOff = math.floor((ai - 1) / 4)
            local bx = rowX + 8 + col * (bw + 8)
            local by = ry + rowOff * (bh + 4)
            dxDrawRectangle(bx, by, bw, bh, tocolor(23, 28, 42, 235))
            dxDrawText(a.label, bx, by, bx + bw, by + bh, a.color, 0.95, "default-bold", "center", "center")
            hitZones[#hitZones + 1] = {
              x = bx, y = by, w = bw, h = bh, act = "click",
              onClick = function() triggerServerEvent("rpMenu:playerAction", localPlayer, a.id, name) end,
            }
          end
          ry = ry + 2 * (bh + 4)
          listed = listed + 1
        end
        listed = listed + 1
      end
    end
    if listed == 0 then
      dxDrawText("No other players online", rowX + 16, ry, rowX + rowW, ry + rowH, tocolor(139, 147, 167, 255), 1, "default", "left", "center")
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
  keyIndex = 0
  keyItems = {}
end

local function menuKey(key)
  if not visible or not allow or collapsed then return end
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
  if visible and allow then setVisible(false) end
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
