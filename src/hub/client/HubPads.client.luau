-- Фургоны команд хаба (этап 9, S2): цвет подсветки фургона, табличка «VAN N / 2/4 / сложность / отсчёт»,
-- и мигалки двух полицейских машин на площади (учитывая SettingLowGraphics).
-- Этап 11, U3: места и «кто может войти» задаёт создатель в окне VAN (VanWindow.client), на табличке — FRIENDS ONLY
-- или ONLY ME, сложность и NEW GAME / CONTINUE.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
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

-- Client-only van departure: only passengers inside the launching van see it pull forward and stop,
-- followed by a smooth fade to black with a bold "TELEPORTING TO THE MUSEUM" loading screen.
local playerGui = localPlayer:WaitForChild("PlayerGui")
local teleportGui = Instance.new("ScreenGui")
teleportGui.Name = "MuseumTeleportScreen"
teleportGui.IgnoreGuiInset = true
teleportGui.ResetOnSpawn = false
teleportGui.DisplayOrder = 100
teleportGui.Enabled = false
teleportGui.Parent = playerGui

local backdrop = Instance.new("Frame")
backdrop.Name = "Backdrop"
backdrop.Size = UDim2.fromScale(1, 1)
backdrop.BackgroundColor3 = Color3.fromRGB(7, 10, 20)
backdrop.BackgroundTransparency = 1
backdrop.BorderSizePixel = 0
backdrop.Parent = teleportGui

local backdropGrad = Instance.new("UIGradient")
backdropGrad.Rotation = 90
backdropGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(14, 21, 42)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(7, 10, 20)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(4, 6, 12)),
})
backdropGrad.Parent = backdrop

local topRule = Instance.new("Frame")
topRule.Name = "TopAccent"
topRule.AnchorPoint = Vector2.new(0.5, 0)
topRule.Position = UDim2.fromScale(0.5, 0.31)
topRule.Size = UDim2.fromScale(0.36, 0)
topRule.SizeConstraint = Enum.SizeConstraint.RelativeXX
topRule.BackgroundColor3 = Color3.fromRGB(235, 186, 72)
topRule.BackgroundTransparency = 1
topRule.BorderSizePixel = 0
topRule.Parent = backdrop

local bottomRule = Instance.new("Frame")
bottomRule.Name = "BottomAccent"
bottomRule.AnchorPoint = Vector2.new(0.5, 0)
bottomRule.Position = UDim2.fromScale(0.5, 0.64)
bottomRule.Size = UDim2.fromScale(0.46, 0)
bottomRule.SizeConstraint = Enum.SizeConstraint.RelativeXX
bottomRule.BackgroundColor3 = Color3.fromRGB(235, 186, 72)
bottomRule.BackgroundTransparency = 1
bottomRule.BorderSizePixel = 0
bottomRule.Parent = backdrop

local kicker = Instance.new("TextLabel")
kicker.Name = "Kicker"
kicker.AnchorPoint = Vector2.new(0.5, 0.5)
kicker.Position = UDim2.fromScale(0.5, 0.37)
kicker.Size = UDim2.fromScale(0.75, 0.05)
kicker.BackgroundTransparency = 1
kicker.Font = Theme.BodyFont
kicker.Text = "NIGHT GUARD: MUSEUM"
kicker.TextScaled = true
kicker.TextColor3 = Color3.fromRGB(235, 186, 72)
kicker.TextTransparency = 1
kicker.Parent = backdrop
Theme.new("UITextSizeConstraint", { MinTextSize = 14, MaxTextSize = 22, Parent = kicker })

local titleHolder = Instance.new("Frame")
titleHolder.Name = "TitleHolder"
titleHolder.AnchorPoint = Vector2.new(0.5, 0.5)
titleHolder.Position = UDim2.fromScale(0.5, 0.49)
titleHolder.Size = UDim2.fromScale(0.88, 0.16)
titleHolder.BackgroundTransparency = 1
titleHolder.Parent = backdrop
local titleScale = Theme.new("UIScale", { Scale = 0.88, Parent = titleHolder })

