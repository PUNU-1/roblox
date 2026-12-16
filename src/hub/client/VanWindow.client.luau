-- Ticket for an empty van, live team preview for an occupied one.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local VanOptions = require(Shared:WaitForChild("VanOptions"))
local friendOf = require(script.Parent:WaitForChild("VanFriends"))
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

local draft: number? = nil
local vanIndex=0
local leaderId: number? = nil
local received=0
local expires=0
local window = PixelWindow.new({ name = "Van", title = "VAN", width = WIDTH, height = HEIGHT,
	onClose=function()
		if draft then
			Remotes.get(Remotes.Names.VanCancel):FireServer(vanIndex,draft)
			draft=nil
		end
	end,
})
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
local armed = false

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
	}, 16)
	return frame
end

-- Выбор подсвечен мятным цветом. Недоступные варианты серые.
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
			textSize = if count >= 5 then 19 else 14,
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
		option.button.setEnabled(usable or on)
		option.button.setColor(if on then Colors.Turquoise elseif usable then Colors.Marble else Colors.Gray)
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
	choice.seats, choice.access = VanOptions.seats(value, choice.access)
	refreshCreate()
end)

local accessRow = row(2, "ACCESS", Icons.Everyone)
accessRow.Parent = create
local accessOptions = options(accessRow, {
	{ value = "Everyone", text = "EVERYONE", icon = Icons.Everyone },
	{ value = "Friends", text = "FRIENDS", icon = Icons.Friends },
	{ value = "OnlyMe", text = "SOLO", icon = Icons.OnlyMe },
}, function(value)
	choice.seats, choice.access = VanOptions.access(choice.seats, value)
	refreshCreate()
end)

local diffRow = row(3, "DIFFICULTY", Icons.Difficulty)
diffRow.Parent = create
local diffList = {}
for _, level in Config.DifficultyLevels.Order do
	table.insert(diffList, { value = level, text = Difficulty.title(level) })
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
	Size = UDim2.new(1, 0, 0, if touchOnly then 24 else 44),
	Text = "",
	TextColor3 = Colors.Red,
	TextWrapped = true,
	ZIndex = 4,
	Parent = create,
}, if touchOnly then 14 else 17)

local confirmation = Theme.new("Frame", {
	Name = "ReplaceSave", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
	Visible = false, ZIndex = 8, Parent = content,
})
local saveIcon = PixelIcon.new("Moon", false, 9)
saveIcon.AnchorPoint = Vector2.new(0.5, 0.5)
saveIcon.Size = UDim2.fromOffset(84, 84)
saveIcon.Position = UDim2.fromScale(0.5, 0.21)
saveIcon.Parent = confirmation
local saveNotice = Theme.label({
	Position = UDim2.fromScale(0.06, 0.40), Size = UDim2.fromScale(0.88, 0.22), MaxTextSize = 23,
	TextWrapped = true, TextColor3 = Colors.Marble, ZIndex = 9, Parent = confirmation,
})

local function sendCreate()
	local pad = currentPad
	if not pad or mode ~= "Create" or not draft then
		window.close()
		return
	end
	if choice.game == "New" and save and not armed then
		armed = true -- первое нажатие — предупреждение, второе — старт
		refreshCreate()
		return
	end
	local index = tonumber(pad:GetAttribute(PadAttr.Index)) or 0
	Remotes.get(Remotes.Names.VanConfigure):FireServer(index, if choice.access == "OnlyMe" then 1 else choice.seats, choice.access, choice.difficulty, choice.game, draft)
	draft=nil
	window.close()
end

PixelButton.text({
	name = "KeepSave", text = "KEEP SAVE", color = Colors.Gold, textSize = 18,
	position = UDim2.fromScale(0.05, 0.7), size = UDim2.new(0.44, 0, 0, START_H),
	zIndex = 9, parent = confirmation, onActivated = function()
		armed = false
		choice.game = "Continue"
		refreshCreate()
	end,
})
PixelButton.text({
	name = "Replace", text = "START NEW", color = Colors.Red, textSize = 16,
	position = UDim2.fromScale(0.51, 0.7), size = UDim2.new(0.44, 0, 0, START_H),
	zIndex = 9, parent = confirmation, onActivated = function()
		if armed and confirmation.Visible and window.isOpen() then sendCreate() end
	end,
})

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
	onActivated = function() if not armed then sendCreate() end end,
})
icon(startButton.root, Icons.Start, 30, UDim2.new(0, 12, 0.5, -1), 7)
startButton.label.Position = UDim2.fromOffset(44, startButton.label.Position.Y.Offset)
startButton.label.Size = UDim2.new(1, -88, startButton.label.Size.Y.Scale, startButton.label.Size.Y.Offset)

