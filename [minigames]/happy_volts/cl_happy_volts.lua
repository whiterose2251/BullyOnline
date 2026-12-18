UseProxyScriptForFunction("main.lua","BlipAddXYZ")
UseProxyScriptForFunction("main.lua","BlipRemove")
UseProxyScriptForFunction("main.lua","BlipSetShortRanged")

local EXIT = {-73.84,-398.07,5.06}
local EXIT_AREA = 0
local EXIT_DISTANCE = 7
local gBlip = -1
local gInRun = false
local gQuitPending = false
local gPendingTransition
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

RegisterNetworkEventHandler("happy_volts:Started",function(x,y,z,area,wave,waveCount,enemies)
	gInRun = true
	gQuitPending = false
	gWave = wave
	gWaveCount = waveCount
	gEnemies = enemies
	gPendingTransition = {x,y,z,area}
	F_Notice("Fight your way through the asylum.")
end)

RegisterNetworkEventHandler("happy_volts:Progress",function(wave,waveCount,enemies)
	gWave = wave
	gWaveCount = waveCount
	gEnemies = enemies
end)

RegisterNetworkEventHandler("happy_volts:Ended",function(success,reward,x,y,z,area,message)
	gInRun = false
	gQuitPending = false
	gPendingTransition = {x,y,z,area}
	if success then
		F_Notice(string.format("%s  +$%.2f",message or "Asylum cleared.",reward/100))
	else
		F_Notice(message or "The asylum challenge has failed.")
	end
end)

RegisterNetworkEventHandler("happy_volts:Notice",function(message)
	F_Notice(message)
end)

RegisterLocalEventHandler("activity:DirectoryJoin",function(id)
	if id == "happy_volts" then
		SendNetworkEvent("happy_volts:Start")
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
	gBlip = BlipAddXYZ(EXIT[1],EXIT[2],EXIT[3],25,1)
	if gBlip and gBlip ~= -1 then
		BlipSetShortRanged(gBlip,false)
	end
	RunLocalEvent("activity:AddDirectoryItem",{
		id = "happy_volts",
		title = "Happy Volts Asylum",
		description = "Join the solo asylum mission. Clear three waves to earn $50.",
		area = EXIT_AREA,
		center = EXIT,
		range = 30,
		directory_action = "happy_volts",
	})

	while true do
		if gPendingTransition then
			local position = gPendingTransition
			gPendingTransition = nil
			F_Transition(position,position[4])
		end

		local now = GetAccurateTimer()
		if gInRun then
			F_DrawText("HAPPY VOLTS ASYLUM  |  WAVE "..gWave.."/"..gWaveCount.."  |  ENEMIES: "..gEnemies,0.08,1.0)
			F_DrawInputPrompt(gQuitPending and "RETREATING..." or "RETREAT","Q",8,0.43,0.12)
			if not gQuitPending and F_InputPressed("Q",8) then
				gQuitPending = true
				SendNetworkEvent("happy_volts:Quit")
			end
		elseif AreaGetVisible() == EXIT_AREA and not AreaIsLoading()
			and not (dsl.activity and dsl.activity.IsPlaying()) then
			local x,y,z = PlayerGetPosXYZ()
			local dx,dy,dz = x-EXIT[1],y-EXIT[2],z-EXIT[3]
			if dx*dx+dy*dy+dz*dz <= EXIT_DISTANCE*EXIT_DISTANCE then
				F_DrawText("HAPPY VOLTS ASYLUM  |  CLEAR 3 WAVES FOR $50",0.08,1.0)
				F_DrawInputPrompt("ENTER","E",9,0.44,0.12)
				if F_InputPressed("E",9) then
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
