local TIMEOUT_MS = 5*60*1000
local INTERMISSION_MS = 2000
local ENEMY_OFFSETS = {{-3,0},{3,0},{0,3},{0,-3}}

local MISSIONS = {
	{
		id = "dorm_sweep",
		title = "Dorm Sweep",
		giver = "Pete Kowalski",
		description = "Pete needs help clearing the last bullies out of the Boys' Dorm.",
		area = 14,
		reward = 2500,
		item_reward = "banana",
		item_reward_name = "Banana",
		waves = {
			{name = "Dorm doorway",models = {85},health = 120},
			{name = "Hallway defenders",models = {99,108},health = 140},
			{name = "Dorm bruiser",models = {108},health = 230},
		},
	},
	{
		id = "library_rescue",
		title = "Library Rescue",
		giver = "Beatrice",
		description = "Help Beatrice clear the troublemakers from the library entrance.",
		area = 0,
		reward = 3000,
		item_reward = "gg_card",
		item_reward_name = "G&G Card",
		waves = {
			{name = "First disruptors",models = {12,13},health = 115},
			{name = "Reinforcements",models = {14,15,16},health = 135},
			{name = "Team captain",models = {17},health = 220},
		},
	},
	{
		id = "gym_tryouts",
		title = "Gym Tryouts",
		giver = "Earnest",
		description = "Earnest wants you to prove yourself against a team of Jocks.",
		area = 12,
		reward = 3500,
		item_reward = "football",
		item_reward_name = "Football",
		waves = {
			{name = "Opening tryouts",models = {12,13},health = 125},
			{name = "Varsity picks",models = {14,15,16},health = 145},
			{name = "Final challenger",models = {18},health = 225},
		},
	},
	{
		id = "hallway_stand",
		title = "Hallway Stand",
		giver = "Mandy",
		description = "Mandy asks you to stop a bully crew from cornering students between classes.",
		area = 2,
		reward = 3000,
		item_reward = "slingshot",
		item_reward_name = "Slingshot and Pebbles",
		item_reward_unique = true,
		item_reward_ammo = "bag_of_pebbles",
		item_reward_ammo_count = 10,
		waves = {
			{name = "First ambush",models = {85},health = 120},
			{name = "Hallway reinforcements",models = {99,108},health = 145},
			{name = "Crew leader",models = {109},health = 235},
		},
	},
	{
		id = "prep_house_honor",
		title = "Prep House Honor",
		giver = "Derby",
		description = "Derby has a test of nerve for anyone claiming to be tough.",
		area = 32,
		reward = 4000,
		item_reward = "stinkbomb",
		item_reward_name = "Stinkbomb",
		waves = {
			{name = "House guards",models = {30,31},health = 140},
			{name = "Honor guard",models = {32,33},health = 165},
			{name = "Final contender",models = {34},health = 235},
		},
	},
}

local gMissions = {}
local gMissionSerial = 0
local gScript = GetCurrentScript()

local function F_Notify(player,message)
	SendNetworkEvent(player,"campus_missions:Notice",message)
end

local function F_ClearEnemies(state)
	for _,enemy in ipairs(state.enemies) do
		if IsSyncPedValid(enemy) then
			DeleteSyncEntity(enemy)
		end
	end
	state.enemies = {}
end

local function F_DeleteMission(state)
	SetSyncActiveDimension(GetSyncMainDimension())
	F_ClearEnemies(state)
	if IsSyncDimensionValid(state.dimension) then
		DeleteSyncDimension(state.dimension)
	end
end

local function F_CountEnemies(state)
	local remaining = 0
	for _,enemy in ipairs(state.enemies) do
		if IsSyncPedValid(enemy) and not PedIsDead(enemy) then
			remaining = remaining + 1
		end
	end
	return remaining
end

local function F_SpawnWave(state,waveIndex)
	local wave = state.mission.waves[waveIndex]
	local enemies = {}
	SetSyncActiveDimension(state.dimension)
	for index,model in ipairs(wave.models) do
		local enemy = CreateSyncPed(model)
		if not IsSyncPedValid(enemy) then
			for _,created in ipairs(enemies) do
				if IsSyncPedValid(created) then
					DeleteSyncEntity(created)
				end
			end
			SetSyncActiveDimension(GetSyncMainDimension())
			PrintWarning("Failed to create a campus mission enemy.")
			return false
		end
		local offset = ENEMY_OFFSETS[index] or ENEMY_OFFSETS[1]
		SetSyncEntityDimension(enemy,state.dimension)
		SetSyncEntityPos(enemy,state.position[1]+offset[1],state.position[2]+offset[2],state.position[3])
		PedSetMaxHealth(enemy,wave.health)
		PedSetHealth(enemy,wave.health)
		PedAttack(enemy,state.ped,1)
		table.insert(enemies,enemy)
	end
	SetSyncActiveDimension(GetSyncMainDimension())
	state.enemies = enemies
	state.wave = waveIndex
	state.wave_name = wave.name
	state.remaining = table.getn(enemies)
	state.next_wave_at = nil
	return true
