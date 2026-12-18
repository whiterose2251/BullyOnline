local START = {-782.21,508.94,2.00,-106.9}
local START_AREA = 38
local ACTIVITY_ID = "happy_volts"
local ENEMY_MODEL = 125
local ENEMY_HEALTH = 100
local REWARD = 5000
local RUN_TIMEOUT_MS = 15*60*1000

local WAVES = {
	{
		{-778.7,505.8,2.00},
		{-777.0,508.0,2.00},
	},
	{
		{-758.4,466.5,2.00},
		{-756.6,468.0,2.00},
		{-754.5,466.3,2.00},
	},
	{
		{-745.5,471.2,2.00},
		{-742.9,471.5,2.00},
		{-744.3,474.0,2.00},
	},
}

local gRuns = {}
local gRunSerial = 0
local gScript = GetCurrentScript()

local function F_Notify(player,message)
	SendNetworkEvent(player,"happy_volts:Notice",message)
end

local function F_GetAvailablePed(player)
	if not IsPlayerValid(player,false) then
		return nil,"You are not connected."
	end
	local ped = GetSyncPlayerPed(player)
	if not IsSyncPedValid(ped) or PedIsDead(ped) then
		return nil,"You must be alive to enter the asylum."
	end
	if GetSyncEntityDimension(ped) ~= GetSyncMainDimension() then
		return nil,"Finish your current activity before entering the asylum."
	end
	if PedIsInAnyVehicle(ped) then
		return nil,"Get off your vehicle before entering the asylum."
	end
	return ped
end

local function F_ClearEnemies(state)
	for _,enemy in ipairs(state.enemies) do
		if IsSyncPedValid(enemy) then
			DeleteSyncEntity(enemy)
		end
	end
	state.enemies = {}
end

local function F_DeleteRun(state)
	SetSyncActiveDimension(GetSyncMainDimension())
	F_ClearEnemies(state)
	DeleteSyncDimension(state.dimension)
end

local function F_EndRun(player,success,message,dropped)
	local state = gRuns[player]
	if not state then
		return
	end

	local ped = GetSyncPlayerPed(player)
	if not dropped and IsPlayerValid(player,false) and IsSyncPedValid(ped) then
		SetSyncEntityDimension(ped,state.return_dimension)
		SetSyncEntityPos(ped,unpack(state.return_position))
	end

	if success and not dsl.inventory.RewardPlayerMoney(player,REWARD) then
		PrintWarning("Failed to pay Happy Volts reward to "..GetPlayerName(player))
		success = false
		message = "The asylum is cleared, but the reward could not be issued. Contact an administrator."
	end

	gRuns[player] = nil
	if not dropped and IsPlayerValid(player,false) then
		dsl.activity.LeaveActivity(player,ACTIVITY_ID)
	end
	F_DeleteRun(state)
	if not dropped and IsPlayerValid(player,false) then
		SendNetworkEvent(
			player,
			"happy_volts:Ended",
			success,
			success and REWARD or 0,
			state.return_position[1],
			state.return_position[2],
			state.return_position[3],
			state.return_area,
			message
		)
	end
end

local function F_SpawnWave(state,wave)
	local enemies = {}
	for _,position in ipairs(WAVES[wave]) do
		local enemy = CreateSyncPed(ENEMY_MODEL)
		if not IsSyncPedValid(enemy) then
			for _,created in ipairs(enemies) do
				if IsSyncPedValid(created) then
					DeleteSyncEntity(created)
				end
			end
			PrintWarning("Failed to create a Happy Volts enemy.")
			return false
		end
		SetSyncEntityDimension(enemy,state.dimension)
		SetSyncEntityPos(enemy,unpack(position))
		PedSetMaxHealth(enemy,ENEMY_HEALTH)
		PedSetHealth(enemy,ENEMY_HEALTH)
		PedAttack(enemy,state.ped,1)
		table.insert(enemies,enemy)
	end
	state.enemies = enemies
	state.wave = wave
	state.last_remaining = table.getn(enemies)
	return true
end

local function F_CountEnemies(state)
	local remaining = 0
	for _,enemy in ipairs(state.enemies) do
		if not IsSyncPedValid(enemy) then
			return nil
		elseif not PedIsDead(enemy) then
			remaining = remaining + 1
		end
	end
	return remaining
end

