-- Обучение в каждом забеге (этап 5, блок C; этап 11, U5, решение 136: без слов, только 2D на экране).
--
-- Что видит игрок:
--  * прыгающая 2D-стрелка (картинка Config.PixelUI.Real.Images.Arrow, нет её — пиксельная):
--      - цель — кнопка интерфейса (SHOP, PHONE / умение, умная кнопка) — стрелка показывает на неё;
--      - цель в мире (Мона Лиза, касса, стена крыла, вор, шокер) — стрелка над точкой на экране
--        (WorldToViewportPoint), цель за краем экрана — стрелка у края, повёрнута к цели;
--  * рядом мигает клавиша шага (B, F, Tab, G…; у толчка — ещё мышь). На телефоне клавиши нет — стрелка
--    показывает на кнопку (умная кнопка, когда подошёл к цели);
--  * шаг выполнен — большая галочка и звук; обучение пройдено — галочка подольше;
--  * кнопка SKIP (клавиша K) — пропустить обучение в этом забеге. Выключить навсегда — TUTORIAL: OFF в окне
--    HOW TO PLAY в хабе (сохраняется в профиле, атрибут TutorialOff).
-- Шевроны по полу, стрелка над целью в мире и плашка с текстом шага убраны (решение 136). Поля Text / TouchText
-- в Config.Tutorial.Segments остаются как описание шага для людей, на экран не выводятся.
--
-- Шаги и числа — Config.Tutorial.Segments: день 1, ночь 1, день 2 (+ свой шаг оператора и техника).
-- Уже сделанное засчитывается сразу. Всё здесь — только подсказки: ничего важного клиент не решает. Траты и аресты
-- забега считает сервер (атрибуты RunSpent, RunArrests), окно магазина пишет локальный атрибут ShopOpen.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))
local UI = script.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local PixelIcon = require(UI:WaitForChild("PixelIcon"))
local PixelButton = require(UI:WaitForChild("PixelButton"))

type Step = Config.TutorialStep
type Target = {
	goal: Vector3, -- куда идти (точка на полу или рядом)
	top: Vector3, -- над чем висит стрелка
	near: Vector3, -- до чего считать «подошёл»
}

local Settings = Config.Tutorial
local ArrowSettings = Settings.Arrow
local Pictures = Config.PixelUI.Real.Tutorial
local Phase = GameState.Phase
local Attr = GameState.Attr
local PlayerAttr = GameState.PlayerAttr
local Colors = Theme.Colors

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")
local touchOnly = Theme.touchOnly()

---------------------------------------------------------------- 2D на экране

local gui = Theme.screenGui("Tutorial", 6) -- над HUD и кнопками телефона: стрелка показывает на них
gui.IgnoreGuiInset = true -- координаты — как у WorldToViewportPoint (весь экран)

local ARROW = if touchOnly then ArrowSettings.TouchSize else ArrowSettings.Size
local KEY = if touchOnly then ArrowSettings.TouchKeySize else ArrowSettings.KeySize
local HINT_SIZE = if touchOnly then ArrowSettings.TouchHintSize else ArrowSettings.HintSize

local arrow = PixelIcon.new("ArrowRight", true, 20)
arrow.Name = "TutorialArrow"
arrow.AnchorPoint = Vector2.new(0.5, 0.5)
arrow.Size = UDim2.fromOffset(ARROW, ARROW)
arrow.Visible = false
arrow.Parent = gui

