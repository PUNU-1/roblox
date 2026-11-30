-- Ощущение поимки (блок R4, решение 118). Только картинка и звук: кто кого поймал, решает сервер (CatchService).
--  • Свой подкат попал (CatchFx "Hit"): стоп-кадр Catch.HitStopSeconds (воры замирают — NpcAnimator), поле зрения
--    дёргается, тряска. Громила оттолкнул ("Bounce") — подсказка «сначала шокер».
--  • У всех: над сбитым вором BAM! и кружатся звёздочки, пока лежит; вор в наручниках на коленях кричит (пузырь
--    из атрибута Plea), из него вылетают монетки; полиция забирает (атрибут PoliceAt) — сине-красная вспышка и свисток.
--  • У того, кто заковал ("Arrest", value — номер в серии): штамп ARRESTED! и DOUBLE / TRIPLE ARREST!.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UI = script.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local CameraShake = require(script.Parent:WaitForChild("CameraShake"))

local Catch = Config.Catch
local Sounds = Config.Sounds
local ThiefAttr = GameState.ThiefAttr
local Anim = GameState.ThiefAnim
local localPlayer = Players.LocalPlayer

local YELLOW = Color3.fromHex("FFD23F")
local RED = Color3.fromHex("E03A3A")
local BLUE = Color3.fromHex("3A7BFF")
local DARK = Color3.fromHex("1B1B24")
local GOLD = Color3.fromHex("F2C230")

local fxFolder = Instance.new("Folder")
fxFolder.Name = "CatchFx"
fxFolder.Parent = Workspace

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function headOf(model: Model): BasePart?
	local head = model:FindFirstChild("Head") or model:FindFirstChild("HumanoidRootPart")
	return if head and head:IsA("BasePart") then head else nil
end

local function playAt(id: string, at: Vector3, volume: number, speed: number?)
	if id == "" then
		return
	end
	local holder = Instance.new("Part")
	holder.Name = "CatchSound"
	holder.Size = Vector3.new(0.2, 0.2, 0.2)
	holder.Transparency = 1
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.CFrame = CFrame.new(at)
	holder.Parent = fxFolder
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = volume
	sound.PlaybackSpeed = speed or 1
	sound.RollOffMaxDistance = 90
	Theme.bindEffects(sound)
	sound.Parent = holder
	sound:Play()
	Debris:AddItem(holder, 4)
end

local function playLocal(id: string, volume: number)
	if id == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = volume
	Theme.bindEffects(sound)
	sound.Parent = SoundService
	sound:Play()
	Debris:AddItem(sound, 4)
end

