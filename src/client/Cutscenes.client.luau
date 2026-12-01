-- Катсцены (этап 10, решение 124): игрок не двигается, камера показывает сцену со стороны, сверху и снизу чёрные
-- полосы «кино», справа внизу кнопка SKIP (у каждого своя). Всё только на клиенте: сервер ничего не ждёт и не
-- останавливает (сцены короткие), клиент сам замечает событие по атрибутам.
--  • Приезд (InRound стал true — начало смены): фургон охраны едет вдоль фасада и тормозит у южного входа, сдвижная
--    дверь отъезжает, охранники (копии персонажей команды с анимацией ходьбы своего аватара) выпрыгивают и идут
--    к двери, двери открываются, камера идёт за ними внутрь — к своему охраннику.
--  • Начало ночи (фаза Night): фасад музея ночью, камера влетает в дверь и возвращается к охраннику у Моны Лизы.
--  • Покупка крыла или зала (атрибут «зал открыт» стал true): у заколоченного прохода падает ящик, крышка слетает,
--    столб света, надпись «… OPEN!», камера пролетает в новый проход.
--  • Налёт (атрибут Raid): камера у первого грабителя, надпись RAID!
--  • Босс (вор Mastermind появился): камера перед боссом снизу, надпись MASTERMIND.
-- Не показываем, если игрок смотрит камеры, наблюдает, лежит без сил или не на смене. Все числа — Config.Cutscenes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))
local UI = script.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))

local Cut = Config.Cutscenes
local PlayerAttr = GameState.PlayerAttr
local Phase = GameState.Phase

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

---------------------------------------------------------------- экран: полосы, надпись, SKIP

local gui = Instance.new("ScreenGui")
gui.Name = "Cutscene"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 60
gui.Enabled = false
gui.Parent = playerGui

local function bar(top: boolean): Frame
	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = Color3.new(0, 0, 0)
	frame.BorderSizePixel = 0
	frame.AnchorPoint = Vector2.new(0, if top then 0 else 1)
	frame.Position = UDim2.fromScale(0, if top then 0 else 1)
	frame.Size = UDim2.fromScale(1, 0)
	frame.Parent = gui
	return frame
end
local topBar, bottomBar = bar(true), bar(false)

local fade = Instance.new("Frame")
fade.BackgroundColor3 = Color3.new(0, 0, 0)
fade.BackgroundTransparency = 1
fade.BorderSizePixel = 0
fade.Size = UDim2.fromScale(1, 1)
fade.ZIndex = 5
fade.Parent = gui

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.AnchorPoint = Vector2.new(0.5, 0.5)
title.Position = UDim2.fromScale(0.5, 0.72)
title.Size = UDim2.fromScale(0.8, 0.12)
title.Font = Theme.Font
title.TextScaled = true
title.TextColor3 = Color3.new(1, 1, 1)
title.TextStrokeTransparency = 0
title.TextTransparency = 1
title.TextStrokeColor3 = Color3.fromRGB(20, 22, 40)
title.ZIndex = 4
title.Parent = gui
local titleSize = Instance.new("UITextSizeConstraint")
titleSize.MaxTextSize = 72
titleSize.Parent = title

local skip = Instance.new("TextButton")
skip.Name = "Skip"
skip.AnchorPoint = Vector2.new(1, 1)
skip.Position = UDim2.new(1, -16, 1, -12)
skip.Size = UDim2.fromOffset(112, 44)
skip.BackgroundColor3 = Color3.fromRGB(32, 36, 60)
skip.BackgroundTransparency = 0.15
skip.Text = "SKIP ▶"
skip.TextColor3 = Color3.new(1, 1, 1)
skip.Font = Theme.Font
skip.TextSize = 22
skip.AutoButtonColor = true
skip.Modal = true -- курсор свободен (вид от первого лица запирает мышь)
skip.ZIndex = 6
skip.Parent = gui
local skipCorner = Instance.new("UICorner")
skipCorner.CornerRadius = UDim.new(0, 12)
skipCorner.Parent = skip
local skipStroke = Instance.new("UIStroke")
skipStroke.Thickness = 2
skipStroke.Color = Color3.fromRGB(255, 214, 64)
skipStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
skipStroke.Parent = skip

local function showTitle(text: string, color: Color3?)
	title.Text = text
	title.TextColor3 = color or Color3.new(1, 1, 1)
	title.TextTransparency = 1
	title.Size = UDim2.fromScale(0.95, 0.15)
	TweenService:Create(title, TweenInfo.new(0.35, Enum.EasingStyle.Back), { TextTransparency = 0, Size = UDim2.fromScale(0.8, 0.12) }):Play()
end

local function flash(seconds: number)
	fade.BackgroundTransparency = 0
	TweenService:Create(fade, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { BackgroundTransparency = 1 }):Play()
end

---------------------------------------------------------------- управление и камера

local controls: any = nil
task.spawn(function()
	local ok, module = pcall(function()
		return require(localPlayer:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: ModuleScript) :: any
	end)
	if ok and module then
		controls = module:GetControls()
	end
end)

