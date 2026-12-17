-- Ощущение поимки (блок R4, решение 118). Только картинка и звук: кто кого поймал, решает сервер (CatchService).
--  • Свой подкат попал (CatchFx "Hit"): стоп-кадр Catch.HitStopSeconds (воры замирают — NpcAnimator), поле зрения
--    дёргается, тряска. Громила оттолкнул ("Bounce") — подсказка «сначала шокер».
--  • У всех: над сбитым вором BAM! и кружатся звёздочки, пока лежит; вор в наручниках на коленях показывает реплику.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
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
local ThiefAttr = GameState.ThiefAttr
local Anim = GameState.ThiefAnim
local localPlayer = Players.LocalPlayer

local YELLOW = Color3.fromHex("FFD23F")
local DARK = Color3.fromHex("1B1B24")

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

Remotes.get(Remotes.Names.CatchFx).OnClientEvent:Connect(function(kind, target)
	if kind == "Hit" then
		localPlayer:SetAttribute(GameState.PlayerAttr.HitStopUntil, now() + Catch.HitStopSeconds)
		fovOffset = Catch.HitFovKick
		CameraShake.shake(Catch.HitShake, 0.2)
	elseif kind == "Arrest" then
		fovOffset = math.max(fovOffset, 2.2)
		CameraShake.shake(0.22, 0.14)
		if typeof(target) == "Instance" and target:IsA("Model") and localPlayer:GetAttribute(GameState.PlayerAttr.SettingLowGraphics) ~= true then
			local r = target:FindFirstChild("HumanoidRootPart")
			if r and r:IsA("BasePart") then
				local burst = Instance.new("Part")
				burst.Name = "ArrestSparkles"
				burst.Size = Vector3.new(0.4, 0.4, 0.4)
				burst.CFrame = r.CFrame
				burst.Anchored = true
				burst.CanCollide = false
				burst.CanQuery = false
				burst.CanTouch = false
				burst.Transparency = 1
				local emitter = Instance.new("ParticleEmitter")
				emitter.Color = ColorSequence.new(YELLOW)
				emitter.LightEmission = 1
				emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
				emitter.Lifetime = NumberRange.new(0.35, 0.6)
				emitter.Speed = NumberRange.new(6, 12)
				emitter.SpreadAngle = Vector2.new(180, 180)
				emitter.Rate = 0
				emitter.Parent = burst
				burst.Parent = fxFolder
				emitter:Emit(12)
				Debris:AddItem(burst, 1.2)
			end
		end
	elseif kind == "Bounce" then
		local isBoss = typeof(target) == "Instance" and target:GetAttribute(GameState.ThiefAttr.Kind) == "Mastermind"
		showHint(if isBoss then "MASTERMIND! PUSH FROM BEHIND OR USE THE TASER" else "TOO STRONG! PUSH FROM BEHIND OR USE THE TASER")
		CameraShake.shake(Catch.HitShake * 0.7, 0.2)

	end
end)

---------------------------------------------------------------- у всех: BAM!, звёздочки, пузырь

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

type Watch = { conns: { RBXScriptConnection }, stars: BillboardGui?, plea: BillboardGui?, lastAnim: any }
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
	local watch: Watch = { conns = {}, stars = nil, plea = nil, lastAnim = model:GetAttribute(GameState.NpcAttr.AnimState) }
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

	end
	local function onPlea()
		local text = model:GetAttribute(ThiefAttr.Plea)
		if typeof(text) == "string" and not watch.plea then
			watch.plea = pleaBubble(model, text)
		end
	end
	table.insert(watch.conns, model:GetAttributeChangedSignal(GameState.NpcAttr.AnimState):Connect(onAnim))
	table.insert(watch.conns, model:GetAttributeChangedSignal(ThiefAttr.Plea):Connect(onPlea))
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
