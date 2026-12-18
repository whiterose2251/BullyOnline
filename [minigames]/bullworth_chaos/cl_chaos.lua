UseProxyScriptForFunction("main.lua","BlipAddXYZ")
UseProxyScriptForFunction("main.lua","BlipRemove")
UseProxyScriptForFunction("main.lua","BlipSetShortRanged")

local ARENA = {198.76,-23.37,6.19}
local ARENA_AREA = 0
local gBlip = -1
local gInvite
local gInvitePending = false
local gInChaos = false
local gLeavePending = false
local gNotice
local gNoticeStarted
local gPendingTransition
local gScript = GetCurrentScript()

local function F_InputPressed(key,button)
	if IsUsingJoystick(0) then
		return IsButtonBeingPressed(button,0)
	end
	return IsKeyBeingPressed(key,0)
end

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

RegisterNetworkEventHandler("bullworth_chaos:Invite",function(duration)
	gInvitePending = false
	gInvite = {
		started = GetAccurateTimer(),
		duration = duration,
	}
	F_Notice("Bullworth Chaos is starting at the Academy courtyard.")
end)

RegisterNetworkEventHandler("bullworth_chaos:InviteEnded",function(message)
	gInvite = nil
	gInvitePending = false
	if message then
		F_Notice(message)
	end
end)

RegisterNetworkEventHandler("bullworth_chaos:Joined",function(x,y,z,area)
	gInvite = nil
	gInvitePending = false
	gInChaos = true
	gLeavePending = false
	gPendingTransition = {x,y,z,area}
	F_Notice("Bullworth Chaos! Fight until the event ends, or press Q to leave.")
end)

RegisterNetworkEventHandler("bullworth_chaos:Ended",function(x,y,z,area,message)
	gInChaos = false
	gLeavePending = false
	gPendingTransition = {x,y,z,area}
	if message then
		F_Notice(message)
	end
end)

RegisterNetworkEventHandler("bullworth_chaos:Notice",function(message)
	gInvitePending = false
	gLeavePending = false
	F_Notice(message)
end)

RegisterLocalEventHandler("activity:DirectoryJoin",function(id)
	if id ~= "bullworth_chaos" then
		return
	end
	if gInvite and not gInvitePending then
		gInvitePending = true
		SendNetworkEvent("bullworth_chaos:Accept")
	else
		F_Notice("Bullworth Chaos is only joinable during its 6:00 PM invitation.")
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
	gBlip = BlipAddXYZ(ARENA[1],ARENA[2],ARENA[3],33,1)
	if gBlip and gBlip ~= -1 then
		BlipSetShortRanged(gBlip,false)
	end
	RunLocalEvent("activity:AddDirectoryItem",{
		id = "bullworth_chaos",
		title = "Bullworth Chaos",
		description = "Join the opt-in Bullworth Academy brawl when it starts daily at 6:00 PM.",
		area = ARENA_AREA,
		center = ARENA,
		range = 30,
		directory_action = "bullworth_chaos",
	})
	SendNetworkEvent("bullworth_chaos:Ready")

	while true do
		if gPendingTransition then
			local position = gPendingTransition
			gPendingTransition = nil
			F_Transition(position,position[4])
		end

		local now = GetAccurateTimer()
		if gInvite then
			local seconds = math.max(0,math.ceil((gInvite.duration-(now-gInvite.started))/1000))
			F_DrawText("BULLWORTH CHAOS  |  ACADEMY COURTYARD",0.08,1.0)
			if gInvitePending then
				F_DrawText("WAITING FOR THE ORGANIZER...",0.12,0.9)
			else
				F_DrawInputPrompt("JOIN","Y",9,0.32,0.12)
				F_DrawInputPrompt("PASS","N",8,0.51,0.12)
				F_DrawText(seconds.."s",0.18,0.85)
			end
			if not gInvitePending and F_InputPressed("Y",9) then
				gInvitePending = true
				SendNetworkEvent("bullworth_chaos:Accept")
			elseif not gInvitePending and F_InputPressed("N",8) then
				gInvite = nil
				SendNetworkEvent("bullworth_chaos:Decline")
			elseif seconds == 0 then
				gInvite = nil
				gInvitePending = false
			end
		elseif gInChaos then
			F_DrawText("BULLWORTH CHAOS",0.08,1.0)
			F_DrawInputPrompt(gLeavePending and "LEAVING..." or "LEAVE","Q",8,0.42,0.12)
			if not gLeavePending and F_InputPressed("Q",8) then
				gLeavePending = true
				SendNetworkEvent("bullworth_chaos:Leave")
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