function refreshCreate()
	local continuing = choice.game == "Continue" and save ~= nil
	local onlyMe = choice.access == "OnlyMe"
	paint(seatOptions, if onlyMe then 1 else choice.seats)
	paint(accessOptions, choice.access)
	paint(diffOptions, if continuing and save then save.difficulty else choice.difficulty, not continuing)
	paint(gameOptions, choice.game)
	local continueButton = gameOptions[2].button
	continueButton.root.Visible = save ~= nil
	if save then
		continueButton.setText(("CONTINUE • NIGHT %d • %s"):format(save.night, Difficulty.title(save.difficulty)))
	end
	create.Visible = not armed
	confirmation.Visible = armed
	if armed and save then
		window.setTitle("REPLACE SAVE?")
		saveNotice.Text = ("Starting over removes your Night %d save (%s)."):format(save.night, Difficulty.title(save.difficulty))
		return
	end
	local index = if currentPad then currentPad:GetAttribute(PadAttr.Index) else 0
	local left=math.max(0,math.ceil(expires-Workspace:GetServerTimeNow()))
	window.setTitle(("VAN %s   /   CREATE TEAM   •   %ds"):format(tostring(index),left))
	gameOptions[1].button.root.Size = if save then continueButton.root.Size else UDim2.new(1, -LABEL_W - 8, 0, ROW_H)
	warning.TextColor3 = Colors.Marble
	if continuing then
		warning.Text = "Saved difficulty is locked. Pick New Game to change it."
	elseif save then
		warning.TextColor3 = Colors.Red
		warning.Text = ("New Game will replace Night %d."):format(save.night)
	else
		warning.Text = VanOptions.details(choice.difficulty)
	end
	startButton.setText(if onlyMe then "START SOLO" elseif continuing then "CREATE & CONTINUE" else "CREATE TEAM")
	startButton.setColor(Colors.Gold)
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
	}, 18)
end

local leaderLine = line(1, Icons.Title)
local seatsLine = line(2, Icons.Seats)
local diffLine = line(3, Icons.Difficulty)
local gameLine = line(4, Icons.Continue)
local accessLine = line(5, Icons.Everyone)

local slots = {}
for index = 1, Config.Players.Max do
	local slot = Theme.new("Frame", {
		Name = "Seat" .. index, Position = UDim2.fromOffset(55 + (index - 1) * 72, 5 + 5 * LINE_STEP),
		Size = UDim2.fromOffset(56, 50), BackgroundColor3 = Colors.NavyLight, ZIndex = 5, Parent = join,
	}, { Theme.corner(10), Theme.stroke(Colors.Marble, 2) })
	local portrait = Theme.new("ImageLabel", {
		Name = "Portrait", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
		ZIndex = 6, Parent = slot,
	}, { Theme.corner(10) })
	local empty = Theme.label({ Size = UDim2.fromScale(1, 1), Text = "+", MaxTextSize = 24, ZIndex = 6, Parent = slot })
	slots[index] = { root = slot, portrait = portrait, empty = empty }
end

