UseProxyScriptForFunction("main.lua","BlipAddXYZ")
UseProxyScriptForFunction("main.lua","BlipRemove")
UseProxyScriptForFunction("main.lua","BlipSetShortRanged")

local START = {-73.84,-398.07,5.06}
local START_AREA = 0
local START_DISTANCE = 14
local gBlip = -1
local gInRun = false
local gAtEntry = false
local gQuitPending = false
local gStartPending = false
local gEntryPending = false
local gPendingTransition
local gPendingTransitionAction
local gWave = 1
local gWaveCount = 3
local gEnemies = 0
local gNotice
local gNoticeStarted
local gScript = GetCurrentScript()

local function F_DrawText(text,y,scale)
	SetTextFont("Georgia")
	SetTextBold()
	SetTextColor(235,235,235,255)
	SetTextOutline(0,0,0,255)
	SetTextAlign("C","T")
	SetTextScale(scale or 1.1)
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

local function F_Notice(message)
	gNotice = message
	gNoticeStarted = GetAccurateTimer()
end

RegisterNetworkEventHandler("happy_volts:EntryStarted",function(x,y,z,area)
	gInRun = false
	gAtEntry = true
	gQuitPending = false
	gStartPending = false
	gEntryPending = false
	gPendingTransitionAction = nil
	gPendingTransition = {x,y,z,area}
	F_Notice("The asylum gate is blocked. Climb through the tree to break in.")
end)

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

RegisterNetworkEventHandler("happy_volts:Started",function(wave,waveCount,enemies)
	gInRun = true
	gAtEntry = false
	gQuitPending = false
	gStartPending = false
	gEntryPending = false
	gWave = wave
	gWaveCount = waveCount
	gEnemies = enemies
	F_Notice("Fight your way through the asylum.")
end)

RegisterNetworkEventHandler("happy_volts:EnterInterior",function(x,y,z,area)
	gAtEntry = false
	gEntryPending = true
	gPendingTransition = {x,y,z,area}
	gPendingTransitionAction = "entered"
	F_Notice("Climbing through the tree...")
end)

RegisterNetworkEventHandler("happy_volts:Progress",function(wave,waveCount,enemies)
	gWave = wave
	gWaveCount = waveCount
	gEnemies = enemies
end)

RegisterNetworkEventHandler("happy_volts:Ended",function(success,reward,x,y,z,area,message)
	gInRun = false
	gAtEntry = false
	gQuitPending = false
	gStartPending = false
	gEntryPending = false
	gPendingTransitionAction = nil
	gPendingTransition = {x,y,z,area}
	if success then
		F_Notice(string.format("%s  +$%.2f",message or "Asylum cleared.",reward/100))
	else
		F_Notice(message or "The asylum challenge has failed.")
	end
end)

RegisterNetworkEventHandler("happy_volts:Notice",function(message)
	if gAtEntry then
		gEntryPending = false
	elseif not gInRun then
		gStartPending = false
	end
	F_Notice(message)
end)

RegisterLocalEventHandler("activity:DirectoryJoin",function(id)
	if id == "happy_volts" then
		F_Notice("Walk to the yellow star at the Happy Volts gate to start the break-in.")
	end
end)

RegisterLocalEventHandler("ScriptDestroyed",function(script)
	if script == gScript and gBlip and gBlip ~= -1 then
		BlipRemove(gBlip)
	end
end)

function main()
	while not SystemIsReady() do
		Wait(0)
	end
	gBlip = BlipAddXYZ(START[1],START[2],START[3],25,1)
	if gBlip and gBlip ~= -1 then
		BlipSetShortRanged(gBlip,false)
	end
	RunLocalEvent("activity:AddDirectoryItem",{
		id = "happy_volts",
		title = "Happy Volts Asylum",
		description = "Walk to the outdoor gate star, then break into the asylum and clear three indoor waves for $50.",
		area = START_AREA,
		center = START,
		range = 30,
	})

	while true do
		if gPendingTransition then
			local position = gPendingTransition
			gPendingTransition = nil
			F_Transition(position,position[4])
			if gPendingTransitionAction == "entered" then
				gPendingTransitionAction = nil
				gEntryPending = false
				SendNetworkEvent("happy_volts:Entered")
			end
		end

		local now = GetAccurateTimer()
		if gInRun then
			F_DrawText("HAPPY VOLTS ASYLUM  |  WAVE "..gWave.."/"..gWaveCount.."  |  ENEMIES: "..gEnemies,0.08,1.0)
			F_DrawInputPrompt(gQuitPending and "RETREATING..." or "RETREAT","Q",8,0.43,0.12)
			if not gQuitPending and F_InputPressed("Q",8) then
				gQuitPending = true
				SendNetworkEvent("happy_volts:Quit")
			end
		elseif gAtEntry then
			F_DrawText("HAPPY VOLTS  |  BREAK INTO THE ASYLUM",0.08,1.0)
			F_DrawInputPrompt(gEntryPending and "CLIMBING..." or "CLIMB THROUGH TREE","E",9,0.34,0.12)
			F_DrawInputPrompt(gQuitPending and "RETREATING..." or "RETREAT","Q",8,0.43,0.16)
			if not gEntryPending and not gQuitPending and F_InputPressed("E",9) then
				gEntryPending = true
				SendNetworkEvent("happy_volts:Climb")
			elseif not gQuitPending and F_InputPressed("Q",8) then
				gQuitPending = true
				SendNetworkEvent("happy_volts:Quit")
			end
		elseif AreaGetVisible() == START_AREA and not AreaIsLoading()
			and not (dsl.activity and dsl.activity.IsPlaying()) then
			local x,y,z = PlayerGetPosXYZ()
			local dx,dy,dz = x-START[1],y-START[2],z-START[3]
			if dx*dx+dy*dy+dz*dz <= START_DISTANCE*START_DISTANCE then
				F_DrawText("HAPPY VOLTS  |  BREAK IN AND CLEAR 3 WAVES FOR $50",0.08,1.0)
				F_DrawInputPrompt(gStartPending and "STARTING..." or "START BREAK-IN","E",9,0.38,0.12)
				if not gStartPending and F_InputPressed("E",9) then
					gStartPending = true
					SendNetworkEvent("happy_volts:Start")
				end
			end
		end

		if gNotice and now-gNoticeStarted < 5000 then
			F_DrawText(gNotice,0.16,0.9)
		elseif gNotice then
			gNotice = nil
		end
		Wait(0)
	end
end
