--!strict
-- Окно уровня и престижа в хабе (этап 9, S9, решение 112): открывается нажатием на полоску уровня
-- (на телефоне — также из «Меню»). На 30+ уровне кнопка PRESTIGE с подтверждением сбрасывает
-- уровень и опыт до 1 ради звезды P1..P10, +10% опыта навсегда (до +50%), +5 💎 и цветной рамки.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local Progress = require(Shared:WaitForChild("Progress"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UI = script.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local PixelIcon = require(UI:WaitForChild("PixelIcon"))
local PixelButton = require(UI:WaitForChild("PixelButton"))
local PixelWindow = require(UI:WaitForChild("PixelWindow"))

local Colors = Theme.Colors
local PlayerAttr = GameState.PlayerAttr
local ProfileStatus = GameState.ProfileStatus
local PrestigeCfg = Config.Prestige

local localPlayer = Players.LocalPlayer

local LevelWindow = {}

local WIDTH, HEIGHT = 560, 420

local confirming = false
local busy = false
local statusMessage = ""
local statusColor = Colors.Marble
local refresh: () -> ()

local window = PixelWindow.new({
	name = "Level",
	title = "LEVEL & PRESTIGE",
	width = WIDTH,
	height = HEIGHT,
	onOpen = function()
		confirming = false
		statusMessage = ""
		if refresh then
			refresh()
		end
	end,
	onClose = function()
		confirming = false
		busy = false
		statusMessage = ""
	end,
})
local content = window.content

---------------------------------------------------------------- верхняя карточка: уровень и текущий престиж

local currentCard = Theme.new("Frame", {
	Name = "CurrentCard",
	Position = UDim2.fromOffset(8, 6),
	Size = UDim2.new(1, -16, 0, 114),
	BackgroundTransparency = 1,
	ZIndex = 3,
	Parent = content,
})
local currentBox, currentInset = PixelIcon.box(currentCard, 3, {
	layers = { PixelIcon.Outline, Colors.Gold, Colors.Dark },
	shadow = true,
	zIndex = 3,
})

local starBox = Theme.new("Frame", {
	Name = "StarBox",
	Position = UDim2.fromOffset(currentInset + 10, currentInset + 10),
	Size = UDim2.fromOffset(68, 68),
	BackgroundTransparency = 1,
	ZIndex = 4,
	Parent = currentCard,
})
local starFrameBox = PixelIcon.box(starBox, 2, {
	layers = { PixelIcon.Outline, Colors.Gray, Colors.Navy },
	zIndex = 4,
})
local starIcon = PixelIcon.new("Favorite", true, 6)
starIcon.AnchorPoint = Vector2.new(0.5, 0)
starIcon.Position = UDim2.new(0.5, 0, 0, 8)
starIcon.Size = PixelIcon.size("Favorite", 2)
starIcon.Parent = starBox
local starTagLabel = Theme.pixelLabel({
	Name = "StarTag",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -6),
	Size = UDim2.new(1, -8, 0, 14),
	Text = "P0",
	TextColor3 = Colors.Gray,
	ZIndex = 6,
	Parent = starBox,
}, 10, 1)

local infoX = currentInset + 90
local infoW = -infoX - currentInset - 10
local levelText = Theme.pixelLabel({
	Name = "Level",
	Position = UDim2.fromOffset(infoX, currentInset + 8),
	Size = UDim2.new(0.5, -infoX / 2, 0, 20),
	TextColor3 = Colors.Gold,
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 4,
	Parent = currentCard,
}, 16, 2)
local rankText = Theme.pixelLabel({
	Name = "Rank",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -currentInset - 10, 0, currentInset + 12),
	Size = UDim2.new(0.45, 0, 0, 14),
	TextXAlignment = Enum.TextXAlignment.Right,
	ZIndex = 4,
	Parent = currentCard,
}, 10, 1)

local xpTrack = Theme.new("Frame", {
	Name = "XpTrack",
	Position = UDim2.fromOffset(infoX, currentInset + 36),
	Size = UDim2.new(1, infoW, 0, 18),
	BackgroundColor3 = Colors.Navy,
	BorderSizePixel = 0,
	ZIndex = 4,
	Parent = currentCard,
})
local xpFill = Theme.new("Frame", {
	Name = "Fill",
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = Colors.Green,
	BorderSizePixel = 0,
	ZIndex = 5,
	Parent = xpTrack,
})
local xpLabel = Theme.pixelLabel({
	Name = "XpLabel",
	Size = UDim2.fromScale(1, 1),
	ZIndex = 6,
	Parent = xpTrack,
}, 8, 1)