local function F_StartRun(player)
	if gRuns[player] then
		F_Notify(player,"You are already fighting through the asylum.")
		return
	end
	local ped,message = F_GetAvailablePed(player)
	if not ped then
		F_Notify(player,message)
		return
	end
	local returnX,returnY,returnZ,returnHeading = GetSyncEntityPos(ped)
	local returnArea = GetSyncEntityArea(ped)
	local returnDimension = GetSyncEntityDimension(ped)
	gRunSerial = gRunSerial + 1
	local dimension = CreateSyncDimension("happy_volts_"..gRunSerial)
	if not dsl.activity.StartActivity(player,ACTIVITY_ID,nil,nil,{
		title = "Happy Volts Asylum",
		description = "Fight through three solo waves inside the asylum.",
		hidden = true,
		warp_pos = {},
	}) then
		SetSyncActiveDimension(GetSyncMainDimension())
		DeleteSyncDimension(dimension)
		F_Notify(player,"You cannot enter the asylum while another activity is active.")
		return
	end

	local state = {
		dimension = dimension,
		ped = ped,
		enemies = {},
		wave = 0,
		started = GetAccurateTimer(),
		return_position = {returnX,returnY,returnZ,returnHeading},
		return_area = returnArea,
		return_dimension = returnDimension,
	}
	gRuns[player] = state
	SetSyncActiveDimension(dimension)
	SetSyncEntityDimension(ped,dimension)
	SetSyncEntityPos(ped,unpack(START))
	local spawned = F_SpawnWave(state,1)
	SetSyncActiveDimension(GetSyncMainDimension())
	if not spawned then
		F_EndRun(player,false,"The asylum could not be prepared. Try again later.")
		return
	end

	SendNetworkEvent(
		player,
		"happy_volts:Started",
		START[1],
		START[2],
		START[3],
		START_AREA,
		1,
		table.getn(WAVES),
		table.getn(state.enemies)
	)
end

RegisterNetworkEventHandler("happy_volts:Start",function(player)
	F_StartRun(player)
end)

RegisterNetworkEventHandler("happy_volts:Quit",function(player)
	if gRuns[player] then
		F_EndRun(player,false,"You left the asylum without clearing it.")
	end
end)

RegisterLocalEventHandler("spawner:Respawned",function(player)
	if gRuns[player] then
		F_EndRun(player,false,"You were knocked out. The asylum challenge has failed.")
	end
end)

RegisterLocalEventHandler("PlayerDropped",function(player)
	local state = gRuns[player]
	if state then
		gRuns[player] = nil
		F_DeleteRun(state)
	end
end)

RegisterLocalEventHandler("ScriptDestroyed",function(script)
	if script ~= gScript then
		return
	end
	for player in pairs(gRuns) do
		F_EndRun(player,false,"The asylum challenge was interrupted.")
	end
end)

function main()
	while true do
		local now = GetAccurateTimer()
		for player,state in pairs(gRuns) do
			if not IsPlayerValid(player,false) then
				gRuns[player] = nil
				F_DeleteRun(state)
			else
				local ped = GetSyncPlayerPed(player)
				if not IsSyncPedValid(ped) then
					F_EndRun(player,false,"Your character is unavailable. The challenge has failed.")
				elseif PedIsDead(ped) then
					state.was_dead = true
				elseif state.was_dead then
					F_EndRun(player,false,"You were knocked out. The asylum challenge has failed.")
				elseif GetSyncEntityDimension(ped) ~= state.dimension then
					F_EndRun(player,false,"You left the asylum challenge.")
				elseif now-state.started >= RUN_TIMEOUT_MS then
					F_EndRun(player,false,"Time ran out. The asylum challenge has failed.")
				elseif now-state.started >= 5000 and GetSyncEntityArea(ped) ~= START_AREA then
					F_EndRun(player,false,"You left the asylum without clearing it.")
				else
					local remaining = F_CountEnemies(state)
					if remaining == nil then
						F_EndRun(player,false,"An enemy disappeared. The challenge has failed.")
					elseif remaining == 0 then
						F_ClearEnemies(state)
						if state.wave >= table.getn(WAVES) then
							F_EndRun(player,true,"You cleared Happy Volts Asylum!")
						else
							SetSyncActiveDimension(state.dimension)
							local spawned = F_SpawnWave(state,state.wave+1)
							SetSyncActiveDimension(GetSyncMainDimension())
							if spawned then
								SendNetworkEvent(
									player,
									"happy_volts:Progress",
									state.wave,
									table.getn(WAVES),
									table.getn(state.enemies)
								)
							else
								F_EndRun(player,false,"The next wave could not be prepared. The challenge has failed.")
							end
						end
					elseif remaining ~= state.last_remaining then
						state.last_remaining = remaining
						SendNetworkEvent(
							player,
							"happy_volts:Progress",
							state.wave,
							table.getn(WAVES),
							remaining
						)
					end
				end
			end
		end
		Wait(250)
	end
end
