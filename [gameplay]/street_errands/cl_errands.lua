UseProxyScriptForFunction("main.lua","BlipAddXYZ")
UseProxyScriptForFunction("main.lua","BlipRemove")
UseProxyScriptForFunction("main.lua","BlipSetShortRanged")

local CONTACT = {478.88,-89.54,5.34}
local CONTACT_AREA = 0
local CONTACT_DISTANCE = 7
local gContactBlip = -1
local gTargetBlip = -1
local gJob
local gNotice
local gNoticeStarted
local gRequesting = false
local gOffer
local gOfferPending = false
local gTravelChoice
local gTravelChoicePending = false
local gManualTravel
local gPendingEnter
local gPendingReturn
local gCancelRequested = false
local gScript = GetCurrentScript()

local function F_RemoveBlip(blip)
	if blip and blip ~= -1 then
		BlipRemove(blip)
	end
end

local function F_DrawText(text,y,scale)
	SetTextFont("Georgia")
	SetTextBold()
	SetTextColor(235,235,235,255)
	SetTextOutline(0,0,0,255)
	SetTextAlign("C","T")
	SetTextScale(scale or 1.2)
	SetTextPosition(0.5,y)
	DrawText(text)
end

local function F_InputPressed(key,button)
	if IsUsingJoystick(0) then
		return IsButtonBeingPressed(button,0)
	end
	return IsKeyBeingPressed(key,0)
end

local function F_DrawInputPrompt(label,key,button,x,y)
	local texture
	if IsUsingJoystick(0) then
		texture = GetInputTexture(button,0)
	else
		texture = GetKeyboardTexture(key)
	end
	local width = 0
	if texture then
		local height = 0.025
		width = height * GetTextureDisplayAspectRatio(texture)
		DrawTexture(texture,x,y,width,height,255,255,255,255)
	end
	SetTextFont("Georgia")
	SetTextBold()
	SetTextColor(235,235,235,255)
	SetTextOutline(0,0,0,255)
	SetTextAlign("L","T")
	SetTextScale(0.75)
	SetTextPosition(x+width+0.006,y)
	DrawText(label)
end

local function F_ShowNotice(message)
	gNotice = message
	gNoticeStarted = GetAccurateTimer()
end

local function F_Transition(position,area)
	CameraFade(250,0)
	Wait(300)
	PlayerSetPosXYZArea(position[1],position[2],position[3],area)
	while AreaIsLoading() do
		Wait(0)
	end
	Wait(100)
	CameraFade(250,1)
end

RegisterNetworkEventHandler("street_errands:Started",function(name,description,reward,x,y,z,timeout)
	gRequesting = false
	gOffer = nil
	gOfferPending = false
	gTravelChoice = nil
	gTravelChoicePending = false
	gManualTravel = nil
	gCancelRequested = false
	gJob = {
		name = name,
		description = description,
		reward = reward,
		started = GetAccurateTimer(),
		timeout = timeout,
	}
	F_RemoveBlip(gTargetBlip)
	gTargetBlip = BlipAddXYZ(x,y,z,25,1)
	if gTargetBlip and gTargetBlip ~= -1 then
		BlipSetShortRanged(gTargetBlip,false)
	end
	gPendingEnter = {x,y,z,CONTACT_AREA}
	F_ShowNotice(description)
end)

RegisterNetworkEventHandler("street_errands:Offer",function(name,description,reward,duration)
	gRequesting = false
	gOfferPending = false
	gOffer = {
		name = name,
		description = description,
		reward = reward,
		started = GetAccurateTimer(),
		duration = duration,
	}
	F_ShowNotice("Someone has an errand for you.")
end)

RegisterNetworkEventHandler("street_errands:TravelChoice",function(name,description,manualReward,fastReward,x,y,z,duration)
	gRequesting = false
	gOffer = nil
	gOfferPending = false
	gTravelChoicePending = false
	gManualTravel = nil
	gTravelChoice = {
		name = name,
		description = description,
		manual_reward = manualReward,
		fast_reward = fastReward,
		position = {x,y,z},
		started = GetAccurateTimer(),
		duration = duration,
	}
	F_ShowNotice("Choose how to travel to the errand.")
end)

