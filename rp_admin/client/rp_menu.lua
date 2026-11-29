--[[
  RpAdmin — Dev By Royalputo
  In-game quick menu (txAdmin style) rendered through an HTML/CSS browser
  overlay (client/rp_menu.html). F5 or /rp toggles. Staff-only (ACL groups
  are checked server side). NoClip movement and player-id labels still render
  through Lua so they work while the menu is closed.
]]

local browser = nil
local menuVisible = false
local allow = false
local noclip = false
local playerIds = false
local webUrl = ""
local connectorOnline = false
local screenW, screenH = guiGetScreenSize()

-- ------------------------------------------------------------------
-- helpers
-- ------------------------------------------------------------------

local function sendToBrowser(functionName, payload)
  if browser then
    executeBrowserFunction(browser, functionName, toJSON(payload or {}))
  end
end

local function refreshPlayers()
  local list = {}
  for _, player in ipairs(getElementsByType("player")) do
    if player ~= localPlayer then
      list[#list + 1] = { name = getPlayerName(player) }
    end
  end
  sendToBrowser("setPlayers", { players = list })
end

local pageReady = false

local function openMenu()
  if menuVisible then return end
  menuVisible = true
  showCursor(true)
  local b = createBrowser(screenW, screenH, true, true)
  if not b then
    menuVisible = false
    showCursor(false)
    outputChatBox("RpAdmin: browser UI could not start on this client", 255, 120, 120)
    return
  end
  browser = b
  pageReady = false
  loadBrowserURL(browser, "http://mta/local/rp_menu.html")
  -- Diagnose a page that never finishes loading instead of showing nothing.
  setTimer(function()
    if browser and not pageReady then
      closeMenu()
      outputChatBox("RpAdmin: menu page failed to load — press F5 to retry", 255, 120, 120)
    end
  end, 3000, 1)
end

local function closeMenu()
  menuVisible = false
  showCursor(false)
  if browser then
    destroyElement(browser)
    browser = nil
  end
end

local pendingOpen = false

local function toggleMenu()
  if menuVisible then
    closeMenu()
    return
  end
  if not allow then
    -- permission not known yet (e.g. logged in after the resource started):
    -- ask the server; the status reply opens the menu if staff.
    pendingOpen = true
    triggerServerEvent("rpMenu:requestStatus", localPlayer)
    return
  end
  openMenu()
end

-- noclip flight (menu must be closed so WASD reach the game)
local function moveNoclip()
  if not isElement(localPlayer) then return end
  local px, py, pz = getElementPosition(localPlayer)
  local cx, cy, cz, tx, ty, tz = getCameraMatrix()
  local dx, dy = tx - cx, ty - cy
  local len = math.sqrt(dx * dx + dy * dy)
  if len == 0 then return end
  local fx, fy = dx / len, dy / len
  local rx, ry = -fy, fx
  local speed = isKeyDown("lshift") and 1.8 or 0.6
  local mx, my, mz = 0, 0, 0
  if isKeyDown("w") then mx, my = mx + fx, my + fy end
  if isKeyDown("s") then mx, my = mx - fx, my - fy end
  if isKeyDown("a") then mx, my = mx - rx, my - ry end
  if isKeyDown("d") then mx, my = mx + rx, my + ry end
  if isKeyDown("space") then mz = mz + 0.9 end
  if isKeyDown("lctrl") then mz = mz - 0.9 end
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
-- events from the page (mta.triggerEvent)
-- ------------------------------------------------------------------

addEvent("rpMenuClose", true)
addEventHandler("rpMenuClose", root, closeMenu)

addEvent("rpMenuToggleNoclip", true)
addEventHandler("rpMenuToggleNoclip", root, function()
  noclip = not noclip
  setElementFrozen(localPlayer, noclip)
  sendToBrowser("setMenuState", { noclip = noclip })
  closeMenu() -- noclip flies with WASD: give input back to the game
end)

addEvent("rpMenuToggleIds", true)
addEventHandler("rpMenuToggleIds", root, function()
  playerIds = not playerIds
  sendToBrowser("setMenuState", { ids = playerIds })
end)

addEvent("rpMenuHeal", true)
addEventHandler("rpMenuHeal", root, function()
  triggerServerEvent("rpMenu:heal", localPlayer)
end)

addEvent("rpMenuTeleport", true)
addEventHandler("rpMenuTeleport", root, function()
  triggerServerEvent("rpMenu:teleport", localPlayer)
end)

addEvent("rpMenuRespawn", true)
addEventHandler("rpMenuRespawn", root, function()
  triggerServerEvent("rpMenu:respawnVehicles", localPlayer)
end)

addEvent("rpMenuVehicle", true)
addEventHandler("rpMenuVehicle", root, function(json)
  local data = fromJSON(json or "{}") or {}
  if data.model then
    triggerServerEvent("rpMenu:vehicle", localPlayer, tostring(data.model))
  end
end)

addEvent("rpMenuAnnounce", true)
addEventHandler("rpMenuAnnounce", root, function(json)
  local data = fromJSON(json or "{}") or {}
  if data.text then
    triggerServerEvent("rpMenu:announce", localPlayer, data.text)
  end
end)

addEvent("rpMenuPlayerAction", true)
addEventHandler("rpMenuPlayerAction", root, function(json)
  local data = fromJSON(json or "{}") or {}
  if data.action and data.name then
    triggerServerEvent("rpMenu:playerAction", localPlayer, data.action, data.name)
  end
end)

-- ------------------------------------------------------------------
-- status + lifecycle
-- ------------------------------------------------------------------

addEvent("rpMenu:status", true)
addEventHandler("rpMenu:status", root, function(staff, url, online)
  allow = staff and true or false
  webUrl = url or ""
  connectorOnline = online and true or false
  if not allow and menuVisible then closeMenu() end
  sendToBrowser("setMenuState", { webUrl = webUrl, online = connectorOnline, noclip = noclip, ids = playerIds })
  if pendingOpen then
    pendingOpen = false
    if allow then
      openMenu()
    else
      outputChatBox("RpAdmin menu is for staff only", 255, 120, 120)
    end
  end
end)

addEventHandler("onClientResourceStart", resourceRoot, function()
  triggerServerEvent("rpMenu:requestStatus", localPlayer)
end)

-- page finished loading: push the current state and hand input to the page
addEventHandler("onClientBrowserDocumentReady", root, function(url)
  if not browser or not menuVisible then return end
  if not tostring(url):find("rp_menu", 1, true) then return end
  sendToBrowser("setMenuState", {
    visible = true,
    noclip = noclip,
    ids = playerIds,
    webUrl = webUrl,
    online = connectorOnline,
  })
  refreshPlayers()
  focusBrowser(browser)
end)

-- draw the browser overlay + noclip/ids each frame
addEventHandler("onClientRender", root, function()
  if menuVisible and browser then
    dxDrawImage(0, 0, screenW, screenH, browser)
  end
  if noclip then
    moveNoclip()
  end
  if playerIds then
    drawPlayerIds()
  end
end)

-- keep the players list fresh while the menu is open
setTimer(function()
  if menuVisible then refreshPlayers() end
end, 3000, 0)

bindKey("F5", "down", toggleMenu)
addCommandHandler("rp", toggleMenu)
