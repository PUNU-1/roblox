-- Фургоны команд хаба (этап 9, S2): цвет подсветки фургона, табличка «VAN N / 2/4 / сложность / отсчёт»,
-- и мигалки двух полицейских машин на площади (учитывая SettingLowGraphics).
-- Этап 11, U3: места и «кто может войти» задаёт создатель в окне VAN (VanWindow.client), на табличке — FRIENDS ONLY
-- или ONLY ME, сложность и NEW GAME / CONTINUE.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))
local Difficulty = require(Shared:WaitForChild("Difficulty"))
local Theme = require(script.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local PadAttr = GameState.PadAttr
local PadState = GameState.PadState
local PlayerAttr = GameState.PlayerAttr
local Colors = Theme.Colors
local Settings = Config.Hub

local localPlayer = Players.LocalPlayer
local map = Workspace:WaitForChild(MapSchema.Root)
local folder = map:WaitForChild(MapSchema.TeamPads)

type PadView = {
	model: Model,
	padGlow: BasePart?,
	lightbar: BasePart?,
	glow: PointLight?,
	color: Color3?,
	title: TextLabel,
	friends: Frame,
	friendsText: TextLabel,
	team: TextLabel,
	names: TextLabel,
	status: TextLabel,
}

local views: { PadView } = {}

local function buildView(model: Model, index: number): PadView
	local roofInst = model:WaitForChild("Roof", 10)
	local adornee: Instance = if roofInst and roofInst:IsA("BasePart") then roofInst else model
	local padGlowInst = model:FindFirstChild("PadGlow")
	local padGlow = if padGlowInst and padGlowInst:IsA("BasePart") then padGlowInst else nil
	local lightbarInst = model:FindFirstChild("Lightbar")
	local lightbar = if lightbarInst and lightbarInst:IsA("BasePart") then lightbarInst else nil
	local glow = if lightbar then lightbar:FindFirstChildOfClass("PointLight") else nil

	if padGlow then
		TweenService:Create(padGlow, TweenInfo.new(Settings.PulseSeconds / 2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
			Transparency = Settings.PulseTransparency,
		}):Play()
	end

	local billboard = Theme.new("BillboardGui", {
		Name = "TeamLabel",
		Adornee = adornee,
		Size = UDim2.fromScale(12, 7.5),
		StudsOffset = Vector3.new(0, Settings.LabelHeight, 0),
		LightInfluence = 0,
		MaxDistance = Settings.LabelMaxDistance,
		Parent = model,
	})
	local panel = Theme.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Colors.Navy,
		BackgroundTransparency = 0.08,
		Parent = billboard,
	})
	Theme.passPanel(panel, Colors.Gold, 10)

	local title = Theme.label({
		Text = ("VAN   /   %02d"):format(index),
		TextColor3 = Colors.Gold,
		Size = UDim2.fromScale(1, 0.2),
		MaxTextSize = 60,
		Parent = panel,
	})
	local friends = Theme.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.21),
		Size = UDim2.fromScale(0.62, 0.1),
		BackgroundColor3 = Settings.FriendsColor,
		Visible = false,
		Parent = panel,
	}, { Theme.corner(10) })
	local friendsText = Theme.label({ Size = UDim2.fromScale(1, 1), Text = "FRIENDS ONLY", MaxTextSize = 28, Parent = friends })
	local team = Theme.label({
		Position = UDim2.fromScale(0, 0.32),
		Size = UDim2.fromScale(1, 0.14),
		MaxTextSize = 44,
		Parent = panel,
	})
	local names = Theme.label({
		Font = Theme.BodyFont,
		TextColor3 = Colors.Marble,
		Position = UDim2.fromScale(0, 0.47),
		Size = UDim2.fromScale(1, 0.38),
		TextYAlignment = Enum.TextYAlignment.Top,
		MaxTextSize = 28,
		Parent = panel,
	})
	local status = Theme.label({
		Position = UDim2.fromScale(0, 0.86),
		Size = UDim2.fromScale(1, 0.14),
		MaxTextSize = 34,
		Parent = panel,
	})
	return {
		model = model,
		padGlow = padGlow,
		lightbar = lightbar,
		glow = glow,
		color = nil,
		title = title,
		friends = friends,
		friendsText = friendsText,
		team = team,
		names = names,
		status = status,
	}
