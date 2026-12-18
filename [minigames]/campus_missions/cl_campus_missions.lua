UseProxyScriptForFunction("main.lua","BlipAddXYZ")
UseProxyScriptForFunction("main.lua","BlipRemove")
UseProxyScriptForFunction("main.lua","BlipSetShortRanged")

local MISSIONS = {
	{id = "dorm_sweep", title = "Dorm Sweep", giver = "Pete Kowalski", area = 14, point = "_SV_MAINBOYSDORM"},
	{id = "library_rescue", title = "Library Rescue", giver = "Beatrice", area = 0, point = "_SV_LIBMAIN"},
	{id = "gym_tryouts", title = "Gym Tryouts", giver = "Earnest", area = 12, point = "_SV_MAINGYM"},
	{id = "hallway_stand", title = "Hallway Stand", giver = "Mandy", area = 2, point = "_SV_MAINSCHOOL"},
	{id = "prep_house_honor", title = "Prep House Honor", giver = "Derby", area = 32, point = "_SV_MAINPREP"},
}

local START_DISTANCE = 12
local START_HEIGHT = 6
local gMissionBlips = {}
local gMissionPositions = {}
local gMissionDirectoryItems = {}
local gMissionPointWarnings = {}
local gMission
local gJoinPending
local gLeavePending
local gPendingTransition
local gNotice
local gNoticeStarted
local gLastBlipAttempt
local gScript = GetCurrentScript()

local function F_DrawText(text,y,scale)
	SetTextFont("Georgia")
	SetTextBold()
	SetTextColor(235,235,235,255)
	SetTextOutline(0,0,0,255)
	SetTextAlign("C","T")
	SetTextScale(scale or 1.0)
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
		width = height*GetTextureDisplayAspectRatio(texture)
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

local function F_Notice(message)
	gNotice = message
	gNoticeStarted = GetAccurateTimer()
end

local function F_Transition(position,area)
	if AreaGetVisible() == area then
		return
	end
	CameraFade(250,0)
	Wait(300)
	PlayerSetPosXYZArea(position[1],position[2],position[3],area)
	while AreaIsLoading() do
		Wait(0)
	end
	Wait(100)
	CameraFade(250,1)
end

local function F_CreateMissionBlips()
	for index,mission in ipairs(MISSIONS) do
		if not gMissionPositions[index] then
			local point = POINTLIST and POINTLIST[mission.point]
			if point and point ~= -1 then
				local x,y,z = GetPointList(point)
				if type(x) == "number" and type(y) == "number" and type(z) == "number"
					and (x ~= 0 or y ~= 0 or z ~= 0) then
					gMissionPositions[index] = {x,y,z}
					gMissionPointWarnings[index] = nil
				elseif not gMissionPointWarnings[index] then
					PrintWarning("Campus mission start point is invalid: "..mission.point)
					gMissionPointWarnings[index] = true
				end
			elseif not gMissionPointWarnings[index] then
				PrintWarning("Campus mission start point is unavailable: "..mission.point)
				gMissionPointWarnings[index] = true
			end
		end
		local position = gMissionPositions[index]
		if position then
			if not gMissionBlips[index] then
				local blip = BlipAddXYZ(position[1],position[2],position[3],25,1)
				if blip and blip ~= -1 then
					BlipSetShortRanged(blip,false)
					gMissionBlips[index] = blip
				end
			end
			if not gMissionDirectoryItems[index] then
				RunLocalEvent("activity:AddDirectoryItem",{
					id = "campus_mission_"..mission.id,
					title = mission.title.." - "..mission.giver,
					description = "Walk to the mission star and start the solo challenge on foot. No warp is available.",
					area = mission.area,
					center = {position[1],position[2],position[3]},
					range = 15,
				})
				gMissionDirectoryItems[index] = true
			end
		end
	end
end

local function F_ClearBlips()
	for _,blip in pairs(gMissionBlips) do
		if blip and blip ~= -1 then
			BlipRemove(blip)
		end
	end
	gMissionBlips = {}
end

RegisterNetworkEventHandler("campus_missions:Notice",function(message)
	gJoinPending = false
	gLeavePending = false
	F_Notice(message)
end)

