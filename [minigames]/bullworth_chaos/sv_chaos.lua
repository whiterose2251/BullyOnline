local ARENA = {198.76,-23.37,6.19}
local ARENA_AREA = 0
local ACTIVITY_ID = "bullworth_chaos"
local EVENT_START_MINUTE = 18*60
local START_GRACE_MINUTES = 5
local EVENT_DURATION_MS = 10*60*1000

local SPAWNS = {
	{0,0,0,0},
	{2,0,0,0},
	{-2,0,0,180},
	{0,2,0,90},
	{0,-2,0,-90},
	{2,2,0,45},
	{-2,2,0,135},
	{2,-2,0,-45},
	{-2,-2,0,-135},
	{4,0,0,0},
	{-4,0,0,180},
	{0,4,0,90},
	{0,-4,0,-90},
}

local gReadyPlayers = {}
local gSpawnedPlayers = {}
local gInvited = {}
local gDeclined = {}
local gParticipants = {}
local gActive = false
local gTriggered = false
local gDimension
local gStarted
local gEventSerial = 0
local gScript = GetCurrentScript()

local function F_Notify(player,message)
	SendNetworkEvent(player,"bullworth_chaos:Notice",message)
end

local function F_GetAvailablePed(player)
	if not IsPlayerValid(player,false) then
		return nil,"You are not connected."
	end
	local ped = GetSyncPlayerPed(player)
	if not IsSyncPedValid(ped) or PedIsDead(ped) then
		return nil,"You must be alive to join Bullworth Chaos."
	end
	if GetSyncEntityDimension(ped) ~= GetSyncMainDimension() then
		return nil,"Finish your current activity before joining Bullworth Chaos."
	end
	if PedIsInAnyVehicle(ped) then
		return nil,"Get off your vehicle before joining Bullworth Chaos."
	end
	return ped
end

local function F_GetArenaSpawn()
	local count = 0
	for _ in pairs(gParticipants) do
		count = count + 1
	end
	local spawn = SPAWNS[math.mod(count,table.getn(SPAWNS)) + 1]
	return ARENA[1] + spawn[1],ARENA[2] + spawn[2],ARENA[3] + spawn[3],math.rad(spawn[4])
end

local function F_SendInvitation(player)
	if not gActive or not gReadyPlayers[player] or not gSpawnedPlayers[player]
		or gInvited[player] or gDeclined[player] or gParticipants[player] then
		return
	end
	gInvited[player] = true
	SendNetworkEvent(player,"bullworth_chaos:Invite",math.max(0,EVENT_DURATION_MS-(GetAccurateTimer()-gStarted)))
end

local function F_ReturnPlayer(player,state,message)
	local ped = GetSyncPlayerPed(player)
	if IsPlayerValid(player,false) and IsSyncPedValid(ped) then
		dsl.activity.LeaveActivity(player,ACTIVITY_ID)
		SetSyncEntityDimension(ped,state.return_dimension)
		SetSyncEntityPos(ped,unpack(state.return_position))
		SendNetworkEvent(
			player,
			"bullworth_chaos:Ended",
			state.return_position[1],
			state.return_position[2],
			state.return_position[3],
			state.return_area,
			message
		)
	end
end

local function F_Leave(player,message)
	local state = gParticipants[player]
	if not state then
		return
	end
	gParticipants[player] = nil
	gDeclined[player] = true
	F_ReturnPlayer(player,state,message or "You left Bullworth Chaos.")
end

local function F_EndEvent(message)
	if not gActive then
		return
	end
	for player,state in pairs(gParticipants) do
		gParticipants[player] = nil
		F_ReturnPlayer(player,state,message or "Bullworth Chaos is over.")
	end
	for player in pairs(gInvited) do
		SendNetworkEvent(player,"bullworth_chaos:InviteEnded",message or "Bullworth Chaos is over.")
	end
	gInvited = {}
	gDeclined = {}
	gParticipants = {}
	SetSyncActiveDimension(GetSyncMainDimension())
	DeleteSyncDimension(gDimension)
	gDimension = nil
	gStarted = nil
	gActive = false
end

local function F_StartEvent()
	gTriggered = true
	gActive = true
	gStarted = GetAccurateTimer()
	gEventSerial = gEventSerial + 1
	gDimension = CreateSyncDimension("bullworth_chaos_"..gEventSerial)
	SetSyncActiveDimension(gDimension)
	local syncApi = dsl["sync+"]
	syncApi.InheritClock()
	syncApi.InheritChapter()
	syncApi.InheritWeather()
	SetSyncActiveDimension(GetSyncMainDimension())

	for player in pairs(gReadyPlayers) do
		if IsPlayerValid(player,false) then
			F_SendInvitation(player)
		end
	end