end

local function setColor(view: PadView, color: Color3)
	if view.color == color then
		return
	end
	view.color = color
	if view.padGlow then
		view.padGlow.Color = color
	end
	if view.lightbar then
		view.lightbar.Color = color
	end
	if view.glow then
		view.glow.Color = color
	end
end

local function refresh(view: PadView)
	local model = view.model
	local ids = GameState.padTeam(model)
	local state = model:GetAttribute(PadAttr.State)
	local access = model:GetAttribute(PadAttr.Access)
	local friendsOnly = access == "Friends" or access == "OnlyMe"
	local seats = math.clamp(tonumber(model:GetAttribute(PadAttr.Seats)) or Config.Players.Max, 1, Config.Players.Max)
	local mine = table.find(ids, localPlayer.UserId) ~= nil
	local full = #ids >= seats

	if state==PadState.Creating then
		setColor(view,Colors.Red)
		view.team.Text="SETTING UP"
		view.friends.Visible=false
		view.status.Text="ROOM LOCKED"
		view.status.TextColor3=Colors.Red
		view.names.Text=""
		return
	elseif state == PadState.Launching then
		setColor(view, Settings.LaunchColor)
	elseif state == PadState.Blocked then
		setColor(view, Settings.BlockedColor)
	elseif mine then
		setColor(view, Settings.MineColor)
	elseif full then
		setColor(view, Settings.FullColor)
	elseif friendsOnly and #ids > 0 then
		setColor(view, Settings.FriendsColor)
	else
		setColor(view, Settings.Color)
	end

	view.friends.Visible = friendsOnly and #ids > 0
	view.friendsText.Text = if access == "OnlyMe" then "ONLY ME" else "FRIENDS ONLY"
	if #ids > 0 then
		local gameText = if model:GetAttribute(PadAttr.Mode) == "Continue"
			then ("CONTINUE N%d"):format(tonumber(model:GetAttribute(PadAttr.SaveNight)) or 0)
			else "NEW"
		view.team.Text = ("%d/%d · %s · %s"):format(#ids, seats, Difficulty.title(model:GetAttribute(PadAttr.Difficulty)), gameText)
	else
		view.team.Text = ("CREATE TEAM   •   1–%d"):format(Config.Players.Max)
	end
	local names = {}
	for index, id in ids do
		local player = Players:GetPlayerByUserId(id)
		local name = if player then player.DisplayName else "Guard"
		table.insert(names, if index == 1 then "★ " .. name else name)
	end
	view.names.Text = table.concat(names, "\n")

	local status = view.status
	local message = model:GetAttribute(PadAttr.Message)
	local endsAt = tonumber(model:GetAttribute(PadAttr.EndsAt)) or 0
	local left = math.max(0, endsAt - Workspace:GetServerTimeNow())
	if (state == PadState.Launching or state == PadState.Blocked) and typeof(message) == "string" and message ~= "" then
		status.Text = message
		status.TextColor3 = if state == PadState.Launching then Colors.Gold else Colors.Red
	elseif full and not mine then
		status.Text = "TEAM FULL"
		status.TextColor3 = Colors.Red
	elseif friendsOnly and #ids > 0 and not mine then
		local creator = Players:GetPlayerByUserId(ids[1])
		local name = if creator then creator.DisplayName else "the leader"
		status.Text = if access == "OnlyMe" then ("%s plays alone"):format(name) else ("Friends of %s only"):format(name)
		status.TextColor3 = Settings.FriendsColor:Lerp(Colors.White, 0.35)
	elseif #ids > 0 and endsAt > 0 then
		status.Text = ("Starting in %d"):format(math.ceil(left))
		status.TextColor3 = Colors.Gold
	elseif #ids > 0 then
		status.Text = "Starting..."
		status.TextColor3 = Colors.Gold
	else
		status.Text = "Touch the van to start a team"
		status.TextColor3 = Colors.White
	end
end

for index = 1, Settings.Pads do
	local model = folder:WaitForChild(MapSchema.TeamPadPrefix .. index) :: Model
	table.insert(views, buildView(model, index))
end

-- Smooth departure screen fade while the player's van turns onto the road and accelerates away
local playerGui = localPlayer:WaitForChild("PlayerGui")
local fadeGui = Instance.new("ScreenGui")
fadeGui.Name = "DepartureFade"
fadeGui.IgnoreGuiInset = true
fadeGui.ResetOnSpawn = false
fadeGui.DisplayOrder = 50
fadeGui.Enabled = false
fadeGui.Parent = playerGui

local fadeOverlay = Instance.new("Frame")
fadeOverlay.BackgroundColor3 = Color3.new(0, 0, 0)
fadeOverlay.BackgroundTransparency = 1
fadeOverlay.BorderSizePixel = 0
fadeOverlay.Size = UDim2.fromScale(1, 1)
fadeOverlay.Parent = fadeGui

local fadeLabel = Theme.label({
	Text = "DEPARTING FOR THE MUSEUM...",
	TextColor3 = Colors.Gold,
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.8, 0.1),
	MaxTextSize = 44,
	Parent = fadeOverlay,
})
fadeLabel.TextTransparency = 1