local function canPlay(): boolean
	local phase = GameState.phase()
	return Cut.Enabled
		and localPlayer:GetAttribute(PlayerAttr.InRound) == true
		and (phase == Phase.Day or phase == Phase.Night)
		and localPlayer:GetAttribute(PlayerAttr.ViewingCameras) ~= true
		and localPlayer:GetAttribute(PlayerAttr.Spectating) ~= true
		and localPlayer:GetAttribute(PlayerAttr.Downed) ~= true
end

local function headCFrame(): CFrame?
	local character = localPlayer.Character
	local head = character and character:FindFirstChild("Head")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (head and head:IsA("BasePart") and root and root:IsA("BasePart")) then
		return nil
	end
	return CFrame.new(head.Position + Vector3.new(0, 0.3, 0)) * root.CFrame.Rotation
end

-- Кадр: камера летит от from к to за seconds (to может считаться в момент кадра — например, голова охранника).
type Shot = {
	from: CFrame | (() -> CFrame?),
	to: CFrame | (() -> CFrame?),
	seconds: number,
	cut: boolean?, -- короткая чёрная вспышка в начале (смена места)
	start: (() -> ())?,
}

type Scene = {
	shots: { Shot },
	update: ((t: number) -> ())?, -- каждый кадр, t — секунды от начала сцены
	cleanup: (() -> ())?,
}

local playing: { token: number, scene: Scene }? = nil
local token = 0
local hiddenGuis: { ScreenGui } = {}
local savedFov = 70

local function resolve(value: CFrame | (() -> CFrame?)): CFrame?
	if typeof(value) == "CFrame" then
		return value
	end
	return (value :: () -> CFrame?)()
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function stop()
	local current = playing
	if not current then
		return
	end
	playing = nil
	RunService:UnbindFromRenderStep("Cutscene")
	if current.scene.cleanup then
		pcall(current.scene.cleanup)
	end
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = savedFov
		local character = localPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			camera.CameraSubject = humanoid
		end
	end
	if controls then
		controls:Enable()
	end
	for _, other in hiddenGuis do
		if other.Parent then
			other.Enabled = true
		end
	end
	table.clear(hiddenGuis)
	TweenService:Create(topBar, TweenInfo.new(0.25), { Size = UDim2.fromScale(1, 0) }):Play()
	TweenService:Create(bottomBar, TweenInfo.new(0.25), { Size = UDim2.fromScale(1, 0) }):Play()
	title.TextTransparency = 1
	task.delay(0.26, function()
		if not playing then
			gui.Enabled = false
		end
	end)
end

skip.Activated:Connect(stop)

local function play(scene: Scene)
	if playing or not canPlay() then
		if scene.cleanup then
			scene.cleanup()
		end
		return
	end
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	token += 1
	local myToken = token
	playing = { token = myToken, scene = scene }
	savedFov = camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = Cut.Fov
	if controls then
		controls:Disable()
	end
	for _, other in playerGui:GetChildren() do
		if other:IsA("ScreenGui") and other ~= gui and other.Enabled then
			other.Enabled = false
			table.insert(hiddenGuis, other)
		end
	end
	gui.Enabled = true
	title.TextTransparency = 1
	topBar.Size = UDim2.fromScale(1, 0)
	bottomBar.Size = UDim2.fromScale(1, 0)
	TweenService:Create(topBar, TweenInfo.new(0.3), { Size = UDim2.fromScale(1, Cut.BarScale) }):Play()
	TweenService:Create(bottomBar, TweenInfo.new(0.3), { Size = UDim2.fromScale(1, Cut.BarScale) }):Play()

	local started = os.clock()
	local index = 0
	local shotStart = started
	local fromCf: CFrame = camera.CFrame
	local function beginShot(i: number)
		index = i
		-- кадры идут встык по сумме длительностей (как время t в update), без накопления задержек
		shotStart = if i == 1 then started else shotStart + scene.shots[i - 1].seconds
		local shot = scene.shots[i]
		fromCf = resolve(shot.from) or camera.CFrame
		if shot.cut then
			flash(0.35)
		end
		if shot.start then
			shot.start()
		end
	end
	beginShot(1)
	RunService:BindToRenderStep("Cutscene", Enum.RenderPriority.Camera.Value + 2, function()
		local current = playing
		if not current or current.token ~= myToken then
			return
		end
		if not canPlay() then
			stop()
			return
		end
		local now = os.clock()
		local shot = scene.shots[index]
		local k = (now - shotStart) / shot.seconds
		while k >= 1 do
			if index >= #scene.shots then
				stop()
				return
			end
			beginShot(index + 1)
			shot = scene.shots[index]
			k = (now - shotStart) / shot.seconds
		end
		local toCf = resolve(shot.to) or fromCf
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = fromCf:Lerp(toCf, smooth(k))
		if scene.update then
			scene.update(now - started)
		end
	end)
end

---------------------------------------------------------------- простые модели для сцен (только у себя)

local fxFolder = Workspace:FindFirstChild("LocalFx") or Instance.new("Folder")
fxFolder.Name = "LocalFx"
fxFolder.Parent = Workspace

