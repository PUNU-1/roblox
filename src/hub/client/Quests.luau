-- Окно QUESTS в хабе (этап 6, блок H1, решение 85): 3 ежедневных задания с полосками прогресса и наградой.
-- Задания выбирает, считает и сохраняет сервер (ProgressService → ProfileStore, день — по UTC, как у подарков);
-- окно только читает атрибут игрока Quests (JSON, Progress.decodeQuests). Выполненное — с галочкой, награда
-- уже начислена; незаконченные видны с полосками («2/6»). Новые задания — через «5H 12M».
-- Вкладки сверху: QUESTS, BADGES (достижения) и FRIENDS (рекорды друзей, этап 6, блок H2).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local Progress = require(Shared:WaitForChild("Progress"))
local UI = script.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local PixelIcon = require(UI:WaitForChild("PixelIcon"))
local PixelButton = require(UI:WaitForChild("PixelButton"))
local PixelWindow = require(UI:WaitForChild("PixelWindow"))

local Colors = Theme.Colors
local PlayerAttr = GameState.PlayerAttr
local ProfileStatus = GameState.ProfileStatus

local localPlayer = Players.LocalPlayer

local Quests = {}

local WIDTH, HEIGHT = 760, 470
local TAB_H = 44
local ROW_H, ROW_GAP = 84, 10

local window = PixelWindow.new({ name = "Quests", title = "QUESTS", width = WIDTH, height = HEIGHT })
local content = window.content

---------------------------------------------------------------- вкладки

type Tab = { name: string, page: Frame, button: PixelButton.TextButtonObject, refresh: () -> () }
local tabs: { Tab } = {}
local current = 1

local function selectTab(index: number)
	current = index
	for i, tab in tabs do
		local on = i == index
		tab.page.Visible = on
		tab.button.setColor(if on then Colors.Turquoise else Colors.NavyLight, if on then Colors.Navy else Colors.White)
	end
	window.setTitle(tabs[index].name)
	tabs[index].refresh()
end

local function addTab(name: string, refresh: (page: Frame) -> ()): Frame
	local index = #tabs + 1
	local page = Theme.new("Frame", {
		Name = name,
		Position = UDim2.fromOffset(0, TAB_H + 8),
		Size = UDim2.new(1, 0, 1, -TAB_H - 8),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 3,
		Parent = content,
	})
	local button = PixelButton.text({
		name = name .. "Tab",
		text = name,
		textSize = 12,
		color = Colors.NavyLight,
		position = UDim2.fromOffset((index - 1) * 182, 0),
		size = UDim2.fromOffset(174, TAB_H),
		zIndex = 4,
		parent = content,
		onActivated = function()
			selectTab(index)
		end,
	})
	table.insert(tabs, {
		name = name,
		page = page,
		button = button,
		refresh = function()
			refresh(page)
		end,
	})
	return page
end

---------------------------------------------------------------- вкладка QUESTS

local function timeLeft(seconds: number): string
	local total = math.ceil(seconds)
	local hours = total // 3600
	local minutes = (total % 3600) // 60
	if hours > 0 then
		return ("%dH %02dM"):format(hours, minutes)
	end
	return ("%dM %02dS"):format(minutes, total % 60)
end

type Row = {
	frame: Frame,
	icon: Frame,
	check: Frame,
	text: TextLabel,
	fill: Frame,
	count: TextLabel,
	reward: TextLabel,
	gem: Frame,
}
local rows: { Row } = {}
local questHint: TextLabel
local questNote: TextLabel

local questPage = addTab("QUESTS", function()
	-- заполняется ниже (refreshQuests)
end)

questHint = Theme.pixelLabel({
	Name = "Hint",
	Size = UDim2.new(1, 0, 0, 14),
	TextColor3 = Colors.Marble,
	ZIndex = 3,
	Parent = questPage,
}, 8, 1)

