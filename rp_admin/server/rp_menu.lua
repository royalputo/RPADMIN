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

-- player moderation: kick / ban / mute / freeze / goto (ACL-gated inside MTA)
addEvent("rpMenu:playerAction", true)
addEventHandler("rpMenu:playerAction", root, function(action, targetName)
  local player = client
  if not isMenuStaff(player) then return end
  local target = getPlayerFromName(tostring(targetName or ""))
  if not target or target == player then return end

  if action == "kick" then
    kickPlayer(target, player, "Kicked from RpAdmin menu")
    outputServerLog("[RpAdmin] " .. getPlayerName(player) .. " kicked " .. getPlayerName(target))
  elseif action == "ban" then
    banPlayer(target, true, false, true, player, "Banned from RpAdmin menu", 0)
    outputServerLog("[RpAdmin] " .. getPlayerName(player) .. " banned " .. getPlayerName(target))
  elseif action == "mute" then
    setPlayerMuted(target, true)
  elseif action == "unmute" then
    setPlayerMuted(target, false)
  elseif action == "freeze" then
    setElementFrozen(target, true)
  elseif action == "unfreeze" then
    setElementFrozen(target, false)
  elseif action == "goto" then
    local x, y, z = getElementPosition(target)
    setElementPosition(player, x + 1, y, z)
  end
end)