local bonusText = Theme.pixelLabel({
	Name = "XpBonus",
	Position = UDim2.fromOffset(infoX, currentInset + 64),
	Size = UDim2.new(1, infoW, 0, 16),
	TextColor3 = Colors.Turquoise,
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 4,
	Parent = currentCard,
}, 8, 1)

---------------------------------------------------------------- блок престижа / подтверждения

local prestigeCard = Theme.new("Frame", {
	Name = "PrestigeCard",
	Position = UDim2.fromOffset(8, 130),
	Size = UDim2.new(1, -16, 0, 152),
	BackgroundTransparency = 1,
	ZIndex = 3,
	Parent = content,
})
local prestigeBox, prestigeInset = PixelIcon.box(prestigeCard, 3, {
	layers = { PixelIcon.Outline, Colors.Gray, Colors.Navy },
	shadow = true,
	zIndex = 3,
})

local nextPage = Theme.new("Frame", {
	Name = "NextPage",
	Position = UDim2.fromOffset(prestigeInset + 8, prestigeInset + 6),
	Size = UDim2.new(1, -2 * (prestigeInset + 8), 1, -2 * (prestigeInset + 6)),
	BackgroundTransparency = 1,
	ZIndex = 4,
	Parent = prestigeCard,
})
local nextTitle = Theme.pixelLabel({
	Name = "NextTitle",
	Position = UDim2.fromOffset(0, 0),
	Size = UDim2.new(1, 0, 0, 18),
	TextColor3 = Colors.Gold,
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 4,
	Parent = nextPage,
}, 12, 1)

local rewardLines: { TextLabel } = {}
for index = 1, 4 do
	rewardLines[index] = Theme.pixelLabel({
		Name = "Line" .. index,
		Position = UDim2.fromOffset(0, 24 + (index - 1) * 22),
		Size = UDim2.new(1, 0, 0, 18),
		TextColor3 = Colors.Marble,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		ZIndex = 4,
		Parent = nextPage,
	}, 8, 1)
end

local confirmPage = Theme.new("Frame", {
	Name = "ConfirmPage",
	Position = UDim2.fromOffset(prestigeInset + 8, prestigeInset + 6),
	Size = UDim2.new(1, -2 * (prestigeInset + 8), 1, -2 * (prestigeInset + 6)),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 4,
	Parent = prestigeCard,
})
local confirmTitle = Theme.pixelLabel({
	Name = "Title",
	Position = UDim2.fromOffset(0, 6),
	Size = UDim2.new(1, 0, 0, 22),
	Text = "CONFIRM PRESTIGE?",
	TextColor3 = Colors.Gold,
	ZIndex = 4,
	Parent = confirmPage,
}, 14, 2)
Theme.pixelLabel({
	Name = "Warning",
	Position = UDim2.fromOffset(0, 36),
	Size = UDim2.new(1, 0, 0, 36),
	Text = "LEVEL AND XP WILL RESET TO LV 1.\nCLASSES, SKINS AND DIAMONDS STAY!",
	TextColor3 = Colors.Marble,
	TextWrapped = true,
	ZIndex = 4,
	Parent = confirmPage,
}, 8, 1)
local confirmReward = Theme.pixelLabel({
	Name = "Reward",
	Position = UDim2.fromOffset(0, 82),
	Size = UDim2.new(1, 0, 0, 24),
	TextColor3 = Colors.Green,
	TextWrapped = true,
	ZIndex = 4,
	Parent = confirmPage,
}, 8, 1)

---------------------------------------------------------------- кнопки и ответ сервера

local statusLabel = Theme.pixelLabel({
	Name = "Status",
	Position = UDim2.fromOffset(12, 286),
	Size = UDim2.new(1, -24, 0, 18),
	TextColor3 = Colors.Marble,
	ZIndex = 4,
	Parent = content,
}, 8, 1)

local prestigeButton = PixelButton.text({
	name = "PrestigeButton",
	text = "PRESTIGE",
	color = Colors.Green,
	textSize = 14,
	anchor = Vector2.new(0.5, 1),
	position = UDim2.new(0.5, 0, 1, -10),
	size = UDim2.fromOffset(300, 48),
	zIndex = 4,
	parent = content,
	onActivated = function()
		if busy then
			return
		end
		local xp = tonumber(localPlayer:GetAttribute(PlayerAttr.Xp)) or 0
		local prestige = math.clamp(math.floor(tonumber(localPlayer:GetAttribute(PlayerAttr.Prestige)) or 0), 0, PrestigeCfg.Max)
		if not Progress.canPrestige(xp, prestige) then
			return
		end
		confirming = true
		statusMessage = ""
		refresh()
	end,
})