for index = 1, Config.Quests.PerDay do
	local frame = Theme.new("Frame", {
		Name = "Quest" .. index,
		Position = UDim2.fromOffset(8, 24 + (index - 1) * (ROW_H + ROW_GAP)),
		Size = UDim2.new(1, -16, 0, ROW_H),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = questPage,
	})
	local inset = PixelWindow.box(frame, Colors.Marble, Colors.NavyLight)
	local icon = PixelIcon.new("Quests", true, 5)
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, inset + 8, 0.5, 0)
	icon.Size = PixelIcon.size("Quests", 3)
	icon.Parent = frame
	local check = PixelIcon.new("Check", true, 6)
	check.AnchorPoint = Vector2.new(0, 0.5)
	check.Position = UDim2.new(0, inset + 8, 0.5, 0)
	check.Size = PixelIcon.size("Check", 3)
	check.Visible = false
	check.Parent = frame
	local left = inset + 8 + 48 + 14
	local text = Theme.label({
		MaxTextSize = 17,
		Position = UDim2.fromOffset(left, inset + 4),
		Size = UDim2.new(1, -left - 150, 0, 27),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		ZIndex = 5,
		Parent = frame,
	})
	local track = Theme.new("Frame", {
		Position = UDim2.fromOffset(left, inset + 36),
		Size = UDim2.new(1, -left - 150, 0, 16),
		BackgroundColor3 = Colors.Dark,
		BorderSizePixel = 0,
		ZIndex = 5,
		Parent = frame,
	})
	local fill = Theme.new("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Colors.Gold,
		BorderSizePixel = 0,
		ZIndex = 6,
		Parent = track,
	})
	Theme.corner(8).Parent = track
	Theme.corner(8).Parent = fill
	local count = Theme.pixelLabel({ Size = UDim2.fromScale(1, 1), ZIndex = 7, Parent = track }, 13, 1)
	local reward = Theme.pixelLabel({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -inset - 48, 0.5, 0),
		Size = UDim2.fromOffset(90, 20),
		TextColor3 = Colors.Navy,
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 5,
		Parent = frame,
	}, 18, 0)
	local gem = PixelIcon.new("Diamond", true, 5)
	gem.AnchorPoint = Vector2.new(1, 0.5)
	gem.Position = UDim2.new(1, -inset - 10, 0.5, 0)
	gem.Size = PixelIcon.size("Diamond", 2)
	gem.Parent = frame
	table.insert(rows, { frame = frame, icon = icon, check = check, text = text, fill = fill, count = count, reward = reward, gem = gem })
end

questNote = Theme.pixelLabel({
	Name = "Note",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -4),
	Size = UDim2.new(1, -20, 0, 12),
	TextColor3 = Colors.Marble,
	TextWrapped = true,
	ZIndex = 3,
	Parent = questPage,
}, 8, 1)