local titleShadow = Instance.new("TextLabel")
titleShadow.Name = "Shadow"
titleShadow.AnchorPoint = Vector2.new(0.5, 0.5)
titleShadow.Position = UDim2.new(0.5, 0, 0.5, 5)
titleShadow.Size = UDim2.fromScale(1, 1)
titleShadow.BackgroundTransparency = 1
titleShadow.Font = Theme.Font
titleShadow.Text = "TELEPORTING TO THE MUSEUM"
titleShadow.TextScaled = true
titleShadow.TextColor3 = Color3.fromRGB(0, 0, 0)
titleShadow.TextTransparency = 1
titleShadow.ZIndex = 2
titleShadow.Parent = titleHolder
Theme.new("UITextSizeConstraint", { MinTextSize = 24, MaxTextSize = 68, Parent = titleShadow })

local mainTitle = Instance.new("TextLabel")
mainTitle.Name = "MainTitle"
mainTitle.AnchorPoint = Vector2.new(0.5, 0.5)
mainTitle.Position = UDim2.fromScale(0.5, 0.5)
mainTitle.Size = UDim2.fromScale(1, 1)
mainTitle.BackgroundTransparency = 1
mainTitle.Font = Theme.Font
mainTitle.Text = "TELEPORTING TO THE MUSEUM"
mainTitle.TextScaled = true
mainTitle.TextColor3 = Color3.new(1, 1, 1)
mainTitle.TextTransparency = 1
mainTitle.ZIndex = 3
mainTitle.Parent = titleHolder
Theme.new("UITextSizeConstraint", { MinTextSize = 24, MaxTextSize = 68, Parent = mainTitle })

local titleGrad = Instance.new("UIGradient")
titleGrad.Rotation = 90
titleGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 252, 232)),
	ColorSequenceKeypoint.new(0.55, Color3.fromRGB(255, 224, 130)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(224, 152, 42)),
})
titleGrad.Parent = mainTitle

local titleStroke = Instance.new("UIStroke")
titleStroke.Color = Color3.fromRGB(14, 18, 34)
titleStroke.Thickness = 4
titleStroke.Transparency = 1
titleStroke.Parent = mainTitle

local subStatus = Instance.new("TextLabel")
subStatus.Name = "SubStatus"
subStatus.AnchorPoint = Vector2.new(0.5, 0.5)
subStatus.Position = UDim2.fromScale(0.5, 0.59)
subStatus.Size = UDim2.fromScale(0.7, 0.045)
subStatus.BackgroundTransparency = 1
subStatus.Font = Theme.BodyFont
subStatus.Text = "Preparing your shift..."
subStatus.TextScaled = true
subStatus.TextColor3 = Color3.fromRGB(185, 200, 228)
subStatus.TextTransparency = 1
subStatus.Parent = backdrop
Theme.new("UITextSizeConstraint", { MinTextSize = 13, MaxTextSize = 20, Parent = subStatus })

local isDeparting = false
local departToken = 0
local activeModel: Model? = nil
local savedPivot: CFrame? = nil
local savedPadGlowCF: CFrame? = nil
local hiddenBarrierParts: { { part: BasePart, collide: boolean } } = {}
local hiddenBillboard: BillboardGui? = nil
local wheelEntries: { { part: BasePart, localCF: CFrame, baseCF: CFrame } } = {}
local driveConn: RBXScriptConnection? = nil

