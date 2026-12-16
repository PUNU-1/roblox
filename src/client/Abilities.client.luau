-- Умения классов на экране (блок 5). Клиент только показывает и просит — решает сервер (AbilityService).
--  • Кнопка умения справа внизу: 3D-картинка класса, название, клавиша, полоска перезарядки.
--    На компьютере — клавиша (Shift, G), на телефоне — кнопка на экране (ContextActionService).
--  • Рывок патруля: свой вид шире, полосы скорости по краям экрана, свист ветра;
--    у других патрульных в рывке — пыль из-под ног и белый шлейф.
--  • Датчики техников: раскладываются на полу, лампочка мигает зелёным; вор рядом — у всей охраны на смене
--    писк, стрелка к датчику вокруг прицела и метка MOTION! над датчиком сквозь стены, по полу бежит волна.
--  • Техник перезапускает камеры у рубильника CAMERA RESET без удержания.
--  • Собаки кинологов ходят, сидят и лают (DogAnimator); у хозяина кнопка умения краснеет: «THIEF NEAR!».

local ContextActionService = game:GetService("ContextActionService")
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
local PixelIcon = require(UI:WaitForChild("PixelIcon"))
local ClassCards = require(UI:WaitForChild("ClassCards"))
local TouchButtons = require(UI:WaitForChild("TouchButtons"))
local Mobile = require(UI:WaitForChild("Mobile"))
local DogAnimator = require(script.Parent:WaitForChild("DogAnimator"))

local PlayerAttr = GameState.PlayerAttr
local Role = GameState.Role
local Classes = Config.Classes
local Colors = Theme.Colors

local localPlayer = Players.LocalPlayer
local touchOnly = Theme.touchOnly()
local useRemote = Remotes.get(Remotes.Names.UseAbility)

local ABILITY_ACTION = "ClassAbility"

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function number(player: Player, attr: string): number
	return tonumber(player:GetAttribute(attr)) or 0
end

local function onShift(): boolean
	local phase = GameState.phase()
	return localPlayer:GetAttribute(PlayerAttr.InRound) == true and (phase == GameState.Phase.Day or phase == GameState.Phase.Night)
end

local function viewing(): boolean
	return localPlayer:GetAttribute(PlayerAttr.ViewingCameras) == true
end

local function blocked(): boolean
	return viewing() or localPlayer:GetAttribute(PlayerAttr.Downed) == true or number(localPlayer, PlayerAttr.KnockedUntil) > now()
end

local function myInfo(): { [string]: any }
	return GameState.classInfo(GameState.roleOf(localPlayer)) or (Classes :: any)[Classes.Default]
end

local function isDashAbility(ability: any): boolean
	return ability == "Dash" or ability == "SprintPlus"
end

local function isSprintRole(role: string): boolean
	return role == Role.Patrol or role == Role.Scout
end

local function cooldownTotal(info: { [string]: any }): number
	return tonumber(info.SprintCooldown) or tonumber(info.Cooldown) or 1
end

local function touchIconFor(ability: any): string
	-- Этап 11, U6: та же 2D-иконка, что на компьютере (Config.PixelUI.Real.Abilities)
	local mapped = Config.PixelUI.Real.Abilities[tostring(ability)]
	if typeof(mapped) == "string" then
		return mapped
	end
	if ability == "SprintPlus" then
		return "Scout"
	elseif ability == "Sensor" then
		return "Sensor"
	elseif ability == "Mark" then
		return "Detective"
	elseif ability == "Safe" then
		return "Keeper"
	end
	return "Dash"
end

local function touchLabelFor(info: { [string]: any }): string
	if info.Ability == "Sensor" then
		return "SENSOR"
	end
	return tostring(info.AbilityTitle or "ABILITY")
end

