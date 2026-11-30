-- Катсцены (этап 10, решение 124): игрок не двигается, камера показывает сцену со стороны, сверху и снизу чёрные
-- полосы «кино», справа внизу кнопка SKIP (у каждого своя). Всё только на клиенте: сервер ничего не ждёт и не
-- останавливает (сцены короткие), клиент сам замечает событие по атрибутам.
--  • Приезд (InRound стал true — начало смены): фургон охраны подъезжает к южному входу, охранники (копии
--    персонажей команды) выходят и идут к двери, двери открываются, камера влетает внутрь — к своему охраннику.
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
		shotStart = os.clock()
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
		if k >= 1 then
			if index >= #scene.shots then
				stop()
				return
			end
			beginShot(index + 1)
			shot = scene.shots[index]
			k = 0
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

-- Фургон охраны: белый кузов, синяя полоса, мигалка, колёса. Возвращает модель и задние двери (для «открыть»).
local function buildVan(): (Model, Part, Part)
	local van = Instance.new("Model")
	van.Name = "CutsceneVan"
	local white, navy = Color3.fromRGB(236, 238, 242), Color3.fromRGB(32, 52, 110)
	local body = block(van, Vector3.new(6.4, 5.4, 13), CFrame.new(0, 3.6, 0), white)
	van.PrimaryPart = body
	block(van, Vector3.new(6.5, 1, 13.05), CFrame.new(0, 3.2, 0), navy)
	block(van, Vector3.new(6, 2.2, 0.2), CFrame.new(0, 4.8, -6.55), Color3.fromRGB(40, 60, 80), Enum.Material.Glass).Transparency = 0.2
	block(van, Vector3.new(2.2, 0.6, 1.2), CFrame.new(-1.3, 6.6, -3), Color3.fromRGB(255, 40, 40), Enum.Material.Neon)
	block(van, Vector3.new(2.2, 0.6, 1.2), CFrame.new(1.3, 6.6, -3), Color3.fromRGB(40, 90, 255), Enum.Material.Neon)
	for _, x in { -3.1, 3.1 } do
		for _, z in { -4.2, 4.2 } do
			block(van, Vector3.new(0.9, 2.4, 2.4), CFrame.new(x, 1.2, z) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(25, 25, 28), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
		end
	end
	local sign = Instance.new("SurfaceGui")
	sign.Face = Enum.NormalId.Right
	sign.LightInfluence = 0
	sign.Parent = body
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 0.4)
	label.Position = UDim2.fromScale(0, 0.15)
	label.Text = "MUSEUM SECURITY"
	label.TextScaled = true
	label.Font = Theme.Font
	label.TextColor3 = navy
	label.Parent = sign
	local left = block(van, Vector3.new(3.1, 4.6, 0.2), CFrame.new(-1.6, 3.7, 6.6), white)
	local right = block(van, Vector3.new(3.1, 4.6, 0.2), CFrame.new(1.6, 3.7, 6.6), white)
	van.Parent = fxFolder
	return van, left, right
end

-- Копия охранника команды для сцены: без скриптов и подсказок, корень заякорен, шагает сам (суставы).
type Walker = { model: Model, root: BasePart, joints: { [string]: Motor6D } }
local function cloneGuard(character: Model): Walker?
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
		if item:IsA("BaseScript") or item:IsA("ProximityPrompt") or item:IsA("BillboardGui") or item:IsA("Sound") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.Anchored = false
			item.LocalTransparencyModifier = 0
		end
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		local animator = humanoid:FindFirstChildOfClass("Animator")
		if animator then
			animator:Destroy()
		end
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		model:Destroy()
		return nil
	end
	root.Anchored = true
	local joints: { [string]: Motor6D } = {}
	for _, item in model:GetDescendants() do
		if item:IsA("Motor6D") then
			joints[item.Name] = item
			item.Transform = CFrame.identity
		end
	end
	model.Parent = fxFolder
	return { model = model, root = root, joints = joints }
end

local function walkPose(walker: Walker, phase: number, amount: number)
	local s = math.sin(phase) * amount
	local function set(name: string, cf: CFrame)
		local joint = walker.joints[name]
		if joint then
			joint.Transform = cf
		end
	end
	set("LeftHip", CFrame.Angles(s * 0.7, 0, 0))
	set("RightHip", CFrame.Angles(-s * 0.7, 0, 0))
	set("LeftKnee", CFrame.Angles(-math.max(0, -s) * 0.9, 0, 0))
	set("RightKnee", CFrame.Angles(-math.max(0, s) * 0.9, 0, 0))
	set("LeftShoulder", CFrame.Angles(-s * 0.6, 0, 0))
	set("RightShoulder", CFrame.Angles(s * 0.6, 0, 0))
end

---------------------------------------------------------------- сцены

local function rootHeight(walker: Walker): number
	local humanoid = walker.model:FindFirstChildOfClass("Humanoid")
	return if humanoid then humanoid.HipHeight + walker.root.Size.Y / 2 else 3
end