-- Клавиша: пустая клавиша картинкой (Key / KeyWide) и буква поверх; картинки нет — рамка кодом.
local keyHint = Theme.new("Frame", {
	Name = "KeyHint",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromOffset(KEY, KEY),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 20,
	Parent = gui,
})
local keyScale = Theme.new("UIScale", { Parent = keyHint })
local keyImage = Theme.new("ImageLabel", {
	Name = "Cap",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	ScaleType = Enum.ScaleType.Fit,
	ZIndex = 20,
	Parent = keyHint,
})
local keyBox = Theme.new("Frame", {
	Name = "Box",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromHex("D9DEE7"),
	ZIndex = 20,
	Parent = keyHint,
}, { Theme.corner(8), Theme.stroke(PixelIcon.Outline, 3) })
local keyLabel = Theme.pixelLabel({
	Name = "Letter",
	Position = UDim2.fromScale(0, 0),
	Size = UDim2.fromScale(1, 0.8),
	TextColor3 = PixelIcon.Outline,
	ZIndex = 22,
	Parent = keyHint,
}, math.floor(KEY * 0.42), 0)
local mouseIcon = PixelIcon.new("MouseLeft", true, 21)
mouseIcon.AnchorPoint = Vector2.new(0, 0.5)
mouseIcon.Position = UDim2.new(1, 6, 0.5, 0)
mouseIcon.Size = UDim2.fromOffset(KEY, KEY)
mouseIcon.Visible = false
mouseIcon.Parent = keyHint

-- Галочка «шаг выполнен» сверху по центру
local check = PixelIcon.new("Check", true, 20)
check.Name = "StepDone"
check.AnchorPoint = Vector2.new(0.5, 0.5)
check.Position = UDim2.new(0.5, 0, 0, ArrowSettings.CheckTop)
check.Size = UDim2.fromOffset(ArrowSettings.CheckSize, ArrowSettings.CheckSize)
check.Visible = false
check.Parent = gui
local checkScale = Theme.new("UIScale", { Parent = check })

-- Иконка-подсказка сверху по центру для шагов без стрелки («Thieves are coming!» — Images.Thief, без текста).
local hintHolder = Theme.new("Frame", {
	Name = "StepHint",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0, ArrowSettings.HintTop),
	Size = UDim2.fromOffset(HINT_SIZE, HINT_SIZE),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 20,
	Parent = gui,
})
local shownHintIcon = ""

local skipped = false -- пропустил обучение в этом забеге (SKIP / K)
local checkUntil = 0 -- до какого времени висит галочка

local skipButton = PixelButton.text({
	text = if touchOnly then "SKIP" else "K - SKIP",
	name = "SkipTutorial",
	color = Colors.NavyLight,
	textSize = 8,
	cell = 2,
	size = UDim2.fromOffset(if touchOnly then 64 else 96, 24),
	anchor = Vector2.new(0.5, 0),
	position = UDim2.new(0.5, 0, 0, ArrowSettings.SkipTop),
	zIndex = 20,
	parent = gui,
	onActivated = function() end, -- подключается ниже (skip объявлен позже)
})
skipButton.root.Visible = false

local doneSound = Instance.new("Sound")
doneSound.Name = "TutorialStepDone"
doneSound.SoundId = Settings.DoneSound
doneSound.Volume = Settings.DoneVolume
doneSound.Parent = SoundService
Theme.bindEffects(doneSound)

