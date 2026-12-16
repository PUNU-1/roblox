-- Guard the Museum • plaza controls
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local Difficulty = require(Shared:WaitForChild("Difficulty"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UI = script.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local PixelIcon = require(UI:WaitForChild("PixelIcon"))
local PixelButton = require(UI:WaitForChild("PixelButton"))
local PixelWindow = require(UI:WaitForChild("PixelWindow"))
local ClassShop = require(script.Parent:WaitForChild("ClassShop"))
local ClassesWindow = require(script.Parent:WaitForChild("ClassesWindow"))
local SkinsWindow = require(script.Parent:WaitForChild("SkinsWindow"))
local StoreWindow = require(script.Parent:WaitForChild("StoreWindow"))
local HowToPlay = require(script.Parent:WaitForChild("HowToPlay"))
local Gifts = require(script.Parent:WaitForChild("Gifts"))
local Codes = require(script.Parent:WaitForChild("Codes"))
local LevelBar = require(script.Parent:WaitForChild("LevelBar"))
local LevelWindow = require(script.Parent:WaitForChild("LevelWindow"))
local Quests = require(script.Parent:WaitForChild("Quests"))
local Collection = require(script.Parent:WaitForChild("Collection"))
local ProgressFx = require(UI:WaitForChild("ProgressFx"))
local Records = require(script.Parent:WaitForChild("Records"))
local SettingsWindow = require(UI:WaitForChild("SettingsWindow"))
local MobileMenu = require(UI:WaitForChild("MobileMenu"))
local InvitePrompt = require(UI:WaitForChild("InvitePrompt"))

local PadAttr = GameState.PadAttr
local PadState = GameState.PadState
local PlayerAttr = GameState.PlayerAttr
local ProfileStatus = GameState.ProfileStatus
local Colors = Theme.Colors

local localPlayer = Players.LocalPlayer
local map = Workspace:WaitForChild(MapSchema.Root)
local padFolder = map:WaitForChild(MapSchema.TeamPads)
local gui = Theme.screenGui("HubHUD", 1)

-- На телефоне и планшете без клавиатуры вместо клавиш — кнопки на экране
local touchOnly = Theme.touchOnly()
local conns: { RBXScriptConnection } = {}
local function track(conn: RBXScriptConnection)
	table.insert(conns, conn)
end

ProgressFx.start() -- LEVEL UP, «Quest done», достижения, подарок новичку (этап 6, блок H1)
SettingsWindow.start() -- применяем сохранённые настройки сразу при входе (этап 6, блок J1)

-- Уровень и полоска опыта слева сверху, под кнопками Roblox (этап 6, блок H1); кнопки меню — под ней.
-- Телефон (этап 8, блок Q): кнопки слева спрятаны в «Меню» (MobileMenu, кнопка ☰ в верхней полосе Roblox),
-- полоска уровня — справа под алмазами, чтобы слева сверху было свободно для панели меню и эмоций.
local LEVEL_TOP = if touchOnly then 62 else 64
local openLevelWindow: () -> ()
local levelBar = LevelBar.new(gui, touchOnly, function()
	if openLevelWindow then
		openLevelWindow()
	end
end)
if touchOnly then
	levelBar.frame.AnchorPoint = Vector2.new(1, 0)
	levelBar.frame.Position = UDim2.new(1, -Config.Mobile.Margin, 0, LEVEL_TOP)
else
	levelBar.frame.Position = UDim2.fromOffset(12, LEVEL_TOP)
end
local MENU_TOP = LEVEL_TOP + levelBar.height + 10

-- Свой фургон и его состояние (nil — не в команде).
local function myPad(): Instance?
	local index = tonumber(localPlayer:GetAttribute(PlayerAttr.Pad)) or 0
	if index <= 0 then
		return nil
	end
	return padFolder:FindFirstChild(MapSchema.TeamPadPrefix .. index)
end

local function isCreator(pad: Instance): boolean
	return GameState.padTeam(pad)[1] == localPlayer.UserId
end

local function launching(): boolean
	local pad = myPad()
	return pad ~= nil and pad:GetAttribute(PadAttr.State) == PadState.Launching
end

---------------------------------------------------------------- сверху по центру: класс и команда

-- Телефон: уже (слева в верхней полосе — кнопки Roblox и ☰, справа — алмазы и уровень) и уменьшаются под длину
local classLine = Theme.pixelLabel({
	Name = "ClassLine",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 14),
	Size = UDim2.new(if touchOnly then 0.36 else 0.38, 0, 0, 20),
	TextScaled = true,
	Parent = gui,
}, 16)
local teamLine = Theme.pixelLabel({
	Name = "TeamLine",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 42),
	Size = UDim2.new(if touchOnly then 0.45 else 0.5, 0, 0, if touchOnly then 28 else 20),
	TextColor3 = Colors.Gold,
	TextWrapped = true,
	TextScaled = true,
	Parent = gui,
}, 16)
if touchOnly then
	Theme.new("UITextSizeConstraint", { MinTextSize = 8, MaxTextSize = 16, Parent = classLine })
	Theme.new("UITextSizeConstraint", { MinTextSize = 8, MaxTextSize = 16, Parent = teamLine })