local function smoothstep(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function restoreLocalVan()
	if driveConn then
		driveConn:Disconnect()
		driveConn = nil
	end
	if activeModel and activeModel.Parent then
		if savedPivot then
			activeModel:PivotTo(savedPivot)
		end
		local padGlow = activeModel:FindFirstChild("PadGlow")
		if padGlow and padGlow:IsA("BasePart") and savedPadGlowCF then
			padGlow.CFrame = savedPadGlowCF
		end
		for _, entry in wheelEntries do
			if entry.part.Parent then
				entry.part.CFrame = entry.baseCF
			end
		end
	end
	for _, item in hiddenBarrierParts do
		if item.part.Parent then
			item.part.LocalTransparencyModifier = 0
			item.part.CanCollide = item.collide
		end
	end
	if hiddenBillboard and hiddenBillboard.Parent then
		hiddenBillboard.Enabled = true
	end
	activeModel = nil
	savedPivot = nil
	savedPadGlowCF = nil
	table.clear(hiddenBarrierParts)
	table.clear(wheelEntries)
	hiddenBillboard = nil
end

local function startLocalVanDrive(model: Model, token: number)
	restoreLocalVan()
	activeModel = model
	savedPivot = model:GetPivot()

	local padGlow = model:FindFirstChild("PadGlow")
	if padGlow and padGlow:IsA("BasePart") then
		savedPadGlowCF = padGlow.CFrame
	end

	local barrierFolder = model:FindFirstChild("Barrier")
	if barrierFolder then
		for _, child in barrierFolder:GetDescendants() do
			if child:IsA("BasePart") then
				table.insert(hiddenBarrierParts, { part = child, collide = child.CanCollide })
				child.LocalTransparencyModifier = 1
				child.CanCollide = false
			end
		end
	end

	local labelGui = model:FindFirstChild("TeamLabel")
	if labelGui and labelGui:IsA("BillboardGui") then
		hiddenBillboard = labelGui
		labelGui.Enabled = false
	end

	local startPivot = savedPivot :: CFrame
	for _, child in model:GetDescendants() do
		if child:IsA("BasePart") and string.find(child.Name, "Wheel", 1, true) ~= nil then
			table.insert(wheelEntries, {
				part = child,
				localCF = startPivot:ToObjectSpace(child.CFrame),
				baseCF = child.CFrame,
			})
		end
	end

	local driveDist = Settings.Van.DriveDistance
	local driveSec = Settings.Van.DriveSeconds
	local wheelRadius = 1.2
	local startedAt = os.clock()

	driveConn = RunService.RenderStepped:Connect(function()
		if not isDeparting or departToken ~= token or not model.Parent then
			restoreLocalVan()
			return
		end
		local t = os.clock() - startedAt
		local progress = math.clamp(t / driveSec, 0, 1)
		local eased = smoothstep(progress)
		local dist = driveDist * eased
		local rumble = if progress < 1 then math.sin(t * 26) * 0.02 * (1 - progress * 0.6) else 0
		local vanCF = startPivot * CFrame.new(0, rumble, -dist)
		model:PivotTo(vanCF)

		-- Keep parking slot glow fixed on the plaza floor while the van pulls forward
		if padGlow and padGlow:IsA("BasePart") and savedPadGlowCF then
			padGlow.CFrame = savedPadGlowCF
		end

		-- Spin wheels proportionally to forward distance (cylinder axis is local X)
		local spinAngle = dist / wheelRadius
		for _, entry in wheelEntries do
			if entry.part.Parent then
				entry.part.CFrame = vanCF * entry.localCF * CFrame.Angles(-spinAngle, 0, 0)
			end
		end

		if progress >= 1 and driveConn then
			driveConn:Disconnect()
			driveConn = nil
		end
	end)
end

local function setDeparting(active: boolean, vanModel: Model?)
	if active == isDeparting then
		return
	end
	isDeparting = active
	departToken += 1
	local myToken = departToken

	if active and vanModel then
		-- Wait briefly for server doors to finish closing, then pull forward locally
		task.delay(Settings.Van.DoorSeconds * 0.7, function()
			if departToken ~= myToken or not isDeparting then
				return
			end
			startLocalVanDrive(vanModel, myToken)
		end)

		local fadeDelay = Settings.Van.DoorSeconds * 0.7 + Settings.Van.FadeStartSeconds
		task.delay(fadeDelay, function()
			if departToken ~= myToken or not isDeparting then
				return
			end
			teleportGui.Enabled = true
			topRule.Size = UDim2.new(0, 0, 0, 3)
			bottomRule.Size = UDim2.new(0, 0, 0, 3)
			titleScale.Scale = 0.86

			TweenService:Create(backdrop, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0 }):Play()
			TweenService:Create(topRule, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0.15, Size = UDim2.new(0.36, 0, 0, 3) }):Play()
			TweenService:Create(bottomRule, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 0.15, Size = UDim2.new(0.46, 0, 0, 3) }):Play()
			TweenService:Create(kicker, TweenInfo.new(0.4, Enum.EasingStyle.Quad), { TextTransparency = 0 }):Play()
			TweenService:Create(mainTitle, TweenInfo.new(0.42, Enum.EasingStyle.Quad), { TextTransparency = 0 }):Play()
			TweenService:Create(titleShadow, TweenInfo.new(0.42, Enum.EasingStyle.Quad), { TextTransparency = 0.35 }):Play()
			TweenService:Create(titleStroke, TweenInfo.new(0.42, Enum.EasingStyle.Quad), { Transparency = 0 }):Play()
			TweenService:Create(titleScale, TweenInfo.new(0.48, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
			TweenService:Create(subStatus, TweenInfo.new(0.45, Enum.EasingStyle.Quad), { TextTransparency = 0 }):Play()

			-- Register a fully visible clone with TeleportService so Roblox keeps this screen across place transition
			task.delay(0.46, function()
				if departToken ~= myToken or not isDeparting then
					return
				end
				local handoff = teleportGui:Clone()
				handoff.Enabled = true
				local handoffBackdrop = handoff:FindFirstChild("Backdrop")
				if handoffBackdrop and handoffBackdrop:IsA("Frame") then
					handoffBackdrop.BackgroundTransparency = 0
					for _, desc in handoffBackdrop:GetDescendants() do
						if desc:IsA("TextLabel") then
							desc.TextTransparency = if desc.Name == "Shadow" then 0.35 else 0
						elseif desc:IsA("UIStroke") then
							desc.Transparency = 0
						elseif desc:IsA("Frame") then
							desc.BackgroundTransparency = 0.15
						end
					end
				end
				pcall(function()
					(TeleportService :: any):SetTeleportGui(handoff)
				end)
			end)

			task.spawn(function()
				local dots = { "Preparing your shift.", "Preparing your shift..", "Preparing your shift..." }
				local idx = 1
				while isDeparting and departToken == myToken do
					subStatus.Text = dots[idx]
					idx = (idx % #dots) + 1
					task.wait(0.4)
				end
			end)
		end)
	else
		restoreLocalVan()
		TweenService:Create(backdrop, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(topRule, TweenInfo.new(0.25), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(bottomRule, TweenInfo.new(0.25), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(kicker, TweenInfo.new(0.25), { TextTransparency = 1 }):Play()
		TweenService:Create(mainTitle, TweenInfo.new(0.25), { TextTransparency = 1 }):Play()
		TweenService:Create(titleShadow, TweenInfo.new(0.25), { TextTransparency = 1 }):Play()
		TweenService:Create(titleStroke, TweenInfo.new(0.25), { Transparency = 1 }):Play()
		TweenService:Create(subStatus, TweenInfo.new(0.25), { TextTransparency = 1 }):Play()
		task.delay(0.32, function()
			if departToken == myToken and not isDeparting then
				teleportGui.Enabled = false
			end
		end)
	end
end

local function refreshAll()
	local departingVan: Model? = nil
	for _, view in views do
		refresh(view)
		local ids = GameState.padTeam(view.model)
		if table.find(ids, localPlayer.UserId) ~= nil and view.model:GetAttribute(PadAttr.State) == PadState.Launching then
			departingVan = view.model
		end
	end
	setDeparting(departingVan ~= nil, departingVan)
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