RegisterNetworkEventHandler("street_errands:ManualTravel",function(name,description,reward,x,y,z,duration)
	gTravelChoice = nil
	gTravelChoicePending = false
	gManualTravel = {
		name = name,
		description = description,
		reward = reward,
		position = {x,y,z},
		started = GetAccurateTimer(),
		duration = duration,
	}
	F_RemoveBlip(gTargetBlip)
	gTargetBlip = BlipAddXYZ(x,y,z,25,1)
	if gTargetBlip and gTargetBlip ~= -1 then
		BlipSetShortRanged(gTargetBlip,false)
	end
	F_ShowNotice("Travel to the errand marker and start the fight there.")
end)

RegisterNetworkEventHandler("street_errands:TravelEnded",function(message)
	gTravelChoice = nil
	gTravelChoicePending = false
	gManualTravel = nil
	F_RemoveBlip(gTargetBlip)
	gTargetBlip = -1
	F_ShowNotice(message or "The errand travel request ended.")
end)

RegisterNetworkEventHandler("street_errands:OfferEnded",function(message)
	gOffer = nil
	gOfferPending = false
	if message then
		F_ShowNotice(message)
	end
end)

RegisterNetworkEventHandler("street_errands:Finished",function(success,reward,x,y,z,area,message)
	gRequesting = false
	gOffer = nil
	gOfferPending = false
	gTravelChoice = nil
	gTravelChoicePending = false
	gManualTravel = nil
	gCancelRequested = false
	gJob = nil
	F_RemoveBlip(gTargetBlip)
	gTargetBlip = -1
	gPendingReturn = {x,y,z,area}
	if success then
		F_ShowNotice(string.format("%s  +$%.2f",message or "Errand complete.",reward/100))
	else
		F_ShowNotice(message or "The errand has failed.")
	end
end)

RegisterNetworkEventHandler("street_errands:Notice",function(message)
	gRequesting = false
	gOfferPending = false
	gTravelChoicePending = false
	if gManualTravel then
		gManualTravel.pending = false
	end
	F_ShowNotice(message)
end)

RegisterLocalEventHandler("ScriptDestroyed",function(script)
	if script == gScript then
		F_RemoveBlip(gContactBlip)
		F_RemoveBlip(gTargetBlip)
	end
end)

