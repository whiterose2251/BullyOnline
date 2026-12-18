local CONTACT = {478.88,-89.54,5.34}
local CONTACT_AREA = 0
local ERRAND_AREA = 0
local CONTACT_MODEL = 87
local CONTACT_DISTANCE = 7
local MANUAL_ARRIVAL_DISTANCE = 10
local JOB_TIMEOUT_MS = 180000
local COOLDOWN_MS = 30000
local OFFER_DURATION_MS = 30000
local OFFER_REPEAT_MS = 60000
local FIRST_OFFER_DELAY_MS = 1000
local FAST_TRAVEL_PENALTY = 2000
local TRAVEL_CHOICE_TIMEOUT_MS = 30000

local ERRANDS = {
	{
		name = "Jerry the Dropout",
		model = 41,
		health = 100,
		reward = 3500,
		position = {493.41,-401.65,2.26},
		description = "A dropout has been shaking down the shopkeepers. Stop him.",
	},
	{
		name = "Peanut the Greaser",
		model = 21,
		health = 150,
		reward = 4000,
		position = {472.25,-420.04,2.08},
		description = "A greaser is roughing up local couriers. Deal with him.",
	},
	{
		name = "Trent the Bully",
		model = 85,
		health = 200,
		reward = 4500,
		position = {551.31,-436.94,4.43},
		description = "A bully is extorting kids around New Coventry. Put a stop to it.",
	},
	{
		name = "Bucky the Dropout",
		model = 41,
		health = 125,
		reward = 4500,
		position = {433.39,-96.02,6.07},
		description = "A dropout is jumping students near the town square. Stop him.",
	},
	{
		name = "Mickey the Greaser",
		model = 21,
		health = 175,
		reward = 5000,
		position = {508.24,-44.13,5.86},
		description = "A greaser is threatening the Dragon's Wing shopkeepers. Deal with him.",
	},
	{
		name = "Russell's Cousin",
		model = 85,
		health = 225,
		reward = 5500,
		position = {342.50,263.53,6.23},
		description = "A bully is harassing seniors outside Happy Endings. Put a stop to it.",
	},
}

local gJobs = {}
local gCooldowns = {}
local gReadyPlayers = {}
local gClientReadyPlayers = {}
local gSpawnedPlayers = {}
local gOffers = {}
local gPendingTravel = {}
local gNextOffer = {}
local gContact
local gJobSerial = 0
local gScript = GetCurrentScript()

local function F_DistanceSquared(x1,y1,z1,x2,y2,z2)
	local dx,dy,dz = x2-x1,y2-y1,z2-z1
	return dx*dx + dy*dy + dz*dz
end

local function F_Notify(player,message)
	SendNetworkEvent(player,"street_errands:Notice",message)
end

local function F_ScheduleOffer(player,delay,started)
	gNextOffer[player] = {
		started = started or GetAccurateTimer(),
		delay = delay,
	}
end

local function F_DeleteJob(job)
	if IsSyncPedValid(job.target) then
		DeleteSyncEntity(job.target)
	end
	SetSyncActiveDimension(GetSyncMainDimension())
	DeleteSyncDimension(job.dimension)
end

local function F_EndJob(player,success,message,dropped)
	local job = gJobs[player]
	if not job then
		return
	end

	local ped = GetSyncPlayerPed(player)
	if not dropped and IsSyncPedValid(ped) then
		SetSyncEntityDimension(ped,job.return_dimension)
		SetSyncEntityPos(ped,unpack(job.return_position))
	end

	if success and not dsl.inventory.RewardPlayerMoney(player,job.reward) then
		PrintWarning("Failed to pay street errand reward to "..GetPlayerName(player))
		success = false
		message = "The errand is complete, but the reward could not be issued. Contact an administrator."
	end

	gJobs[player] = nil
	if not dropped then
		local now = GetAccurateTimer()
		gCooldowns[player] = now
		F_ScheduleOffer(player,OFFER_REPEAT_MS,now)
		gOffers[player] = nil
		SendNetworkEvent(
			player,
			"street_errands:Finished",
			success,
			success and job.reward or 0,
			job.return_position[1],
			job.return_position[2],
			job.return_position[3],
			job.return_area,
			message
		)
	end
	F_DeleteJob(job)
