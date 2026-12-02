-- Окно фургона (этап 11, U3, решение 133). Касание барьера у фургона — сервер шлёт VanOpen:
--   * пустой фургон — окно VAN создателю: SEATS 1–5, WHO CAN JOIN (EVERYONE / FRIENDS / ONLY ME), DIFFICULTY
--     (EASY / NORMAL / HARD), NEW GAME / CONTINUE (только если есть сохранение: «CONTINUE · NIGHT 6 · HARD») и START;
--     NEW GAME поверх сохранения — START просит нажать ещё раз («Your saved run (night 6) will be lost»);
--   * фургон с создателем — окно JOIN: кто создатель, места «2/4», сложность, NEW / CONTINUE, JOIN и LEAVE;
--     FULL, FRIENDS ONLY (не друг) или ONLY ME — JOIN серая.
-- Клиент только показывает и шлёт выбор: сервер (PadService) проверяет всё сам.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Difficulty = require(Shared:WaitForChild("Difficulty"))
local UI = script.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local PixelIcon = require(UI:WaitForChild("PixelIcon"))
local PixelButton = require(UI:WaitForChild("PixelButton"))
local PixelWindow = require(UI:WaitForChild("PixelWindow"))

local PadAttr = GameState.PadAttr
local PadState = GameState.PadState
local Colors = Theme.Colors
local Icons = Config.PixelUI.Real.Van

local localPlayer = Players.LocalPlayer
local padFolder = Workspace:WaitForChild(MapSchema.Root):WaitForChild(MapSchema.TeamPads)
local touchOnly = Theme.touchOnly()
local WinCfg = Config.Hub.VanWindow

local WIDTH = if touchOnly then WinCfg.TouchWidth else WinCfg.Width
local HEIGHT = if touchOnly then WinCfg.TouchHeight else WinCfg.Height
local ROW_H = if touchOnly then WinCfg.TouchRowHeight else WinCfg.RowHeight
local ROW_GAP = if touchOnly then WinCfg.TouchRowGap else WinCfg.RowGap
local LABEL_W = if touchOnly then WinCfg.TouchLabelWidth else WinCfg.LabelWidth
local START_H = if touchOnly then WinCfg.TouchStartHeight else WinCfg.StartHeight
local LINE_STEP = if touchOnly then WinCfg.TouchJoinLineStep else WinCfg.JoinLineStep
local LINE_H = if touchOnly then WinCfg.TouchJoinLineHeight else WinCfg.JoinLineHeight
local TOP_PAD = if touchOnly then 4 else 6
local BOTTOM_PAD = if touchOnly then 4 else 8
local OPT_GAP = if touchOnly then 6 else 8

local window = PixelWindow.new({ name = "Van", title = "VAN", width = WIDTH, height = HEIGHT })
local content = window.content

type Save = { night: number, difficulty: string }
type Option = { value: any, button: PixelButton.TextButtonObject }

local currentPad: Instance? = nil
local save: Save? = nil
local mode = "Create" -- "Create" | "Join"
local choice = {
	seats = Config.Hub.DefaultSeats,
	access = "Everyone",
	difficulty = Config.DifficultyLevels.Default,
	game = "New",
}
local armed = false -- NEW GAME поверх сохранения: первое нажатие START только предупреждает
local friendOf: { [number]: boolean } = {}
local friendPending: { [number]: boolean } = {}

---------------------------------------------------------------- помощники

local function icon(parent: Instance, name: string, size: number, position: UDim2, z: number?): Frame
	local art = PixelIcon.new(name, true, z or 5)
	art.AnchorPoint = Vector2.new(0, 0.5)
	art.Size = UDim2.fromOffset(size, size)
	art.Position = position
	art.Parent = parent
	return art
end

-- Строка окна: иконка, подпись слева и место под кнопки справа.
local function row(order: number, title: string, iconName: string): Frame
	local frame = Theme.new("Frame", {
		Name = "Row" .. order,
		Position = UDim2.fromOffset(0, TOP_PAD + (order - 1) * (ROW_H + ROW_GAP)),
		Size = UDim2.new(1, 0, 0, ROW_H),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = content,
	})
	icon(frame, iconName, if touchOnly then 28 else 34, UDim2.new(0, 6, 0.5, 0))
	local textLeft = if touchOnly then 40 else 48
	Theme.pixelLabel({
		Position = UDim2.fromOffset(textLeft, 0),
		Size = UDim2.new(0, LABEL_W - textLeft, 1, 0),
		Text = title,
		TextColor3 = Colors.Gold,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		ZIndex = 4,
		Parent = frame,
	}, 12)
	return frame