local confirmRow = Theme.new("Frame", {
	Name = "ConfirmRow",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -10),
	Size = UDim2.fromOffset(360, 48),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 4,
	Parent = content,
})

local confirmButton = PixelButton.text({
	name = "ConfirmPrestige",
	text = "CONFIRM",
	color = Colors.Green,
	textSize = 12,
	position = UDim2.fromOffset(0, 0),
	size = UDim2.fromOffset(172, 48),
	zIndex = 4,
	parent = confirmRow,
	onActivated = function()
		if busy then
			return
		end
		local xp = tonumber(localPlayer:GetAttribute(PlayerAttr.Xp)) or 0
		local prestige = math.clamp(math.floor(tonumber(localPlayer:GetAttribute(PlayerAttr.Prestige)) or 0), 0, PrestigeCfg.Max)
		if not Progress.canPrestige(xp, prestige) then
			confirming = false
			refresh()
			return
		end
		busy = true
		statusMessage = "PROCESSING PRESTIGE..."
		statusColor = Colors.Marble
		refresh()
		Remotes.get(Remotes.Names.RequestPrestige):FireServer()
	end,
})

local cancelButton = PixelButton.text({
	name = "CancelPrestige",
	text = "CANCEL",
	color = Colors.Red,
	textSize = 12,
	position = UDim2.fromOffset(188, 0),
	size = UDim2.fromOffset(172, 48),
	zIndex = 4,
	parent = confirmRow,
	onActivated = function()
		if busy then
			return
		end
		confirming = false
		refresh()
	end,
})

---------------------------------------------------------------- обновление