-- Приезд: фургон по дорожке к южному входу, охранники идут к двери, двери открываются, камера влетает внутрь.
local function arrivalScene(): Scene
	local A = Cut.Arrival
	local door = Vector3.new(0, 0, A.DoorZ)
	local parkAt = Vector3.new(A.VanX, 0, A.ParkZ)
	local van, leftDoor, rightDoor = buildVan()
	local vanFrom = CFrame.new(A.VanX, 0, A.StartZ) -- кабина к музею (−Z)
	van:PivotTo(vanFrom)
	local leftClosed, rightClosed = leftDoor.CFrame, rightDoor.CFrame
	local walkers: { Walker } = {}
	local team: { Player } = {}
	for _, player in Players:GetPlayers() do
		if player:GetAttribute(PlayerAttr.InRound) == true and player.Character then
			table.insert(team, player)
		end
	end
	for i, player in team do
		if i > 5 then
			break
		end
		local walker = cloneGuard(player.Character :: Model)
		if walker then
			walker.model:PivotTo(CFrame.new(0, -500, 0))
			table.insert(walkers, walker)
		end
	end
	local doorModel: Instance? = nil
	local doors = Workspace:FindFirstChild(MapSchema.Root)
	doors = doors and doors:FindFirstChild(MapSchema.Doors)
	if doors then
		doorModel = doors:FindFirstChild("SouthDoor")
	end
	local doorsOpened = false
	local titled = false

	local scene: Scene = {
		shots = {
			{ from = CFrame.lookAt(Vector3.new(30, 8, A.ParkZ + 24), Vector3.new(A.VanX, 3, A.StartZ)),
				to = CFrame.lookAt(Vector3.new(28, 7, A.ParkZ + 6), parkAt + Vector3.new(0, 2, 0)), seconds = A.DriveSeconds },
			{ from = CFrame.lookAt(Vector3.new(-6, 7, A.ParkZ + 18), door + Vector3.new(0, 5, 0)),
				to = CFrame.lookAt(Vector3.new(-14, 6, A.DoorZ + 16), door + Vector3.new(0, 5, 0)), seconds = A.WalkSeconds },
			{ from = CFrame.lookAt(Vector3.new(0, 6, A.DoorZ + 12), door + Vector3.new(0, 5, -10)),
				to = CFrame.lookAt(Vector3.new(0, 5.5, A.DoorZ - 2), door + Vector3.new(0, 5, -20)), seconds = A.EnterSeconds },
			{ cut = true, from = function(): CFrame?
				local head = headCFrame()
				return head and CFrame.lookAt(head.Position + head.LookVector * -14 + Vector3.new(0, 7, 0), head.Position)
			end, to = headCFrame, seconds = Cut.BlendBack },
		},
		update = function(t: number)
			local drive = math.clamp(t / A.DriveSeconds, 0, 1)
			local eased = 1 - (1 - drive) ^ 3
			van:PivotTo(vanFrom:Lerp(CFrame.new(parkAt), eased))
			local walkT = t - A.DriveSeconds
			if walkT > 0 then
				local swing = math.clamp(walkT / 0.4, 0, 1)
				local back = van:GetPivot()
				leftDoor.CFrame = back * CFrame.new(-3.2, 3.7, 6.6) * CFrame.Angles(0, -swing * 1.9, 0) * CFrame.new(1.6, 0, 0)
				rightDoor.CFrame = back * CFrame.new(3.2, 3.7, 6.6) * CFrame.Angles(0, swing * 1.9, 0) * CFrame.new(-1.6, 0, 0)
			else
				leftDoor.CFrame, rightDoor.CFrame = leftClosed, rightClosed
			end
			for i, walker in walkers do
				local myT = walkT - (i - 1) * 0.25
				if myT < 0 then
					walker.model:PivotTo(CFrame.new(0, -500, 0))
					continue
				end
				local startPos = parkAt + Vector3.new((i - 3) * 1.6, 0, 8)
				local endPos = door + Vector3.new((i - 3) * 2, 0, -6)
				local k = math.clamp(myT / (A.WalkSeconds + A.EnterSeconds - 0.3), 0, 1)
				local pos = startPos:Lerp(endPos, k)
				local height = rootHeight(walker)
				walker.root.CFrame = CFrame.lookAt(pos + Vector3.new(0, height, 0), endPos + Vector3.new(0, height, 0))
				walkPose(walker, myT * 9, if k < 1 then 1 else 0)
			end
			if not doorsOpened and walkT > A.WalkSeconds * 0.5 and doorModel then
				doorsOpened = true
				doorModel:SetAttribute(GameState.DoorAttr.Open, true) -- только у себя: Doors.client откроет створки
			end
			if t > 0.4 and not titled then
				titled = true
				showTitle("NIGHT GUARD: MUSEUM")
			end
		end,
		cleanup = function()
			van:Destroy()
			for _, walker in walkers do
				walker.model:Destroy()
			end
			if doorModel and doorsOpened then
				doorModel:SetAttribute(GameState.DoorAttr.Open, false)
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
	watchThieves(map:WaitForChild(MapSchema.Thieves))
end)

localPlayer.CharacterAdded:Connect(function()
	stop()
end)