local function block(parent: Instance, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	if shape then
		part.Shape = shape
	end
	part.Parent = parent
	return part
end

-- Фургон охраны (01.12, переделан): кабина спереди (−Z), правый бок (+X) — сдвижная дверь. Белый кузов, синяя полоса,
-- лобовое стекло наклонное, фары со светом, мигалка на крыше, колёса крутятся. Начало координат — земля под центром.
type Van = {
	model: Model,
	wheels: { { part: BasePart, offset: CFrame } },
	sliding: { { part: BasePart, offset: CFrame } }, -- сдвижная дверь и полоса на ней
	red: BasePart,
	blue: BasePart,
	parts: { { part: BasePart, offset: CFrame } },
}

local function buildVan(): Van
	local model = Instance.new("Model")
	model.Name = "CutsceneVan"
	local white = Color3.fromRGB(240, 242, 246)
	local navy = Color3.fromRGB(30, 50, 112)
	local dark = Color3.fromRGB(34, 36, 42)
	local glass = Color3.fromRGB(28, 40, 60)
	local parts: { { part: BasePart, offset: CFrame } } = {}
	local function add(size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
		local part = block(model, size, offset, color, material, shape)
		table.insert(parts, { part = part, offset = offset })
		return part
	end
	local function wedge(size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?): WedgePart
		local part = Instance.new("WedgePart")
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
		part.Size, part.CFrame, part.Color = size, offset, color
		part.Material = material or Enum.Material.SmoothPlastic
		part.Parent = model
		table.insert(parts, { part = part, offset = offset })
		return part
	end

	local body = add(Vector3.new(6, 4.2, 12.6), CFrame.new(0, 3.55, 0.3), white)
	model.PrimaryPart = body
	add(Vector3.new(6, 2.3, 1.9), CFrame.new(0, 2.6, -6.95), white) -- капот
	wedge(Vector3.new(5.9, 1.9, 1.9), CFrame.new(0, 4.7, -6.95), glass, Enum.Material.Glass) -- лобовое стекло
	add(Vector3.new(6.06, 0.7, 12.66), CFrame.new(0, 3, 0.3), navy) -- полоса
	add(Vector3.new(6.06, 0.7, 1.96), CFrame.new(0, 3, -6.95), navy)
	for _, side in { -1, 1 } do
		add(Vector3.new(0.1, 1.1, 2.6), CFrame.new(side * 3.02, 4.75, -4.6), glass, Enum.Material.Glass) -- окна кабины
		add(Vector3.new(0.1, 1.1, 3.4), CFrame.new(side * 3.02, 4.75, 4.2), glass, Enum.Material.Glass) -- окна салона
		add(Vector3.new(0.45, 0.55, 0.4), CFrame.new(side * 3.3, 4.2, -5.75), dark) -- зеркала
		add(Vector3.new(1, 0.55, 0.12), CFrame.new(side * 2.25, 2.95, -7.93), Color3.fromRGB(255, 244, 214), Enum.Material.Neon) -- фары
		add(Vector3.new(0.6, 1, 0.12), CFrame.new(side * 2.55, 3.5, 6.63), Color3.fromRGB(220, 30, 30), Enum.Material.Neon) -- задние огни
	end
	add(Vector3.new(3.2, 0.9, 0.1), CFrame.new(0, 2.6, -7.93), dark) -- решётка
	add(Vector3.new(6.2, 0.7, 0.5), CFrame.new(0, 1.65, -8), dark) -- бамперы
	add(Vector3.new(6.2, 0.7, 0.5), CFrame.new(0, 1.65, 6.75), dark)
	add(Vector3.new(5.9, 1.4, 0.08), CFrame.new(0, 4.6, 6.62), glass, Enum.Material.Glass) -- заднее стекло
	add(Vector3.new(3.6, 0.35, 1), CFrame.new(0, 5.82, -4.6), dark) -- мигалка
	local red = add(Vector3.new(1.6, 0.45, 0.9), CFrame.new(-0.9, 6.1, -4.6), Color3.fromRGB(255, 40, 40), Enum.Material.Neon)
	local blue = add(Vector3.new(1.6, 0.45, 0.9), CFrame.new(0.9, 6.1, -4.6), Color3.fromRGB(40, 100, 255), Enum.Material.Neon)
	for _, lamp in { red, blue } do
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness = lamp.Color, 14, 2
		light.Parent = lamp
	end
	local sliding = {
		{ part = block(model, Vector3.new(0.12, 3.5, 3.6), CFrame.new(3.07, 3.4, 0.2), white) :: BasePart, offset = CFrame.new(3.07, 3.4, 0.2) },
		{ part = block(model, Vector3.new(0.14, 0.7, 3.6), CFrame.new(3.08, 3, 0.2), navy) :: BasePart, offset = CFrame.new(3.08, 3, 0.2) },
	}

	local wheels: { { part: BasePart, offset: CFrame } } = {}
	for _, x in { -2.95, 2.95 } do
		for _, z in { -4.1, 4 } do
			local tire = block(model, Vector3.new(0.9, 2.5, 2.5), CFrame.new(x, 1.25, z), dark, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
			table.insert(wheels, { part = tire, offset = CFrame.new(x, 1.25, z) })
			local cap = block(model, Vector3.new(0.2, 1.3, 1.3), CFrame.new(x + math.sign(x) * 0.45, 1.25, z), Color3.fromRGB(200, 204, 212), Enum.Material.Metal, Enum.PartType.Cylinder)
			table.insert(wheels, { part = cap, offset = CFrame.new(x + math.sign(x) * 0.45, 1.25, z) })
			add(Vector3.new(1, 0.5, 3), CFrame.new(x, 2.7, z), dark) -- арка над колесом
		end
	end

	for _, face in { Enum.NormalId.Right, Enum.NormalId.Left } do
		local sign = Instance.new("SurfaceGui")
		sign.Face = face
		sign.LightInfluence = 0.4
		sign.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sign.PixelsPerStud = 30
		sign.Parent = body
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.AnchorPoint = Vector2.new(0.5, 0)
		label.Position = UDim2.fromScale(0.5, 0.52)
		label.Size = UDim2.fromScale(0.62, 0.17)
		label.Text = "MUSEUM SECURITY"
		label.TextScaled = true
		label.Font = Theme.Font
		label.TextColor3 = navy
		label.Parent = sign
	end
	local headlight = Instance.new("SpotLight")
	headlight.Face = Enum.NormalId.Front
	headlight.Angle, headlight.Range, headlight.Brightness = 70, 34, 2.5
	headlight.Color = Color3.fromRGB(255, 240, 210)
	headlight.Parent = body

	model.Parent = fxFolder
	return { model = model, wheels = wheels, sliding = sliding, red = red, blue = blue, parts = parts }
end

-- Поставить фургон: pivot — где стоит (земля под центром), spin — поворот колёс, tilt — клевок носом (радианы),
-- open — сдвижная дверь 0..1, flash — время для мигалки.
local function placeVan(van: Van, pivot: CFrame, spin: number, tilt: number, bob: number, open: number, flash: number)
	local bodyCf = pivot * CFrame.new(0, bob, 0) * CFrame.new(0, 1.4, -4) * CFrame.Angles(tilt, 0, 0) * CFrame.new(0, -1.4, 4)
	for _, item in van.parts do
		item.part.CFrame = bodyCf * item.offset
	end
	local slide = CFrame.new(0.18 * math.min(open * 4, 1), 0, 3.5 * open) -- чуть наружу и назад вдоль борта
	for _, item in van.sliding do
		item.part.CFrame = bodyCf * item.offset * slide
	end
	for _, wheel in van.wheels do
		wheel.part.CFrame = pivot * wheel.offset * CFrame.Angles(spin, 0, 0)
	end
	local on = math.floor(flash * 4) % 2 == 0
	van.red.Transparency = if on then 0 else 0.7
	van.blue.Transparency = if on then 0.7 else 0
	local redLight = van.red:FindFirstChildOfClass("PointLight")
	local blueLight = van.blue:FindFirstChildOfClass("PointLight")
	if redLight and blueLight then
		redLight.Enabled, blueLight.Enabled = on, not on
	end
end

-- Копия охранника команды для сцены: без скриптов и подсказок, корень заякорен и двигается кодом, а ноги шагают
-- настоящей анимацией ходьбы его аватара (Animator работает и у копии на клиенте).
type Walker = { model: Model, root: BasePart, track: AnimationTrack?, heightScale: number, height: number }
local DEFAULT_WALK = "rbxassetid://507777826"
local function cloneGuard(character: Model): Walker?
	local walkId = DEFAULT_WALK
	local animate = character:FindFirstChild("Animate")
	local walkFolder = animate and animate:FindFirstChild("walk")
	local walkAnim = walkFolder and walkFolder:FindFirstChildOfClass("Animation")
	if walkAnim and walkAnim.AnimationId ~= "" then
		walkId = walkAnim.AnimationId
	end
	local wasArchivable = character.Archivable
	character.Archivable = true
	local ok, copy = pcall(function()
		return character:Clone()
	end)
	character.Archivable = wasArchivable
	if not ok or not copy then
		return nil
	end
	local model = copy :: Model
	for _, item in model:GetDescendants() do
		if item:IsA("BaseScript") or item:IsA("ProximityPrompt") or item:IsA("BillboardGui") or item:IsA("Sound") or item:IsA("Tool") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.Anchored = false
			item.LocalTransparencyModifier = 0
		elseif item:IsA("Motor6D") then
			item.Transform = CFrame.identity
		end
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and humanoid) then
		model:Destroy()
		return nil
	end
	root.Anchored = true
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.EvaluateStateMachine = false
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = humanoid
	model:PivotTo(CFrame.new(0, -500, 0))
	model.Parent = fxFolder
	local track: AnimationTrack? = nil
	local animation = Instance.new("Animation")
	animation.AnimationId = walkId
	local loaded, result = pcall(function()
		return animator:LoadAnimation(animation)
	end)
	if loaded and result then
		track = result
		result.Looped = true
		result.Priority = Enum.AnimationPriority.Movement
	end
	local heightScale = math.max(0.5, humanoid.HipHeight / 2)
	return { model = model, root = root, track = track, heightScale = heightScale, height = humanoid.HipHeight + root.Size.Y / 2 }
end

---------------------------------------------------------------- сцены

-- Путь охранника: выпрыгнуть из двери фургона, потом идти по точкам. Возвращает позицию и направление взгляда.
local function alongPath(points: { Vector3 }, distance: number): (Vector3, Vector3, boolean)
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local length = (b - a).Magnitude
		if distance <= length or i == #points - 1 then
			local k = if length > 0 then math.clamp(distance / length, 0, 1) else 1
			return a:Lerp(b, k), (b - a).Unit, distance >= length and i == #points - 1
		end
		distance -= length
	end
	return points[#points], Vector3.new(0, 0, -1), true
end

-- Приезд: фургон едет вдоль фасада и тормозит у южного входа, сдвижная дверь отъезжает, охранники выпрыгивают и
-- идут к дверям музея, двери открываются, камера идёт за ними внутрь.
local function arrivalScene(): Scene
	local A = Cut.Arrival
	local door = Vector3.new(0, 0, A.DoorZ)
	local function vanAt(x: number): CFrame
		return CFrame.lookAt(Vector3.new(x, 0, A.RoadZ), Vector3.new(x - 1, 0, A.RoadZ)) -- едет к −X, правый бок к музею
	end
	local parkCf = vanAt(A.ParkX)
	local van = buildVan()
	local road = block(fxFolder, Vector3.new(300, 0.1, 12), CFrame.new(0, 0.03, A.RoadZ), Color3.fromRGB(52, 54, 60), Enum.Material.Asphalt)
	local lines: { BasePart } = { road }
	for x = -140, 140, 10 do
		table.insert(lines, block(fxFolder, Vector3.new(4, 0.1, 0.35), CFrame.new(x, 0.05, A.RoadZ), Color3.fromRGB(240, 200, 60)))
	end

	local walkers: { Walker } = {}
	for _, player in Players:GetPlayers() do
		if #walkers >= 5 then
			break
		end
		if player:GetAttribute(PlayerAttr.InRound) == true and player.Character then
			local walker = cloneGuard(player.Character :: Model)
			if walker then
				table.insert(walkers, walker)
			end
		end
	end
	local exitAt = (parkCf * CFrame.new(3.4, 0, 0.6)).Position -- у сдвижной двери, внутри
	local landAt = (parkCf * CFrame.new(6.2, 0, 0.6)).Position -- на земле у двери
	local paths: { { Vector3 } } = {}
	for i = 1, #walkers do
		local lane = (i - (#walkers + 1) / 2) * 2.2
		paths[i] = { landAt, Vector3.new(lane, 0, A.DoorZ + 5), Vector3.new(lane * 0.6, 0, A.DoorZ - 6) }
	end

	local doorModel: Instance? = nil
	local doors = Workspace:FindFirstChild(MapSchema.Root)
	doors = doors and doors:FindFirstChild(MapSchema.Doors)
	if doors then
		doorModel = doors:FindFirstChild("SouthDoor")
	end
	local doorWasOpen = doorModel and doorModel:GetAttribute(GameState.DoorAttr.Open)
	local doorsOpened = false
	local titled, untitled = false, false
	local stopAt = A.DriveSeconds
	local openAt = stopAt + 0.15
	local firstOut = openAt + A.DoorSeconds
	local shot2 = A.DriveSeconds + A.WalkSeconds

	local scene: Scene = {
		shots = {
			-- 1. Низко у дороги: фургон въезжает справа и тормозит перед входом, за ним фасад
			{ from = CFrame.lookAt(Vector3.new(-9, 3.2, A.RoadZ + 9), Vector3.new(30, 3.5, A.RoadZ - 1)),
				to = CFrame.lookAt(Vector3.new(-10, 3.6, A.RoadZ + 10), Vector3.new(A.ParkX + 1, 3.2, A.RoadZ - 2)), seconds = A.DriveSeconds },
			-- 2. Справа сзади фургона: сдвижная дверь отъезжает, охранники выпрыгивают и идут к входу музея (он справа),
			-- камера поворачивается за ними
			{ from = CFrame.lookAt(Vector3.new(22, 4.5, A.DoorZ + 13.5), (parkCf * CFrame.new(3, 3, 0.6)).Position),
				to = CFrame.lookAt(Vector3.new(21, 4.8, A.DoorZ + 13.5), Vector3.new(3, 4, A.DoorZ + 9)), seconds = A.WalkSeconds },
			-- 3. За спинами, между средними колоннами: двери открываются, камера идёт за охраной внутрь
			{ from = CFrame.lookAt(Vector3.new(-1, 6.3, A.DoorZ + 16), door + Vector3.new(0, 5, -2)),
				to = CFrame.lookAt(Vector3.new(0, 6, A.DoorZ + 10), door + Vector3.new(0, 4.5, -20)), seconds = A.EnterSeconds },
			{ cut = true, from = function(): CFrame?
				local head = headCFrame()
				return head and CFrame.lookAt(head.Position + head.LookVector * -14 + Vector3.new(0, 7, 0), head.Position)
			end, to = headCFrame, seconds = Cut.BlendBack },
		},
		update = function(t: number)
			-- фургон: едет ровно, последние BrakeSeconds тормозит до нуля (нос клюёт вниз, после остановки кузов
			-- качается назад), колёса крутятся по пройденному пути
			local total = A.StartX - A.ParkX
			local brakeFrom = A.DriveSeconds - A.BrakeSeconds
			local cruise = total / (A.DriveSeconds - A.BrakeSeconds / 2)
			local travelled, speed
			if t < brakeFrom then
				travelled, speed = cruise * t, 1
			else
				local tau = math.min(t - brakeFrom, A.BrakeSeconds)
				travelled = cruise * brakeFrom + cruise * tau - cruise * tau * tau / (2 * A.BrakeSeconds)
				speed = 1 - tau / A.BrakeSeconds
			end
			local after = math.max(0, t - stopAt)
			local tilt = if t < brakeFrom then 0 elseif t < stopAt then -0.045 * math.min(1, (t - brakeFrom) / 0.25)
				else -0.045 * math.exp(-4 * after) * math.cos(8 * after)
			local bob = math.sin(t * 15) * 0.04 * speed
			local open = math.clamp((t - openAt) / A.DoorSeconds, 0, 1)
			placeVan(van, vanAt(A.StartX - travelled), travelled / 1.25, tilt, bob, smooth(open), t)

			for i, walker in walkers do
				local myT = t - firstOut - (i - 1) * A.Stagger
				if myT < 0 then
					walker.model:PivotTo(CFrame.new(0, -500, 0))
					continue
				end
				local pos: Vector3, facing: Vector3, done = nil, nil, false
				if myT < A.HopSeconds then
					local k = myT / A.HopSeconds
					pos = exitAt:Lerp(landAt, k) + Vector3.new(0, 1.2 * (1 - k) + math.sin(math.pi * k) * 0.7, 0)
					facing = (landAt - exitAt).Unit
				else
					pos, facing, done = alongPath(paths[i], (myT - A.HopSeconds) * A.WalkSpeed)
				end
				walker.root.CFrame = CFrame.lookAt(pos + Vector3.new(0, walker.height, 0), pos + Vector3.new(0, walker.height, 0) + Vector3.new(facing.X, 0, facing.Z))
				local track = walker.track
				if track then
					local walking = not done
					if walking and not track.IsPlaying then
						track:Play(0.15)
					elseif not walking and track.IsPlaying then
						track:Stop(0.2)
					end
					-- скорость шага как у Animate Roblox: (скорость / 16 × 1.25 / рост) / 0.5
					track:AdjustSpeed(A.WalkSpeed / 16 * 1.25 / walker.heightScale / 0.5)
				end
			end
			if not doorsOpened and t > shot2 - 0.4 and doorModel then
				doorsOpened = true
				doorModel:SetAttribute(GameState.DoorAttr.Open, true) -- только у себя: Doors.client откроет створки
			end
			if t > 0.5 and not titled then
				titled = true
				showTitle("NIGHT GUARD: MUSEUM")
			end
			if t > A.DriveSeconds and not untitled then
				untitled = true
				TweenService:Create(title, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
			end
		end,
		cleanup = function()
			van.model:Destroy()
			for _, part in lines do
				part:Destroy()
			end
			for _, walker in walkers do
				walker.model:Destroy()
			end
			if doorModel and doorsOpened then
				doorModel:SetAttribute(GameState.DoorAttr.Open, doorWasOpen)
			end
		end,
	}
	return scene
end

-- Начало ночи: фасад ночью, камера влетает в дверь, потом — к своему охраннику у Моны Лизы.
local function nightScene(night: number): Scene
	local N = Cut.Night
	local door = Vector3.new(0, 0, Cut.Arrival.DoorZ)
	local titled = false
	return {
		shots = {
			{ from = CFrame.lookAt(Vector3.new(70, 34, Cut.Arrival.DoorZ + 95), door + Vector3.new(0, 12, 0)),
				to = CFrame.lookAt(Vector3.new(26, 14, Cut.Arrival.DoorZ + 40), door + Vector3.new(0, 7, 0)), seconds = N.FacadeSeconds },
			{ from = CFrame.lookAt(Vector3.new(26, 14, Cut.Arrival.DoorZ + 40), door + Vector3.new(0, 7, 0)),
				to = CFrame.lookAt(Vector3.new(0, 6, Cut.Arrival.DoorZ + 3), door + Vector3.new(0, 5, -20)), seconds = N.DoorSeconds },
			{ cut = true, from = function(): CFrame?
				local head = headCFrame()
				return head and CFrame.lookAt(head.Position + head.LookVector * -16 + Vector3.new(0, 9, 0), head.Position)
			end, to = headCFrame, seconds = Cut.BlendBack },
		},
		update = function(t: number)
			if t > 0.3 and not titled then
				titled = true
				showTitle(("NIGHT %d"):format(night), Color3.fromRGB(150, 180, 255))
			end
		end,
	}
end

-- Покупка крыла или зала: ящик падает у прохода, крышка слетает, столб света, камера пролетает в проход.
local function unlockScene(hall: string): Scene?
	local map = Workspace:FindFirstChild(MapSchema.Root)
	if not map then
		return nil
	end
	local target: Model? = nil
	for _, folderName in { MapSchema.WingDoors, MapSchema.HallDoors } do
		local folder = map:FindFirstChild(folderName)
		for _, child in (if folder then folder:GetChildren() else {}) do
			if child:IsA("Model") and (child:GetAttribute("Wing") == hall or child:GetAttribute("Hall") == hall) then
				target = child
			end
		end
	end
	local character = localPlayer.Character
	local myRoot = character and character:FindFirstChild("HumanoidRootPart")
	if not target or not (myRoot and myRoot:IsA("BasePart")) then
		return nil
	end
	local boxCf, size = target:GetBoundingBox()
	-- Нормаль прохода — по самой тонкой стороне, к игроку
	local normal = if size.X < size.Z then boxCf.RightVector else boxCf.LookVector
	normal = Vector3.new(normal.X, 0, normal.Z).Unit
	if normal:Dot(myRoot.Position - boxCf.Position) < 0 then
		normal = -normal
	end
	local floorY = boxCf.Position.Y - size.Y / 2
	local center = Vector3.new(boxCf.Position.X, floorY, boxCf.Position.Z)
	local U = Cut.Unlock
	local cratePos = center + normal * U.CrateOffset
	local crate = Instance.new("Model")
	crate.Name = "CutsceneCrate"
	local wood, dark = Color3.fromRGB(176, 122, 70), Color3.fromRGB(110, 70, 38)
	local s = U.CrateSize
	local sides: { Part } = {}
	local base = block(crate, Vector3.new(s, 0.4, s), CFrame.new(0, 0.2, 0), dark, Enum.Material.WoodPlanks)
	crate.PrimaryPart = base
	for i = 0, 3 do
		local angle = i * math.pi / 2
		local side = block(crate, Vector3.new(s, s, 0.4), CFrame.Angles(0, angle, 0) * CFrame.new(0, s / 2, s / 2 - 0.2), wood, Enum.Material.WoodPlanks)
		table.insert(sides, side)
	end
	local lid = block(crate, Vector3.new(s + 0.3, 0.5, s + 0.3), CFrame.new(0, s + 0.25, 0), dark, Enum.Material.WoodPlanks)
	local emblem = block(crate, Vector3.new(1.6, 1.6, 0.2), CFrame.new(0, s / 2, s / 2 + 0.05), Color3.fromRGB(255, 200, 60), Enum.Material.Neon)
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 220, 140)
	glow.Brightness = 0
	glow.Range = 22
	glow.Parent = base
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Color = ColorSequence.new(Color3.fromRGB(255, 230, 120))
	sparkles.LightEmission = 1
	sparkles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	sparkles.Lifetime = NumberRange.new(0.6, 1.2)
	sparkles.Speed = NumberRange.new(8, 16)
	sparkles.SpreadAngle = Vector2.new(30, 30)
	sparkles.EmissionDirection = Enum.NormalId.Top
	sparkles.Rate = 0
	sparkles.Parent = base
	local beam = block(crate, Vector3.new(0.2, s * 0.8, s * 0.8), CFrame.new(0, 0.5, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(255, 230, 150), Enum.Material.Neon, Enum.PartType.Cylinder)
	beam.Transparency = 1
	local parts: { [BasePart]: CFrame } = {}
	for _, part in crate:GetDescendants() do
		if part:IsA("BasePart") then
			parts[part] = part.CFrame -- от основания ящика
		end
	end
	crate.Parent = fxFolder
	local facing = CFrame.lookAt(cratePos, cratePos + normal)
	local placed = function(height: number): CFrame
		return facing + Vector3.new(0, height, 0)
	end
	local landed = false
	local opened = false
	local look = center + Vector3.new(0, 3, 0)
	return {
		shots = {
			{ from = CFrame.lookAt(center + normal * 22 + Vector3.new(6, 9, 0), look), to = CFrame.lookAt(center + normal * 16 + Vector3.new(3, 6, 0), look), seconds = U.DropSeconds + U.OpenSeconds },
			{ from = CFrame.lookAt(center + normal * 16 + Vector3.new(3, 6, 0), look), to = CFrame.lookAt(center - normal * 6 + Vector3.new(0, 5, 0), center - normal * 30 + Vector3.new(0, 4, 0)), seconds = U.FlySeconds },
			{ cut = true, from = function(): CFrame?
				local head = headCFrame()
				return head and CFrame.lookAt(head.Position + head.LookVector * -10 + Vector3.new(0, 5, 0), head.Position)
			end, to = headCFrame, seconds = Cut.BlendBack },
		},
		update = function(t: number)
			-- Падение с отскоком
			local drop = math.clamp(t / U.DropSeconds, 0, 1)
			local height = if drop < 1 then (1 - drop * drop) * U.DropHeight else 0
			if drop >= 1 and not landed then
				landed = true
				sparkles:Emit(25)
			end
			local root = placed(height)
			local openT = t - U.DropSeconds
			for part, offset in parts do
				local cf = root * offset
				if openT > 0 then
					local k = math.clamp(openT / 0.6, 0, 1)
					if part == lid then
						cf = root * CFrame.new(0, s + 0.25 + k * 14, 0) * CFrame.Angles(k * 3, k * 2, 0)
						part.Transparency = math.max(0, k - 0.5) * 2
					elseif part == emblem then
						part.Transparency = k
					elseif part == beam then
						cf = root * CFrame.new(0, 0.5 + k * 20, 0) * CFrame.Angles(0, 0, math.rad(90))
						part.Size = Vector3.new(k * 40, s * 0.8, s * 0.8)
						part.Transparency = 0.25 + 0.5 * math.max(0, (openT - 1) / 1)
					else
						local index = table.find(sides, part :: Part)
						if index then
							-- Стенки ящика раскрываются наружу, как лепестки
							local angle = (index - 1) * math.pi / 2
							cf = root * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0.2, s / 2 - 0.2) * CFrame.Angles(k * 1.5, 0, 0) * CFrame.new(0, s / 2, 0)
						end
					end
				end
				part.CFrame = cf
			end
			if openT > 0 and not opened then
				opened = true
				sparkles.Rate = 40
				glow.Brightness = 3
				showTitle(GameState.hallTitle(hall) .. " OPEN!", Color3.fromRGB(255, 214, 64))
			end
		end,
		cleanup = function()
			crate:Destroy()
		end,
	}
end

-- Налёт или босс: камера перед моделью снизу, крупная надпись.
local function closeUpScene(model: Model, text: string, color: Color3, seconds: number): Scene?
	local root = model:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return nil
	end
	local function front(distance: number, height: number): CFrame?
		if not root.Parent then
			return nil
		end
		local cf = root.CFrame
		local pos = cf.Position + cf.LookVector * distance + Vector3.new(0, height, 0)
		return CFrame.lookAt(pos, cf.Position + Vector3.new(0, 1.5, 0))
	end
	return {
		shots = {
			{ from = function(): CFrame?
				return front(14, 1)
			end, to = function(): CFrame?
				return front(8, 0.5)
			end, seconds = seconds, start = function()
				showTitle(text, color)
			end },
			{ cut = true, from = function(): CFrame?
				local head = headCFrame()
				return head and CFrame.lookAt(head.Position + head.LookVector * -8 + Vector3.new(0, 4, 0), head.Position)
			end, to = headCFrame, seconds = Cut.BlendBack * 0.75 },
		},
	}
end

---------------------------------------------------------------- когда показывать

-- Начало смены: InRound стал true
localPlayer:GetAttributeChangedSignal(PlayerAttr.InRound):Connect(function()
	if localPlayer:GetAttribute(PlayerAttr.InRound) ~= true then
		stop()
		return
	end
	task.delay(Cut.Arrival.Delay, function()
		if canPlay() and GameState.phase() == Phase.Day then
			play(arrivalScene())
		end
	end)
end)

local folder = GameState.folder()

-- Начало ночи — после затемнения Transitions.client
folder:GetAttributeChangedSignal(GameState.Attr.Phase):Connect(function()
	local phase = GameState.phase()
	if phase ~= Phase.Night then
		if phase ~= Phase.Day then
			stop()
		end
		return
	end
	local night = tonumber(GameState.get(GameState.Attr.NightNumber)) or 1
	task.delay(Cut.Night.Delay, function()
		if GameState.phase() == Phase.Night then
			play(nightScene(night))
		end
	end)
end)

-- Покупка крыла или зала: атрибут «зал открыт» стал true посреди смены
local hallOpen: { [string]: boolean } = {}
local allHalls: { string } = {}
for _, id in GameState.PaidHalls do
	table.insert(allHalls, id)
end
for _, id in GameState.WingOrder do
	table.insert(allHalls, id)
end
for _, id in allHalls do
	local attr = GameState.hallOpenAttr(id)
	hallOpen[id] = GameState.get(attr) == true
	folder:GetAttributeChangedSignal(attr):Connect(function()
		local open = GameState.get(attr) == true
		local was = hallOpen[id]
		hallOpen[id] = open
		if open and not was and GameState.phase() == Phase.Day then
			local scene = unlockScene(id)
			if scene then
				play(scene)
			end
		end
	end)
end

-- Налёт: первый грабитель в папке воров; босс: вор Mastermind
local raidShown = false
folder:GetAttributeChangedSignal(GameState.Attr.Raid):Connect(function()
	if GameState.get(GameState.Attr.Raid) ~= true then
		raidShown = false
	end
end)

local function watchThieves(thieves: Instance)
	thieves.ChildAdded:Connect(function(child)
		if not child:IsA("Model") then
			return
		end
		task.wait(Cut.SpawnWait)
		if not child.Parent then
			return
		end
		if child:GetAttribute(GameState.ThiefAttr.Kind) == "Mastermind" then
			local scene = closeUpScene(child, "MASTERMIND", Color3.fromRGB(255, 90, 90), Cut.BossSeconds)
			if scene then
				play(scene)
			end
		elseif child:GetAttribute(GameState.ThiefAttr.Robber) == true and not raidShown and GameState.get(GameState.Attr.Raid) == true then
			raidShown = true
			local scene = closeUpScene(child, "RAID!", Color3.fromRGB(255, 70, 70), Cut.RaidSeconds)
			if scene then
				play(scene)
			end
		end
	end)
end

task.spawn(function()
	local map = Workspace:WaitForChild(MapSchema.Root)
	watchThieves(map:WaitForChild(MapSchema.Thieves, math.huge)) -- папка появляется с первым вором: ждём без предупреждения
end)

localPlayer.CharacterAdded:Connect(function()
	stop()
end)