refresh = function()
	local status = localPlayer:GetAttribute(PlayerAttr.ProfileStatus)
	local ready = status == ProfileStatus.Ready or status == ProfileStatus.Offline
	local xp = tonumber(localPlayer:GetAttribute(PlayerAttr.Xp)) or 0
	local prestige = math.clamp(math.floor(tonumber(localPlayer:GetAttribute(PlayerAttr.Prestige)) or 0), 0, PrestigeCfg.Max)
	local level, into, need = Progress.levelOf(xp)
	local rank = Progress.rankOf(level)
	window.setTitle(if ready then ("LEVEL %d   /   PRESTIGE %d"):format(level,prestige) else "LEVEL & PRESTIGE")
	local hasPrestige = prestige > 0
	local currentColor = if hasPrestige then Progress.prestigeColor(prestige) else Colors.Gray
	local bonusPct = math.round(Progress.prestigeBonus(prestige) * 100)
	local maxBonusPct = math.round(PrestigeCfg.XpBonusMax * 100)

	PixelIcon.recolor(currentBox, 2, if hasPrestige then currentColor else Colors.Gold)
	PixelIcon.recolor(starFrameBox, 2, currentColor)
	starIcon.Visible = hasPrestige
	starTagLabel.Text = if hasPrestige then Progress.prestigeLabel(prestige) else "NONE"
	starTagLabel.TextColor3 = currentColor

	levelText.Text = ("LV %d"):format(level)
	rankText.Text = rank.Name
	rankText.TextColor3 = rank.Color
	xpFill.Size = UDim2.fromScale(if need > 0 then into / need else 1, 1)
	xpFill.BackgroundColor3 = rank.Color
	xpLabel.Text = if need > 0 then ("%d/%d XP"):format(into, need) else "MAX LEVEL"
	bonusText.Text = ("XP BONUS: +%d%% FOREVER (MAX +%d%%)"):format(bonusPct, maxBonusPct)

	local canDo = ready and Progress.canPrestige(xp, prestige)
	if not canDo then
		confirming = false
	end

	nextPage.Visible = not confirming
	confirmPage.Visible = confirming
	prestigeButton.root.Visible = not confirming
	confirmRow.Visible = confirming

	if prestige >= PrestigeCfg.Max then
		PixelIcon.recolor(prestigeBox, 2, currentColor)
		nextTitle.Text = ("MAX PRESTIGE REACHED (%s)"):format(Progress.prestigeLabel(prestige))
		nextTitle.TextColor3 = currentColor
		rewardLines[1].Text = ("- PERMANENT +%d%% XP BONUS ACTIVE"):format(maxBonusPct)
		rewardLines[2].Text = "- YOUR STAR AND FRAME ARE SHOWN TO ALL PLAYERS"
		rewardLines[3].Text = "- KEEP LEVELING UP TO LEGEND"
		rewardLines[4].Text = ""
		prestigeButton.setEnabled(false)
		prestigeButton.setColor(Colors.Gray)
		prestigeButton.setText("MAX PRESTIGE")
	else
		local nextStar = prestige + 1
		local nextColor = Progress.prestigeColor(nextStar)
		local nextBonusPct = math.round(Progress.prestigeBonus(nextStar) * 100)
		local gainPct = nextBonusPct - bonusPct
		PixelIcon.recolor(prestigeBox, 2, if canDo then nextColor else Colors.Gray)

		nextTitle.Text = ("NEXT: PRESTIGE %s (AT LV %d)"):format(Progress.prestigeLabel(nextStar), PrestigeCfg.Level)
		nextTitle.TextColor3 = nextColor
		rewardLines[1].Text = ("- REWARD: %s STAR, COLORED FRAME AND +%d DIAMONDS"):format(Progress.prestigeLabel(nextStar), PrestigeCfg.DiamondsPerStar)
		rewardLines[2].Text = if gainPct > 0
			then ("- +%d%% XP FOREVER (TOTAL +%d%%, MAX +%d%%)"):format(gainPct, nextBonusPct, maxBonusPct)
			else ("- +%d%% MAX XP BONUS ALREADY ACTIVE"):format(maxBonusPct)
		rewardLines[3].Text = "- LEVEL AND XP RESET TO LV 1"
		rewardLines[4].Text = "- CLASSES, SKINS AND DIAMONDS STAY YOURS"

		if confirming then
			confirmTitle.Text = ("PRESTIGE TO %s?"):format(Progress.prestigeLabel(nextStar))
			confirmTitle.TextColor3 = nextColor
			confirmReward.Text = if gainPct > 0
				then ("REWARD: %s STAR, +%d DIAMONDS, +%d%% XP"):format(Progress.prestigeLabel(nextStar), PrestigeCfg.DiamondsPerStar, gainPct)
				else ("REWARD: %s STAR, +%d DIAMONDS"):format(Progress.prestigeLabel(nextStar), PrestigeCfg.DiamondsPerStar)
			confirmButton.setEnabled(not busy)
			confirmButton.setColor(if busy then Colors.Gray else Colors.Green)
			cancelButton.setEnabled(not busy)
		elseif not ready then
			prestigeButton.setEnabled(false)
			prestigeButton.setColor(Colors.Gray)
			prestigeButton.setText("LOADING...")
		elseif canDo then
			prestigeButton.setEnabled(not busy)
			prestigeButton.setColor(if busy then Colors.Gray else Colors.Green)
			prestigeButton.setText(("PRESTIGE (%s)"):format(Progress.prestigeLabel(nextStar)))
		else
			prestigeButton.setEnabled(false)
			prestigeButton.setColor(Colors.Gray)
			prestigeButton.setText(("REACH LV %d (%d/%d)"):format(PrestigeCfg.Level, level, PrestigeCfg.Level))
		end
	end

	statusLabel.Text = statusMessage
	statusLabel.TextColor3 = statusColor
end

Remotes.get(Remotes.Names.PrestigeResult).OnClientEvent:Connect(function(ok: any, _newPrestige: any, _diamonds: any, message: any)
	busy = false
	confirming = false
	statusMessage = if typeof(message) == "string" then Theme.pixelText(string.upper(message)) else ""
	statusColor = if ok == true then Colors.Green else Colors.Red
	if ok == true then
		PixelButton.click()
	end
	refresh()
end)

for _, name in { PlayerAttr.Xp, PlayerAttr.Level, PlayerAttr.Prestige, PlayerAttr.ProfileStatus } do
	localPlayer:GetAttributeChangedSignal(name):Connect(refresh)
end
refresh()

function LevelWindow.canPrestige(): boolean
	local status = localPlayer:GetAttribute(PlayerAttr.ProfileStatus)
	if status ~= ProfileStatus.Ready and status ~= ProfileStatus.Offline then
		return false
	end
	local xp = tonumber(localPlayer:GetAttribute(PlayerAttr.Xp)) or 0
	local prestige = math.clamp(math.floor(tonumber(localPlayer:GetAttribute(PlayerAttr.Prestige)) or 0), 0, PrestigeCfg.Max)
	return Progress.canPrestige(xp, prestige)
end

function LevelWindow.open()
	window.open()
end

function LevelWindow.close()
	window.close()
end

function LevelWindow.toggle()
	window.toggle()
end

function LevelWindow.isOpen(): boolean
	return window.isOpen()
end

return LevelWindow