local function showCheck(seconds: number)
	checkUntil = os.clock() + seconds
	check.Visible = true
	checkScale.Scale = 0.4
	TweenService:Create(checkScale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

local function clearHintIcon()
	hintHolder.Visible = false
	if shownHintIcon ~= "" then
		shownHintIcon = ""
		hintHolder:ClearAllChildren()
	end
end

local function showHintIcon(iconName: string)
	if shownHintIcon ~= iconName then
		shownHintIcon = iconName
		hintHolder:ClearAllChildren()
		local icon = PixelIcon.new(iconName, true, 20)
		icon.Size = UDim2.fromScale(1, 1)
		icon.Parent = hintHolder
	end
	hintHolder.Visible = true
end

local function hideFx()
	arrow.Visible = false
	keyHint.Visible = false
	hintHolder.Visible = false
end

-- Клавиша шага: Tab и Shift — широкая клавиша.
local shownKey = ""
local function setKey(key: string?, mouse: boolean?)
	if touchOnly or not key then
		keyHint.Visible = false
		return
	end
	local id = key .. (if mouse then "+M" else "")
	if shownKey ~= id then
		shownKey = id
		local wide = #key > 1
		local picture = if wide then Pictures.KeyWide else Pictures.Key
		local hasPicture = typeof(picture) == "string" and picture ~= ""
		local width = if wide then math.floor(KEY * Pictures.KeyWideSize.X / Pictures.KeyWideSize.Y) else KEY
		keyHint.Size = UDim2.fromOffset(width, KEY)
		keyImage.Image = if hasPicture then picture else ""
		keyImage.Visible = hasPicture
		keyBox.Visible = not hasPicture
		keyLabel.Text = string.upper(key)
		keyLabel.Size = if hasPicture then UDim2.fromScale(1, 0.72) else UDim2.fromScale(1, 1)
		mouseIcon.Visible = mouse == true
	end
	keyHint.Visible = true
end

---------------------------------------------------------------- кнопки интерфейса как цель

-- Видна ли кнопка на экране (сама, все родители и её ScreenGui).
local function shown(object: GuiObject): boolean
	if object.AbsoluteSize.X < 1 then
		return false
	end
	local node: Instance? = object
	while node and node ~= playerGui do
		if node:IsA("GuiObject") and not node.Visible then
			return false
		elseif node:IsA("LayerCollector") and not node.Enabled then
			return false
		end
		node = node.Parent
	end
	return true
end

-- Первая видимая кнопка из Config.Tutorial.Buttons[name] (по порядку имён).
local buttonCache: { [string]: { GuiObject } } = {}
local cacheAt = 0
local function findButton(name: string): GuiObject?
	local names = Settings.Buttons[name]
	if not names then
		return nil
	end
	if os.clock() - cacheAt > 1 then
		cacheAt = os.clock()
		table.clear(buttonCache)
	end
	local list = buttonCache[name]
	if not list then
		list = {}
		for _, wanted in names do
			for _, object in playerGui:GetDescendants() do
				if object:IsA("GuiObject") and object.Name == wanted and object:FindFirstAncestorOfClass("ScreenGui") ~= gui then
					table.insert(list, object)
				end
			end
		end
		buttonCache[name] = list
	end
	for _, object in list do
		if object.Parent and shown(object) then
			return object
		end
	end
	return nil
end

-- Центр кнопки в координатах всего экрана.
local function screenCenter(object: GuiObject): Vector2
	local center = object.AbsolutePosition + object.AbsoluteSize / 2
	local screen = object:FindFirstAncestorOfClass("ScreenGui")
	-- У DeviceSafeInsets / TopbarSafeInsets (кнопки телефона и MobileMenu) AbsolutePosition уже в координатах экрана;
	-- GetGuiInset() нужен только для CoreUISafeInsets.
	if screen and not screen.IgnoreGuiInset and screen.ScreenInsets == Enum.ScreenInsets.CoreUISafeInsets then
		center += GuiService:GetGuiInset()
	end
	return center
end

---------------------------------------------------------------- цели в мире

local function mapRoot(): Instance?
	return Workspace:FindFirstChild(MapSchema.Root)
end

local function markerPosition(name: string): Vector3?
	local map = mapRoot()
	local markers = map and map:FindFirstChild(MapSchema.Markers)
	local part = markers and markers:FindFirstChild(name)
	return if part and part:IsA("BasePart") then part.Position else nil
end

local function monaLisa(): Target?
	local spot = markerPosition(MapSchema.PaintingSpot)
	if not spot then
		return nil
	end
	local stand = markerPosition(MapSchema.PatrolSpawn) or spot -- перед картиной: туда и ведут шевроны
	return { goal = stand, top = spot + Vector3.new(0, ArrowSettings.Height, 0), near = spot }
end

local function shopCounter(): Target?
	local map = mapRoot()
	local props = map and map:FindFirstChild(MapSchema.Props)
	local counter = props and props:FindFirstChild(MapSchema.ShopCounter)
	if not (counter and counter:IsA("Model")) then
		return nil
	end
	local pivot = counter:GetPivot()
	return {
		goal = pivot.Position + pivot.LookVector * 4, -- перед кассой, со стороны покупателя
		top = pivot.Position + Vector3.new(0, 3 + ArrowSettings.Height, 0),
		near = pivot.Position,
	}
end

-- Ближайшая заколоченная стена ещё не купленного крыла (WingService), со стороны центра.
local function wingWall(rootPosition: Vector3): Target?
	local map = mapRoot()
	local walls = map and map:FindFirstChild(MapSchema.WingDoors)
	if not walls then
		return nil
	end
	local center = markerPosition(MapSchema.PaintingSpot) or Vector3.zero
	local best: Target? = nil
	local bestDistance = math.huge
	for _, model in walls:GetChildren() do
		local id = model:GetAttribute("Wing")
		local boards = model:FindFirstChild(MapSchema.HallDoorPanel)
		if GameState.isWing(id) and not GameState.isHallOpen(id) and boards and boards:IsA("BasePart") then
			-- Стена тонкая: подходим вдоль самой тонкой оси, с той стороны, что ближе к центру музея
			local size = boards.Size
			local axis = if size.X <= size.Y and size.X <= size.Z
				then boards.CFrame.RightVector
				elseif size.Z <= size.Y then boards.CFrame.LookVector
				else boards.CFrame.UpVector
			local a = boards.Position + axis * 4
			local b = boards.Position - axis * 4
			local front = if (a - center).Magnitude < (b - center).Magnitude then a else b
			local distance = (front - rootPosition).Magnitude
			if distance < bestDistance then
				bestDistance = distance
				best = {
					goal = front,
					top = boards.Position + Vector3.new(0, ArrowSettings.Height, 0),
					near = front,
				}
			end
		end
	end
	return best
end

-- Шокер: оружейная (служебный коридор открывается с южным крылом), иначе касса SHOP — вкладка Weapons.
local function taserSeller(): Target?
	if GameState.isHallOpen(GameState.Wings.South) then
		local map = mapRoot()
		local props = map and map:FindFirstChild(MapSchema.Props)
		local armory = props and props:FindFirstChild("Armory")
		local point = armory and armory:FindFirstChild("Buy_Taser")
		if point and point:IsA("BasePart") then
			return {
				goal = point.Position,
				top = point.Position + Vector3.new(0, ArrowSettings.Height - 2, 0),
				near = point.Position,
			}
		end
	end
	return shopCounter()
end

-- Первый вор 1-й ночи: стрелка только к нему одному (решение 70 «без подсказок» — для остальных воров и ночей).
local firstThief: Model? = nil
local firstThiefChosen = false

local function trackFirstThief()
	if firstThiefChosen then
		return
	end
	local folder = Workspace:FindFirstChild(MapSchema.Thieves)
	if not folder then
		return
	end
	for _, model in folder:GetChildren() do
		if model:IsA("Model") and model:GetAttribute(GameState.ThiefAttr.Robber) ~= true and model:GetAttribute(GameState.ThiefAttr.FakeAlarm) ~= true then
			firstThief = model
			firstThiefChosen = true
			return
		end
	end
end

local function thiefTarget(): Target?
	local thief = firstThief
	if not (thief and thief.Parent) then
		return nil
	end
	if thief:GetAttribute(GameState.NpcAttr.AnimState) == GameState.ThiefAnim.Arrest then
		return nil -- его уже арестовали
	end
	local root = thief:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return nil
	end
	return { goal = root.Position, top = root.Position + Vector3.new(0, ArrowSettings.ThiefHeight, 0), near = root.Position }
end

local function resolveTarget(kind: string?, rootPosition: Vector3): Target?
	if kind == "MonaLisa" then
		return monaLisa()
	elseif kind == "ShopCounter" then
		return shopCounter()
	elseif kind == "WingWall" then
		return wingWall(rootPosition)
	elseif kind == "TaserSeller" then
		return taserSeller()
	elseif kind == "FirstThief" then
		return thiefTarget()
	end
	return nil
end

---------------------------------------------------------------- выполнено ли

-- «Уже делал в этом забеге»: окно магазина и камеры открываются ненадолго, поэтому запоминаем
local seen = { shop = false, cameras = false, sensor = false, firstArrested = false }

localPlayer:GetAttributeChangedSignal(PlayerAttr.ShopOpen):Connect(function()
	if localPlayer:GetAttribute(PlayerAttr.ShopOpen) == true then
		seen.shop = true
	end
end)
localPlayer:GetAttributeChangedSignal(PlayerAttr.ViewingCameras):Connect(function()
	if localPlayer:GetAttribute(PlayerAttr.ViewingCameras) == true then
		seen.cameras = true
	end
end)

local function hasSensor(): boolean
	local folder = Workspace:FindFirstChild(MapSchema.Sensors)
	if not folder then
		return false
	end
	for _, model in folder:GetChildren() do
		if model:GetAttribute(GameState.SensorAttr.Owner) == localPlayer.UserId then
			return true
		end
	end
	return false
end

local function anyWingOpen(): boolean
	for _, wing in GameState.WingOrder do
		if GameState.isHallOpen(wing) then
			return true
		end
	end
	return false
end

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

local function isDone(step: Step, target: Target?, rootPosition: Vector3?): boolean
	local done = step.Done
	if done == "Near" then
		return target ~= nil and rootPosition ~= nil and flatDistance(rootPosition, target.near) <= Settings.NearDistance
	elseif done == "ShopOpened" then
		return seen.shop
	elseif done == "Bought" then
		return (tonumber(localPlayer:GetAttribute(PlayerAttr.RunSpent)) or 0) > 0
	elseif done == "PhoneOpened" then
		return seen.cameras
	elseif done == "SensorPlaced" then
		if not seen.sensor and hasSensor() then
			seen.sensor = true
		end
		return seen.sensor
	elseif done == "ThiefSeen" then
		return (tonumber(GameState.get(Attr.ThievesSpawned)) or 0) > 0
	elseif done == "Arrested" then
		-- Первого вора (к нему вела стрелка) арестовал товарищ — шаг тоже выполнен: иначе в команде он висел бы
		-- без стрелки до конца ночи у всех, кто сам не успел арестовать (seen.firstArrested пишет tick)
		return seen.firstArrested or (tonumber(localPlayer:GetAttribute(PlayerAttr.RunArrests)) or 0) > 0
	elseif done == "WingOpen" then
		return anyWingOpen()
	elseif done == "HasTaser" then
		return localPlayer:GetAttribute(PlayerAttr.HasTaser) == true
	end
	return false -- Info: без галочки
end

---------------------------------------------------------------- шаги

local segmentIndex = 0 -- какая часть идёт (0 — никакая)
local stepIndex = 0 -- какой шаг части (больше числа шагов — часть пройдена)
local stepStartedAt = 0
local doneAt: number? = nil -- когда шаг выполнен (галочка)

local function roleApplies(step: Step): boolean
	return step.Role == nil or step.Role == GameState.roleOf(localPlayer)
end

local function nextApplicable(segment: number, from: number): number
	local steps = Settings.Segments[segment].Steps
	local index = from + 1
	while index <= #steps and not roleApplies(steps[index]) do
		index += 1
	end
	return index
end

local function segmentFor(phase: string, night: number): number
	for index, part in Settings.Segments do
		if part.Phase == phase and part.Night == night then
			return index
		end
	end
	return 0
end

local function startStep(index: number)
	stepIndex = index
	stepStartedAt = os.clock()
	doneAt = nil
	clearHintIcon()
end

local function resetRun()
	skipped = false
	seen.shop, seen.cameras, seen.sensor, seen.firstArrested = false, false, false, false
	firstThief = nil
	firstThiefChosen = false
	segmentIndex = 0
	stepIndex = 0
	doneAt = nil
	checkUntil = 0
	hideFx()
	clearHintIcon()
end

local function skip()
	if skipped or segmentIndex == 0 then
		return
	end
	skipped = true
	hideFx()
	clearHintIcon()
end

skipButton.root.Activated:Connect(skip)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed or input.KeyCode ~= Config.Keys.SkipTutorial then
		return
	end
	if skipButton.root.Visible then
		skip()
	end
end)

