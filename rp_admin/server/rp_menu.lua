--[[
  RpAdmin — Dev By Royalputo
  In-game quick menu (txAdmin style): server-side handlers.
  Actions are gated on MTA ACL staff groups; the admin functions themselves
  (kickPlayer, banPlayer, ...) are still gated by the RpAdmin ACL rights.
]]

local STAFF_GROUPS = { "Admin", "SuperModerator", "Moderator", "RpAdmin" }

local function isMenuStaff(player)
  if not isElement(player) or getElementType(player) ~= "player" then return false end
  local account = getPlayerAccount(player)
  if not account or isGuestAccount(account) then return false end
  local user = "user." .. getAccountName(account)
  for _, group in ipairs(STAFF_GROUPS) do
    local groupElement = aclGetGroup(group)
    if groupElement and isObjectInACLGroup(user, groupElement) then
      return true
    end
  end
  return false
end

-- web panel / connector status + staff check for the client menu
local function sendStatus(player)
  if not isElement(player) then return end
  local online = false
  if type(rpAdminGetStatus) == "function" then
    online = rpAdminGetStatus()
  end
  triggerClientEvent(player, "rpMenu:status", player,
    isMenuStaff(player),
    tostring(RP_ADMIN and RP_ADMIN.url or ""),
    online and true or false)
end

addEvent("rpMenu:requestStatus", true)
addEventHandler("rpMenu:requestStatus", root, function()
  if client then sendStatus(client) end
end)

-- Players log in AFTER the resource started: re-check the moment they do,
-- otherwise the menu stays locked out until the next resource restart.
addEventHandler("onPlayerLogin", root, function()
  local player = source
  setTimer(function()
    if isElement(player) then sendStatus(player) end
  end, 1500, 1)
end)

-- broadcast announcement
addEvent("rpMenu:announce", true)
addEventHandler("rpMenu:announce", root, function(text)
  local player = client
  if not isMenuStaff(player) then return end
  text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if text == "" then return end
  outputChatBox("[Announcement] " .. text:sub(1, 150), root, 255, 190, 60)
  outputServerLog("[RpAdmin] Announcement by " .. getPlayerName(player) .. ": " .. text)
end)

-- heal + armor
addEvent("rpMenu:heal", true)
addEventHandler("rpMenu:heal", root, function()
  local player = client
  if not isMenuStaff(player) then return end
  setElementHealth(player, 100)
  setPedArmor(player, 100)
end)

-- spawn a vehicle under the player
addEvent("rpMenu:vehicle", true)
addEventHandler("rpMenu:vehicle", root, function(modelName)
  local player = client
  if not isMenuStaff(player) then return end
  local model = tonumber(modelName) or 411
  local x, y, z = getElementPosition(player)
  local _, _, rot = getElementRotation(player)
  local vehicle = createVehicle(model, x + 3 * math.cos(math.rad(rot)), y + 3 * math.sin(math.rad(rot)), z + 1, 0, 0, rot)
  if vehicle and warpPedIntoVehicle(player, vehicle) then
    outputChatBox("[RpAdmin] Vehicle spawned", player, 140, 200, 255)
  end
end)

-- teleport to a spawn point (falls back to LS airport)
addEvent("rpMenu:teleport", true)
addEventHandler("rpMenu:teleport", root, function()
  local player = client
  if not isMenuStaff(player) then return end
  local points = getElementsByType("spawnpoint")
  if #points > 0 then
    local point = points[math.random(#points)]
    local x, y, z = getElementPosition(point)
    setElementPosition(player, x, y, z + 1)
  else
    setElementPosition(player, 1685.6, -2237.2, 13.5)
  end
end)

-- respawn every vehicle on the map
addEvent("rpMenu:respawnVehicles", true)
addEventHandler("rpMenu:respawnVehicles", root, function()
  local player = client
  if not isMenuStaff(player) then return end
  for _, vehicle in ipairs(getElementsByType("vehicle")) do
    respawnVehicle(vehicle)
  end
  outputChatBox("[Server] All vehicles respawned", root, 140, 200, 255)
  outputServerLog("[RpAdmin] Vehicles respawned by " .. getPlayerName(player))
end)

-- player moderation: kick / ban / mute / freeze / heal / bring / slap / goto
-- / dm / warn (ACL-gated inside MTA)
addEvent("rpMenu:playerAction", true)
addEventHandler("rpMenu:playerAction", root, function(action, targetName, extra)
  local player = client
  if not isMenuStaff(player) then return end
  local target = getPlayerFromName(tostring(targetName or ""))
  if not target then return end
  local harmful = (action == "kick" or action == "ban" or action == "slap")
  if target == player and harmful then return end

  if action == "kick" then
    kickPlayer(target, player, "Kicked from RpAdmin menu")
    outputServerLog("[RpAdmin] " .. getPlayerName(player) .. " kicked " .. getPlayerName(target))
  elseif action == "ban" then
    banPlayer(target, true, false, true, player, "Banned from RpAdmin menu", 0)
    outputServerLog("[RpAdmin] " .. getPlayerName(player) .. " banned " .. getPlayerName(target))
  elseif action == "mute" then
    setPlayerMuted(target, not isPlayerMuted(target))
  elseif action == "unmute" then
    setPlayerMuted(target, false)
  elseif action == "freeze" then
    setElementFrozen(target, not isElementFrozen(target))
  elseif action == "unfreeze" then
    setElementFrozen(target, false)
  elseif action == "heal" then
    setElementHealth(target, 100)
    setPedArmor(target, 100)
  elseif action == "bring" then
    local x, y, z = getElementPosition(player)
    setElementPosition(target, x + 1, y, z)
  elseif action == "slap" then
    local hp = getElementHealth(target)
    setElementHealth(target, math.max(1, hp - 25))
    local vx, vy, vz = getElementVelocity(target)
    setElementVelocity(target, vx, vy, vz + 0.4)
  elseif action == "goto" then
    local x, y, z = getElementPosition(target)
    setElementPosition(player, x + 1, y, z)
  elseif action == "dm" then
    local text = tostring(extra or ""):gsub("^%s+", "")
    if text ~= "" then
      outputChatBox("[DM from " .. getPlayerName(player) .. "] " .. text:sub(1, 150), target, 140, 200, 255)
    end
  elseif action == "warn" then
    local text = tostring(extra or "")
    if text == "" then text = "You have been warned by staff" end
    outputChatBox("[WARN] " .. text:sub(1, 150), target, 255, 190, 60)
  end
end)

-- player detail info for the in-game dialog
addEvent("rpMenu:playerInfo", true)
addEventHandler("rpMenu:playerInfo", root, function(targetName)
  local player = client
  if not isMenuStaff(player) then return end
  local target = getPlayerFromName(tostring(targetName or ""))
  if not target then return end
  local account = getPlayerAccount(target)
  triggerClientEvent(player, "rpMenu:playerInfoData", player, {
    name = getPlayerName(target),
    id = getElementID(target),
    ping = getPlayerPing(target),
    health = math.floor(getElementHealth(target) or 0),
    armor = math.floor(getPedArmor(target) or 0),
    serial = getPlayerSerial(target),
    ip = getPlayerIP(target) or "",
    account = (account and not isGuestAccount(account)) and getAccountName(account) or "guest",
  })
end)

-- server systems from the quick menu: time + weather
addEvent("rpMenu:serverAction", true)
addEventHandler("rpMenu:serverAction", root, function(action, value)
  local player = client
  if not isMenuStaff(player) then return end
  if action == "time" then
    setTime(tonumber(value) or 12, 0)
  elseif action == "weather" then
    setWeather(tonumber(value) or 0)
  end
end)