local function playSound(id: string, volume: number, speed: number, parent: Instance)
	if id == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = volume
	sound.PlaybackSpeed = speed
	sound.Parent = parent
	Theme.bindEffects(sound)
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	sound:Play()
	task.delay(4, function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
end

---------------------------------------------------------------- кнопка умения

local gui = Theme.screenGui("Abilities", 2)

-- Телефон (этап 8, блок Q): умение с клавишей — круглая кнопка справа (место Ability, TouchButtons), телефон оператора —
-- там же (CameraController). Этот квадрат с картинкой на телефоне виден только у классов без кнопки (кинолог,
-- штурмовик): в том же месте Ability, подпись — слева от него (под ним — маленькая R).
local SIZE = if touchOnly then Config.Mobile.AbilitySize else 88
local widget = Theme.new("Frame", {
	Name = "Ability",
	AnchorPoint = if touchOnly then Vector2.new(1, 0) else Vector2.new(1, 1),
	-- компьютер: справа внизу над патронами; телефон: справа под деньгами и кнопкой SHOP (внизу справа — кнопки на экране)
	Position = if touchOnly then UDim2.new(1, -12, 0, 136) else UDim2.new(1, -20, 1, -96),
	Size = UDim2.fromOffset(SIZE + 40, SIZE + 30),
	BackgroundTransparency = 1,
	Visible = false,
	Parent = gui,
})
local square = Theme.new("Frame", {
	Name = "Square",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, 0),
	Size = UDim2.fromOffset(SIZE, SIZE),
	BackgroundColor3 = Colors.Navy,
	BackgroundTransparency = 0.15,
	ClipsDescendants = true,
	Parent = widget,
}, { Theme.corner(16) })
local squareScale = Theme.new("UIScale", { Parent = square })
local squareStroke = Theme.stroke(Colors.Turquoise, 2.5)
squareStroke.Parent = square
local glow = Theme.new("Frame", {
	Name = "Glow",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.8, 0.8),
	BackgroundColor3 = Colors.Turquoise,
	BackgroundTransparency = 0.75,
	Parent = square,
}, { Theme.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }) })
local viewport = Theme.new("ViewportFrame", {
	Name = "Picture",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Ambient = Color3.fromRGB(150, 150, 165),
	LightColor = Color3.fromRGB(255, 246, 230),
	LightDirection = Vector3.new(-0.6, -1, -0.8),
	ZIndex = 2,
	Parent = square,
})
local viewportCamera = Instance.new("Camera")
viewportCamera.Parent = viewport
viewport.CurrentCamera = viewportCamera
-- Этап 11, U6 (решение 137): понятная 2D-иконка умения (Config.PixelUI.Real.Abilities) вместо крутящейся 3D-картинки.
-- 3D-картинка остаётся запасной, если умению не назначена иконка.
local iconHolder = Theme.new("Frame", {
	Name = "AbilityIcon",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.78, 0.78),
	BackgroundTransparency = 1,
	ZIndex = 2,
	Parent = square,
})
-- Клавиша умения в углу кнопки (на компьютере; square стоит по центру widget со смещением 0.5)
local keyCap = Theme.new("Frame", {
	Name = "KeyCap",
	AnchorPoint = Vector2.new(0, 0),
	Position = UDim2.new(0.5, -SIZE / 2 - 8, 0, -8),
	Size = UDim2.fromOffset(34, 26),
	BackgroundColor3 = Color3.fromHex("D9DEE7"),
	Visible = false,
	ZIndex = 6,
	Parent = widget,
}, { Theme.corner(6), Theme.stroke(Colors.Dark, 2) })
local keyCapLabel = Theme.label({ Size = UDim2.fromScale(1, 1), TextColor3 = Colors.Dark, MaxTextSize = 14, ZIndex = 7, Parent = keyCap })
-- Полоска перезарядки под кнопкой: заполняется, пока умение заряжается; полная и зелёная — готово
local cooldownBar = Theme.new("Frame", {
	Name = "CooldownBar",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, SIZE + 2),
	Size = UDim2.fromOffset(SIZE, 7),
	BackgroundColor3 = Colors.Dark,
	BackgroundTransparency = 0.2,
	ZIndex = 3,
	Parent = widget,
}, { Theme.corner(4) })
local cooldownFill = Theme.new("Frame", {
	Name = "Fill",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Colors.Green,
	BorderSizePixel = 0,
	ZIndex = 4,
	Parent = cooldownBar,
}, { Theme.corner(4) })

-- Перезарядка: тёмная шторка сверху вниз и секунды
local cooldownShade = Theme.new("Frame", {
	Name = "Cooldown",
	Size = UDim2.fromScale(1, 0),
	BackgroundColor3 = Colors.Dark,
	BackgroundTransparency = 0.3,
	BorderSizePixel = 0,
	ZIndex = 3,
	Parent = square,
})
local cooldownLabel = Theme.label({ Size = UDim2.fromScale(1, 1), MaxTextSize = 34, ZIndex = 4, Visible = false, Parent = square })
Theme.new("UIStroke", { Color = Colors.Dark, Thickness = 2, Parent = cooldownLabel })
-- Умение действует (рывок): полоска внизу тает
local activeBar = Theme.new("Frame", {
	Name = "Active",
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.fromScale(0, 1),
	Size = UDim2.new(1, 0, 0, 6),
	BackgroundColor3 = Colors.Turquoise,
	BorderSizePixel = 0,
	Visible = false,
	ZIndex = 4,
	Parent = square,
})
-- Сколько ещё раз этой ночью (датчики техника)
local chargesBadge = Theme.new("Frame", {
	Name = "Charges",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -4, 0, 4),
	Size = UDim2.fromOffset(22, 22),
	BackgroundColor3 = Colors.Gold,
	Visible = false,
	ZIndex = 5,
	Parent = square,
}, { Theme.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }) })
local chargesLabel = Theme.label({ Size = UDim2.fromScale(1, 1), TextColor3 = Colors.Navy, MaxTextSize = 16, ZIndex = 5, Parent = chargesBadge })
local usedLabel = Theme.label({ Size = UDim2.fromScale(1, 0.4), Position = UDim2.fromScale(0, 0.3), Text = "USED", MaxTextSize = 22, ZIndex = 4, Visible = false, Parent = square })
Theme.new("UIStroke", { Color = Colors.Dark, Thickness = 2, Parent = usedLabel })

local nameLabel = Theme.label({
	AnchorPoint = if touchOnly then Vector2.new(1, 0.5) else Vector2.new(0.5, 0),
	Position = if touchOnly then UDim2.new(0.5, -SIZE / 2 - 6, 0, SIZE / 2) else UDim2.new(0.5, 0, 0, SIZE + 11),
	Size = if touchOnly then UDim2.fromOffset(150, 22) else UDim2.new(1, 0, 0, 22),
	TextXAlignment = if touchOnly then Enum.TextXAlignment.Right else Enum.TextXAlignment.Center,
	RichText = true,
	MaxTextSize = 16,
	Parent = widget,
})
Theme.new("UIStroke", { Color = Colors.Dark, Thickness = 2, Parent = nameLabel })

-- Короткая подсказка над кнопкой («Stand up to dash»)
local toast = Theme.label({
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, 0, 0, -6),
	Size = UDim2.fromOffset(260, 22),
	Font = Theme.BodyFont,
	TextColor3 = Colors.Gold,
	TextXAlignment = Enum.TextXAlignment.Right,
	MaxTextSize = 16,
	Visible = false,
	Parent = widget,
})
Theme.new("UIStroke", { Color = Colors.Dark, Thickness = 2, Parent = toast })
local toastToken = 0

local function showToast(text: string)
	toastToken += 1
	local token = toastToken
	toast.Text = text
	toast.Visible = true
	task.delay(1.6, function()
		if toastToken == token then
			toast.Visible = false
		end
	end)