end

RegisterNetworkEventHandler("bullworth_chaos:Ready",function(player)
	if not IsPlayerValid(player,false) then
		return
	end
	gReadyPlayers[player] = true
	if gActive then
		F_SendInvitation(player)
	end
end)

RegisterLocalEventHandler("models:GameplaySpawned",function(player)
	gSpawnedPlayers[player] = true
	if gActive then
		F_SendInvitation(player)
	end
end)

RegisterNetworkEventHandler("bullworth_chaos:Accept",function(player)
	if not gActive or not gInvited[player] then
		F_Notify(player,"There is no active Bullworth Chaos invitation.")
		return
	end
	local ped,message = F_GetAvailablePed(player)
	if not ped then
		F_Notify(player,message)
		return
	end

	local x,y,z,h = GetSyncEntityPos(ped)
	local returnArea = GetSyncEntityArea(ped)
	local spawnX,spawnY,spawnZ,heading = F_GetArenaSpawn()
	if not dsl.activity.StartActivity(player,ACTIVITY_ID,nil,nil,{
		title = "Bullworth Chaos",
		description = "A daily, opt-in brawl in the Bullworth Academy courtyard.",
		hidden = true,
		warp_pos = {},
	}) then
		F_Notify(player,"You cannot join Bullworth Chaos while another activity is active.")
		return
	end
	SetSyncActiveDimension(gDimension)
	SetSyncEntityDimension(ped,gDimension)
	SetSyncEntityPos(ped,spawnX,spawnY,spawnZ,heading)
	SetSyncActiveDimension(GetSyncMainDimension())
	gParticipants[player] = {
		return_position = {x,y,z,h},
		return_area = returnArea,
		return_dimension = GetSyncMainDimension(),
	}
	gInvited[player] = nil
	SendNetworkEvent(player,"bullworth_chaos:Joined",spawnX,spawnY,spawnZ,ARENA_AREA)
end)

RegisterNetworkEventHandler("bullworth_chaos:Decline",function(player)
	if gInvited[player] then
		gInvited[player] = nil
		gDeclined[player] = true
		SendNetworkEvent(player,"bullworth_chaos:InviteEnded","You passed on Bullworth Chaos.")
	end
end)

RegisterNetworkEventHandler("bullworth_chaos:Leave",function(player)
	F_Leave(player,"You left Bullworth Chaos.")
end)

RegisterLocalEventHandler("spawner:Respawned",function(player)
	if not gActive or not gParticipants[player] then
		return
	end
	local ped = GetSyncPlayerPed(player)
	if IsSyncPedValid(ped) then
		local x,y,z,h = F_GetArenaSpawn()
		SetSyncActiveDimension(gDimension)
		SetSyncEntityDimension(ped,gDimension)
		SetSyncEntityPos(ped,x,y,z,h)
		SetSyncActiveDimension(GetSyncMainDimension())
	end
end)

RegisterLocalEventHandler("PlayerDropped",function(player)
	gReadyPlayers[player] = nil
	gSpawnedPlayers[player] = nil
	gInvited[player] = nil
	gDeclined[player] = nil
	gParticipants[player] = nil
end)

RegisterLocalEventHandler("ScriptDestroyed",function(script)
	if script == gScript then
		F_EndEvent("Bullworth Chaos was interrupted.")
	end
end)

function main()
	local previousMinute
	while true do
		SetSyncActiveDimension(GetSyncMainDimension())
		local hour,minute = ClockGet()
		local currentMinute = hour*60 + minute
		local now = GetAccurateTimer()

		if gActive and (now-gStarted >= EVENT_DURATION_MS or currentMinute < EVENT_START_MINUTE) then
			F_EndEvent("Bullworth Chaos is over.")
		elseif currentMinute < EVENT_START_MINUTE then
			gTriggered = false
		elseif not gActive and not gTriggered then
			local crossedStart = previousMinute and previousMinute < EVENT_START_MINUTE
				and currentMinute >= EVENT_START_MINUTE
			local serverStartedNearEvent = not previousMinute
				and currentMinute < EVENT_START_MINUTE + START_GRACE_MINUTES
			if crossedStart or serverStartedNearEvent then
				F_StartEvent()
			elseif currentMinute >= EVENT_START_MINUTE + START_GRACE_MINUTES then
				gTriggered = true
			end
		end
		previousMinute = currentMinute
		Wait(1000)
	end
end