RegisterNetworkEventHandler("campus_missions:Started",function(title,giver,description,waveCount,enemies,timeout,waveName)
	gJoinPending = false
	gLeavePending = false
	gMission = {
		title = title,
		giver = giver,
		description = description,
		wave = 1,
		wave_count = waveCount,
		wave_name = waveName,
		enemies = enemies,
		started = GetAccurateTimer(),
		timeout = timeout,
	}
	F_Notice(giver..": "..description)
end)

RegisterNetworkEventHandler("campus_missions:Progress",function(wave,waveCount,enemies,waveName)
	if gMission then
		gMission.wave = wave
		gMission.wave_count = waveCount
		gMission.wave_name = waveName
		gMission.enemies = enemies
		gMission.intermission = nil
	end
end)

RegisterNetworkEventHandler("campus_missions:Intermission",function(wave,waveName,duration)
	if gMission then
		gMission.intermission = {
			wave = wave,
			name = waveName,
			ends = GetAccurateTimer()+duration,
		}
	end
end)

RegisterNetworkEventHandler("campus_missions:Ended",function(success,title,reward,x,y,z,area,message,itemRewardName)
	gMission = nil
	gLeavePending = false
	gJoinPending = false
	gPendingTransition = {x,y,z,area}
	if success then
		F_Notice(string.format("%s complete  +$%.2f  +%s",title,reward/100,itemRewardName or "item"))
	else
		F_Notice(message or (title.." mission ended."))
	end
end)

RegisterLocalEventHandler("ScriptDestroyed",function(script)
	if script == gScript then
		F_ClearBlips()
		if gMission then
			SendNetworkEvent("campus_missions:Leave")
		end
	end
end)

function main()
	while not SystemIsReady() do
		Wait(0)
	end
	while true do
		local now = GetAccurateTimer()
		if not gLastBlipAttempt or now-gLastBlipAttempt >= 5000 then
			F_CreateMissionBlips()
			gLastBlipAttempt = now
		end
		if gPendingTransition then
			local position = gPendingTransition
			gPendingTransition = nil
			F_Transition(position,position[4])
		end
		if gMission then
			local seconds = math.max(0,math.ceil((gMission.timeout-(now-gMission.started))/1000))
			F_DrawText(string.upper(gMission.title).."  |  "..gMission.giver,0.08,1.0)
			F_DrawText("WAVE "..gMission.wave.."/"..gMission.wave_count.."  |  ENEMIES: "..gMission.enemies,0.12,0.9)
			if gMission.intermission then
				local wait = math.max(0,math.ceil((gMission.intermission.ends-now)/1000))
				F_DrawText("NEXT: "..gMission.intermission.name.."  ("..wait.."s)",0.16,0.75)
			else
				F_DrawText(gMission.wave_name or gMission.description,0.16,0.75)
			end
			F_DrawText(seconds.."s",0.20,0.8)
			F_DrawInputPrompt(gLeavePending and "LEAVING..." or "ABANDON MISSION","Q",8,0.39,0.24)
			if not gLeavePending and F_InputPressed("Q",8) then
				gLeavePending = true
				SendNetworkEvent("campus_missions:Leave")
			end
		elseif not gJoinPending then
			local currentArea = AreaGetVisible()
			local x,y,z = PlayerGetPosXYZ()
			for index,mission in ipairs(MISSIONS) do
				local position = gMissionPositions[index]
				if position and currentArea == mission.area then
					local dx,dy,dz = x-position[1],y-position[2],z-position[3]
					if dx*dx+dy*dy <= START_DISTANCE*START_DISTANCE and math.abs(dz) <= START_HEIGHT then
						F_DrawText(string.upper(mission.title).."  |  "..mission.giver,0.08,1.0)
						F_DrawInputPrompt("START MISSION","E",9,0.39,0.12)
						if F_InputPressed("E",9) and not PedIsInAnyVehicle(gPlayer) then
							gJoinPending = true
							SendNetworkEvent("campus_missions:Start",mission.id)
						end
						break
					end
				end
			end
		elseif gJoinPending then
			F_DrawText("STARTING CAMPUS MISSION...",0.08,0.9)
		end

		local now = GetAccurateTimer()
		if gNotice and now-gNoticeStarted < 5000 then
			F_DrawText(gNotice,0.26,0.85)
		elseif gNotice then
			gNotice = nil
		end
		Wait(0)
	end
end