end

local function bump(scale: number)
	squareScale.Scale = scale
	TweenService:Create(squareScale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

local shownRole = ""
local pictureModel: Model? = nil
local pictureBase = CFrame.identity
local pictureAngle = 0

local function setWidgetRole(role: string)
	if role == shownRole then
		return
	end
	shownRole = role
	local info = myInfo()
	local color: Color3 = info.Color
	squareStroke.Color = color
	glow.BackgroundColor3 = color
	activeBar.BackgroundColor3 = color
	if pictureModel then
		pictureModel:Destroy()
		pictureModel = nil
	end
	iconHolder:ClearAllChildren()
	local iconName = Config.PixelUI.Real.Abilities[tostring(info.Ability)]
	if typeof(iconName) == "string" then
		local icon = PixelIcon.new(iconName, true, 3)
		icon.Size = UDim2.fromScale(1, 1)
		icon.Parent = iconHolder
		viewport.Visible = false
	else
		viewport.Visible = true
		local model = ClassCards.picture(role)
		model.Parent = viewport
		ClassCards.frameCamera(viewportCamera, model)
		pictureModel = model
		pictureBase = model.WorldPivot
	end
	local key = tostring(info.KeyLabel or "")
	keyCap.Visible = key ~= "" and not touchOnly
	keyCapLabel.Text = string.upper(key)
	keyCap.Size = UDim2.fromOffset(math.max(34, 12 + 10 * #key), 26)
end

-- Подпись под кнопкой: «[SHIFT] DASH»; у кинолога, когда собака чует вора, — «THIEF NEAR!»
local function abilityCaption(info: { [string]: any }, dogAlert: boolean): string
	if dogAlert then
		return '<font color="#FF5A5A">THIEF NEAR!</font>'
	end
	local key = tostring(info.KeyLabel or "")
	local title = tostring(info.AbilityTitle)
	if key ~= "" and not touchOnly then
		return ('<font color="#D4A93A">[%s]</font> %s'):format(string.upper(key), title)
	end
	return title
end

local readyFlashFor = 0 -- когда перезарядка кончилась — кнопка вспыхивает

if touchOnly then
	local widgetScale = Theme.new("UIScale", { Parent = widget })
	widget.AnchorPoint = Vector2.new(0.5, 0)
	Mobile.bind(function()
		local slot = Mobile.slot("Ability")
		widgetScale.Scale = Mobile.scale()
		widget.Position = UDim2.fromOffset(math.floor(slot.center.X), math.floor(slot.center.Y - slot.size / 2))
	end)
end

local function refreshWidget(dt: number)
	local show = onShift() and not viewing()
	if touchOnly then
		local touchInfo = myInfo()
		show = show and touchInfo.Keys == nil and touchInfo.Ability ~= "Phone" and localPlayer:GetAttribute(PlayerAttr.Spectating) ~= true
	end
	widget.Visible = show
	if not show then
		return
	end
	local role = GameState.roleOf(localPlayer)
	setWidgetRole(role)
	local info = myInfo()
	local t = now()
	local readyAt = number(localPlayer, PlayerAttr.AbilityReadyAt)
	local activeUntil = number(localPlayer, PlayerAttr.AbilityUntil)
	local active = activeUntil > t and (isDashAbility(info.Ability) or info.Ability == "Safe")
	local cooling = readyAt > t and not active

	activeBar.Visible = active
	if active then
		local activeTotal = math.max(0.1, tonumber(if isDashAbility(info.Ability) then info.SprintSeconds else info.CastSeconds) or 1)
		activeBar.Size = UDim2.new(math.clamp((activeUntil - t) / activeTotal, 0, 1), 0, 0, 6)
	end
	local total = cooldownTotal(info)
	cooldownShade.Size = UDim2.fromScale(1, if cooling then math.clamp((readyAt - t) / total, 0, 1) else (if active then 1 else 0))
	cooldownShade.BackgroundTransparency = if active then 0.75 else 0.3
	cooldownLabel.Visible = cooling and readyAt - t > 0.95
	cooldownLabel.Text = tostring(math.ceil(readyAt - t))
	-- полоска под кнопкой: сколько уже зарядилось
	local charged = if cooling then 1 - math.clamp((readyAt - t) / total, 0, 1) else 1
	cooldownFill.Size = UDim2.fromScale(charged, 1)
	cooldownFill.BackgroundColor3 = if cooling then Colors.Gold else Colors.Green

	if cooling then
		readyFlashFor = 1
	elseif readyFlashFor > 0 then
		readyFlashFor = 0
		bump(1.15)
	end

	local usesCharges = info.Ability == "Sensor"
	local charges = number(localPlayer, PlayerAttr.AbilityCharges)
	chargesBadge.Visible = usesCharges and charges > 0
	chargesLabel.Text = tostring(charges)
	usedLabel.Visible = usesCharges and charges <= 0
	if usesCharges and charges <= 0 then
		cooldownShade.Size = UDim2.fromScale(1, 1)
	end

	-- Кинолог: собака чует вора — кнопка мигает красным
	local dogAlert = role == Role.DogHandler and DogAnimator.ownAlert(localPlayer.UserId)
	nameLabel.Text = abilityCaption(info, dogAlert)
	if dogAlert then
		local pulse = 0.5 + 0.5 * math.sin(t * 10)
		squareStroke.Color = Classes.Sensor.AlarmColor
		squareStroke.Thickness = 2.5 + 1.5 * pulse
		glow.BackgroundColor3 = Classes.Sensor.AlarmColor
	else
		squareStroke.Color = info.Color
		squareStroke.Thickness = 2.5
		glow.BackgroundColor3 = info.Color
	end

	if pictureModel then
		pictureAngle += dt * (if active or dogAlert then 4 else 0.6)
		pictureModel:PivotTo(pictureBase * CFrame.Angles(0, pictureAngle, 0))
	end
end

---------------------------------------------------------------- нажатие

-- Прогресс-бар укрытия экспоната в сейф (Keeper, 2 сек)
local safePanel = Theme.new("Frame", {
	Name = "SafeProgress",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0.62, 0),
	Size = UDim2.fromOffset(220, 34),
	BackgroundColor3 = Colors.Dark,
	BackgroundTransparency = 0.2,
	Visible = false,
	ZIndex = 4,
	Parent = gui,
}, { Theme.corner(10), Theme.stroke(Classes.Keeper.Color, 2) })
local safeFill = Theme.new("Frame", {
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = Classes.Keeper.Color,
	ZIndex = 4,
	Parent = safePanel,
}, { Theme.corner(10) })
Theme.label({
	Size = UDim2.fromScale(1, 1),
	Text = "HIDING IN SAFE...",
	MaxTextSize = 16,
	ZIndex = 5,
	Parent = safePanel,
})

local function updateSafeBar()
	local info = myInfo()
	local t = now()
	local untilTime = number(localPlayer, PlayerAttr.AbilityUntil)
	local casting = onShift() and not viewing() and info.Ability == "Safe" and untilTime > t
	safePanel.Visible = casting
	if casting then
		local total = math.max(0.1, tonumber(info.CastSeconds) or 2)
		safeFill.Size = UDim2.fromScale(math.clamp(1 - (untilTime - t) / total, 0, 1), 1)
	end
end

local INACTIVE_THIEF_ANIM: { [string]: boolean } = {
	[GameState.ThiefAnim.Arrest] = true,
	[GameState.ThiefAnim.Surrender] = true,
	[GameState.ThiefAnim.Knockout] = true,
}

local function hasLookedThief(origin: Vector3, dir: Vector3, range: number, minDot: number): boolean
	local folder = Workspace:FindFirstChild(MapSchema.Thieves)
	if not folder then
		return false
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local ignore: { Instance } = { folder }
	for _, name in { MapSchema.Tourists, MapSchema.Dogs, MapSchema.Sensors } do
		local found = Workspace:FindFirstChild(name)
		if found then
			table.insert(ignore, found)
		end
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignore

	for _, model in folder:GetChildren() do
		if model:IsA("Model") and model:GetAttribute(GameState.ThiefAttr.Surrendered) ~= true and model:GetAttribute(GameState.ThiefAttr.FakeAlarm) ~= true then
			local state = model:GetAttribute(GameState.NpcAttr.AnimState)
			local head = model:FindFirstChild("Head")
			local root = model:FindFirstChild("HumanoidRootPart")
			local aim = if head and head:IsA("BasePart") then head else (if root and root:IsA("BasePart") then root else nil)
			if aim and not (typeof(state) == "string" and INACTIVE_THIEF_ANIM[state]) then
				local offset = aim.Position - origin
				local dist = offset.Magnitude
				if dist > 0.1 and dist <= range and dir:Dot(offset.Unit) >= minDot then
					if Workspace:Raycast(origin, offset, params) == nil then
						return true
					end
				end
			end
		end
	end
	return false
end

local function checkSafeExhibit(range: number): (boolean, string?)
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local map = Workspace:FindFirstChild(MapSchema.Root)
	local exhibits = map and map:FindFirstChild(MapSchema.Exhibits)
	if not (root and root:IsA("BasePart") and exhibits) then
		return false, "Stand near a bought exhibit"
	end
	local t = now()
	local bestOk = false
	local bestDist = range
	local reason: string? = nil
	for _, child in exhibits:GetChildren() do
		if child:IsA("PVInstance") then
			local pos = child:GetPivot().Position
			local dist = (pos - root.Position).Magnitude
			if dist <= range then
				if child.Name == MapSchema.Models.MonaLisa then
					if not reason then
						reason = "Can't hide Mona Lisa"
					end
				elseif (tonumber(child:GetAttribute(GameState.ExhibitAttr.SafeUntil)) or 0) > t then
					if not reason then
						reason = "Already in a safe"
					end
				elseif dist <= bestDist then
					bestOk = true
					bestDist = dist
				end
			end
		end
	end
	if bestOk then
		return true, nil
	end
	return false, reason or "Stand near a bought exhibit"
end

local lastRequest = 0

local function tryUse()
	local info = myInfo()
	local ability = info.Ability
	if not onShift() or blocked() then
		return
	end
	local t = now()
	if t - lastRequest < 0.25 then
		return
	end
	if number(localPlayer, PlayerAttr.AbilityReadyAt) > t + Classes.AbilitySlack then
		bump(0.9)
		return
	end
	if isDashAbility(ability) and localPlayer:GetAttribute(PlayerAttr.Crouch) == true then
		showToast(if touchOnly then "Stand up to dash" else "Stand up to dash (C)")
		bump(0.9)
		return
	end
	if ability == "Sensor" and number(localPlayer, PlayerAttr.AbilityCharges) <= 0 then
		showToast("No sensors left tonight")
		bump(0.9)
		return
	end
	if ability == "Mark" then
		if GameState.phase() ~= GameState.Phase.Night then
			showToast("Night only")
			bump(0.9)
			return
		end
		local camera = Workspace.CurrentCamera
		local character = localPlayer.Character
		local head = character and character:FindFirstChild("Head")
		local origin = if head and head:IsA("BasePart") then head.Position elseif camera then camera.CFrame.Position else nil
		local dir = if camera then camera.CFrame.LookVector else nil
		if not (origin and dir) or not hasLookedThief(origin, dir, info.MarkRange, info.MinAimDot) then
			showToast("No thief in sight")
			bump(0.9)
			return
		end
		lastRequest = t
		useRemote:FireServer(ability, dir)
		return
	end
	if ability == "Safe" then
		if number(localPlayer, PlayerAttr.AbilityUntil) > t then
			return
		end
		local ok, reason = checkSafeExhibit(info.Range)
		if not ok then
			showToast(reason or "Stand near a bought exhibit")
			bump(0.9)
			return
		end
	end
	lastRequest = t
	useRemote:FireServer(ability)
end

local function onAbilityAction(_name: string, state: Enum.UserInputState)
	if state == Enum.UserInputState.Begin then
		tryUse()
	end
	return Enum.ContextActionResult.Sink
end

-- На телефоне — пиксельная кнопка умения справа внизу (этап 5, блок D; раньше — кнопка ContextActionService).
-- На ней видна перезарядка: вместо названия — секунды, у датчика без зарядов — USED.
local touchButton: TouchButtons.TouchButton? = nil
if touchOnly then
	touchButton = TouchButtons.new({
		place = "Ability",
		icon = "Dash",
		label = "DASH",
		onActivated = tryUse,
	})
end

local boundRole: string? = nil

local function refreshTouchButton()
	local button = touchButton
	if not button then
		return
	end
	-- Открыт экран камер (пульт) — на этом месте кнопка CLOSE телефона (CameraController)
	button.setVisible(boundRole ~= nil and localPlayer:GetAttribute(PlayerAttr.ViewingCameras) ~= true and localPlayer:GetAttribute(PlayerAttr.Spectating) ~= true)
	local info = myInfo()
	local title = touchLabelFor(info)
	local t = now()
	local readyAt = number(localPlayer, PlayerAttr.AbilityReadyAt)
	local activeUntil = number(localPlayer, PlayerAttr.AbilityUntil)
	local active = activeUntil > t and (isDashAbility(info.Ability) or info.Ability == "Safe")
	local cooling = readyAt > t and not active
	local progress: number? = nil
	if info.Ability == "Sensor" and number(localPlayer, PlayerAttr.AbilityCharges) <= 0 then
		title = "USED"
	elseif active then
		if info.Ability == "Safe" then
			title = ("%dS"):format(math.ceil(activeUntil - t))
		end
		local activeTotal = math.max(0.1, tonumber(if isDashAbility(info.Ability) then info.SprintSeconds else info.CastSeconds) or 1)
		progress = math.clamp((activeUntil - t) / activeTotal, 0, 1)
	elseif cooling then
		title = ("%dS"):format(math.ceil(readyAt - t))
		progress = 1 - math.clamp((readyAt - t) / cooldownTotal(info), 0, 1)
	end
	button.setLabel(title)
	button.setProgress(progress)
end

-- Клавиша умения работает только на смене и только у классов с клавишей (Shift / G)
local function refreshBinding()
	local info = myInfo()
	local want: string? = if onShift() and info.Keys ~= nil then GameState.roleOf(localPlayer) else nil
	if want == boundRole then
		return
	end
	if boundRole then
		ContextActionService:UnbindAction(ABILITY_ACTION)
	end
	boundRole = want
	if want then
		ContextActionService:BindActionAtPriority(ABILITY_ACTION, onAbilityAction, false, Enum.ContextActionPriority.High.Value, table.unpack(info.Keys))
	end
	local button = touchButton
	if button then
		button.setIcon(touchIconFor(info.Ability))
	end
end

---------------------------------------------------------------- рывок: свой экран

local speedLines = Theme.new("Frame", {
	Name = "SpeedLines",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 0,
	Parent = gui,
})

type Streak = { frame: Frame, angle: number, radius: number, speed: number, length: number }
local streaks: { Streak } = {}
for index = 1, 22 do
	local frame = Theme.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Colors.White,
		BorderSizePixel = 0,
		BackgroundTransparency = 1,
		Parent = speedLines,
	})
	table.insert(streaks, { frame = frame, angle = index / 22 * math.pi * 2, radius = math.random(), speed = 0, length = 0 })