end

local function F_EndMission(player,success,message,dropped)
	local state = gMissions[player]
	if not state then
		return
	end
	gMissions[player] = nil
	local ped = GetSyncPlayerPed(player)
	if not dropped and IsPlayerValid(player,false) and IsSyncPedValid(ped) then
		SetSyncActiveDimension(GetSyncMainDimension())
		SetSyncEntityDimension(ped,state.return_dimension)
		SetSyncEntityPos(ped,unpack(state.return_position))
		PedSetMaxHealth(ped,state.max_health)
		PedSetHealth(ped,state.health)
	end
	local itemRewardName = state.mission.item_reward_name
	local alreadyHasItemReward = state.mission.item_reward_unique
		and dsl.inventory.GetPlayerItemCount(player,state.mission.item_reward) > 0
	if success and not alreadyHasItemReward
		and dsl.inventory.GiveItemToPlayer(player,state.mission.item_reward,1) < 1 then
		PrintWarning("Failed to give the campus mission item reward to "..GetPlayerName(player))
		success = false
		message = "The mission is complete, but the item reward could not be issued. No cash was paid; contact an administrator."
	elseif success and state.mission.item_reward_ammo
		and dsl.inventory.GetPlayerItemCount(player,state.mission.item_reward_ammo) < 1
		and dsl.inventory.GiveItemToPlayer(
			player,
			state.mission.item_reward_ammo,
			state.mission.item_reward_ammo_count
		) < 1 then
		PrintWarning("Failed to give campus mission item ammunition to "..GetPlayerName(player))
		success = false
		message = "The item was issued, but its ammunition could not be issued. No cash was paid; contact an administrator."
	end
	if success and not dsl.inventory.RewardPlayerMoney(player,state.mission.reward) then
		PrintWarning("Failed to pay campus mission reward to "..GetPlayerName(player))
		success = false
		message = "The mission is complete, but the cash reward could not be issued. Your item reward was issued."
	end
	if not dropped and IsPlayerValid(player,false) then
		dsl.activity.LeaveActivity(player,"campus_"..state.mission.id)
	end
	F_DeleteMission(state)
	if not dropped and IsPlayerValid(player,false) then
		SendNetworkEvent(
			player,
			"campus_missions:Ended",
			success,
			state.mission.title,
			success and state.mission.reward or 0,
			state.return_position[1],
			state.return_position[2],
			state.return_position[3],
			state.return_area,
			message,
			success and itemRewardName or nil
		)
	end
end

