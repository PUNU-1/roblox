-- Contextual onboarding. Show one short action, credit actual play and leave the centre clear.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))
local UI = script.Parent:WaitForChild("UI")
local Guide = require(Shared:WaitForChild("TutorialGuide"))
local PixelWindow = require(UI:WaitForChild("PixelWindow"))
local MobileMenu = require(UI:WaitForChild("MobileMenu"))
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

local skipped = false
local guideGui = Theme.screenGui("GuideTicket", 3)
local card = Theme.new("Frame", {
	Name = "Lesson", AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, if touchOnly then 51 else 68),
	Size = UDim2.new(if touchOnly then 0.68 else 0.52, 0, 0, if touchOnly then Settings.TouchGuideHeight else Settings.GuideHeight),
	Visible = false, BackgroundTransparency = 1, Parent = guideGui,
}, { Theme.new("UISizeConstraint", { MaxSize = Vector2.new(Settings.GuideWidth, Settings.GuideHeight) }) })
-- Keep the right-hand two-column action panel clear on small desktop windows.
local function layoutGuide()
	local width = guideGui.AbsoluteSize.X
	if width <= 0 then return end
	if touchOnly then
		card.Size = UDim2.fromOffset(math.min(Settings.GuideWidth, math.max(210, width - 144)), Settings.TouchGuideHeight)
	else
		local narrow = width < 734
		card.Position = UDim2.new(0.5, 0, 0, if narrow then 212 else 68)
		card.Size = UDim2.fromOffset(math.min(Settings.GuideWidth, width - (if narrow then 40 else 448)), Settings.GuideHeight)
	end
end
layoutGuide()
guideGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutGuide)
Theme.ticket(card, Colors.Marble)
local badge = Theme.new("Frame", {
	Name = "Badge", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, -1),
	Size = UDim2.fromOffset(34, 34), BackgroundTransparency = 1, Parent = card,
})
local stepNumber = Theme.label({
	Position = UDim2.fromOffset(50, 4), Size = UDim2.new(1, -120, 0, 15), MaxTextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Colors.NavyLight, Parent = card,
})
local instruction = Theme.label({
	Position = UDim2.fromOffset(50, 18), Size = UDim2.new(1, -123, 1, -26), MaxTextSize = 17,
	TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Colors.Dark, Parent = card,
})
local skip: () -> ()
PixelButton.text({
	text = if touchOnly then "SKIP" else "K • SKIP", name = "SkipTutorial", color = Colors.Navy, textSize = 12,
	cell = 2, size = UDim2.fromOffset(57, if touchOnly then 42 else 36),
	anchor = Vector2.new(1, 0.5), position = UDim2.new(1, -10, 0.5, -1),
	parent = card, onActivated = function() skip() end,
})
local displayedIcon = ""
local function setBadge(name: string)
	if displayedIcon == name then return end
	displayedIcon = name
	badge:ClearAllChildren()
	local icon = PixelIcon.new(name, false, 2)
	icon.Size = UDim2.fromScale(1, 1)
	icon.Parent = badge
end

local doneSound = Instance.new("Sound")
doneSound.Name = "TutorialStepDone"
doneSound.SoundId = Settings.DoneSound
doneSound.Volume = Settings.DoneVolume
doneSound.Parent = SoundService
Theme.bindEffects(doneSound)

local function hideFx()
	arrow.Visible = false
	keyHint.Visible = false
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

-- Первый вор 1-й ночи: стрелка только к нему одному (решение 70 «без подсказок» — для остальных воров и ночей).
local firstThief: Model? = nil
local firstThiefChosen = false

local function trackFirstThief()
	if firstThiefChosen and firstThief and firstThief.Parent then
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
		return firstThiefChosen
	elseif done == "Arrested" then
		-- Первого вора (к нему вела стрелка) арестовал товарищ — шаг тоже выполнен: иначе в команде он висел бы
		-- без стрелки до конца ночи у всех, кто сам не успел арестовать (seen.firstArrested пишет tick)
		return seen.firstArrested or (tonumber(localPlayer:GetAttribute(PlayerAttr.RunArrests)) or 0) > 0
	elseif done == "WingOpen" then
		return anyWingOpen()
	end
	return false -- Info: без галочки