local function refreshQuests()
	local status = localPlayer:GetAttribute(PlayerAttr.ProfileStatus)
	local ready = status == ProfileStatus.Ready or status == ProfileStatus.Offline
	local now = Workspace:GetServerTimeNow()
	local today = GameState.dayNumber(now)
	local day, list = Progress.decodeQuests(localPlayer:GetAttribute(PlayerAttr.Quests))
	local fresh = ready and day == today and #list > 0
	if current==1 then
		local completed=0
		for _,q in list do if q.d then completed+=1 end end
		window.setTitle(if fresh then ("DAILY QUESTS   /   %d OF %d DONE"):format(completed,#list) else "DAILY QUESTS")
	end
	if not ready then
		questHint.Text = if status == ProfileStatus.Error then "QUESTS ARE UNAVAILABLE - TRYING AGAIN" else "LOADING..."
	elseif not fresh then
		questHint.Text = "NEW QUESTS ARE COMING..."
	else
		local left = (today + 1) * Config.DailyGift.DaySeconds - now
		questHint.Text = "NEW QUESTS IN " .. timeLeft(math.max(0, left)) .. " - PLAY IN THE MUSEUM TO FINISH THEM"
	end
	for index, row in rows do
		local quest = if fresh then list[index] else nil
		row.frame.Visible = quest ~= nil
		if quest then
			row.text.Text = Progress.questText(quest)
			row.text.TextColor3 = if quest.d then Color3.fromHex("00604D") else Colors.Dark
			row.icon.Visible = not quest.d
			row.check.Visible = quest.d
			row.fill.Size = UDim2.fromScale(math.clamp(quest.p / math.max(1, quest.g), 0, 1), 1)
			row.fill.BackgroundColor3 = if quest.d then Colors.Green else Colors.Turquoise
			row.count.Text = if quest.d then "DONE!" else ("%d/%d"):format(quest.p, quest.g)
			row.reward.Text = "+" .. quest.r
			row.reward.TextTransparency = if quest.d then 0.5 else 0
		end
	end
	questNote.Text = if status == ProfileStatus.Offline then "NOT SAVED IN STUDIO" else "REWARDS ARE ADDED AT ONCE WHEN A QUEST IS DONE"
end
tabs[1].refresh = refreshQuests

---------------------------------------------------------------- вкладка WEEKLY (этап 9, S10)

local function formatWeekLeft(seconds: number): string
	local total = math.max(0, math.ceil(seconds))
	local days = total // 86400
	local hours = (total % 86400) // 3600
	if days > 0 then
		return ("%dD %02dH"):format(days, hours)
	end
	return timeLeft(seconds)
end

local weeklyPage = addTab("WEEKLY", function() end)
local weeklyHint = Theme.pixelLabel({
	Name = "Hint",
	Size = UDim2.new(1, 0, 0, 14),
	TextColor3 = Colors.Marble,
	ZIndex = 3,
	Parent = weeklyPage,
}, 8, 1)

local eventCard = Theme.new("Frame", {
	Name = "EventCard",
	Position = UDim2.fromOffset(8, 28),
	Size = UDim2.new(1, -16, 0, 118),
	BackgroundTransparency = 1,
	ZIndex = 3,
	Parent = weeklyPage,
})
local eventInset = PixelWindow.box(eventCard, Colors.NavyLight, Colors.Gold)
local eventBadge = Theme.pixelLabel({
	Position = UDim2.fromOffset(eventInset + 12, eventInset + 10),
	Size = UDim2.new(1, -2 * eventInset - 24, 0, 14),
	Text = "THIS WEEK'S EVENT",
	TextColor3 = Colors.Marble,
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 5,
	Parent = eventCard,
}, 8, 1)
local eventTitle = Theme.pixelLabel({
	Position = UDim2.fromOffset(eventInset + 12, eventInset + 30),
	Size = UDim2.new(1, -2 * eventInset - 24, 0, 26),
	Text = "",
	TextColor3 = Colors.Gold,
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 5,
	Parent = eventCard,
}, 20, 2)
local eventRule = Theme.pixelLabel({
	Position = UDim2.fromOffset(eventInset + 12, eventInset + 64),
	Size = UDim2.new(1, -2 * eventInset - 24, 0, 22),
	Text = "",
	TextColor3 = Colors.White,
	TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 5,
	Parent = eventCard,
}, 12, 1)

local weeklyRowFrame = Theme.new("Frame", {
	Name = "WeeklyQuest",
	Position = UDim2.fromOffset(8, 162),
	Size = UDim2.new(1, -16, 0, 96),
	BackgroundTransparency = 1,
	ZIndex = 3,
	Parent = weeklyPage,
})
local wInset = PixelWindow.box(weeklyRowFrame, Colors.NavyLight, Colors.Gray)
local wIcon = PixelIcon.new("Quests", true, 5)
wIcon.AnchorPoint = Vector2.new(0, 0.5)
wIcon.Position = UDim2.new(0, wInset + 8, 0.5, 0)
wIcon.Size = PixelIcon.size("Quests", 3)
wIcon.Parent = weeklyRowFrame
local wCheck = PixelIcon.new("Check", true, 6)
wCheck.AnchorPoint = Vector2.new(0, 0.5)
wCheck.Position = UDim2.new(0, wInset + 8, 0.5, 0)
wCheck.Size = PixelIcon.size("Check", 3)
wCheck.Visible = false
wCheck.Parent = weeklyRowFrame
local wLeft = wInset + 8 + 48 + 14
local wText = Theme.pixelLabel({
	Position = UDim2.fromOffset(wLeft, wInset + 10),
	Size = UDim2.new(1, -wLeft - 150, 0, 18),
	TextXAlignment = Enum.TextXAlignment.Left,
	TextWrapped = true,
	ZIndex = 5,
	Parent = weeklyRowFrame,
}, 12, 2)
local wTrack = Theme.new("Frame", {
	Position = UDim2.fromOffset(wLeft, wInset + 42),
	Size = UDim2.new(1, -wLeft - 150, 0, 18),
	BackgroundColor3 = Colors.Dark,
	BorderSizePixel = 0,
	ZIndex = 5,
	Parent = weeklyRowFrame,
})
local wFill = Theme.new("Frame", {
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = Colors.Gold,
	BorderSizePixel = 0,
	ZIndex = 6,
	Parent = wTrack,
})
local wCount = Theme.pixelLabel({ Size = UDim2.fromScale(1, 1), ZIndex = 7, Parent = wTrack }, 8, 1)
local wReward = Theme.pixelLabel({
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -wInset - 48, 0.5, 0),
	Size = UDim2.fromOffset(90, 20),
	TextColor3 = Colors.Diamond,
	TextXAlignment = Enum.TextXAlignment.Right,
	ZIndex = 5,
	Parent = weeklyRowFrame,
}, 16, 2)
local wGem = PixelIcon.new("Diamond", true, 5)
wGem.AnchorPoint = Vector2.new(1, 0.5)
wGem.Position = UDim2.new(1, -wInset - 10, 0.5, 0)
wGem.Size = PixelIcon.size("Diamond", 2)
wGem.Parent = weeklyRowFrame

local weeklyNote = Theme.pixelLabel({
	Name = "Note",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -4),
	Size = UDim2.new(1, -20, 0, 12),
	TextColor3 = Colors.Marble,
	TextWrapped = true,
	ZIndex = 3,
	Parent = weeklyPage,
}, 8, 1)