end

local brand = Theme.new("Frame", {
	Name = "MuseumPass", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 8),
	Size = UDim2.new(if touchOnly then 0.35 else 0.39, 0, 0, 55), BackgroundTransparency = 1,
	ZIndex = 0, Parent = gui,
}, { Theme.new("UISizeConstraint", { MaxSize = Vector2.new(410, 55) }) })
Theme.ticket(brand, Colors.Navy)
classLine.Parent = brand
classLine.Position = UDim2.new(0.5, 0, 0, 4)
classLine.Size = UDim2.new(1, -32, 0, 24)
classLine.TextColor3 = Colors.Marble
teamLine.Parent = brand
teamLine.Position = UDim2.new(0.5, 0, 0, 28)
teamLine.Size = UDim2.new(1, -22, 0, 19)
---------------------------------------------------------------- алмазы 💎 (этап 4, блок 1)
-- Справа вверху: пиксельный алмаз и число (сохраняются навсегда). В Studio без доступа к API — пометка.

-- Этап 11, U7: плашка алмазов картинкой Meta AI под иконкой и числом (пусто — без плашки)
local diamondPlateHolder = Theme.new("Frame", {
	Name = "DiamondPlate",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -8, 0, 12),
	Size = UDim2.fromOffset(200, 52),
	BackgroundTransparency = 1,
	ZIndex = 1,
	Parent = gui,
})
if not PixelIcon.plate(diamondPlateHolder, "Diamonds", 1) then
	diamondPlateHolder:Destroy()
end
local diamondIcon = PixelIcon.new("Diamond", true, 2)
diamondIcon.AnchorPoint = Vector2.new(1, 0)
diamondIcon.Position = UDim2.new(1, -16, 0, 10)
diamondIcon.Size = PixelIcon.size("Diamond", 3)
diamondIcon.Parent = gui
local diamondLabel = Theme.pixelLabel({
	Name = "Diamonds",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -72, 0, 22),
	Size = UDim2.fromOffset(200, 26),
	Text = "0",
	TextColor3 = Colors.Diamond,
	TextXAlignment = Enum.TextXAlignment.Right,
	ZIndex = 3,
	Parent = gui,
}, 24, 3)
local diamondNote = Theme.pixelLabel({
	Name = "DiamondNote",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -16, 0, 66),
	Size = UDim2.fromOffset(420, 12),
	TextColor3 = Colors.Marble,
	TextXAlignment = Enum.TextXAlignment.Right,
	Visible = false,
	ZIndex = 3,
	Parent = gui,
}, 8)

local function layoutTop()
	local w = gui.AbsoluteSize.X
	if w < 1 then return end
	local compact = touchOnly and w < 720
	local wallet = if compact then 132 else 200
	diamondPlateHolder.Size = UDim2.fromOffset(wallet, 48)
	diamondLabel.Size = UDim2.fromOffset(wallet - 76, 26)
	diamondLabel.TextScaled = true
	diamondNote.Position = UDim2.new(1, -12, 0, if touchOnly then 122 else 66)
	diamondNote.Size = UDim2.fromOffset(202, 14)
	diamondNote.TextScaled = true
	local middle = math.clamp(w - (if compact then 352 else 460), 146, 410)
	brand.Size = UDim2.fromOffset(middle, 55)
	brand.Position = if w < 512 then UDim2.new(0.5, -45, 0, 73) else UDim2.new(0.5, if compact then 26 else 0, 0, 6)
	if touchOnly then
		levelBar.frame.Position = UDim2.new(1, -Config.Mobile.Margin, 0, if w < 512 then 144 else LEVEL_TOP)
	end