end

local function respawnStreak(streak: Streak)
	streak.angle = math.random() * math.pi * 2
	streak.radius = 0.55 + math.random() * 0.15
	streak.speed = 0.9 + math.random() * 0.8
	streak.length = 50 + math.random() * 90
	streak.frame.Size = UDim2.fromOffset(streak.length, if math.random() < 0.3 then 3 else 2)
end

for _, streak in streaks do
	respawnStreak(streak)
	streak.radius = 0.55 + math.random() * 0.45
end

local fovKick = 0 -- насколько сейчас шире свой вид
local dashFxStarted = false

local function updateDashScreen(dt: number)
	local t = now()
	local info = myInfo()
	local dashing = isDashAbility(info.Ability) and number(localPlayer, PlayerAttr.AbilityUntil) > t and onShift()
	if dashing and not dashFxStarted then
		dashFxStarted = true
		playSound(Config.Sounds.Dash, Config.Sounds.DashVolume, Config.Sounds.DashSpeed, gui)
	elseif not dashing then
		dashFxStarted = false
	end

	-- Свой вид шире, пока рывок (камеры и пульт задают свой угол сами — тогда не трогаем)
	local camera = Workspace.CurrentCamera
	local maxKick = tonumber(info.FovKick) or Classes.Patrol.FovKick
	local target = if dashing and not viewing() then maxKick else 0
	local before = fovKick
	fovKick += (target - fovKick) * math.min(1, dt * (if target > fovKick then 10 else 4))
	if camera and not viewing() and (fovKick > 0.01 or before > 0.01) then
		camera.FieldOfView = Config.Players.FieldOfView + (if fovKick > 0.01 then fovKick else 0)
	end

	-- Полосы скорости летят от центра к краям
	local strength = fovKick / math.max(1, maxKick)
	speedLines.Visible = strength > 0.02
	if not speedLines.Visible then
		return
	end
	local size = speedLines.AbsoluteSize
	local half = math.max(size.X, size.Y) * 0.5
	for _, streak in streaks do
		streak.radius += dt * streak.speed
		if streak.radius > 1.15 then
			respawnStreak(streak)
		end
		local r = streak.radius * half
		streak.frame.Position = UDim2.new(0.5, math.cos(streak.angle) * r, 0.5, math.sin(streak.angle) * r)
		streak.frame.Rotation = math.deg(streak.angle)
		local fade = math.clamp((streak.radius - 0.55) / 0.2, 0, 1) * math.clamp((1.15 - streak.radius) / 0.2, 0, 1)
		streak.frame.BackgroundTransparency = 1 - 0.55 * fade * strength
	end