local joinButton: PixelButton.TextButtonObject
local function sendJoin()
	if not joinButton.enabled() then
		return
	end
	local pad = currentPad
	if pad then
		Remotes.get(Remotes.Names.VanJoin):FireServer(tonumber(pad:GetAttribute(PadAttr.Index)) or 0,leaderId)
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
	text = "BACK",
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
local function refreshJoin(pad: Instance)
	local ids = GameState.padTeam(pad)
	local creatorId = ids[1]
	if not creatorId then
		window.close() -- фургон опустел
		return
	end
	local creator = Players:GetPlayerByUserId(creatorId)
	local seats = math.clamp(tonumber(pad:GetAttribute(PadAttr.Seats)) or Config.Players.Max, 1, Config.Players.Max)
	local access = pad:GetAttribute(PadAttr.Access)
	local level = pad:GetAttribute(PadAttr.Difficulty)
	local saveNight = tonumber(pad:GetAttribute(PadAttr.SaveNight)) or 0
	local full = #ids >= seats
	for index, slot in slots do
		local userId = ids[index]
		slot.root.Visible = index <= seats
		slot.root.Position = UDim2.new(0.5, (index - (seats + 1) / 2) * 72 - 28, 0, 5 + 5 * LINE_STEP)
		slot.empty.Visible = userId == nil
		slot.portrait.Visible = userId ~= nil
		slot.portrait.Image = if userId then ("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150"):format(userId) else ""
	end
	leaderLine.Text = "LEADER: " .. (if creator then creator.DisplayName else "Guard")
	seatsLine.Text = ("SEATS %d/%d"):format(#ids, seats) .. (if full then "  FULL" else "")
	seatsLine.TextColor3 = if full then Colors.Red else Colors.White
	diffLine.Text = "DIFFICULTY: " .. Difficulty.title(level)
	gameLine.Text = if pad:GetAttribute(PadAttr.Mode) == "Continue" then ("CONTINUE · NIGHT %d"):format(saveNight) else "NEW GAME"
	accessLine.Text = if access == "Friends" then "FRIENDS ONLY" elseif access == "OnlyMe" then "ONLY ME" else "EVERYONE"
	local open = pad:GetAttribute(PadAttr.State) == PadState.Open
	local canJoin, status = VanOptions.status(open, #ids, seats, access, friendOf(creatorId, access))
	joinButton.setEnabled(canJoin)
	joinButton.setColor(if canJoin then Colors.Gold else Colors.Gray)
	joinButton.setText(if canJoin then "JOIN" else status)
end

---------------------------------------------------------------- открыть по сигналу сервера

refresh = function()
	local pad = currentPad
	if not pad or not window.isOpen() then
		return
	end
	local ids = GameState.padTeam(pad)
	if mode=="Create" then
		if pad:GetAttribute(PadAttr.State)==PadState.Creating and ids[1]==localPlayer.UserId then
			refreshCreate()
		elseif os.clock()-received>1.5 then
			window.close()
		else
			refreshCreate()
		end
		return
	end
	if table.find(ids,localPlayer.UserId) or ids[1]~=leaderId or pad:GetAttribute(PadAttr.State)~=PadState.Open then
		window.close()
		return
	end
	window.setTitle("VAN " .. tostring(pad:GetAttribute(PadAttr.Index)) .. "   /   JOIN TEAM")
	refreshJoin(pad)
end

Remotes.get(Remotes.Names.VanOpen).OnClientEvent:Connect(function(index: any, saved: any, ticket: any, owner: any, deadline: any, solo: any)
	if typeof(index) ~= "number" then
		return
	end
	local pad = padFolder:FindFirstChild(MapSchema.TeamPadPrefix .. index)
	if not pad then
		return
	end
	if window.isOpen() then
		if currentPad==pad and ticket==draft then return end
		window.close()
	end
	received=os.clock()
	vanIndex=index
	draft=ticket
	expires=tonumber(deadline) or 0
	leaderId=owner
	currentPad = pad
	confirmation.Visible = false
	save = nil
	if typeof(saved) == "table" and typeof(saved.night) == "number" and typeof(saved.difficulty) == "string" then
		save = { night = saved.night, difficulty = saved.difficulty }
	end
	mode = if draft then "Create" else "Join"
	create.Visible = mode == "Create"
	join.Visible = mode == "Join"
	window.setTitle(("VAN %d"):format(index))
	armed = false
	choice.game = if save then "Continue" else "New"
	if draft then
		choice.access = if solo == true then "OnlyMe" else "Everyone"
		choice.seats = if solo == true then 1 else Config.Hub.DefaultSeats
		choice.difficulty = Config.DifficultyLevels.Default
		if solo == true and saved == nil then
			sendCreate()
			return
		end
	end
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