local function refreshWeekly()
	local status = localPlayer:GetAttribute(PlayerAttr.ProfileStatus)
	local ready = status == ProfileStatus.Ready or status == ProfileStatus.Offline
	local now = Workspace:GetServerTimeNow()
	local week = GameState.weekNumber(now)
	local serverEvent = GameState.get(GameState.Attr.WeeklyEvent)
	local eventId = if typeof(serverEvent) == "string" and GameState.weeklyEventInfo(serverEvent)
		then serverEvent
		else GameState.weeklyEventIdForWeek(week)
	local info = GameState.weeklyEventInfo(eventId)
	local left = GameState.weekEndsAt(week) - now
	weeklyHint.Text = "ENDS IN " .. formatWeekLeft(left) .. " - RESETS MONDAY 00:00 UTC"
	if info then
		eventBadge.Text = "THIS WEEK'S EVENT"
		eventTitle.Text = tostring(info.Title)
		eventTitle.TextColor3 = if typeof(info.Color) == "Color3" then info.Color else Colors.Gold
		eventRule.Text = tostring(info.Rule)
	end
	local wq = Progress.decodeWeekly(localPlayer:GetAttribute(PlayerAttr.WeeklyQuest))
	local fresh = ready and wq ~= nil and wq.w == week and wq.e == eventId
	if fresh and wq then
		local qInfo = GameState.weeklyEventInfo(wq.e)
		wText.Text = if qInfo then tostring(qInfo.QuestText) else string.upper(wq.k)
		wText.TextColor3 = if wq.d then Colors.Green else Colors.White
		wIcon.Visible = not wq.d
		wCheck.Visible = wq.d
		wFill.Size = UDim2.fromScale(math.clamp(wq.p / math.max(1, wq.g), 0, 1), 1)
		wFill.BackgroundColor3 = if wq.d then Colors.Green else Colors.Gold
		wCount.Text = if wq.d then "DONE!" else ("%d/%d"):format(wq.p, wq.g)
		wReward.Text = "+" .. wq.r
		wReward.TextTransparency = if wq.d then 0.5 else 0
	elseif info then
		wText.Text = tostring(info.QuestText)
		wText.TextColor3 = Colors.White
		wIcon.Visible = true
		wCheck.Visible = false
		local goal = math.max(1, tonumber(info.QuestGoal) or 1)
		wFill.Size = UDim2.fromScale(0, 1)
		wFill.BackgroundColor3 = Colors.Gold
		wCount.Text = if not ready then "..." else ("0/%d"):format(goal)
		wReward.Text = "+" .. tostring(tonumber(info.QuestReward) or 5)
		wReward.TextTransparency = 0
	end
	weeklyNote.Text = if status == ProfileStatus.Offline then "NOT SAVED IN STUDIO" else "WEEKLY REWARD IS GRANTED ONCE PER WEEK"