end

local function F_GetMainPed(player,requireOnFoot)
	if not IsPlayerValid(player,false) then
		return nil,"You are not connected."
	end
	local ped = GetSyncPlayerPed(player)
	if not IsSyncPedValid(ped) or PedIsDead(ped) then
		return nil,"You must be alive to take an errand."
	end
	if GetSyncEntityDimension(ped) ~= GetSyncMainDimension() then
		return nil,"Finish your current activity before taking an errand."
	end
	if requireOnFoot and PedIsInAnyVehicle(ped) then
		return nil,"Get off your vehicle before taking an errand."
	end
	return ped
end

local function F_GetAvailablePed(player)
	return F_GetMainPed(player,true)
end

local function F_TrySetReady(player)
	if gReadyPlayers[player] or not gClientReadyPlayers[player] or not gSpawnedPlayers[player] then
		return
	end
	if not F_GetAvailablePed(player) then
		return
	end
	gReadyPlayers[player] = true
	F_ScheduleOffer(player,FIRST_OFFER_DELAY_MS)
end

local function F_IsNearContact(player)
	local ped = F_GetAvailablePed(player)
	if not ped or GetSyncEntityArea(ped) ~= CONTACT_AREA then
		return false
	end
	local x,y,z = GetSyncEntityPos(ped)
	return F_DistanceSquared(x,y,z,CONTACT[1],CONTACT[2],CONTACT[3]) <= CONTACT_DISTANCE*CONTACT_DISTANCE
end

local function F_RequestTravelChoice(player,errand)
	if gJobs[player] or gPendingTravel[player] then
		F_Notify(player,"You already have an errand in progress.")
		return false
	end
	local ped,message = F_GetMainPed(player,false)
	if not ped then
		F_Notify(player,message)
		return false
	end
	local x,y,z,h = GetSyncEntityPos(ped)
	gPendingTravel[player] = {
		errand = errand,
		mode = "choice",
		started = GetAccurateTimer(),
		return_position = {x,y,z,h},
		return_area = GetSyncEntityArea(ped),
		return_dimension = GetSyncEntityDimension(ped),
	}
	gOffers[player] = nil
	gNextOffer[player] = nil
	SendNetworkEvent(
		player,
		"street_errands:TravelChoice",
		errand.name,
		errand.description,
		errand.reward,
		errand.reward-FAST_TRAVEL_PENALTY,
		errand.position[1],
		errand.position[2],
		errand.position[3],
		TRAVEL_CHOICE_TIMEOUT_MS
	)
	return true
end