end

---------------------------------------------------------------- шаги

local steps: { Step } = {}
local stepIndex = 1
local lastPhase, lastNight = "", 0
local stage = ""
local elapsed = 0
local doneAt: number? = nil
local function currentStep(): Step?
	return steps[stepIndex]
end

local function resetStage()
	stage = ""
	steps = {}
	stepIndex, elapsed, doneAt = 1, 0, nil
	card.Visible = false
	hideFx()
end

function skip()
	skipped = true
	resetStage()
	localPlayer:SetAttribute("GuideShop", nil)
end

UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and card.Visible and input.KeyCode == Config.Keys.SkipTutorial then skip() end
end)

local function rootPart(): BasePart?
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function tickGuide(dt: number)
	local phase = GameState.phase()
	local night = tonumber(GameState.get(Attr.NightNumber)) or 1
	if phase ~= lastPhase or night ~= lastNight then
		if phase == Phase.Lobby or (phase == Phase.Day and night == 1) then
			skipped = false
			seen.shop, seen.cameras, seen.sensor, seen.firstArrested = false, false, false, false
			firstThief, firstThiefChosen = nil, false
		end
		lastPhase, lastNight = phase, night
	end
	if skipped or localPlayer:GetAttribute(PlayerAttr.TutorialOff) == true or localPlayer:GetAttribute(PlayerAttr.InRound) ~= true then
		if stage ~= "" then resetStage() end
		if localPlayer:GetAttribute("GuideShop") then localPlayer:SetAttribute("GuideShop", nil) end
		return
	end
	local role = GameState.roleOf(localPlayer)
	local closing = Guide.closing(phase, night, GameState.secondsLeft())
	local id = phase .. tostring(night) .. role .. (if closing then "Closing" else "")
	if id ~= stage then
		resetStage()
		stage = id
		steps = Guide.steps(phase, night, role)
		if closing then
			steps = {{Text = "Closing time! Return to the Mona Lisa.", Icon = "Painting", Target = "MonaLisa", Done = "Near"}}
		end
	end
	local step = currentStep()
	local shopping = localPlayer:GetAttribute(PlayerAttr.ShopOpen) == true
	local guidingShop = (step ~= nil and (step.Done == "ShopOpened" or step.Done == "Bought"))
		or (shopping and phase == Phase.Day and night == 1 and not closing and localPlayer:GetAttribute("GuideShop") == true)
	if (localPlayer:GetAttribute("GuideShop") == true) ~= guidingShop then
		localPlayer:SetAttribute("GuideShop", guidingShop)
	end
	if not step then
		card.Visible = false
		return
	end
	local cameras = localPlayer:GetAttribute(PlayerAttr.ViewingCameras) == true
	seen.shop = seen.shop or shopping
	seen.cameras = seen.cameras or cameras
	local root = rootPart()
	local paused = not root or localPlayer:GetAttribute(PlayerAttr.Downed) == true or PixelWindow.anyOpen()
	card.Visible = not paused and not shopping and not cameras and not MobileMenu.isOpen()
	if paused then return end
	if phase == Phase.Night and night == 1 then
		trackFirstThief()
		local thief = firstThief
		if thief and thief:GetAttribute(GameState.NpcAttr.AnimState) == GameState.ThiefAnim.Arrest then
			seen.firstArrested = true
		end
	end

	if card.Visible then elapsed += dt end
	local target = if root then resolveTarget(step.Target, root.Position) else nil
	local result = Guide.evaluate(step, elapsed, isDone(step, target, if root then root.Position else nil))
	if not doneAt and result == "done" then
		doneAt = os.clock()
		if card.Visible then doneSound:Play() end
	end
	if (doneAt and os.clock() - doneAt >= Settings.NextDelay) or (not doneAt and result == "advance") then
		stepIndex += 1
		elapsed, doneAt = 0, nil
		card.Visible = false
		return
	end
	if not card.Visible then return end
	setBadge(if doneAt then "Check" else step.Icon)
	local status = ("%s %d   /   %d of %d"):format(string.upper(phase), night, stepIndex, #steps)
	if target and root and not doneAt and (step.Done == "Near" or step.Done == "WingOpen") then
		status ..= ("   •   %d studs"):format(math.ceil(flatDistance(root.Position, target.near)))
	end
	stepNumber.Text = status
	local message = (if touchOnly then step.TouchText else nil) or step.Text
	if doneAt then
		message = if step.Done == "Arrested" then "Caught! The team stopped a thief."
			elseif step.Done == "WingOpen" then "Wing open! More visitors tomorrow."
			elseif step.Done == "Near" then "This painting must stay in the museum."
			elseif step.Done == "Bought" then "Your contribution counts!"
			elseif step.Done == "ThiefSeen" then "First thief spotted!" else "Done!"
	elseif step.Done == "Arrested" then
		local anim = firstThief and firstThief:GetAttribute(GameState.NpcAttr.AnimState)
		if anim == GameState.ThiefAnim.Tackled or anim == GameState.ThiefAnim.Stunned then
			message = if touchOnly then "Tap ARREST now!" else "Press F again to arrest!"
		elseif not target then
			message = "Watch the painting. Stay near your team."
		end
	elseif step.Done == "WingOpen" and (tonumber(localPlayer:GetAttribute(PlayerAttr.Money)) or 0) == 0 then
		message = "Wait for ticket money or let your team help."
	end
	instruction.Text = message
end

local accumulator = 0
RunService.Heartbeat:Connect(function(dt)
	accumulator += dt
	if accumulator >= 0.1 then
		tickGuide(accumulator)
		accumulator = 0
	end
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
	local step = currentStep()
	local root = rootPart()
	local camera = Workspace.CurrentCamera
	if
		(not card.Visible and not (MobileMenu.isOpen() and step and step.Button == "Shop"))
		or step == nil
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
	if not buttonName and target and touchOnly and current.TouchButton then
		local near = flatDistance(root.Position, target.near) <= ArrowSettings.ButtonNear
		buttonName = if near then current.TouchButton else nil
	end
	local button = if buttonName then findButton(buttonName) else nil
	local anchor: Vector2 -- где стрелка; клавиша — дальше от цели
	local away: Vector2 -- направление от цели к стрелке
	if button then
		local c = screenCenter(button)
		away = center - c
		away = if away.Magnitude > 1 then away.Unit else Vector2.new(-1, 0)
		local reach = math.max(button.AbsoluteSize.X, button.AbsoluteSize.Y) / 2 + ARROW * 0.6 + bounce
		anchor = c + away * reach
		placeArrow(anchor, c)
	elseif target then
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
	else
		hideFx()
		return
	end

	-- Клавиша мигает рядом со стрелкой (дальше от цели)
	setKey(current.Key, current.Mouse)
	if keyHint.Visible then
		local spot = anchor + away * (ARROW * 0.5 + KEY * 0.7)
		spot = Vector2.new(
			math.clamp(spot.X, KEY, math.max(KEY, viewport.X - KEY * 2)),
			math.clamp(spot.Y, KEY, math.max(KEY, viewport.Y - KEY))
		)
		keyHint.Position = UDim2.fromOffset(spot.X, spot.Y)
		local blink = math.sin(now * math.pi * 2 / ArrowSettings.BlinkSeconds) > 0
		keyScale.Scale = if blink then 1.12 else 1
		keyLabel.TextColor3 = if blink then Colors.Red else PixelIcon.Outline
	end
end)