local isDeparting = false
local fadeToken = 0

local function setDeparting(active: boolean)
	if active == isDeparting then
		return
	end
	isDeparting = active
	fadeToken += 1
	local myToken = fadeToken
	if active then
		task.delay(0.9, function()
			if fadeToken ~= myToken or not isDeparting then
				return
			end
			fadeGui.Enabled = true
			TweenService:Create(fadeOverlay, TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { BackgroundTransparency = 0 }):Play()
			TweenService:Create(fadeLabel, TweenInfo.new(0.65, Enum.EasingStyle.Quad), { TextTransparency = 0 }):Play()
		end)
	else
		TweenService:Create(fadeOverlay, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(fadeLabel, TweenInfo.new(0.25), { TextTransparency = 1 }):Play()
		task.delay(0.32, function()
			if fadeToken == myToken and not isDeparting then
				fadeGui.Enabled = false
			end
		end)
	end
end

local function refreshAll()
	local departingNow = false
	for _, view in views do
		refresh(view)
		local ids = GameState.padTeam(view.model)
		if table.find(ids, localPlayer.UserId) ~= nil and view.model:GetAttribute(PadAttr.State) == PadState.Launching then
			departingNow = true
		end
	end
	setDeparting(departingNow)
end

local accumulator = 0
RunService.Heartbeat:Connect(function(dt)
	accumulator += dt
	if accumulator < 0.1 then
		return
	end
	accumulator = 0
	refreshAll()
end)
refreshAll()

localPlayer:GetAttributeChangedSignal(PlayerAttr.Pad):Connect(refreshAll)

---------------------------------------------------------------- мигалки полицейских машин

type Flasher = { part: BasePart, light: PointLight?, isRed: boolean }
local flashers: { Flasher } = {}

local function collectFlashers()
	table.clear(flashers)
	local policeFolder = map:FindFirstChild(MapSchema.PoliceCars)
	if not policeFolder then
		return
	end
	for _, car in policeFolder:GetChildren() do
		for _, spec in { { "FlashRed", true }, { "FlashBlue", false } } do
			local lamp = car:FindFirstChild(spec[1])
			if lamp and lamp:IsA("BasePart") then
				table.insert(flashers, {
					part = lamp,
					light = lamp:FindFirstChildOfClass("PointLight"),
					isRed = spec[2] :: boolean,
				})
			end
		end
	end
end

collectFlashers()
task.spawn(function()
	local flashCfg = Settings.PoliceFlash
	local phase = true
	while true do
		task.wait(flashCfg.Interval)
		if #flashers == 0 then
			collectFlashers()
		end
		local low = localPlayer:GetAttribute(PlayerAttr.SettingLowGraphics) == true
		phase = not phase
		for _, item in flashers do
			local lit = if low then true else (item.isRed == phase)
			item.part.Transparency = if low then 0.25 else (if lit then 0 else 0.55)
			if item.light then
				item.light.Brightness = if low then flashCfg.LowBrightness else (if lit then flashCfg.Brightness else 0)
			end
		end
	end
end)