local function F_StartJob(player,errand,fastTravel,returnState)
	if gJobs[player] then
		F_Notify(player,"You already have an active errand.")
		return false
	end
	local ped,message = F_GetAvailablePed(player)
	if not ped then
		F_Notify(player,message)
		return false
	end
	local x,y,z,h = GetSyncEntityPos(ped)
	local returnPosition = {x,y,z,h}
	local returnArea = GetSyncEntityArea(ped)
	local returnDimension = GetSyncEntityDimension(ped)
	if fastTravel and returnState then
		returnPosition = returnState.return_position
		returnArea = returnState.return_area
		returnDimension = returnState.return_dimension
	end
	local payout = errand.reward-(fastTravel and FAST_TRAVEL_PENALTY or 0)
	gJobSerial = gJobSerial + 1
	local dimension = CreateSyncDimension("street_errand_"..gJobSerial)
	SetSyncActiveDimension(dimension)
	local syncApi = dsl["sync+"]
	syncApi.InheritClock()
	syncApi.InheritChapter()
	syncApi.InheritWeather()

	local target = CreateSyncPed(errand.model)
	if not IsSyncPedValid(target) then
		SetSyncActiveDimension(GetSyncMainDimension())
		DeleteSyncDimension(dimension)
		PrintWarning("Failed to create a street errand target.")
		F_Notify(player,"The contact cannot find a target right now. Try again shortly.")
		return false
	end

	SetSyncEntityDimension(target,dimension)
	SetSyncEntityPos(target,unpack(errand.position))
	PedSetMaxHealth(target,errand.health)
	PedSetHealth(target,errand.health)
	SetSyncEntityDimension(ped,dimension)
	SetSyncEntityPos(ped,unpack(errand.position))
	PedAttack(target,ped,1)

	gJobs[player] = {
		dimension = dimension,
		target = target,
		errand = errand,
		reward = payout,
		fast_travel = fastTravel,
		started = GetAccurateTimer(),
		duration = JOB_TIMEOUT_MS,
		return_position = returnPosition,
		return_area = returnArea,
		return_dimension = returnDimension,
	}

	SetSyncActiveDimension(GetSyncMainDimension())
	SendNetworkEvent(
		player,
		"street_errands:Started",
		errand.name,
		errand.description,
		payout,
		errand.position[1],
		errand.position[2],
		errand.position[3],
		JOB_TIMEOUT_MS
	)
	gOffers[player] = nil
	gNextOffer[player] = nil
	return true
end

local function F_SendOffer(player)
	if not gReadyPlayers[player] or gJobs[player] or gOffers[player] or gPendingTravel[player] then
		return
	end
	local errand = ERRANDS[math.random(table.getn(ERRANDS))]
	gOffers[player] = {
		errand = errand,
		started = GetAccurateTimer(),
		duration = OFFER_DURATION_MS,
	}
	SendNetworkEvent(
		player,
		"street_errands:Offer",
		errand.name,
		errand.description,
		errand.reward,
		OFFER_DURATION_MS
	)
end

RegisterNetworkEventHandler("street_errands:Ready",function(player)
	if not IsPlayerValid(player,false) then
		return
	end
	gClientReadyPlayers[player] = true
	F_TrySetReady(player)
end)

RegisterLocalEventHandler("models:GameplaySpawned",function(player)
	gSpawnedPlayers[player] = true
	F_TrySetReady(player)
end)

RegisterNetworkEventHandler("street_errands:Request",function(player)
	if gJobs[player] then
		F_Notify(player,"You already have an active errand.")
		return
	end
	if not F_IsNearContact(player) then
		F_Notify(player,"Find the errand contact in Bullworth Town and make sure you are on foot.")
		return
	end
	local cooldown = gCooldowns[player]
	if cooldown and GetAccurateTimer()-cooldown < COOLDOWN_MS then
		F_Notify(player,"The contact needs a little time before offering another errand.")
		return
	end
	F_RequestTravelChoice(player,ERRANDS[math.random(table.getn(ERRANDS))])
end)

RegisterNetworkEventHandler("street_errands:AcceptOffer",function(player)
	local offer = gOffers[player]
	if not offer then
		F_Notify(player,"There is no active errand offer.")
		return
	end
	local now = GetAccurateTimer()
	if now-offer.started >= offer.duration then
		gOffers[player] = nil
		F_ScheduleOffer(player,OFFER_REPEAT_MS,now)
		SendNetworkEvent(player,"street_errands:OfferEnded","That errand offer expired.")
		return
	end
	local cooldown = gCooldowns[player]
	if cooldown and now-cooldown < COOLDOWN_MS then
		F_Notify(player,"The contact needs a little time before offering another errand.")
		return
	end
	F_RequestTravelChoice(player,offer.errand)
end)