local function F_StartMission(player,missionId)
	local mission
	for _,candidate in ipairs(MISSIONS) do
		if candidate.id == missionId then
			mission = candidate
			break
		end
	end
	if not mission then
		F_Notify(player,"That campus mission is unavailable.")
		return
	end
	if gMissions[player] then
		F_Notify(player,"Finish or leave your current campus mission first.")
		return
	end
	if not IsPlayerValid(player,false) then
		return
	end
	local ped = GetSyncPlayerPed(player)
	if not IsSyncPedValid(ped) or PedIsDead(ped) then
		F_Notify(player,"You must be alive to start this mission.")
		return
	end
	if GetSyncEntityDimension(ped) ~= GetSyncMainDimension() then
		F_Notify(player,"Finish your current activity before starting this mission.")
		return
	end
	if GetSyncEntityArea(ped) ~= mission.area then
		F_Notify(player,"Stand at the mission star in its marked area.")
		return
	end
	if PedIsInAnyVehicle(ped) then
		F_Notify(player,"Get off your vehicle before starting this mission.")
		return
	end

	local x,y,z,h = GetSyncEntityPos(ped)
	local dimension = CreateSyncDimension("campus_"..mission.id.."_"..gMissionSerial)
	gMissionSerial = gMissionSerial + 1
	if not IsSyncDimensionValid(dimension) then
		PrintWarning("Failed to create a campus mission dimension.")
		F_Notify(player,"This mission could not be started. Please try again.")
		return
	end
	if not dsl.activity.StartActivity(player,"campus_"..mission.id,nil,nil,{
		title = mission.title,
		description = mission.description,
		hidden = true,
	}) then
		SetSyncActiveDimension(GetSyncMainDimension())
		DeleteSyncDimension(dimension)
		F_Notify(player,"You cannot start a campus mission while another activity is active.")
		return
	end
	local state = {
		mission = mission,
		dimension = dimension,
		ped = ped,
		enemies = {},
		position = {x,y,z},
		return_position = {x,y,z,h},
		return_area = GetSyncEntityArea(ped),
		return_dimension = GetSyncMainDimension(),
		max_health = PedGetMaxHealth(ped),
		health = PedGetHealth(ped),
		started = GetAccurateTimer(),
	}
	gMissions[player] = state
	SetSyncActiveDimension(dimension)
	local syncApi = dsl["sync+"]
	syncApi.InheritClock()
	syncApi.InheritChapter()
	syncApi.InheritWeather()
	SetSyncEntityDimension(ped,dimension)
	SetSyncEntityPos(ped,x,y,z,h)
	SetSyncActiveDimension(GetSyncMainDimension())
	if not F_SpawnWave(state,1) then
		F_EndMission(player,false,"The mission could not be prepared. Please try again.")
		return
	end
	SendNetworkEvent(
		player,
		"campus_missions:Started",
		mission.title,
		mission.giver,
		mission.description,
		table.getn(mission.waves),
		table.getn(state.enemies),
		TIMEOUT_MS,
		state.wave_name
	)
end

RegisterNetworkEventHandler("campus_missions:Start",function(player,missionId)
	F_StartMission(player,missionId)
end)

RegisterNetworkEventHandler("campus_missions:Leave",function(player)
	F_EndMission(player,false,"You left the campus mission.")
end)

RegisterLocalEventHandler("spawner:Respawned",function(player)
	if gMissions[player] then
		F_EndMission(player,false,"You were knocked out. The campus mission has failed.")
	end
end)

RegisterLocalEventHandler("PlayerDropped",function(player)
	if gMissions[player] then
		F_EndMission(player,false,"",true)
	end
end)

RegisterLocalEventHandler("ScriptDestroyed",function(script)
	if script == gScript then
		for player in pairs(gMissions) do
			F_EndMission(player,false,"The campus mission was interrupted.")
		end
	end
end)

function main()
	while true do
		local now = GetAccurateTimer()
		for player,state in pairs(gMissions) do
			if not IsPlayerValid(player,false) then
				gMissions[player] = nil
				F_DeleteMission(state)
			else
				local ped = GetSyncPlayerPed(player)
				if not IsSyncPedValid(ped) then
					F_EndMission(player,false,"Your character is unavailable. The campus mission has failed.")
				elseif PedIsDead(ped) then
					F_EndMission(player,false,"You were knocked out. The campus mission has failed.")
				elseif GetSyncEntityDimension(ped) ~= state.dimension
					or GetSyncEntityArea(ped) ~= state.mission.area then
					F_EndMission(player,false,"You left the campus mission area.")
				elseif now-state.started >= TIMEOUT_MS then
					F_EndMission(player,false,"Time ran out. The campus mission has failed.")
				else
					local remaining = F_CountEnemies(state)
					if remaining == 0 then
						if state.wave >= table.getn(state.mission.waves) then
							F_EndMission(player,true,"Campus mission complete.")
						elseif not state.next_wave_at then
							F_ClearEnemies(state)
							state.remaining = 0
							state.next_wave_at = now+INTERMISSION_MS
							local nextWave = state.mission.waves[state.wave+1]
							SendNetworkEvent(
								player,
								"campus_missions:Intermission",
								state.wave+1,
								nextWave.name,
								INTERMISSION_MS
							)
						elseif now >= state.next_wave_at and F_SpawnWave(state,state.wave+1) then
							SendNetworkEvent(
								player,
								"campus_missions:Progress",
								state.wave,
								table.getn(state.mission.waves),
								table.getn(state.enemies),
								state.wave_name
							)
						elseif now >= state.next_wave_at then
							F_EndMission(player,false,"The next wave could not be prepared.")
						end
					elseif remaining ~= state.remaining then
						state.remaining = remaining
						SendNetworkEvent(
							player,
							"campus_missions:Progress",
							state.wave,
							table.getn(state.mission.waves),
							remaining,
							state.wave_name
						)
					end
				end
			end
		end
		Wait(250)
	end
end