end
layoutTop()
track(gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutTop))

local function refreshDiamonds()
	local status = localPlayer:GetAttribute(PlayerAttr.ProfileStatus)
	if status == ProfileStatus.Loading or status == nil then
		diamondLabel.Text = "..."
	else
		diamondLabel.Text = tostring(GameState.diamondsOf(localPlayer))
	end
	if status == ProfileStatus.Offline then
		diamondNote.Text = "DIAMONDS ARE NOT SAVED IN STUDIO"
	elseif status == ProfileStatus.Error then
		diamondNote.Text = "DIAMONDS ARE UNAVAILABLE - TRYING AGAIN"
	else
		diamondNote.Text = ""
	end
	diamondNote.Visible = diamondNote.Text ~= ""
end

---------------------------------------------------------------- крупная надпись

local banner = Theme.pixelLabel({
	Name = "Banner",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0.16, 0),
	Size = UDim2.new(0.8, 0, 0, 64),
	TextColor3 = Colors.Gold,
	TextWrapped = true,
	Visible = false,
	ZIndex = 20,
	Parent = gui,
}, if touchOnly then 16 else 24, 3)
local bannerToken = 0

local function showBanner(text: string, kind: string?)
	bannerToken += 1
	local token = bannerToken
	banner.Text = string.upper(text)
	banner.TextColor3 = if kind == "danger" then Colors.Red else Colors.Gold
	banner.Visible = true
	task.delay(Config.Effects.BannerSeconds + 1, function()
		if bannerToken == token then
			banner.Visible = false
		end
	end)
end

track(Remotes.get(Remotes.Names.Banner).OnClientEvent:Connect(function(text, kind)
	if typeof(text) == "string" then
		showBanner(text, if typeof(kind) == "string" then kind else nil)
	end
end))

---------------------------------------------------------------- выбор класса (окно CLASSES)

local CLASS_KEYS = {
	{ Enum.KeyCode.One, Enum.KeyCode.KeypadOne },
	{ Enum.KeyCode.Two, Enum.KeyCode.KeypadTwo },
	{ Enum.KeyCode.Three, Enum.KeyCode.KeypadThree },
	{ Enum.KeyCode.Four, Enum.KeyCode.KeypadFour },
	{ Enum.KeyCode.Five, Enum.KeyCode.KeypadFive },
	{ Enum.KeyCode.Six, Enum.KeyCode.KeypadSix },
	{ Enum.KeyCode.Seven, Enum.KeyCode.KeypadSeven },
	{ Enum.KeyCode.Eight, Enum.KeyCode.KeypadEight },
	{ Enum.KeyCode.Nine, Enum.KeyCode.KeypadNine },
}

-- Сервер сам проверит, можно ли сейчас менять класс; тут только не шлём лишнего
local function chooseClass(role: string)
	if launching() then
		return
	end
	if not GameState.ownsClass(localPlayer, role) then
		-- Подарок новичку (этап 6, блок H1): есть бесплатный забег — класс выбирается на пробу, иначе магазин
		if (tonumber(localPlayer:GetAttribute(PlayerAttr.FreeTries)) or 0) > 0 then
			if GameState.roleOf(localPlayer) ~= role then
				Remotes.get(Remotes.Names.SetRole):FireServer(role)
				local info = GameState.classInfo(role)
				showBanner(("FREE TRY: %s - ONE RUN"):format(string.upper(if info then tostring(info.Title) else role)), "info")
			end
			ClassesWindow.close()
			return
		end
		ClassShop.open(role) -- некупленный класс — сразу в магазин на нём (окно классов закроется само)
		return
	end
	if GameState.roleOf(localPlayer) ~= role then
		Remotes.get(Remotes.Names.SetRole):FireServer(role)
	end
	ClassesWindow.close()
end

ClassesWindow.init(chooseClass)

---------------------------------------------------------------- кнопки слева

local menu = Theme.new("Frame", {
	Name = "Menu",
	BackgroundTransparency = 1,
	Parent = gui,
})

type MenuItem = { icon: string, label: string, key: string?, action: () -> () }

local openEmotesPanel: () -> ()
local closeEmotesPanel: () -> ()
local toggleEmotesPanel: () -> ()
local layoutEmotes: () -> ()

local function openShop()
	if not launching() then
		closeEmotesPanel()
		ClassShop.toggle()
	end
end

local function openClasses()
	if not launching() then
		closeEmotesPanel()
		ClassesWindow.toggle()
	end