end

---------------------------------------------------------------- рывок: другие патрульные

type DashFx = { attachments: { Attachment }, dust: ParticleEmitter, trail: Trail, root: BasePart }
local dashFx: { [Player]: DashFx } = {}

local function removeDashFx(player: Player)
	local fx = dashFx[player]
	if fx then
		for _, attachment in fx.attachments do
			attachment:Destroy()
		end
		dashFx[player] = nil
	end
end

local function addDashFx(player: Player, root: BasePart, roleColor: Color3)
	local feet = Instance.new("Attachment")
	feet.Name = "DashFeet"
	feet.Position = Vector3.new(0, -root.Size.Y / 2 - 2, 0.4)
	feet.Parent = root
	local top = Instance.new("Attachment")
	top.Name = "DashTrailTop"
	top.Position = Vector3.new(0, 1, 0.35)
	top.Parent = root
	local bottom = Instance.new("Attachment")
	bottom.Name = "DashTrailBottom"
	bottom.Position = Vector3.new(0, -1.2, 0.35)
	bottom.Parent = root

	local dust = Instance.new("ParticleEmitter")
	dust.Name = "DashDust"
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.Color = ColorSequence.new(Color3.fromHex("D8CCB4"))
	dust.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1.8) })
	dust.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
	dust.Lifetime = NumberRange.new(0.35, 0.6)
	dust.Speed = NumberRange.new(1.5, 3.5)
	dust.SpreadAngle = Vector2.new(35, 35)
	dust.Rate = 26
	dust.LightInfluence = 0.6
	dust.Parent = feet

	local trail = Instance.new("Trail")
	trail.Name = "DashTrail"
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.Color = ColorSequence.new(Colors.White, roleColor)
	trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
	trail.Lifetime = 0.22
	trail.LightEmission = 0.6
	trail.FaceCamera = true
	trail.Parent = top

	dashFx[player] = { attachments = { feet, top, bottom }, dust = dust, trail = trail, root = root }