end

-- Кнопки выбора в строке: выбранная — золотая, остальные — синие, недоступные — серые.
local function options(frame: Frame, list: { { value: any, text: string, icon: string?, icons: number? } }, onPick: (value: any) -> ()): { Option }
	local out: { Option } = {}
	local count = #list
	local gap = OPT_GAP
	local free = WIDTH - 2 * window.inset - LABEL_W - 8
	local width = math.floor((free - gap * (count - 1)) / count)
	for index, item in list do
		local button = PixelButton.text({
			name = "Option" .. index,
			text = item.text,
			color = Colors.NavyLight,
			textSize = if count >= 5 then 16 else 11,
			cell = 2,
			position = UDim2.fromOffset(LABEL_W + (index - 1) * (width + gap), 0),
			size = UDim2.fromOffset(width, ROW_H),
			zIndex = 4,
			parent = frame,
			onActivated = function()
				onPick(item.value)
			end,
		})
		local icons = item.icons or (if item.icon then 1 else 0)
		if icons > 0 and item.icon then
			-- иконки слева в кнопке (черепа сложности — по одному на уровень)
			local size = 20
			for n = 1, icons do
				icon(button.root, item.icon, size, UDim2.new(0, 6 + (n - 1) * (size - 6), 0.5, -1), 7)
			end
			local shift = 6 + size + (icons - 1) * (size - 6)
			button.label.Position = UDim2.new(0, shift, 0, button.label.Position.Y.Offset)
			button.label.Size = UDim2.new(1, -shift - 7, button.label.Size.Y.Scale, button.label.Size.Y.Offset)
		end
		table.insert(out, { value = item.value, button = button })
	end
	return out
end

local function paint(list: { Option }, selected: any, enabled: boolean?)
	for _, option in list do
		local on = option.value == selected
		local usable = enabled ~= false
		option.button.setEnabled(usable)
		option.button.setColor(if not usable then (if on then Colors.Gray else Colors.Navy) elseif on then Colors.Gold else Colors.NavyLight)
	end
end

---------------------------------------------------------------- окно VAN (создатель)

local create = Theme.new("Frame", { Name = "Create", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 3, Parent = content })
local join = Theme.new("Frame", { Name = "Join", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 3, Visible = false, Parent = content })

local refreshCreate: () -> ()

local seatsRow = row(1, "SEATS", Icons.Seats)
seatsRow.Parent = create
local seatList = {}
for n = 1, Config.Players.Max do
	table.insert(seatList, { value = n, text = tostring(n) })
end
local seatOptions = options(seatsRow, seatList, function(value)
	if choice.access == "OnlyMe" then
		return
	end
	choice.seats = value
	refreshCreate()
end)

local accessRow = row(2, "WHO CAN JOIN", Icons.Everyone)
accessRow.Parent = create
local accessOptions = options(accessRow, {
	{ value = "Everyone", text = "EVERYONE", icon = Icons.Everyone },
	{ value = "Friends", text = "FRIENDS", icon = Icons.Friends },
	{ value = "OnlyMe", text = "ONLY ME", icon = Icons.OnlyMe },
}, function(value)
	choice.access = value
	refreshCreate()
end)

local diffRow = row(3, "DIFFICULTY", Icons.Difficulty)
diffRow.Parent = create
local diffList = {}
for index, level in Config.DifficultyLevels.Order do
	table.insert(diffList, { value = level, text = Difficulty.title(level), icon = Icons.Difficulty, icons = index })
end
local diffOptions = options(diffRow, diffList, function(value)
	if choice.game == "Continue" and save then
		return
	end
	choice.difficulty = value
	refreshCreate()
end)

local gameRow = row(4, "GAME", Icons.New)
gameRow.Parent = create
local gameOptions = options(gameRow, {
	{ value = "New", text = "NEW GAME", icon = Icons.New },
	{ value = "Continue", text = "CONTINUE", icon = Icons.Continue },
}, function(value)
	if value == "Continue" and not save then
		return
	end
	choice.game = value
	armed = false
	refreshCreate()
end)