end

local function openSettings()
	if not launching() then
		closeEmotesPanel()
		SettingsWindow.toggle()
	end
end

local function openSkins()
	if not launching() then
		closeEmotesPanel()
		SkinsWindow.toggle()
	end
end

local function openStore()
	if not launching() then
		closeEmotesPanel()
		StoreWindow.toggle()
	end
end

openLevelWindow = function()
	if not launching() then
		closeEmotesPanel()
		LevelWindow.toggle()
	end
end

local ITEMS: { MenuItem } = {
	{ icon = "Shop", label = "SHOP", key = "B", action = openShop },
	{ icon = "Classes", label = "CLASSES", key = "C", action = openClasses },
	{ icon = "Skins", label = "SKINS", action = openSkins },
	{ icon = "Store", label = "STORE", action = openStore },
	{
		icon = "Gift",
		label = "GIFTS",
		action = function()
			closeEmotesPanel()
			Gifts.toggle()
		end,
	},
	{
		icon = "Codes",
		label = "CODES",
		action = function()
			closeEmotesPanel()
			Codes.toggle()
		end,
	},
	{
		icon = "Invite",
		label = "INVITE",
		action = function()
			if not launching() then
				closeEmotesPanel()
				InvitePrompt.open(showBanner)
			end
		end,
	},
	{
		icon = "Quests",
		label = "QUESTS",
		key = "Q",
		action = function()
			closeEmotesPanel()
			Quests.toggle()
		end,
	}, -- задания и достижения (этап 6, блок H1)
	{
		icon = "Collection",
		label = "COLLECTION",
		action = function()
			closeEmotesPanel()
			Collection.toggle()
		end,
	}, -- воры и экспонаты (этап 6, блок H2)
	{
		icon = "HowToPlay",
		label = "HOW TO PLAY",
		action = function()
			closeEmotesPanel()
			HowToPlay.toggle()
		end,
	},
	{
		icon = "Medal", label = "RECORDS",
		action = function()
			closeEmotesPanel()
			Records.toggle()
		end,
	},
	{
		icon = "Emotes",
		label = "EMOTES",
		action = function()
			toggleEmotesPanel()
		end,
	},
	{ icon = "Settings", label = "SETTINGS", key = Config.Settings.KeyLabel, action = openSettings }, -- настройки (этап 6, блок J1)
}

local mobileOrder = {"HowToPlay","Classes","Shop","Quests","Gift","Collection","Skins","Emotes","Invite","Settings","Codes","Store","Medal"}
if touchOnly then
	for index, item in ITEMS do
		MobileMenu.add({
			id = item.label,
			icon = item.icon,
			label = item.label,
			order = table.find(mobileOrder,item.icon) or index,

			onActivated = item.action,
		})
	end
	MobileMenu.add({
		id = "LEVEL",
		icon = "Favorite",
		label = "LEVEL",
		order = #ITEMS + 1,
		dot = LevelWindow.canPrestige,
		onActivated = openLevelWindow,
	})
end

-- Keep the main rail short. Secondary actions remain reachable from More.
local buttons: { [string]: PixelButton.IconButton } = {}
local buttonList: { PixelButton.IconButton } = {}
local primary = { "Shop", "Classes", "Quests", "Gift", "Collection" }
local more = PixelWindow.new({ name = "More", title = "PLAZA MENU", width = 492, height = 466 })
if not touchOnly then
	table.insert(ITEMS, {icon = "Favorite", label = "LEVEL", action = openLevelWindow})