RegisterNetworkEventHandler("street_errands:ChooseTravel",function(player,mode)
	local pending = gPendingTravel[player]
	if not pending or pending.mode ~= "choice" then
		F_Notify(player,"There is no errand travel choice to make.")
		return
	end
	if GetAccurateTimer()-pending.started >= TRAVEL_CHOICE_TIMEOUT_MS then
		gPendingTravel[player] = nil
		F_ScheduleOffer(player,OFFER_REPEAT_MS)
		SendNetworkEvent(player,"street_errands:TravelEnded","The travel choice expired.")
		return
	end
	if mode == "fast" then
		local ped,message = F_GetAvailablePed(player)
		if not ped then
			F_Notify(player,message)
			return
		end
		if F_StartJob(player,pending.errand,true,pending) then
			gPendingTravel[player] = nil
		end
	elseif mode == "manual" then
		local ped,message = F_GetMainPed(player,false)
		if not ped then
			F_Notify(player,message)
			return
		end
		pending.mode = "manual"
		pending.started = GetAccurateTimer()
		SendNetworkEvent(
			player,
			"street_errands:ManualTravel",
			pending.errand.name,
			pending.errand.description,
			pending.errand.reward,
			pending.errand.position[1],
			pending.errand.position[2],
			pending.errand.position[3],
			JOB_TIMEOUT_MS
		)
	else
		F_Notify(player,"Choose fast travel or manual travel.")
	end
end)

RegisterNetworkEventHandler("street_errands:Arrive",function(player)
	local pending = gPendingTravel[player]
	if not pending or pending.mode ~= "manual" then
		F_Notify(player,"You do not have a manual errand route.")
		return
	end
	local ped,message = F_GetAvailablePed(player)
	if not ped then
		F_Notify(player,message)
		return
	end
	if GetSyncEntityArea(ped) ~= ERRAND_AREA then
		F_Notify(player,"Reach the errand location in Bullworth.")
		return
	end
	local x,y,z = GetSyncEntityPos(ped)
	local target = pending.errand.position
	if F_DistanceSquared(x,y,z,target[1],target[2],target[3])
		> MANUAL_ARRIVAL_DISTANCE*MANUAL_ARRIVAL_DISTANCE then
		F_Notify(player,"Move closer to the errand location.")
		return
	end
	if F_StartJob(player,pending.errand,false) then
		gPendingTravel[player] = nil
	end
end)

RegisterNetworkEventHandler("street_errands:CancelTravel",function(player)
	if gPendingTravel[player] then
		gPendingTravel[player] = nil
		F_ScheduleOffer(player,OFFER_REPEAT_MS)
		SendNetworkEvent(player,"street_errands:TravelEnded","You cancelled the errand.")
	end
end)

RegisterNetworkEventHandler("street_errands:DeclineOffer",function(player)
	if gOffers[player] then
		gOffers[player] = nil
		F_ScheduleOffer(player,OFFER_REPEAT_MS)
		SendNetworkEvent(player,"street_errands:OfferEnded","You passed on the errand. Another offer will come later.")
	end
end)

RegisterNetworkEventHandler("street_errands:Cancel",function(player)
	if gJobs[player] then
		F_EndJob(player,false,"You abandoned the errand.")
	end
end)

RegisterLocalEventHandler("spawner:Respawned",function(player)
	if gJobs[player] then
		F_EndJob(player,false,"You were knocked out. The errand has failed.")
	end
end)

RegisterLocalEventHandler("PlayerDropped",function(player)
	local job = gJobs[player]
	if job then
		gJobs[player] = nil
		F_DeleteJob(job)
	end
	gCooldowns[player] = nil
	gReadyPlayers[player] = nil
	gClientReadyPlayers[player] = nil
	gSpawnedPlayers[player] = nil
	gOffers[player] = nil
	gPendingTravel[player] = nil
	gNextOffer[player] = nil
end)

