local ACTIVITY_ID = "nerds_vs_jocks"
local ARENA = {287.01,195.58,4.58}
local ARENA_AREA = 0
local MAX_TEAM_SIZE = 8
local COUNTDOWN_MS = 15000
local MATCH_TIMEOUT_MS = 10*60*1000
local NERD_MODELS = {3,4,5,6,7,8,9,10}
local JOCK_MODELS = {12,13,14,15,16,17,18,19}

local gMatch
local gScript = GetCurrentScript()
local gMatchSerial = 0

local function F_Notify(player,message)
	SendNetworkEvent(player,"nerds_vs_jocks:Notice",message)
end

local function F_CountTeams(match)
	local nerds,jocks = 0,0
	for _,state in pairs(match.players) do
		if state.team == "Nerds" then
			nerds = nerds + 1
		else
			jocks = jocks + 1
		end
	end
	return nerds,jocks
end

local function F_GetSpawn(team,index)
	local side = team == "Nerds" and -1 or 1
	local row = math.mod(index-1,4)
	local column = math.floor((index-1)/4)
	local x = ARENA[1] + side*(8+column*2)
	local y = ARENA[2] + (row-1.5)*3
	local heading = team == "Nerds" and 0 or math.pi
	return x,y,ARENA[3],heading
end

local function F_SendLobby()
	if not gMatch or gMatch.phase ~= "lobby" then
		return
	end
	local nerds,jocks = F_CountTeams(gMatch)
	local seconds = gMatch.countdown and math.max(0,math.ceil((COUNTDOWN_MS-(GetAccurateTimer()-gMatch.countdown))/1000)) or nil
	for player,state in pairs(gMatch.players) do
		SendNetworkEvent(player,"nerds_vs_jocks:Lobby",state.team,nerds,jocks,seconds)
	end
end

local function F_ReturnPlayer(player,state,message)
	if not IsPlayerValid(player,false) then
		return
	end
	local ped = GetSyncPlayerPed(player)
	if not IsSyncPedValid(ped) then
		return
	end
	SetSyncActiveDimension(GetSyncMainDimension())
	dsl.activity.LeaveActivity(player,ACTIVITY_ID)
	SetSyncEntityDimension(ped,state.return_dimension)
	SetSyncEntityModel(ped,state.return_model)
	SetSyncEntityPos(ped,unpack(state.return_position))
	PedSetMaxHealth(ped,state.max_health)
	PedSetHealth(ped,state.health)
	SendNetworkEvent(
		player,
		"nerds_vs_jocks:Ended",
		state.return_position[1],
		state.return_position[2],
		state.return_position[3],
		state.return_area,
		message
	)
end

local function F_EndMatch(message)
	local match = gMatch
	if not match then
		return
	end
	gMatch = nil
	for player,state in pairs(match.players) do
		F_ReturnPlayer(player,state,message)
	end
	if match.dimension and IsSyncDimensionValid(match.dimension) then
		SetSyncActiveDimension(GetSyncMainDimension())
		DeleteSyncDimension(match.dimension)
	end
end

local function F_CheckForWinner()
	if not gMatch or gMatch.phase ~= "live" then
		return
	end
	local nerds,jocks = F_CountTeams(gMatch)
	if nerds == 0 then
		F_EndMatch("Jocks win Nerds vs Jocks!")
	elseif jocks == 0 then
		F_EndMatch("Nerds win Nerds vs Jocks!")
	end
end

local function F_Leave(player,message)
	local match = gMatch
	local state = match and match.players[player]
	if not state then
		return
	end
	match.players[player] = nil
	if match.phase == "live" then
		local id = GetPlayerId(player)
		for other in pairs(match.players) do
			SendNetworkEvent(other,"nerds_vs_jocks:PlayerRemoved",id)
		end
	end
	F_ReturnPlayer(player,state,message or "You left Nerds vs Jocks.")
	if match.phase == "live" then
		F_CheckForWinner()
	else
		local nerds,jocks = F_CountTeams(match)
		if nerds+jocks == 0 then
			gMatch = nil
		elseif nerds+jocks < 2 then
			match.countdown = nil
		end
		F_SendLobby()
	end
end

local function F_StartMatch()
	local match = gMatch
	if not match or match.phase ~= "lobby" then
		return
	end
	local nerds,jocks = F_CountTeams(match)
	if nerds < 1 or jocks < 1 then
		match.countdown = nil
		F_SendLobby()
		return
	end

	match.phase = "starting"
	for player in pairs(match.players) do
		SendNetworkEvent(player,"nerds_vs_jocks:Prepare")
	end
	Wait(500)
	if gMatch ~= match then
		return
	end
	nerds,jocks = F_CountTeams(match)
	if nerds < 1 or jocks < 1 then
		F_EndMatch("Nerds vs Jocks was cancelled because a team had no players.")
		return
	end

	match.phase = "live"
	match.started = GetAccurateTimer()
	gMatchSerial = gMatchSerial + 1
	match.dimension = CreateSyncDimension("nerds_vs_jocks_"..gMatchSerial)
	SetSyncActiveDimension(match.dimension)
	local syncApi = dsl["sync+"]
	syncApi.InheritClock()
	syncApi.InheritChapter()
	syncApi.InheritWeather()

	local teamIndexes = {Nerds = 0, Jocks = 0}
	for player,state in pairs(match.players) do
		local ped = GetSyncPlayerPed(player)
		teamIndexes[state.team] = teamIndexes[state.team] + 1
		local models = state.team == "Nerds" and NERD_MODELS or JOCK_MODELS
		state.team_model = models[math.random(table.getn(models))]
		local x,y,z,heading = F_GetSpawn(state.team,teamIndexes[state.team])
		SetSyncEntityDimension(ped,match.dimension)
		SetSyncEntityModel(ped,state.team_model)
		SetSyncEntityPos(ped,x,y,z,heading)
		PedSetMaxHealth(ped,100)
		PedSetHealth(ped,100)
	end
	SetSyncActiveDimension(GetSyncMainDimension())

	for player,state in pairs(match.players) do
		local x,y,z = GetSyncEntityPos(GetSyncPlayerPed(player))
		SendNetworkEvent(player,"nerds_vs_jocks:Started",state.team,x,y,z,ARENA_AREA)
		for opponent,opponentState in pairs(match.players) do
			if opponentState.team ~= state.team then
				SendNetworkEvent(
					player,
					"nerds_vs_jocks:OpponentAdded",
					GetPlayerId(opponent),
					GetSyncPlayerPed(opponent)
				)
			end
		end
	end