local warning = Theme.pixelLabel({
	Position = UDim2.fromOffset(0, TOP_PAD + 4 * (ROW_H + ROW_GAP)),
	Size = UDim2.new(1, 0, 0, if touchOnly then 16 else 22),
	Text = "",
	TextColor3 = Colors.Red,
	TextWrapped = true,
	ZIndex = 4,
	Parent = create,
}, if touchOnly then 10 else 11)

local function sendCreate()
	local pad = currentPad
	if not pad then
		return
	end
	if choice.game == "New" and save and not armed then
		armed = true -- первое нажатие — предупреждение, второе — старт
		refreshCreate()
		return
	end
	local index = tonumber(pad:GetAttribute(PadAttr.Index)) or 0
	Remotes.get(Remotes.Names.VanConfigure):FireServer(index, choice.seats, choice.access, choice.difficulty, choice.game)
	window.close()
end

local startButton = PixelButton.text({
	name = "Start",
	text = "START",
	color = Colors.Green,
	textSize = 18,
	position = UDim2.new(0.5, 0, 1, -BOTTOM_PAD),
	anchor = Vector2.new(0.5, 1),
	size = UDim2.new(if touchOnly then 0.66 else 0.6, 0, 0, START_H),
	zIndex = 4,
	parent = create,
	onActivated = sendCreate,
})
icon(startButton.root, Icons.Start, 30, UDim2.new(0, 12, 0.5, -1), 7)
startButton.label.Position = UDim2.fromOffset(44, startButton.label.Position.Y.Offset)
startButton.label.Size = UDim2.new(1, -88, startButton.label.Size.Y.Scale, startButton.label.Size.Y.Offset)

function refreshCreate()
	local continuing = choice.game == "Continue" and save ~= nil
	local onlyMe = choice.access == "OnlyMe"
	paint(seatOptions, if onlyMe then 1 else choice.seats, not onlyMe)
	paint(accessOptions, choice.access)
	paint(diffOptions, if continuing and save then save.difficulty else choice.difficulty, not continuing)
	paint(gameOptions, choice.game)
	local continueButton = gameOptions[2].button
	continueButton.root.Visible = save ~= nil
	if save then
		continueButton.setText(("CONTINUE · NIGHT %d · %s"):format(save.night, Difficulty.title(save.difficulty)))
	end
	if choice.game == "New" and save then
		warning.Text = ("Your saved run (night %d) will be lost"):format(save.night)
	else
		warning.Text = ""
	end
	startButton.setText(if armed then "SURE? START NEW" else "START")
	startButton.setColor(if armed then Colors.Red else Colors.Green)
end

---------------------------------------------------------------- окно JOIN (остальные)

local function line(order: number, iconName: string?): TextLabel
	local y = 6 + (order - 1) * LINE_STEP
	if iconName then
		icon(join, iconName, 30, UDim2.fromOffset(16, y + math.floor(LINE_H / 2)))
	end
	return Theme.pixelLabel({
		Position = UDim2.fromOffset(60, y),
		Size = UDim2.new(1, -70, 0, LINE_H),
		Text = "",
		TextColor3 = Colors.White,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		ZIndex = 4,
		Parent = join,
	}, 14)
end

local leaderLine = line(1, Icons.Title)
local seatsLine = line(2, Icons.Seats)
local diffLine = line(3, Icons.Difficulty)
local gameLine = line(4, Icons.Continue)
local accessLine = line(5, Icons.Everyone)

local joinButton: PixelButton.TextButtonObject
local function sendJoin()
	if not joinButton.enabled() then
		return
	end
	local pad = currentPad
	if pad then
		Remotes.get(Remotes.Names.VanJoin):FireServer(tonumber(pad:GetAttribute(PadAttr.Index)) or 0)
	end
	window.close()
end

joinButton = PixelButton.text({
	name = "Join",
	text = "JOIN",
	color = Colors.Green,
	textSize = 18,
	position = UDim2.new(0.5, -8, 1, -BOTTOM_PAD),
	anchor = Vector2.new(1, 1),
	size = UDim2.new(0.42, 0, 0, START_H),
	zIndex = 4,
	parent = join,
	onActivated = sendJoin,
})
PixelButton.text({
	name = "Leave",
	text = "LEAVE",
	color = Colors.Red,
	textSize = 18,
	position = UDim2.new(0.5, 8, 1, -BOTTOM_PAD),
	anchor = Vector2.new(0, 1),
	size = UDim2.new(0.42, 0, 0, START_H),
	zIndex = 4,
	parent = join,
	onActivated = window.close,
})