function main()
	while not SystemIsReady() do
		Wait(0)
	end
	gContactBlip = BlipAddXYZ(CONTACT[1],CONTACT[2],CONTACT[3],19,1)
	if gContactBlip and gContactBlip ~= -1 then
		BlipSetShortRanged(gContactBlip,false)
	end
	RunLocalEvent("activity:AddDirectoryItem",{
		id = "street_errands",
		title = "Street Errands",
		description = "Find combat errands, then choose a manual route for the full payout or fast travel for $20 less.",
		area = CONTACT_AREA,
		center = CONTACT,
		range = 30,
		warp_pos = {CONTACT[1],CONTACT[2],CONTACT[3]},
	})
	SendNetworkEvent("street_errands:Ready")

	while true do
		if gPendingEnter then
			local position = gPendingEnter
			gPendingEnter = nil
			F_Transition(position,CONTACT_AREA)
		elseif gPendingReturn then
			local position = gPendingReturn
			gPendingReturn = nil
			F_Transition(position,position[4])
		end

		local now = GetAccurateTimer()
		if gJob then
			local seconds = math.max(0,math.ceil((gJob.timeout - (now-gJob.started))/1000))
			F_DrawText(gJob.description.."  [$"..string.format("%.2f",gJob.reward/100).."]",0.08,1.0)
			F_DrawInputPrompt("ABANDON ERRAND","Q",8,0.40,0.12)
			F_DrawText(seconds.."s",0.16,0.85)
			if not gCancelRequested and F_InputPressed("Q",8) then
				gCancelRequested = true
				SendNetworkEvent("street_errands:Cancel")
			end
		elseif gOffer then
			local seconds = math.max(0,math.ceil((gOffer.duration - (now-gOffer.started))/1000))
			F_DrawText("ERRAND OFFER: "..gOffer.name.."  [$"..string.format("%.2f",gOffer.reward/100).."]",0.08,1.0)
			if gOfferPending then
				F_DrawText("WAITING FOR THE CONTACT...",0.12,0.9)
			else
				F_DrawInputPrompt("ACCEPT","Y",9,0.34,0.12)
				F_DrawInputPrompt("PASS","N",8,0.56,0.12)
				F_DrawText(seconds.."s",0.16,0.85)
			end
			if not gOfferPending and F_InputPressed("Y",9) then
				gOfferPending = true
				SendNetworkEvent("street_errands:AcceptOffer")
			elseif not gOfferPending and F_InputPressed("N",8) then
				gOffer = nil
				SendNetworkEvent("street_errands:DeclineOffer")
			elseif seconds == 0 then
				gOffer = nil
				gOfferPending = false
			end
		elseif gTravelChoice then
			local seconds = math.max(0,math.ceil((gTravelChoice.duration-(now-gTravelChoice.started))/1000))
			F_DrawText("ERRAND: "..gTravelChoice.name.."  |  FAST TRAVEL IS $20 LESS",0.08,0.9)
			if gTravelChoicePending then
				F_DrawText("WAITING...",0.12,0.9)
			else
				F_DrawInputPrompt("MANUAL $"..string.format("%.2f",gTravelChoice.manual_reward/100),"E",9,0.20,0.12)
				F_DrawInputPrompt("FAST $"..string.format("%.2f",gTravelChoice.fast_reward/100),"F",6,0.51,0.12)
				F_DrawInputPrompt("CANCEL","N",8,0.43,0.16)
				F_DrawText(seconds.."s",0.20,0.8)
			end
			if not gTravelChoicePending and F_InputPressed("E",9) then
				gTravelChoicePending = true
				SendNetworkEvent("street_errands:ChooseTravel","manual")
			elseif not gTravelChoicePending and F_InputPressed("F",6) then
				gTravelChoicePending = true
				SendNetworkEvent("street_errands:ChooseTravel","fast")
			elseif not gTravelChoicePending and F_InputPressed("N",8) then
				gTravelChoicePending = true
				SendNetworkEvent("street_errands:CancelTravel")
			elseif seconds == 0 then
				gTravelChoicePending = true
				SendNetworkEvent("street_errands:CancelTravel")
			end
		elseif gManualTravel then
			local seconds = math.max(0,math.ceil((gManualTravel.duration-(now-gManualTravel.started))/1000))
			F_DrawText("ERRAND: "..gManualTravel.name.."  [$"..string.format("%.2f",gManualTravel.reward/100).."]",0.08,1.0)
			if gManualTravel.pending then
				F_DrawText("PROCESSING...",0.12,0.9)
			else
				F_DrawText("TRAVEL TO THE MAP MARKER  |  "..seconds.."s",0.12,0.85)
				F_DrawInputPrompt("CANCEL","N",8,0.43,0.20)
				if AreaGetVisible() == CONTACT_AREA and not AreaIsLoading()
					and not (dsl.activity and dsl.activity.IsPlaying()) then
					local x,y,z = PlayerGetPosXYZ()
					local target = gManualTravel.position
					local dx,dy,dz = x-target[1],y-target[2],z-target[3]
					if dx*dx+dy*dy+dz*dz <= 10*10 and not PedIsInAnyVehicle(gPlayer) then
						F_DrawInputPrompt("START FIGHT","E",9,0.39,0.16)
						if F_InputPressed("E",9) then
							gManualTravel.pending = true
							SendNetworkEvent("street_errands:Arrive")
						end
					end
				end
				if F_InputPressed("N",8) or seconds == 0 then
					SendNetworkEvent("street_errands:CancelTravel")
					gManualTravel.pending = true
				end
			end
		elseif not gRequesting and AreaGetVisible() == CONTACT_AREA and not AreaIsLoading()
			and not (dsl.activity and dsl.activity.IsPlaying()) then
			local x,y,z = PlayerGetPosXYZ()
			local dx,dy,dz = x-CONTACT[1],y-CONTACT[2],z-CONTACT[3]
			if dx*dx + dy*dy + dz*dz <= CONTACT_DISTANCE*CONTACT_DISTANCE then
				F_DrawText("ERRAND CONTACT",0.08,1.1)
				F_DrawInputPrompt("ASK FOR WORK","E",9,0.40,0.12)
				if F_InputPressed("E",9) then
					gRequesting = true
					SendNetworkEvent("street_errands:Request")
				end
			end
		end

		if gNotice and now-gNoticeStarted < 5000 then
			F_DrawText(gNotice,0.24,0.9)
		elseif gNotice then
			gNotice = nil
		end
		Wait(0)
	end
end