end
local groups={"Skins","Store","Codes","Invite","Medal","Favorite","HowToPlay","Emotes","Settings"}
if not touchOnly then
	for i,caption in {"WARDROBE & STORE","COMMUNITY","HELP & CONTROLS"} do
		Theme.label({Text=caption,TextColor3=if i==3 then Colors.Turquoise else Colors.Gold,
			Size=UDim2.new(1,0,0,21),Position=UDim2.fromOffset(0,3+(i-1)*128),
			MaxTextSize=15,ZIndex=3,Parent=more.content})
	end
	for _, item in ITEMS do
		local slot = table.find(primary, item.icon)
		local button = PixelButton.new({
			icon = item.icon, label = item.label, key = item.key, cell = 4, width = if slot then 102 else 130,
			parent = if slot then menu else more.content,
			onActivated = function()
				more.close()
				item.action()
			end,
		})
		buttons[item.icon] = button
		if slot then
			buttonList[slot] = button
		else
			local extra=(table.find(groups,item.icon) or 1)-1
			button.root.Position = UDim2.fromOffset(19 + extra % 3 * 146, 26 + (extra // 3) * 128)
		end
	end
	table.insert(buttonList, PixelButton.new({
		icon = "Settings", label = "MORE", width = 102, parent = menu,
		onActivated = function()
			closeEmotesPanel()
			more.toggle()
		end,
	}))
end

local function layoutMenu()
	if touchOnly then return end
	local camera = Workspace.CurrentCamera
	local viewport = if camera then camera.ViewportSize else Vector2.new(1280, 720)
	local room = if touchOnly then viewport.Y * 0.62 - levelBar.height else viewport.Y - MENU_TOP - 12
	local baseCols = if touchOnly then 2 else 1
	local columns = baseCols
	local rows = math.ceil(#buttonList / columns)
	local cell = Config.PixelUI.MinCell
	local fit = false
	for cols = baseCols, baseCols + 1 do
		local tryRows = math.ceil(#buttonList / cols)
		for try = Config.PixelUI.Cell, Config.PixelUI.MinCell, -1 do
			buttonList[1].setCell(try)
			if tryRows * buttonList[1].height() + (tryRows - 1) * try <= room then
				columns = cols
				rows = tryRows
				cell = try
				fit = true
				break
			end
		end
		if fit then
			break
		end
	end
	if not fit then
		columns = baseCols + 1
		rows = math.ceil(#buttonList / columns)
	end
	local width, height = 0, 0
	for _, button in buttonList do
		button.setCell(cell)
		width = math.max(width, button.width())
		height = math.max(height, button.height())
	end
	for index, button in buttonList do
		local column = (index - 1) % columns
		local row = (index - 1) // columns
		button.root.Position = UDim2.fromOffset(column * (width + 5), row * (height + cell))
	end
	menu.Size = UDim2.fromOffset(columns * (width + 5), rows * height + (rows - 1) * cell)
	menu.AnchorPoint = Vector2.new(0, 0)
	if touchOnly then
		menu.Position = UDim2.fromOffset(8, MENU_TOP)
	else
		-- По центру высоты, если влезает под полоской уровня, иначе сразу под ней
		menu.Position = UDim2.fromOffset(12, math.max(MENU_TOP, math.floor((viewport.Y - menu.Size.Y.Offset) / 2)))
	end
	if layoutEmotes then
		layoutEmotes()
	end
end

---------------------------------------------------------------- панель эмоций (этап 7, задание K2)

local EmotesCfg = Config.Hub.Emotes
local EMOTE_W = if touchOnly then EmotesCfg.PanelTouchWidth else EmotesCfg.PanelWidth
local EMOTE_BTN_H = if touchOnly then EmotesCfg.ButtonTouchHeight else EmotesCfg.ButtonHeight
local EMOTE_HEADER_H = if touchOnly then 16 else 20
local EMOTE_PAD = 6

local emotePanel = Theme.new("Frame", {
	Name = "EmotePanel",
	Size = UDim2.fromOffset(EMOTE_W, 100),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 4,
	Parent = gui,
})
local emoteInset = PixelWindow.box(emotePanel, Colors.Navy, Colors.Gold)
local EMOTE_H = emoteInset * 2 + EMOTE_HEADER_H + EMOTE_PAD + #EmotesCfg.List * EMOTE_BTN_H + (#EmotesCfg.List - 1) * EmotesCfg.Gap + EMOTE_PAD
emotePanel.Size = UDim2.fromOffset(EMOTE_W, EMOTE_H)

Theme.pixelLabel({
	Name = "Title",
	Position = UDim2.fromOffset(emoteInset, emoteInset + 2),
	Size = UDim2.new(1, -2 * emoteInset, 0, EMOTE_HEADER_H),
	Text = "EMOTES",
	TextColor3 = Colors.Gold,
	ZIndex = 5,
	Parent = emotePanel,
}, if touchOnly then 10 else 12)

local emoteListFrame = Theme.new("Frame", {
	Name = "List",
	Position = UDim2.fromOffset(emoteInset + 4, emoteInset + EMOTE_HEADER_H + EMOTE_PAD),
	Size = UDim2.new(1, -2 * (emoteInset + 4), 1, -(emoteInset * 2 + EMOTE_HEADER_H + EMOTE_PAD * 2)),
	BackgroundTransparency = 1,
	ZIndex = 5,
	Parent = emotePanel,
})
Theme.new("UIListLayout", {
	Padding = UDim.new(0, EmotesCfg.Gap),
	SortOrder = Enum.SortOrder.LayoutOrder,
	Parent = emoteListFrame,
})

layoutEmotes = function()
	local camera = Workspace.CurrentCamera
	local viewport = if camera then camera.ViewportSize else Vector2.new(1280, 720)
	if touchOnly then
		-- Телефон: слева сверху, под верхней полосой (кнопки слева спрятаны в «Меню»)
		emotePanel.Position = UDim2.fromOffset(Config.Mobile.Margin, math.max(8, math.min(62, viewport.Y - EMOTE_H - 8)))
		return
	end
	local targetX = menu.Position.X.Offset + menu.Size.X.Offset + 8
	local maxX = math.max(8, viewport.X - EMOTE_W - 8)
	local emoteBtn = buttons.Emotes
	local anchorY = menu.Position.Y.Offset + (if emoteBtn then emoteBtn.root.Position.Y.Offset else 0)
	local minY = MENU_TOP
	local maxY = math.max(minY, viewport.Y - EMOTE_H - (if touchOnly then 8 else 12))
	emotePanel.Position = UDim2.fromOffset(math.min(targetX, maxX), math.clamp(anchorY, minY, maxY))
end

closeEmotesPanel = function()
	emotePanel.Visible = false
end

openEmotesPanel = function()
	if launching() then
		return
	end
	if PixelWindow.anyOpen() then
		PixelWindow.closeAll()
	end
	layoutEmotes()
	emotePanel.Visible = true
end

toggleEmotesPanel = function()
	if emotePanel.Visible then
		closeEmotesPanel()
	else
		openEmotesPanel()
	end
end

local function isStandingStill(character: Model?): boolean
	if not character then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false
	end
	local state = humanoid:GetState()
	if humanoid.MoveDirection.Magnitude >= EmotesCfg.MaxMove
		or humanoid.Jump
		or humanoid.Sit
		or state == Enum.HumanoidStateType.Jumping
		or state == Enum.HumanoidStateType.Freefall
		or state == Enum.HumanoidStateType.FallingDown
		or state == Enum.HumanoidStateType.Seated
	then
		return false
	end
	return true
end

local function playEmote(emoteName: string)
	if launching() then
		closeEmotesPanel()
		return
	end
	local character = localPlayer.Character
	if not isStandingStill(character) then
		showBanner("STAND STILL TO USE EMOTES", "info")
		return
	end
	local animate = if character then character:FindFirstChild("Animate") else nil
	local playFn = if animate then animate:FindFirstChild("PlayEmote") else nil
	if not playFn or not playFn:IsA("BindableFunction") then
		closeEmotesPanel()
		return
	end
	pcall(function()
		return playFn:Invoke(emoteName)
	end)
	closeEmotesPanel()
end

for index, entry in EmotesCfg.List do
	local button = PixelButton.text({
		name = "Emote_" .. entry.label,
		text = entry.label,
		color = Colors.NavyLight,
		textSize = if touchOnly then 10 else 12,
		cell = 2,
		size = UDim2.new(1, 0, 0, EMOTE_BTN_H),
		zIndex = 6,
		parent = emoteListFrame,
		onActivated = function()
			playEmote(entry.emote)
		end,
	})
	button.root.LayoutOrder = index
end

layoutMenu()
if Workspace.CurrentCamera then
	track(Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(layoutMenu))
end

---------------------------------------------------------------- панель создателя команды

local LEADER_W, LEADER_H = 300, 210
local leader = Theme.new("Frame", {
	Name = "LeaderPanel",
	AnchorPoint = Vector2.new(1, 0.5),
	-- телефон: чуть ниже — над ней справа полоска уровня, под ней кнопка прыжка Roblox
	Position = UDim2.new(1, -16, if touchOnly then 0.52 else 0.45, 0),
	Size = UDim2.fromOffset(LEADER_W, LEADER_H),
	BackgroundTransparency = 1,
	Visible = false,
	Parent = gui,
})
local leaderInset = PixelWindow.box(leader)
local leaderScale = Theme.new("UIScale", { Parent = leader })
local leaderTitle = Theme.pixelLabel({
	Position = UDim2.fromOffset(leaderInset, leaderInset + 6),
	Size = UDim2.new(1, -2 * leaderInset, 0, 20),
	TextColor3 = Colors.Gold,
	ZIndex = 3,
	Parent = leader,
}, 16)
local teamSummary = Theme.label({
	Position = UDim2.fromOffset(leaderInset, leaderInset + 30),
	Size = UDim2.new(1, -2 * leaderInset, 0, 22),
	TextColor3 = Colors.Marble,
	MaxTextSize = 16,
	ZIndex = 3,
	Parent = leader,
})

local function pressStart()
	local pad = myPad()
	if pad and isCreator(pad) and pad:GetAttribute(PadAttr.State) == PadState.Open then
		Remotes.get(Remotes.Names.VanStart):FireServer()
	end
end

-- Этап 11, U3: кто может войти, выбирают в окне VAN; здесь — выйти из фургона
local function leaveVan()
	local pad = myPad()
	if pad and pad:GetAttribute(PadAttr.State) ~= PadState.Launching then
		Remotes.get(Remotes.Names.VanLeave):FireServer()
	end
end

local startButton = PixelButton.text({
	name = "Start",
	text = if touchOnly then "START NOW" else "START NOW [F]",
	color = Colors.Green,
	position = UDim2.fromOffset(leaderInset + 4, leaderInset + 60),
	size = UDim2.new(1, -2 * leaderInset - 8, 0, 56),
	zIndex = 3,
	parent = leader,
	onActivated = pressStart,
})
local leaveButton = PixelButton.text({
	name = "Leave",
	text = if touchOnly then "LEAVE" else "LEAVE [G]",
	color = Colors.Red,
	textSize = 12,
	position = UDim2.fromOffset(leaderInset + 4, leaderInset + 124),
	size = UDim2.new(0.5, -leaderInset - 8, 0, 48),
	zIndex = 3,
	parent = leader,
	onActivated = leaveVan,
})

local inviteTeam = PixelButton.text({
	name = "InviteTeam", text = "INVITE", textSize = 15, color = Colors.Turquoise,
	position = UDim2.new(0.5, 4, 0, leaderInset + 124), size = UDim2.new(0.5, -leaderInset - 8, 0, 48),
	zIndex = 3, parent = leader, onActivated = function()
		local pad = myPad()
		if pad and isCreator(pad) and pad:GetAttribute(PadAttr.State) == PadState.Open then
			InvitePrompt.open(showBanner)
		end
	end,
})

local function rescaleLeader()
	local camera = Workspace.CurrentCamera
	local viewport = if camera then camera.ViewportSize else Vector2.new(1280, 720)
	leaderScale.Scale = math.clamp(math.min(viewport.X * 0.3 / LEADER_W, viewport.Y * 0.45 / LEADER_H), 0.5, 1)
end
rescaleLeader()
if Workspace.CurrentCamera then
	track(Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescaleLeader))
end

---------------------------------------------------------------- затемнение при телепорте

local overlay = Theme.new("Frame", {
	Name = "Teleporting",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Colors.Dark,
	BackgroundTransparency = 0.45,
	Visible = false,
	ZIndex = 10,
	Parent = gui,
})
Theme.pixelLabel({
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.45),
	Size = UDim2.new(0.9, 0, 0, 40),
	Text = "NEXT STOP   /   THE MUSEUM",
	TextColor3 = Colors.Gold,
	TextWrapped = true,
	ZIndex = 10,
	Parent = overlay,
}, if touchOnly then 16 else 32, 3)
local overlayHint = Theme.pixelLabel({
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.55),
	Size = UDim2.new(0.8, 0, 0, 20),
	TextColor3 = Colors.Marble,
	ZIndex = 10,
	Parent = overlay,
}, 16)

---------------------------------------------------------------- клавиши

track(UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end
	if input.KeyCode == Config.Keys.Shop then
		openShop()
		return
	elseif input.KeyCode == Enum.KeyCode.C then
		openClasses()
		return
	elseif input.KeyCode == Enum.KeyCode.Q and not launching() then
		closeEmotesPanel()
		Quests.toggle()
		return
	elseif input.KeyCode == Config.Settings.Key then
		openSettings()
		return
	end
	if ClassesWindow.isOpen() then
		for index, keys in CLASS_KEYS do
			local role = Config.Classes.Order[index]
			if role and table.find(keys, input.KeyCode) then
				chooseClass(role)
				return
			end
		end
		return
	end
	if PixelWindow.anyOpen() then
		return -- пока открыто окно, клавиши хаба не работают
	end
	if input.KeyCode == Config.Keys.Action then
		pressStart()
	elseif input.KeyCode == Enum.KeyCode.G then
		leaveVan()
	end
end))

---------------------------------------------------------------- обновление

local chooseVan = require(script.Parent:WaitForChild("VanDirectory")).new(gui, padFolder, showBanner)

local function teamText(pad: Instance?): string
	if not pad then
		return ""
	end
	local index = tonumber(pad:GetAttribute(PadAttr.Index)) or 0
	local ids = GameState.padTeam(pad)
	local state = pad:GetAttribute(PadAttr.State)
	local message = pad:GetAttribute(PadAttr.Message)
	if state == PadState.Launching then
		return "DEPARTING FOR THE MUSEUM..."
	elseif state == PadState.Blocked and typeof(message) == "string" then
		return string.upper(message)
	end
	local endsAt = tonumber(pad:GetAttribute(PadAttr.EndsAt)) or 0
	local left = Theme.formatTime(math.max(0, endsAt - Workspace:GetServerTimeNow()))
	local who = if isCreator(pad) then "YOU LEAD" else "YOU'RE IN"
	local seats = math.clamp(tonumber(pad:GetAttribute(PadAttr.Seats)) or Config.Players.Max, 1, Config.Players.Max)
	return ("%s VAN %d (%d/%d) - STARTING IN %s"):format(who, index, #ids, seats, left)
end

local accumulator = 0
track(RunService.Heartbeat:Connect(function(dt)
	accumulator += dt
	if accumulator < 0.1 then
		return
	end
	accumulator = 0

	refreshDiamonds()
	local pad = myPad()
	local info = GameState.classInfo(GameState.roleOf(localPlayer))
	local className = string.upper(if info then tostring(info.Title) else "Patrol")
	if not GameState.ownsClass(localPlayer, GameState.roleOf(localPlayer)) then
		className ..= " (FREE TRY)" -- выбран на пробу (этап 6, блок H1)
	end
	classLine.Text = if pad then className else "GUARD THE MUSEUM"
	teamLine.Text = if pad then teamText(pad) else className .. "  /  Choose a van"

	local flying = pad ~= nil and pad:GetAttribute(PadAttr.State) == PadState.Launching
	overlay.Visible = flying
	chooseVan(pad == nil and not flying and not emotePanel.Visible)
	if flying then
		overlayHint.Text = "YOUR CLASS: " .. className
		if PixelWindow.anyOpen() then
			PixelWindow.closeAll() -- команда улетает — окна закрываем
		end
	end
	if flying or PixelWindow.anyOpen() then
		closeEmotesPanel()
	end
	menu.Visible = not flying and not touchOnly -- телефон: эти кнопки — в «Меню»
	MobileMenu.setHidden(flying)
	ClassesWindow.refresh()
	local leading = pad ~= nil and isCreator(pad) and pad:GetAttribute(PadAttr.State)==PadState.Open
	leader.Visible = leading
	if pad and leading then
		local seats = tonumber(pad:GetAttribute(PadAttr.Seats)) or Config.Players.Max
		local count = #GameState.padTeam(pad)
		local access = pad:GetAttribute(PadAttr.Access)
		leaderTitle.Text = ("VAN %d   /   %d of %d"):format(tonumber(pad:GetAttribute(PadAttr.Index)) or 0, count, seats)
		local privacy = if access == "OnlyMe" then "SOLO" elseif access == "Friends" then "FRIENDS ONLY" else "EVERYONE"
		teamSummary.Text = Difficulty.title(pad:GetAttribute(PadAttr.Difficulty)) .. "   •   " .. privacy
		local open = pad:GetAttribute(PadAttr.State) == PadState.Open
		local canInvite = open and count < seats and access ~= "OnlyMe"
		inviteTeam.root.Visible = canInvite
		leaveButton.root.Size = if canInvite then UDim2.new(0.5, -leaderInset - 8, 0, 48) else UDim2.new(1, -2 * leaderInset - 8, 0, 48)
		startButton.setEnabled(open)
		startButton.setColor(if open then Colors.Gold else Colors.Gray)
		leaveButton.setEnabled(not flying)
	end
end))

gui.Destroying:Connect(function()
	for _, conn in conns do
		conn:Disconnect()
	end
	table.clear(conns)
end)