local refresh: () -> ()
local function ensureFriend(creatorId: number?)
	if not creatorId or creatorId == localPlayer.UserId or friendOf[creatorId] ~= nil or friendPending[creatorId] then
		return
	end
	friendPending[creatorId] = true
	task.spawn(function()
		local ok, result = pcall(localPlayer.IsFriendsWith, localPlayer, creatorId)
		friendPending[creatorId] = nil
		friendOf[creatorId] = ok and result == true
		if refresh then
			refresh()
		end
	end)
end

local function refreshJoin(pad: Instance)
	local ids = GameState.padTeam(pad)
	local creatorId = ids[1]
	if not creatorId then
		window.close() -- фургон опустел
		return
	end
	ensureFriend(creatorId)
	local creator = Players:GetPlayerByUserId(creatorId)
	local seats = math.clamp(tonumber(pad:GetAttribute(PadAttr.Seats)) or Config.Players.Max, 1, Config.Players.Max)
	local access = pad:GetAttribute(PadAttr.Access)
	local level = pad:GetAttribute(PadAttr.Difficulty)
	local saveNight = tonumber(pad:GetAttribute(PadAttr.SaveNight)) or 0
	local full = #ids >= seats
	local friend = friendOf[creatorId] == true
	leaderLine.Text = "LEADER: " .. (if creator then creator.DisplayName else "Guard")
	seatsLine.Text = ("SEATS %d/%d"):format(#ids, seats) .. (if full then "  FULL" else "")
	seatsLine.TextColor3 = if full then Colors.Red else Colors.White
	diffLine.Text = "DIFFICULTY: " .. Difficulty.title(level)
	gameLine.Text = if pad:GetAttribute(PadAttr.Mode) == "Continue" then ("CONTINUE · NIGHT %d"):format(saveNight) else "NEW GAME"
	accessLine.Text = if access == "Friends" then "FRIENDS ONLY" elseif access == "OnlyMe" then "ONLY ME" else "EVERYONE"
	local open = pad:GetAttribute(PadAttr.State) == PadState.Open
	local canJoin = open and not full and access ~= "OnlyMe" and (access ~= "Friends" or friend)
	joinButton.setEnabled(canJoin)
	joinButton.setColor(if canJoin then Colors.Green else Colors.Gray)
	joinButton.setText(if full then "FULL" elseif access == "Friends" and not friend then "FRIENDS ONLY" elseif access == "OnlyMe" then "ONLY ME" else "JOIN")
end

---------------------------------------------------------------- открыть по сигналу сервера

refresh = function()
	local pad = currentPad
	if not pad or not window.isOpen() then
		return
	end
	local ids = GameState.padTeam(pad)
	if table.find(ids, localPlayer.UserId) then
		window.close() -- уже в фургоне: дальше панель создателя или LEAVE прыжком
		return
	end
	if mode == "Create" then
		if #ids > 0 then
			mode = "Join" -- пока выбирал, фургон занял другой
			create.Visible = false
			join.Visible = true
		else
			refreshCreate()
			return
		end
	end
	refreshJoin(pad)
end

Remotes.get(Remotes.Names.VanOpen).OnClientEvent:Connect(function(index: any, saved: any)
	if typeof(index) ~= "number" then
		return
	end
	local pad = padFolder:FindFirstChild(MapSchema.TeamPadPrefix .. index)
	if not pad then
		return
	end
	currentPad = pad
	save = nil
	if typeof(saved) == "table" and typeof(saved.night) == "number" and typeof(saved.difficulty) == "string" then
		save = { night = saved.night, difficulty = saved.difficulty }
	end
	local ids = GameState.padTeam(pad)
	mode = if #ids == 0 then "Create" else "Join"
	create.Visible = mode == "Create"
	join.Visible = mode == "Join"
	window.setTitle(("VAN %d"):format(index))
	armed = false
	choice.game = if save then "Continue" else "New"
	ensureFriend(ids[1])
	window.open()
	refresh()
end)

local accumulator = 0
RunService.Heartbeat:Connect(function(dt)
	accumulator += dt
	if accumulator < 0.25 then
		return
	end
	accumulator = 0
	refresh()
end)
