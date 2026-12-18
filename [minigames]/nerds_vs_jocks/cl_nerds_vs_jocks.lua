UseProxyScriptForFunction("main.lua","BlipAddXYZ")
UseProxyScriptForFunction("main.lua","BlipRemove")
UseProxyScriptForFunction("main.lua","BlipSetShortRanged")

local ARENA = {287.01,195.58,4.58}
local ARENA_AREA = 0
local gBlip = -1
local gInMatch = false
local gJoinPending = false
local gLeavePending = false
local gTeam
local gLobbyInfo
local gEnemyBlips = {}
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
	SetTextScale(scale or 1.0)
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
	CameraFade(250,0)
	Wait(300)
	PlayerSetPosXYZArea(position[1],position[2],position[3],area)
	while AreaIsLoading() do
		Wait(0)
	end
	Wait(100)
	CameraFade(250,1)
end

local function F_ClearEnemyBlips()
	for _,ped in pairs(gEnemyBlips) do
		if PedIsValid(ped) then
			BlipRemoveFromChar(ped)
		end
	end
	gEnemyBlips = {}
end

local function F_Join()
	if not gJoinPending and not gInMatch then
		gJoinPending = true
		SendNetworkEvent("nerds_vs_jocks:Join")
	end
end

RegisterNetworkEventHandler("nerds_vs_jocks:Notice",function(message)
	gJoinPending = false
	gLeavePending = false
	F_Notice(message)
end)

RegisterNetworkEventHandler("nerds_vs_jocks:Lobby",function(team,nerds,jocks,seconds)
	gJoinPending = false
	gInMatch = true
	gTeam = team
	gLobbyInfo = {nerds = nerds,jocks = jocks,seconds = seconds}
end)

RegisterNetworkEventHandler("nerds_vs_jocks:Prepare",function()
	RunLocalEvent("models:SetFactionOverride",false)
end)

RegisterNetworkEventHandler("nerds_vs_jocks:Started",function(team,x,y,z,area)
	gLobbyInfo = nil
	gTeam = team
	gLeavePending = false
	gPendingTransition = {x,y,z,area}
	F_Notice("You are on the "..team.." team. Eliminate the other team!")
end)

RegisterNetworkEventHandler("nerds_vs_jocks:OpponentAdded",function(id,sped)
	local ped = PedFromSyncPed(sped)
	if PedIsValid(ped) and ped ~= gPlayer then
		local previous = gEnemyBlips[id]
		if previous and PedIsValid(previous) then
			BlipRemoveFromChar(previous)
		end
		AddBlipForChar(ped,0,1,1)
		gEnemyBlips[id] = ped
	end
end)

RegisterNetworkEventHandler("nerds_vs_jocks:PlayerRemoved",function(id)
	local ped = gEnemyBlips[id]
	if ped and PedIsValid(ped) then
		BlipRemoveFromChar(ped)
	end
	gEnemyBlips[id] = nil
end)

RegisterNetworkEventHandler("nerds_vs_jocks:Ended",function(x,y,z,area,message)
	gInMatch = false
	gJoinPending = false
	gLeavePending = false
	gLobbyInfo = nil
	gTeam = nil
	F_ClearEnemyBlips()
	RunLocalEvent("models:SetFactionOverride",true)
	gPendingTransition = {x,y,z,area}
	if message then
		F_Notice(message)
	end
end)

RegisterLocalEventHandler("activity:DirectoryJoin",function(id)
	if id == "nerds_vs_jocks" then
		F_Join()
	end
end)

RegisterLocalEventHandler("ScriptDestroyed",function(script)
	if script == gScript then
		F_ClearEnemyBlips()
		if gBlip and gBlip ~= -1 then
			BlipRemove(gBlip)
		end
		if gInMatch then
			RunLocalEvent("models:SetFactionOverride",true)
			SendNetworkEvent("nerds_vs_jocks:Leave")
		end
	end
end)

function main()
	while not SystemIsReady() do
		Wait(0)
	end
	gBlip = BlipAddXYZ(ARENA[1],ARENA[2],ARENA[3],25,1)
	if gBlip and gBlip ~= -1 then
		BlipSetShortRanged(gBlip,false)
	end
	RunLocalEvent("activity:AddDirectoryItem",{
		id = "nerds_vs_jocks",
		title = "Nerds vs Jocks",
		description = "Join a one-life team fight. Matches start with at least one player on each team.",
		area = ARENA_AREA,
		center = ARENA,
		range = 30,
		directory_action = "nerds_vs_jocks",
	})
	while true do
		if gPendingTransition then
			local position = gPendingTransition
			gPendingTransition = nil
			F_Transition(position,position[4])
		end

		if gInMatch then
			if gLobbyInfo then
				local seconds = gLobbyInfo.seconds
				F_DrawText("NERDS VS JOCKS  |  "..string.upper(gTeam),0.08,1.0)
				F_DrawText(string.format("NERDS %d  -  %d JOCKS",gLobbyInfo.nerds,gLobbyInfo.jocks),0.12,0.9)
				if seconds then
					F_DrawText("STARTING IN "..seconds,0.16,0.85)
				else
					F_DrawText("WAITING FOR THE OTHER TEAM",0.16,0.85)
				end
			else
				F_DrawText("NERDS VS JOCKS  |  "..string.upper(gTeam or ""),0.08,1.0)
				F_DrawText("ELIMINATE THE OPPOSING TEAM",0.12,0.85)
			end
			F_DrawInputPrompt(gLeavePending and "LEAVING..." or "LEAVE","Q",8,0.42,0.18)
			if not gLeavePending and F_InputPressed("Q",8) then
				gLeavePending = true
				SendNetworkEvent("nerds_vs_jocks:Leave")
			end
		elseif not gJoinPending then
			local x,y,z = PlayerGetPosXYZ()
			local dx,dy,dz = x-ARENA[1],y-ARENA[2],z-ARENA[3]
			if dx*dx+dy*dy+dz*dz <= 100 then
				F_DrawText("NERDS VS JOCKS",0.08,1.0)
				F_DrawInputPrompt("JOIN","Y",9,0.43,0.12)
				if F_InputPressed("Y",9) then
					F_Join()
				end
			end
		elseif gJoinPending then
			F_DrawText("JOINING NERDS VS JOCKS...",0.08,0.9)
		end

		local now = GetAccurateTimer()
		if gNotice and now-gNoticeStarted < 5000 then
			F_DrawText(gNotice,0.22,0.9)
		elseif gNotice then
			gNotice = nil
		end
		Wait(0)
	end
end