RegisterLocalEventHandler("ScriptDestroyed",function(script)
	if script ~= gScript then
		return
	end
	for player in pairs(gJobs) do
		F_EndJob(player,false,"The errand has been interrupted.")
	end
	for player in pairs(gOffers) do
		SendNetworkEvent(player,"street_errands:OfferEnded")
	end
	for player in pairs(gPendingTravel) do
		SendNetworkEvent(player,"street_errands:TravelEnded","The errand was interrupted.")
	end
	gPendingTravel = {}
	if gContact and IsSyncPedValid(gContact) then
		DeleteSyncEntity(gContact)
	end
end)

function main()
	local contactSpawnFailedAt
	while true do
		local now = GetAccurateTimer()
		if not gContact and (not contactSpawnFailedAt or now-contactSpawnFailedAt >= 10000) then
			SetSyncActiveDimension(GetSyncMainDimension())
			local contact = CreateSyncPed(CONTACT_MODEL)
			if IsSyncPedValid(contact) then
				gContact = contact
				SetSyncEntityPos(gContact,CONTACT[1],CONTACT[2],CONTACT[3])
				PedSetInvulnerable(gContact,true)
			else
				PrintWarning("Failed to create the street errand contact; will retry.")
				contactSpawnFailedAt = now
			end
		end
		for player,pending in pairs(gPendingTravel) do
			if not IsPlayerValid(player,false) then
				gPendingTravel[player] = nil
			else
				local timeout = pending.mode == "manual" and JOB_TIMEOUT_MS or TRAVEL_CHOICE_TIMEOUT_MS
				if now-pending.started >= timeout then
					gPendingTravel[player] = nil
					F_ScheduleOffer(player,OFFER_REPEAT_MS,now)
					SendNetworkEvent(player,"street_errands:TravelEnded","The errand travel request expired.")
				end
			end
		end
		for player in pairs(gClientReadyPlayers) do
			if not IsPlayerValid(player,false) then
				gClientReadyPlayers[player] = nil
				gSpawnedPlayers[player] = nil
			elseif gSpawnedPlayers[player] and not gReadyPlayers[player] then
				F_TrySetReady(player)
			end
		end
		for player in pairs(gReadyPlayers) do
			if not IsPlayerValid(player,false) then
				gReadyPlayers[player] = nil
				gClientReadyPlayers[player] = nil
				gSpawnedPlayers[player] = nil
				gOffers[player] = nil
				gNextOffer[player] = nil
				gCooldowns[player] = nil
			else
				local offer = gOffers[player]
				if offer and now-offer.started >= offer.duration then
					gOffers[player] = nil
					F_ScheduleOffer(player,OFFER_REPEAT_MS,now)
					SendNetworkEvent(player,"street_errands:OfferEnded","That errand offer expired.")
				elseif not gJobs[player] and not offer and gNextOffer[player]
					and now-gNextOffer[player].started >= gNextOffer[player].delay then
					local cooldown = gCooldowns[player]
					if cooldown and now-cooldown < COOLDOWN_MS then
						F_ScheduleOffer(player,COOLDOWN_MS,cooldown)
					else
						F_SendOffer(player)
					end
				end
			end
		end
		for player,job in pairs(gJobs) do
			if not IsPlayerValid(player,false) then
				gJobs[player] = nil
				F_DeleteJob(job)
			else
				local ped = GetSyncPlayerPed(player)
				if not IsSyncPedValid(ped) then
					F_EndJob(player,false,"Your character is unavailable. The errand has failed.")
				elseif not PedIsDead(ped) then
					if not IsSyncPedValid(job.target) then
						F_EndJob(player,false,"The target disappeared. The errand has failed.")
					elseif GetSyncEntityDimension(ped) ~= job.dimension then
						F_EndJob(player,false,"You left the errand area. The errand has failed.")
					elseif PedIsDead(job.target) then
						F_EndJob(player,true,"Errand complete.")
					elseif now-job.started >= job.duration then
						F_EndJob(player,false,"Time ran out. The errand has failed.")
					end
				end
			end
		end
		Wait(250)
	end
end