end

local function updateOthersDash()
	local t = now()
	for _, player in Players:GetPlayers() do
		if player ~= localPlayer then
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local otherRole = GameState.roleOf(player)
			local dashing = root ~= nil and root:IsA("BasePart") and isSprintRole(otherRole) and number(player, PlayerAttr.AbilityUntil) > t
			local fx = dashFx[player]
			if fx and (not dashing or fx.root ~= root or not fx.root.Parent) then
				removeDashFx(player)
				fx = nil
			end
			if dashing and not fx and root and root:IsA("BasePart") then
				local otherInfo = GameState.classInfo(otherRole)
				addDashFx(player, root, if otherInfo then otherInfo.Color else Classes.Patrol.Color)
			end
			local current = dashFx[player]
			if current then
				local moving = current.root.AssemblyLinearVelocity.Magnitude > 8
				current.dust.Enabled = moving
				current.trail.Enabled = moving
			end
		end
	end
end

Players.PlayerRemoving:Connect(removeDashFx)

---------------------------------------------------------------- датчики движения техников

local SensorSettings = Classes.Sensor
local SensorAttr = GameState.SensorAttr

local arrowLayer = Theme.new("Frame", {
	Name = "SensorArrows",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	ZIndex = 6,
	Parent = gui,
})

type SensorView = {
	model: Model,
	root: BasePart,
	lamp: BasePart?,
	light: PointLight?,
	dashes: { BasePart },
	pivot: CFrame,
	placedAt: number,
	pingAt: number,
	arrow: Frame,
	arrowScale: UIScale,
	arrowText: TextLabel,
	marker: BillboardGui,
	markerText: TextLabel,
	connection: RBXScriptConnection,
}
local sensorViews: { [Model]: SensorView } = {}

local function beep()
	for index = 0, SensorSettings.Beeps - 1 do
		task.delay(index * SensorSettings.BeepGap, function()
			playSound(Config.Sounds.SensorBeep, Config.Sounds.SensorBeepVolume, Config.Sounds.SensorBeepSpeed, gui)
		end)
	end
end

-- Волна по полу от датчика: светящийся диск расходится до края круга и тает (видят все рядом).
local function wave(view: SensorView)
	local radius = tonumber(view.model:GetAttribute(SensorAttr.Radius)) or Classes.Technician.SensorRadius
	local disc = Instance.new("Part")
	disc.Name = "SensorWave"
	disc.Shape = Enum.PartType.Cylinder
	disc.Anchored = true
	disc.CanCollide = false
	disc.CanQuery = false
	disc.CanTouch = false
	disc.CastShadow = false
	disc.Material = Enum.Material.Neon
	disc.Color = SensorSettings.AlarmColor
	disc.Transparency = 0.5
	disc.Size = Vector3.new(0.05, 1, 1)
	disc.CFrame = view.pivot * CFrame.new(0, 0.08, 0) * CFrame.Angles(0, 0, math.pi / 2)
	disc.Parent = view.model
	local tween = TweenService:Create(disc, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.05, radius * 2, radius * 2),
		Transparency = 1,
	})
	tween.Completed:Once(function()
		disc:Destroy()
	end)
	tween:Play()