end
tabs[#tabs].refresh = refreshWeekly

---------------------------------------------------------------- вкладка BADGES

-- 9 достижений сеткой 3 × 3: медаль (серая, пока не получено), название, условие и «3/5» или DONE.
-- Счётчики — атрибут Stats (JSON, Progress.decodeStats). Значок Roblox выдаёт сервер, если владелец вписал номер.
local BADGE_COLUMNS, BADGE_GAP, BADGE_H = 3, 10, 98

type BadgeCard = { id: string, frame: Frame, icon: Frame, lockIcon: Frame, title: TextLabel, count: TextLabel }
local badgeCards: { BadgeCard } = {}
local badgeHint: TextLabel

local badgePage = addTab("BADGES", function() end)

badgeHint = Theme.pixelLabel({
	Name = "Hint",
	Size = UDim2.new(1, 0, 0, 14),
	TextColor3 = Colors.Marble,
	ZIndex = 3,
	Parent = badgePage,
}, 8, 1)

local badgeRows = math.max(1, math.ceil(#Config.Badges.Order / BADGE_COLUMNS))
local badgeList = Theme.new("ScrollingFrame", {
	Name = "BadgeList",
	Position = UDim2.fromOffset(0, 22),
	Size = UDim2.new(1, 0, 1, -22),
	CanvasSize = UDim2.fromOffset(0, badgeRows * (BADGE_H + BADGE_GAP) - BADGE_GAP),
	ScrollBarThickness = 6,
	ScrollBarImageColor3 = Colors.Gray,
	BorderSizePixel = 0,
	BackgroundTransparency = 1,
	ZIndex = 3,
	Parent = badgePage,
})

for index, id in Config.Badges.Order do
	local info = (Config.Badges :: any)[id]
	local column = (index - 1) % BADGE_COLUMNS
	local row = (index - 1) // BADGE_COLUMNS
	local frame = Theme.new("Frame", {
		Name = id,
		Position = UDim2.new(column / BADGE_COLUMNS, 4 + column * 2, 0, row * (BADGE_H + BADGE_GAP)),
		Size = UDim2.new(1 / BADGE_COLUMNS, -BADGE_GAP - 4, 0, BADGE_H),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = badgeList,
	})
	local inset = PixelWindow.box(frame, Colors.NavyLight, Colors.Gray)
	local icon = PixelIcon.new("Medal", true, 5)
	icon.Position = UDim2.fromOffset(inset + 6, inset + 8)
	icon.Size = PixelIcon.size("Medal", 2)
	icon.Parent = frame
	-- Не получено — та же медаль тёмным силуэтом
	local lockIcon = PixelIcon.new({ rows = PixelIcon.Icons.Medal.rows, palette = { K = "141420", r = "3A3F4E", b = "3A3F4E", y = "4A5063", Y = "566078", d = "3A3F4E" } }, false, 5)
	lockIcon.Position = icon.Position
	lockIcon.Size = icon.Size
	lockIcon.Parent = frame
	local left = inset + 6 + 32 + 8
	local title = Theme.pixelLabel({
		Position = UDim2.fromOffset(left, inset + 8),
		Size = UDim2.new(1, -left - inset - 4, 0, 10),
		Text = tostring(info.Title),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 5,
		Parent = frame,
	}, 8, 1)
	Theme.pixelLabel({
		Position = UDim2.fromOffset(left, inset + 24),
		Size = UDim2.new(1, -left - inset - 4, 0, 30),
		Text = string.upper(tostring(info.Text)),
		TextColor3 = Colors.Marble,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		ZIndex = 5,
		Parent = frame,
	}, 8, 1)
	local count = Theme.pixelLabel({
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, left, 1, -inset - 6),
		Size = UDim2.new(1, -left - inset - 4, 0, 10),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 5,
		Parent = frame,
	}, 8, 1)
	table.insert(badgeCards, { id = id, frame = frame, icon = icon, lockIcon = lockIcon, title = title, count = count })
end

local function refreshBadges()
	local status = localPlayer:GetAttribute(PlayerAttr.ProfileStatus)
	local ready = status == ProfileStatus.Ready or status == ProfileStatus.Offline
	local data = Progress.decodeStats(localPlayer:GetAttribute(PlayerAttr.Stats))
	local earned = 0
	for _, card in badgeCards do
		local done = ready and data.badges[card.id] == true
		if done then
			earned += 1
		end
		local have, goal = Progress.badgeProgress(card.id, data)
		card.icon.Visible = done
		card.lockIcon.Visible = not done
		card.title.TextColor3 = if done then Colors.Gold else Colors.White
		card.count.Text = if done then "DONE!" elseif ready then ("%d/%d"):format(have, goal) else "..."
		card.count.TextColor3 = if done then Colors.Green else Colors.Diamond
	end
	if not ready then
		badgeHint.Text = if status == ProfileStatus.Error then "BADGES ARE UNAVAILABLE - TRYING AGAIN" else "LOADING..."
	else
		badgeHint.Text = ("BADGES %d/%d"):format(earned, #badgeCards)
			.. (if status == ProfileStatus.Offline then " - NOT SAVED IN STUDIO" else "")
	end
end
tabs[#tabs].refresh = refreshBadges

---------------------------------------------------------------- вкладка FRIENDS (этап 6, блок H2)

-- Лучшие рекорды друзей (ночей за один забег) — атрибут FriendRecords, его пишет сервер (FriendService) из
-- профилей друзей. Сверху свой рекорд. Без доступа к API или без рекордов — «пока нет».
local FRIEND_ROW_H = 26
local friendPage = addTab("FRIENDS", function() end)
local friendHint = Theme.pixelLabel({
	Name = "Hint",
	Size = UDim2.new(1, 0, 0, 14),
	TextColor3 = Colors.Marble,
	ZIndex = 3,
	Parent = friendPage,
}, 8, 1)
local friendRows: { TextLabel } = {}
for index = 1, Config.FriendRecords.Show do
	table.insert(friendRows, Theme.pixelLabel({
		Name = "Friend" .. index,
		Position = UDim2.fromOffset(24, 26 + (index - 1) * FRIEND_ROW_H),
		Size = UDim2.new(1, -48, 0, 16),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 4,
		Parent = friendPage,
	}, 12, 2))
end

local function refreshFriends()
	local list = Progress.decodeFriendRecords(localPlayer:GetAttribute(PlayerAttr.FriendRecords))
	local mine = Progress.decodeStats(localPlayer:GetAttribute(PlayerAttr.Stats)).stats.bestRun or 0
	friendHint.Text = if #list > 0
		then ("YOUR RECORD: %d NIGHTS - BEST FRIENDS IN NIGHT GUARD"):format(mine)
		else ("YOUR RECORD: %d NIGHTS - NO FRIEND RECORDS YET. PLAY WITH FRIENDS!"):format(mine)
	for index, row in friendRows do
		local record = list[index]
		row.Visible = record ~= nil
		if record then
			row.Text = ("%d. %s - %d NIGHTS"):format(index, string.upper(record.n), record.v)
			row.TextColor3 = if record.v > mine then Colors.Turquoise else Colors.Gray
		end
	end
end
tabs[#tabs].refresh = refreshFriends

---------------------------------------------------------------- обновление

local function refreshCurrent()
	local tab = tabs[current]
	if tab and window.isOpen() then
		tab.refresh()
	end
end

for _, name in { PlayerAttr.Quests, PlayerAttr.WeeklyQuest, PlayerAttr.Stats, PlayerAttr.ProfileStatus, PlayerAttr.FriendRecords } do
	localPlayer:GetAttributeChangedSignal(name):Connect(refreshCurrent)
end
GameState.folder():GetAttributeChangedSignal(GameState.Attr.WeeklyEvent):Connect(refreshCurrent)

-- Пока окно открыто — отсчёт до новых заданий
local accumulator = 0
RunService.Heartbeat:Connect(function(dt)
	if not window.isOpen() then
		return
	end
	accumulator += dt
	if accumulator >= 1 then
		accumulator = 0
		refreshCurrent()
	end
end)

function Quests.open(tabIndex: number?)
	window.open()
	selectTab(tabIndex or 1)
end

function Quests.toggle()
	if window.isOpen() then
		window.close()
	else
		Quests.open(current)
	end
end

Quests.close = window.close
Quests.isOpen = window.isOpen

return Quests