---------------------------------------------------------------- главный цикл

local lastPhase = ""
local accumulator = 0

-- Шаг, который сейчас показываем (nil — обучения сейчас нет)
local function currentStep(): Step?
	if segmentIndex == 0 then
		return nil
	end
	local steps = Settings.Segments[segmentIndex].Steps
	return steps[stepIndex]
end

local function active(): boolean
	return not skipped
		and localPlayer:GetAttribute(PlayerAttr.TutorialOff) ~= true
		and localPlayer:GetAttribute(PlayerAttr.InRound) == true
end

local function rootPart(): BasePart?
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function tick()
	local phase = GameState.phase()
	local night = tonumber(GameState.get(Attr.NightNumber)) or 1
	if phase ~= lastPhase then
		-- Новый забег (лобби или снова день 1 после Play again) — обучение с начала
		if phase == Phase.Lobby or (phase == Phase.Day and night == 1) then
			resetRun()
		end
		lastPhase = phase
	end

	local segment = if active() then segmentFor(phase, night) else 0
	if segment ~= segmentIndex then
		segmentIndex = segment
		if segment ~= 0 then
			startStep(nextApplicable(segment, 0))
		end
	end
	if phase == Phase.Night and night == 1 then
		trackFirstThief()
		local thief = firstThief
		if thief and thief.Parent and thief:GetAttribute(GameState.NpcAttr.AnimState) == GameState.ThiefAnim.Arrest then
			seen.firstArrested = true -- арестовал кто угодно из охраны
		end
	end

	local step = currentStep()
	if step then
		local now = os.clock()
		local root = rootPart()
		local target = if root then resolveTarget(step.Target, root.Position) else nil
		if not doneAt then
			local elapsed = now - stepStartedAt
			if step.Done == "Info" then
				if step.Seconds and elapsed >= step.Seconds then
					startStep(nextApplicable(segmentIndex, stepIndex))
				end
			elseif elapsed >= Settings.MinStepSeconds
				and (isDone(step, target, if root then root.Position else nil) or (step.Seconds ~= nil and elapsed >= step.Seconds))
			then
				doneAt = now
				doneSound:Play()
				showCheck(Settings.NextDelay)
			end
		elseif now - (doneAt :: number) >= Settings.NextDelay then
			local nextIndex = nextApplicable(segmentIndex, stepIndex)
			local steps = Settings.Segments[segmentIndex].Steps
			if nextIndex > #steps and segmentIndex == #Settings.Segments then
				showCheck(Settings.CompleteSeconds) -- всё обучение пройдено
			end
			startStep(nextIndex)
		end
	end
	skipButton.root.Visible = currentStep() ~= nil