end

local function onPing(view: SensorView)
	view.pingAt = tonumber(view.model:GetAttribute(SensorAttr.PingAt)) or 0
	if now() - view.pingAt > 2 then
		return -- старое значение (зашли в игру позже)
	end
	wave(view)
	if onShift() then
		beep()
		view.arrowScale.Scale = 1.5
		TweenService:Create(view.arrowScale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
end

local function removeSensorView(model: Model)
	local view = sensorViews[model]
	if view then
		view.connection:Disconnect()
		view.arrow:Destroy()
		view.marker:Destroy()
		if view.light then
			view.light:Destroy()
		end
		sensorViews[model] = nil
	end
end

local function addSensorView(model: Model)
	if sensorViews[model] then
		return
	end
	local root = model:WaitForChild("Root", 5)
	if not (root and root:IsA("BasePart")) or not model.Parent then
		return
	end
	-- Ждём, пока придут все детали (круг на полу — последним)
	model:WaitForChild("Range", 5)
	local lamp = model:FindFirstChild("Lamp", true)
	local lampPart = if lamp and lamp:IsA("BasePart") then lamp else nil
	local light: PointLight? = nil
	if lampPart then
		local created = Instance.new("PointLight")
		created.Range = 5
		created.Brightness = 1.5
		created.Color = SensorSettings.LampColor
		created.Shadows = false
		created.Parent = lampPart
		light = created
	end
	local dashes = {}
	local range = model:FindFirstChild("Range")
	if range then
		for _, child in range:GetChildren() do
			if child:IsA("BasePart") then
				table.insert(dashes, child)
			end
		end
	end

	-- Стрелка к датчику по краю круга вокруг прицела и расстояние
	local arrow = Theme.new("Frame", {
		Name = "Arrow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(80, 64),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = arrowLayer,
	})
	local arrowScale = Theme.new("UIScale", { Parent = arrow })
	local glyph = Theme.label({
		Name = "Glyph",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.32),
		Size = UDim2.fromOffset(40, 40),
		Text = "▲",
		TextColor3 = SensorSettings.AlarmColor,
		MaxTextSize = 40,
		Parent = arrow,
	})
	Theme.new("UIStroke", { Color = Colors.White, Thickness = 2, Parent = glyph })
	local arrowText = Theme.label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.62),
		Size = UDim2.new(1, 40, 0, 20),
		Font = Theme.BodyFont,
		TextColor3 = Colors.White,
		MaxTextSize = 15,
		Parent = arrow,
	})
	Theme.new("UIStroke", { Color = Colors.Dark, Thickness = 2, Parent = arrowText })

	-- Метка MOTION! над датчиком, видна сквозь стены
	local marker = Instance.new("BillboardGui")
	marker.Name = "MotionMarker"
	marker.AlwaysOnTop = true
	marker.LightInfluence = 0
	marker.Size = UDim2.fromOffset(130, 52)
	marker.StudsOffsetWorldSpace = Vector3.new(0, 4.2, 0)
	marker.MaxDistance = SensorSettings.MarkerMaxDistance
	marker.Enabled = false
	marker.Adornee = root
	local pill = Theme.new("Frame", {
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundColor3 = SensorSettings.AlarmColor,
		Parent = marker,
	}, { Theme.corner(15), Theme.stroke(Colors.White, 2) })
	Theme.label({ Size = UDim2.fromScale(1, 1), Text = "MOTION!", MaxTextSize = 22, Parent = pill })
	local markerText = Theme.label({
		Position = UDim2.fromOffset(0, 32),
		Size = UDim2.new(1, 0, 0, 18),
		Font = Theme.BodyFont,
		MaxTextSize = 14,
		Parent = marker,
	})
	Theme.new("UIStroke", { Color = Colors.Dark, Thickness = 2, Parent = markerText })
	marker.Parent = root

	local view: SensorView
	view = {
		model = model,
		root = root,
		lamp = lampPart,
		light = light,
		dashes = dashes,
		pivot = root.CFrame,
		placedAt = tonumber(model:GetAttribute(SensorAttr.PlacedAt)) or 0,
		pingAt = tonumber(model:GetAttribute(SensorAttr.PingAt)) or 0,
		arrow = arrow,
		arrowScale = arrowScale,
		arrowText = arrowText,
		marker = marker,
		markerText = markerText,
		connection = model:GetAttributeChangedSignal(SensorAttr.PingAt):Connect(function()
			onPing(view)
		end),
	}
	sensorViews[model] = view
end

local function easeOutBack(x: number): number
	local c1, c3 = 1.70158, 2.70158
	return 1 + c3 * (x - 1) ^ 3 + c1 * (x - 1) ^ 2
end