-- Комикс-надпись над головой: выпрыгивает, чуть качается и тает.
local function comicText(model: Model, text: string, color: Color3, seconds: number)
	local head = headOf(model)
	if not head then
		return
	end
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "ComicText"
	billboard.Size = UDim2.fromScale(4.5, 2)
	billboard.StudsOffset = Vector3.new(0, 2.2, 0)
	billboard.MaxDistance = 90
	billboard.LightInfluence = 0
	billboard.Adornee = head
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = text
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = color
	label.TextStrokeColor3 = DARK
	label.TextStrokeTransparency = 0
	label.Rotation = -10
	label.Parent = billboard
	local scale = Instance.new("UIScale")
	scale.Scale = 0.2
	scale.Parent = label
	billboard.Parent = fxFolder
	TweenService:Create(scale, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.15 }):Play()
	TweenService:Create(billboard, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = Vector3.new(0, 3.2, 0) }):Play()
	task.delay(seconds * 0.55, function()
		TweenService:Create(label, TweenInfo.new(seconds * 0.45), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	end)
	Debris:AddItem(billboard, seconds + 0.1)
end

---------------------------------------------------------------- свой подкат

local fovOffset = 0
local fovApplied = 0
RunService:BindToRenderStep("CatchFov", Enum.RenderPriority.Camera.Value + 3, function(dt)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	fovOffset = math.max(0, fovOffset - Catch.HitFovKick * dt / Catch.HitFovSeconds)
	if fovOffset ~= fovApplied then
		camera.FieldOfView = math.clamp(camera.FieldOfView - fovApplied + fovOffset, 1, 120)
		fovApplied = fovOffset
	end
end)

-- Подсказка по центру экрана (Громила оттолкнул)
local hintGui = Theme.screenGui("CatchHint", 6)
local hintLabel = Instance.new("TextLabel")
hintLabel.AnchorPoint = Vector2.new(0.5, 0.5)
hintLabel.Position = UDim2.fromScale(0.5, 0.62)
hintLabel.Size = UDim2.fromScale(0.6, 0.06)
hintLabel.BackgroundTransparency = 1
hintLabel.Font = Enum.Font.FredokaOne
hintLabel.TextScaled = true
hintLabel.TextColor3 = Color3.fromHex("FF9A3C")
hintLabel.TextStrokeColor3 = DARK
hintLabel.TextStrokeTransparency = 0
hintLabel.Text = ""
hintLabel.Visible = false
hintLabel.Parent = hintGui
local hintToken = 0

local function showHint(text: string)
	hintToken += 1
	local token = hintToken
	hintLabel.Text = text
	hintLabel.Visible = true
	task.delay(1.6, function()
		if hintToken == token then
			hintLabel.Visible = false
		end
	end)
end

---------------------------------------------------------------- штамп ARRESTED! и серия

local stampGui = Theme.screenGui("ArrestStamp", 7)
local stamp = Instance.new("Frame")
stamp.Name = "Stamp"
stamp.AnchorPoint = Vector2.new(0.5, 0.5)
stamp.Position = UDim2.fromScale(0.5, 0.36)
stamp.Size = UDim2.fromScale(0.34, 0.12)
stamp.BackgroundTransparency = 1
stamp.Rotation = -8
stamp.Visible = false
stamp.Parent = stampGui
local stampAspect = Instance.new("UIAspectRatioConstraint")
stampAspect.AspectRatio = 3.6
stampAspect.Parent = stamp
local stampStroke = Instance.new("UIStroke")
stampStroke.Color = RED
stampStroke.Thickness = 6
stampStroke.Parent = stamp
local stampCorner = Instance.new("UICorner")
stampCorner.CornerRadius = UDim.new(0, 12)
stampCorner.Parent = stamp
local stampLabel = Instance.new("TextLabel")
stampLabel.BackgroundTransparency = 1
stampLabel.Size = UDim2.new(1, -16, 1, -12)
stampLabel.Position = UDim2.fromOffset(8, 6)
stampLabel.Font = Enum.Font.FredokaOne
stampLabel.TextScaled = true
stampLabel.Text = "ARRESTED!"
stampLabel.TextColor3 = RED
stampLabel.Parent = stamp
local stampScale = Instance.new("UIScale")
stampScale.Parent = stamp
local comboLabel = Instance.new("TextLabel")
comboLabel.Name = "Combo"
comboLabel.AnchorPoint = Vector2.new(0.5, 0.5)
comboLabel.Position = UDim2.fromScale(0.5, 0.48)
comboLabel.Size = UDim2.fromScale(0.5, 0.07)
comboLabel.BackgroundTransparency = 1
comboLabel.Font = Enum.Font.FredokaOne
comboLabel.TextScaled = true
comboLabel.TextColor3 = YELLOW
comboLabel.TextStrokeColor3 = DARK
comboLabel.TextStrokeTransparency = 0
comboLabel.Visible = false
comboLabel.Parent = stampGui
local comboScale = Instance.new("UIScale")
comboScale.Parent = comboLabel
local stampToken = 0

local function comboTitle(count: number): string
	local titles = Catch.Combo.Titles
	if count <= #titles then
		return titles[count]
	end
	return ("%d ARRESTS IN A ROW!"):format(count)
end

local function showStamp(count: number)
	stampToken += 1
	local token = stampToken
	stamp.Visible = true
	stampLabel.TextTransparency = 0
	stampStroke.Transparency = 0
	stampScale.Scale = 2.3
	stamp.Rotation = -8 + math.random(-4, 4)
	TweenService:Create(stampScale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	local title = if count >= 2 then comboTitle(count) else ""
	if title ~= "" then
		local multipliers = Catch.Combo.Multipliers
		local multiplier = multipliers[math.min(count, #multipliers)] or 1
		comboLabel.Text = ("%s  x%s"):format(title, tostring(multiplier))
		comboLabel.TextTransparency = 0
		comboLabel.TextStrokeTransparency = 0
		comboLabel.Visible = true
		comboScale.Scale = 0.3
		TweenService:Create(comboScale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		playLocal(Sounds.ComboArrest, Sounds.ComboArrestVolume)
	else
		comboLabel.Visible = false
	end
	local hold = Catch.StampSeconds * 0.6
	task.delay(hold, function()
		if stampToken ~= token then
			return
		end
		local fade = TweenInfo.new(Catch.StampSeconds - hold)
		TweenService:Create(stampLabel, fade, { TextTransparency = 1 }):Play()
		TweenService:Create(stampStroke, fade, { Transparency = 1 }):Play()
		TweenService:Create(comboLabel, fade, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		task.delay(Catch.StampSeconds - hold, function()
			if stampToken == token then
				stamp.Visible = false
				comboLabel.Visible = false
			end
		end)
	end)
end

Remotes.get(Remotes.Names.CatchFx).OnClientEvent:Connect(function(kind, target, value)
	if kind == "Hit" then
		localPlayer:SetAttribute(GameState.PlayerAttr.HitStopUntil, now() + Catch.HitStopSeconds)
		fovOffset = Catch.HitFovKick
		CameraShake.shake(Catch.HitShake, 0.2)
	elseif kind == "Bounce" then
		local isBoss = typeof(target) == "Instance" and target:GetAttribute(GameState.ThiefAttr.Kind) == "Mastermind"
		showHint(if isBoss then "MASTERMIND! PUSH FROM BEHIND OR USE THE TASER" else "TOO STRONG! PUSH FROM BEHIND OR USE THE TASER")
		CameraShake.shake(Catch.HitShake * 0.7, 0.2)
	elseif kind == "Arrest" then
		showStamp(if typeof(value) == "number" then value else 1)
	end
end)

---------------------------------------------------------------- у всех: BAM!, звёздочки, пузырь, монетки, полиция

local function starsOver(model: Model): BillboardGui?
	local head = headOf(model)
	if not head then
		return nil
	end
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "TackleStars"
	billboard.Size = UDim2.fromScale(3, 1)
	billboard.StudsOffset = Vector3.new(0, 1.2, 0)
	billboard.MaxDistance = 70
	billboard.LightInfluence = 0
	billboard.Adornee = head
	local label = Instance.new("TextLabel")
	label.Name = "Stars"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = "★  ★  ★"
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = YELLOW
	label.TextStrokeTransparency = 0
	label.Parent = billboard
	billboard.Parent = fxFolder
	return billboard
end

local function pleaBubble(model: Model, text: string): BillboardGui?
	local head = headOf(model)
	if not head then
		return nil
	end
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "Plea"
	billboard.Size = UDim2.fromScale(5, 1.5)
	billboard.StudsOffset = Vector3.new(0, 2.4, 0)
	billboard.MaxDistance = 60
	billboard.LightInfluence = 0
	billboard.Adornee = head
	local bubble = Instance.new("Frame")
	bubble.Size = UDim2.fromScale(1, 0.8)
	bubble.BackgroundColor3 = Color3.new(1, 1, 1)
	bubble.Parent = billboard
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.4, 0)
	corner.Parent = bubble
	local stroke = Instance.new("UIStroke")
	stroke.Color = DARK
	stroke.Thickness = 2
	stroke.Parent = bubble
	local tail = Instance.new("Frame")
	tail.AnchorPoint = Vector2.new(0.5, 0.5)
	tail.Position = UDim2.fromScale(0.45, 0.82)
	tail.Size = UDim2.fromScale(0.08, 0.26)
	tail.Rotation = 45
	tail.BackgroundColor3 = Color3.new(1, 1, 1)
	tail.BorderSizePixel = 0
	tail.ZIndex = 0
	tail.Parent = billboard
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, -12, 1, -6)
	label.Position = UDim2.fromOffset(6, 3)
	label.Text = text
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = DARK
	label.Parent = bubble
	local scale = Instance.new("UIScale")
	scale.Scale = 0.2
	scale.Parent = bubble
	billboard.Parent = fxFolder
	TweenService:Create(scale, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	return billboard
end

type Coin = { part: BasePart, start: Vector3, velocity: Vector3, spin: number, born: number }
local coins: { Coin } = {}

local function coinBurst(model: Model)
	local head = headOf(model)
	if not head then
		return
	end
	local count = Catch.CoinCount
	if localPlayer:GetAttribute(GameState.PlayerAttr.SettingLowGraphics) == true then
		count = math.max(2, math.floor(count / 2))
	end
	for i = 1, count do
		local part = Instance.new("Part")
		part.Name = "Coin"
		part.Shape = Enum.PartType.Cylinder
		part.Size = Vector3.new(0.12, 0.7, 0.7)
		part.Color = GOLD
		part.Material = Enum.Material.Neon
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.CFrame = CFrame.new(head.Position)
		part.Parent = fxFolder
		local angle = (i / count) * math.pi * 2 + math.random() * 0.6
		local velocity = Vector3.new(math.cos(angle) * 6, 11 + math.random() * 4, math.sin(angle) * 6)
		table.insert(coins, { part = part, start = head.Position, velocity = velocity, spin = 8 + math.random() * 8, born = os.clock() })
	end
end

RunService.Heartbeat:Connect(function()
	local clock = os.clock()
	for index = #coins, 1, -1 do
		local coin = coins[index]
		local t = clock - coin.born
		if t >= Catch.CoinSeconds then
			coin.part:Destroy()
			table.remove(coins, index)
		else
			local position = coin.start + coin.velocity * t + Vector3.new(0, -24, 0) * (t * t / 2)
			coin.part.CFrame = CFrame.new(position) * CFrame.Angles(0, t * coin.spin, math.pi / 2)
			coin.part.Transparency = math.clamp((t / Catch.CoinSeconds - 0.6) / 0.4, 0, 1)
		end
	end
end)

local function policeFlash(model: Model)
	local root = model:FindFirstChild("HumanoidRootPart") or headOf(model)
	if not (root and root:IsA("BasePart")) then
		return
	end
	local at = root.Position
	local flash = Instance.new("Part")
	flash.Name = "PoliceFlash"
	flash.Shape = Enum.PartType.Ball
	flash.Size = Vector3.new(2, 2, 2)
	flash.CFrame = CFrame.new(at)
	flash.Material = Enum.Material.Neon
	flash.Color = RED
	flash.Transparency = 0.25
	flash.Anchored = true
	flash.CanCollide = false
	flash.CanQuery = false
	flash.CanTouch = false
	flash.CastShadow = false
	flash.Parent = fxFolder
	local light = Instance.new("PointLight")
	light.Range = 18
	light.Brightness = 4
	light.Color = RED
	light.Parent = flash
	playAt(Sounds.PoliceWhistle, at, Sounds.PoliceWhistleVolume, Sounds.PoliceWhistleSpeed)
	local seconds = Catch.PoliceFlashSeconds
	TweenService:Create(flash, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(7, 7, 7),
		Transparency = 1,
	}):Play()
	task.spawn(function()
		local started = os.clock()
		while os.clock() - started < seconds and flash.Parent do
			local blue = math.floor((os.clock() - started) / 0.1) % 2 == 1
			flash.Color = if blue then BLUE else RED
			light.Color = flash.Color
			task.wait()
		end
		flash:Destroy()
	end)
end

type Watch = { conns: { RBXScriptConnection }, stars: BillboardGui?, plea: BillboardGui?, lastAnim: any, police: boolean }
local watches: { [Model]: Watch } = {}

local function clearStars(watch: Watch)
	if watch.stars then
		watch.stars:Destroy()
		watch.stars = nil
	end
end

local function unwatch(model: Model)
	local watch = watches[model]
	if not watch then
		return
	end
	for _, conn in watch.conns do
		conn:Disconnect()
	end
	clearStars(watch)
	if watch.plea then
		watch.plea:Destroy()
	end
	watches[model] = nil
end

local function watchThief(model: Instance)
	if not model:IsA("Model") or watches[model] or model:GetAttribute(ThiefAttr.FakeAlarm) == true then
		return
	end
	local watch: Watch = { conns = {}, stars = nil, plea = nil, lastAnim = model:GetAttribute(GameState.NpcAttr.AnimState), police = false }
	watches[model] = watch
	local function fresh(): boolean
		-- Состояние только что началось (не старое, увиденное при входе в игру)
		local at = model:GetAttribute(GameState.NpcAttr.AnimStateAt)
		return typeof(at) == "number" and now() - at < 1
	end
	local function onAnim()
		local anim = model:GetAttribute(GameState.NpcAttr.AnimState)
		if anim == watch.lastAnim then
			return
		end
		watch.lastAnim = anim
		if anim == Anim.Tackled then
			if fresh() then
				comicText(model, "BAM!", YELLOW, Catch.BamSeconds)
			end
			clearStars(watch)
			watch.stars = starsOver(model)
		else
			clearStars(watch)
		end
		if anim == Anim.Arrest and fresh() then
			coinBurst(model)
		end
	end
	local function onPlea()
		local text = model:GetAttribute(ThiefAttr.Plea)
		if typeof(text) == "string" and not watch.plea then
			watch.plea = pleaBubble(model, text)
		end
	end
	local function onPolice()
		local at = model:GetAttribute(ThiefAttr.PoliceAt)
		if typeof(at) == "number" and not watch.police and now() - at < 1 then
			watch.police = true
			policeFlash(model)
		end
	end
	table.insert(watch.conns, model:GetAttributeChangedSignal(GameState.NpcAttr.AnimState):Connect(onAnim))
	table.insert(watch.conns, model:GetAttributeChangedSignal(ThiefAttr.Plea):Connect(onPlea))
	table.insert(watch.conns, model:GetAttributeChangedSignal(ThiefAttr.PoliceAt):Connect(onPolice))
	if watch.lastAnim == Anim.Tackled then
		watch.stars = starsOver(model)
	end
	onPlea()
end

local thieves = Workspace:WaitForChild(MapSchema.Thieves)
thieves.ChildAdded:Connect(watchThief)
thieves.ChildRemoved:Connect(function(child)
	if child:IsA("Model") then
		unwatch(child)
	end
end)
for _, child in thieves:GetChildren() do
	watchThief(child)
end

-- Звёздочки над сбитым вором кружатся
RunService.RenderStepped:Connect(function(dt)
	for _, watch in watches do
		local stars = watch.stars
		local label = stars and stars:FindFirstChild("Stars")
		if label and label:IsA("TextLabel") then
			label.Rotation = (label.Rotation + dt * 240) % 360
		end
	end
end)