end

RunService.Heartbeat:Connect(function(dt)
	accumulator += dt
	if accumulator < 0.1 then
		return
	end
	accumulator = 0
	tick()
end)

-- Стрелка у точки p, остриём к точке aim (картинка стрелки смотрит вправо).
local function placeArrow(p: Vector2, aim: Vector2)
	local d = aim - p
	arrow.Position = UDim2.fromOffset(p.X, p.Y)
	arrow.Rotation = math.deg(math.atan2(d.Y, d.X))
	arrow.Visible = true
end

-- Каждый кадр: стрелка прыгает и следует за целью, клавиша мигает
RunService.RenderStepped:Connect(function()
	local now = os.clock()
	if check.Visible and now >= checkUntil then
		check.Visible = false
	end
	local step = currentStep()
	local root = rootPart()
	local camera = Workspace.CurrentCamera
	if
		step == nil
		or root == nil
		or camera == nil
		or doneAt ~= nil
		or localPlayer:GetAttribute(PlayerAttr.ViewingCameras) == true
		or localPlayer:GetAttribute(PlayerAttr.ShopOpen) == true
	then
		hideFx()
		return
	end
	local current = step :: Step
	local bounce = math.abs(math.sin(now * math.pi / ArrowSettings.BounceSeconds)) * ArrowSettings.Bounce
	local viewport = camera.ViewportSize
	local center = viewport / 2
	local target = resolveTarget(current.Target, root.Position)

	-- Кнопка интерфейса: всегда (Button) или на телефоне, когда подошёл к цели или цели в мире нет (TouchButton)
	local buttonName = current.Button
	if not buttonName and touchOnly and current.TouchButton then
		local near = target == nil or flatDistance(root.Position, target.near) <= ArrowSettings.ButtonNear
		buttonName = if near then current.TouchButton else nil
	end
	local button = if buttonName then findButton(buttonName) else nil
	local anchor: Vector2 -- где стрелка; клавиша — дальше от цели
	local away: Vector2 -- направление от цели к стрелке
	if button then
		hintHolder.Visible = false
		local c = screenCenter(button)
		away = center - c
		away = if away.Magnitude > 1 then away.Unit else Vector2.new(-1, 0)
		local reach = math.max(button.AbsoluteSize.X, button.AbsoluteSize.Y) / 2 + ARROW * 0.6 + bounce
		anchor = c + away * reach
		placeArrow(anchor, c)
	elseif target then
		hintHolder.Visible = false
		local v = camera:WorldToViewportPoint(target.top)
		local point = Vector2.new(v.X, v.Y)
		local margin = ArrowSettings.EdgeMargin
		local onScreen = v.Z > 0 and point.X > margin and point.X < viewport.X - margin and point.Y > margin and point.Y < viewport.Y - margin
		if onScreen then
			-- над целью, остриём вниз
			away = Vector2.new(0, -1)
			anchor = point + away * (ARROW * 0.6 + bounce)
			placeArrow(anchor, point)
		else
			-- за краем экрана (или за спиной): у края, остриём к цели
			local d = point - center
			if v.Z <= 0 then
				d = -d
			end
			if d.Magnitude < 1 then
				d = Vector2.new(0, 1)
			end
			local half = center - Vector2.new(margin + ARROW / 2, margin + ARROW / 2)
			local scale = math.min(half.X / math.max(math.abs(d.X), 0.001), half.Y / math.max(math.abs(d.Y), 0.001))
			local edge = center + d * scale
			away = -d.Unit
			anchor = edge + away * bounce
			placeArrow(anchor, anchor - away * ARROW)
		end
	elseif current.Target == nil and current.Button == nil and current.Icon ~= "" then
		arrow.Visible = false
		keyHint.Visible = false
		showHintIcon(current.Icon)
		return
	else
		hideFx()
		return
	end

	-- Клавиша мигает рядом со стрелкой (дальше от цели)
	setKey(current.Key, current.Mouse)
	if keyHint.Visible then
		local spot = anchor + away * (ARROW * 0.5 + KEY * 0.7)
		spot = Vector2.new(
			math.clamp(spot.X, KEY, viewport.X - KEY * 2),
			math.clamp(spot.Y, KEY, viewport.Y - KEY)
		)
		keyHint.Position = UDim2.fromOffset(spot.X, spot.Y)
		local blink = math.sin(now * math.pi * 2 / ArrowSettings.BlinkSeconds) > 0
		keyScale.Scale = if blink then 1.12 else 1
		keyLabel.TextColor3 = if blink then Colors.Red else PixelIcon.Outline
	end
end)