end

local function F_GetAvailablePed(player)
	if not IsPlayerValid(player,false) then
		return nil,"You are not connected."
	end
	local ped = GetSyncPlayerPed(player)
	if not IsSyncPedValid(ped) or PedIsDead(ped) then
		return nil,"You must be alive to join Nerds vs Jocks."
	end
	if GetSyncEntityDimension(ped) ~= GetSyncMainDimension() then
		return nil,"Finish your current activity before joining Nerds vs Jocks."
	end
	if PedIsInAnyVehicle(ped) then
		return nil,"Get off your vehicle before joining Nerds vs Jocks."
	end
	return ped
end

RegisterNetworkEventHandler("nerds_vs_jocks:Join",function(player)
	if gMatch and gMatch.phase ~= "lobby" then
		F_Notify(player,"A Nerds vs Jocks match is already in progress.")
		return
	end
	if gMatch and gMatch.players[player] then
		return
	end
	local ped,message = F_GetAvailablePed(player)
	if not ped then
		F_Notify(player,message)
		return
	end
	if gMatch then
		local nerds,jocks = F_CountTeams(gMatch)
		if nerds+jocks >= MAX_TEAM_SIZE*2 then
			F_Notify(player,"Nerds vs Jocks is full. Try again after this match.")
			return
		end
	end
	if not dsl.activity.StartActivity(player,ACTIVITY_ID,nil,nil,{
		title = "Nerds vs Jocks",
		description = "A player-only, one-life team fight. Eliminate the opposing team.",
		hidden = true,
		warp_pos = {},
	}) then
		F_Notify(player,"You cannot join Nerds vs Jocks while another activity is active.")
		return
	end
	if not gMatch then
		gMatch = {phase = "lobby",players = {}}
	end
	local nerds,jocks = F_CountTeams(gMatch)
	local team
	if nerds < jocks then
		team = "Nerds"
	elseif jocks < nerds then
		team = "Jocks"
	else
		team = math.random(2) == 1 and "Nerds" or "Jocks"
	end
	local x,y,z,h = GetSyncEntityPos(ped)
	gMatch.players[player] = {
		team = team,
		return_position = {x,y,z,h},
		return_area = GetSyncEntityArea(ped),
		return_dimension = GetSyncMainDimension(),
		return_model = GetSyncEntityModel(ped),
		max_health = PedGetMaxHealth(ped),
		health = PedGetHealth(ped),
	}
	if not gMatch.countdown then
		local countNerds,countJocks = F_CountTeams(gMatch)
		if countNerds > 0 and countJocks > 0 then
			gMatch.countdown = GetAccurateTimer()
		end
	end
	F_SendLobby()
end)

RegisterNetworkEventHandler("nerds_vs_jocks:Leave",function(player)
	F_Leave(player,"You left Nerds vs Jocks.")
end)

RegisterLocalEventHandler("spawner:Respawned",function(player)
	if gMatch and gMatch.phase == "live" and gMatch.players[player] then
		F_Leave(player,"You were eliminated. The match has ended for you.")
	end
end)

RegisterLocalEventHandler("PlayerDropped",function(player)
	if not gMatch or not gMatch.players[player] then
		return
	end
	local match = gMatch
	match.players[player] = nil
	if match.phase == "live" then
		local id = GetPlayerId(player)
		for other in pairs(match.players) do
			SendNetworkEvent(other,"nerds_vs_jocks:PlayerRemoved",id)
		end
		F_CheckForWinner()
	else
		local nerds,jocks = F_CountTeams(match)
		if nerds+jocks == 0 then
			gMatch = nil
		elseif nerds+jocks < 2 then
			match.countdown = nil
		end
		F_SendLobby()
	end
end)

RegisterLocalEventHandler("ScriptDestroyed",function(script)
	if script == gScript then
		F_EndMatch("Nerds vs Jocks was interrupted.")
	end
end)

function main()
	while true do
		if gMatch and gMatch.phase == "lobby" then
			local nerds,jocks = F_CountTeams(gMatch)
			if nerds > 0 and jocks > 0 then
				if not gMatch.countdown then
					gMatch.countdown = GetAccurateTimer()
				elseif GetAccurateTimer()-gMatch.countdown >= COUNTDOWN_MS then
					F_StartMatch()
				end
			else
				gMatch.countdown = nil
			end
			F_SendLobby()
		elseif gMatch and gMatch.phase == "live"
			and GetAccurateTimer()-gMatch.started >= MATCH_TIMEOUT_MS then
			local nerds,jocks = F_CountTeams(gMatch)
			if nerds > jocks then
				F_EndMatch("Nerds win Nerds vs Jocks on time!")
			elseif jocks > nerds then
				F_EndMatch("Jocks win Nerds vs Jocks on time!")
			else
				F_EndMatch("Nerds vs Jocks ended in a draw.")
			end
		end
		Wait(500)
	end
end