local function updateSensors()
	local t = now()
	local camera = Workspace.CurrentCamera
	local shift = onShift() and not viewing()
	local halfSize = arrowLayer.AbsoluteSize / 2
	local radius = math.min(SensorSettings.ArrowRadius, math.min(halfSize.X, halfSize.Y) - 50)
	for model, view in sensorViews do
		if not model.Parent then
			removeSensorView(model)
			continue
		end
		-- Датчик раскладывается: поднимается из пола с поворотом
		local deploy = (t - view.placedAt) / SensorSettings.DeploySeconds
		if deploy < 1.2 then
			local e = easeOutBack(math.clamp(deploy, 0, 1))
			model:PivotTo(view.pivot * CFrame.new(0, -1.4 * (1 - e), 0) * CFrame.Angles(0, (1 - e) * math.pi, 0))
		end
		local alarm = t - view.pingAt < Classes.Technician.PingSeconds
		-- Лампочка: тихо — зелёная вспышка раз в BlinkSeconds, вор рядом — часто мигает красным
		local on: boolean
		local color: Color3
		if alarm then
			on = (t * 6) % 1 < 0.5
			color = SensorSettings.AlarmColor
		else
			on = t % SensorSettings.BlinkSeconds < 0.15
			color = SensorSettings.LampColor
		end
		if view.lamp then
			view.lamp.Color = if on then color else color:Lerp(Color3.new(0, 0, 0), 0.7)
		end
		if view.light then
			view.light.Color = color
			view.light.Enabled = on
		end
		local pulse = if alarm then 0.35 + 0.25 * math.sin(t * 12) else SensorSettings.RingTransparency
		for _, dash in view.dashes do
			dash.Color = if alarm then SensorSettings.AlarmColor else SensorSettings.RingColor
			dash.Transparency = pulse
		end

		-- Стрелка и метка — у охраны на смене, пока горит тревога
		local showAlert = alarm and shift and camera ~= nil
		view.marker.Enabled = alarm and onShift()
		view.arrow.Visible = false
		if showAlert and camera then
			local position = view.root.Position
			local distance = (position - camera.CFrame.Position).Magnitude
			view.markerText.Text = ("%d studs"):format(math.floor(distance))
			local relative = camera.CFrame:PointToObjectSpace(position)
			local angle = math.atan2(relative.X, -relative.Z)
			view.arrow.Visible = true
			view.arrow.Position = UDim2.new(0.5, math.sin(angle) * radius, 0.5, -math.cos(angle) * radius)
			view.arrow.Rotation = math.deg(angle)
			view.arrowText.Rotation = -math.deg(angle) -- надпись не переворачивается
			view.arrowText.Text = ("MOTION  %d"):format(math.floor(distance))
			local left = Classes.Technician.PingSeconds - (t - view.pingAt)
			local glyph = view.arrow:FindFirstChild("Glyph")
			if glyph and glyph:IsA("TextLabel") then
				glyph.TextTransparency = if left < 0.6 then 1 - left / 0.6 else 0
			end
		end
	end
end

task.spawn(function()
	local folder = Workspace:WaitForChild(MapSchema.Sensors)
	folder.ChildAdded:Connect(function(child)
		if child:IsA("Model") then
			addSensorView(child)
		end
	end)
	folder.ChildRemoved:Connect(function(child)
		if child:IsA("Model") then
			removeSensorView(child)
		end
	end)
	for _, child in folder:GetChildren() do
		if child:IsA("Model") then
			task.spawn(addSensorView, child)
		end
	end
end)

---------------------------------------------------------------- техник: камеры перезапускаются мгновенно

-- Рубильник CAMERA RESET у пульта и кнопки «Repair camera» на табличках CAMERA SPOT (этап 5, блок E):
-- у техника срабатывают сразу, у остальных — удержание (сервер не проверяет время удержания этих кнопок,
-- поэтому меняем его только у себя).
local repairPrompts: { ProximityPrompt } = {}

local function findRepairPrompts()
	local map = Workspace:FindFirstChild(MapSchema.Root)
	if not map then
		return
	end
	local list = {}
	local switch = map:FindFirstChild("CameraResetSwitch", true)
	local reset = switch and switch:FindFirstChild("RepairPrompt")
	if reset and reset:IsA("ProximityPrompt") then
		table.insert(list, reset)
	end
	local spots = map:FindFirstChild(MapSchema.CameraSpots)
	if spots then
		for _, descendant in spots:GetDescendants() do
			if descendant:IsA("ProximityPrompt") and descendant.Name == Config.Cameras.FixPromptName then
				table.insert(list, descendant)
			end
		end
	end
	if reset and #list > 1 then -- всё уже пришло с сервера: дальше не ищем
		repairPrompts = list
	end
end

local function refreshRepairPrompt()
	if #repairPrompts == 0 then
		findRepairPrompts()
	end
	local instant = GameState.roleOf(localPlayer) == Role.Technician and Classes.Technician.InstantCameraReset
	local hold = if instant then 0 else Config.Cameras.RepairHoldSeconds
	for _, prompt in repairPrompts do
		if prompt.HoldDuration ~= hold then
			prompt.HoldDuration = hold
		end
	end
end

-- Медик (этап 9, S5): удержание кнопки Revive у себя вдвое короче (сервер сам проверяет время Медика).
local function refreshRevivePrompts()
	local isMedic = GameState.roleOf(localPlayer) == Role.Medic
	local hold = if isMedic then Config.Health.ReviveSeconds / Classes.Medic.ReviveSpeedMultiplier elseif GameState.roleOf(localPlayer) == "Assault" then Config.Health.ReviveSeconds * 0.75 else Config.Health.ReviveSeconds
	for _, player in Players:GetPlayers() do
		if player ~= localPlayer and player.Character then
			local root = player.Character:FindFirstChild("HumanoidRootPart")
			local prompt = root and root:FindFirstChild("RevivePrompt")
			if prompt and prompt:IsA("ProximityPrompt") and prompt.HoldDuration ~= hold then
				prompt.HoldDuration = hold
			end
		end
	end
end

---------------------------------------------------------------- каждый кадр

DogAnimator.start() -- собаки кинологов в мире

local slowTick = 0
RunService.RenderStepped:Connect(function(dt)
	refreshWidget(dt)
	updateSafeBar()
	updateDashScreen(dt)
	updateSensors()
	slowTick += dt
	if slowTick >= 0.1 then
		slowTick = 0
		refreshBinding()
		refreshTouchButton()
		updateOthersDash()
		refreshRepairPrompt()
		refreshRevivePrompts()
	end
end)
