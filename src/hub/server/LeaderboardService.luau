-- The plaza and the portable records window use the same server snapshots.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserService = game:GetService("UserService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))
local RecordStore = require(script.Parent:WaitForChild("RecordStore"))

local Settings = Config.Leaderboard
local hex = Color3.fromHex

local NAVY = hex("162747")
local DARK = hex("0C152D")
local GOLD = hex("FFBE32")
local MARBLE = hex("FFF2CF")
local MINT = hex("41E2C2")
local SKY = hex("80CEFF")
local MEDALS = { hex("F2C230"), hex("C9CED6"), hex("CD8A4A") } -- золото, серебро, бронза

local LeaderboardService = {}

type Row = { frame: Frame, medal: Frame, rank: TextLabel, names: TextLabel, nights: TextLabel }
type Board = { kind: "teams" | "arrests", scope: string, rows: { Row }, status: TextLabel, subtitle: TextLabel }

local boards: { Board } = {}
local podiums: {Instance} = {}
local nameCache: { [number]: string } = {}

local function label(parent: Instance, props: { [string]: any }): TextLabel
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.FredokaOne
	text.TextScaled = true
	text.TextColor3 = Color3.new(1, 1, 1)
	for key, value in props do
		(text :: any)[key] = value
	end
	text.Parent = parent
	return text
end

local function frame(parent: Instance, position: UDim2, size: UDim2, color: Color3, zIndex: number): Frame
	local f = Instance.new("Frame")
	f.Position = position
	f.Size = size
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.ZIndex = zIndex
	f.Parent = parent
	return f
end

local function corner(parent: Instance, radius: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = parent
end

-- Рисует пустую доску: заголовок, шапка таблицы, 10 строк, надпись поверх (загрузка, ошибка, пусто).
local function buildBoard(
	part: BasePart,
	kind: "teams" | "arrests",
	scope: string,
	title: string,
	subtitle: string,
	colHeader: string,
	valueHeader: string,
	footer: string
): Board
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Leaderboard"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 80
	gui.LightInfluence = 0
	gui.Parent = part
	local root = frame(gui, UDim2.new(), UDim2.fromScale(1, 1), DARK, 1)
	local accent = if scope == "Weekly" then MINT elseif kind == "arrests" then SKY else GOLD
	local edge = frame(root, UDim2.fromScale(.009,.012), UDim2.fromScale(.982,.976), MARBLE, 1)
	corner(edge, UDim.new(.035,0))
	local face = frame(edge, UDim2.fromScale(.006,.008), UDim2.fromScale(.988,.984), NAVY, 1)
	corner(face, UDim.new(.03,0))
	for _, x in {0, .973} do
		corner(frame(root, UDim2.fromScale(x,.474), UDim2.fromScale(.027,.052), DARK, 6), UDim.new(.5,0))
	end
	local head = frame(root, UDim2.fromScale(.035,.04), UDim2.fromScale(.93,.112), DARK, 2)
	corner(head, UDim.new(.18,0))
	local chip = frame(head, UDim2.fromScale(.014,.15), UDim2.fromScale(.105,.70), accent, 3)
	corner(chip, UDim.new(.2,0))
	label(chip, {Text = if kind == "arrests" then "03" elseif scope == "Weekly" then "02" else "01",
		TextColor3 = DARK, Size = UDim2.fromScale(1,.91), ZIndex = 4})
	label(head, {Text = title, TextColor3 = MARBLE, TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromScale(.145,.15), Size = UDim2.fromScale(.46,.68), ZIndex = 3})
	local sub = label(head, {Text = subtitle, TextColor3 = accent, TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.fromScale(.625,.26), Size = UDim2.fromScale(.345,.46), ZIndex = 3})
	for i=0,29 do
		frame(root, UDim2.fromScale(.042+i*.031,.166), UDim2.fromScale(.018,.004), accent, 2)
	end
	for i, text in {"RANK", colHeader, valueHeader} do
		label(root, {Text=text, TextColor3=accent, TextXAlignment=if i==2 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center,
			Position=UDim2.fromScale(({.046,.16,.758})[i],.183), Size=UDim2.fromScale(({.084,.5,.19})[i],.039), ZIndex=3})
	end
	local rows: { Row } = {}
	local top, rowH = 0.234, 0.675 / Settings.Top
	for index = 1, Settings.Top do
		local y = top + (index - 1) * rowH
		local rowFrame = frame(root, UDim2.fromScale(0.04, y), UDim2.fromScale(0.92, rowH - 0.008), if index % 2 == 0 then hex("233C60") else DARK, 2)
		rowFrame.BackgroundTransparency = 0
		corner(rowFrame, UDim.new(0.25, 0))
		local medal = frame(rowFrame, UDim2.fromScale(0.015, 0.1), UDim2.fromScale(0.07, 0.8), MEDALS[index] or NAVY, 3)
		corner(medal, UDim.new(0.5, 0))
		medal.Visible = true
		local rank = label(rowFrame, {
			Text = tostring(index),
			TextColor3 = if index <= 3 then NAVY else MARBLE,
			Position = UDim2.fromScale(0.015, 0.12),
			Size = UDim2.fromScale(0.07, 0.76),
			ZIndex = 4,
		})
		local names = label(rowFrame, {
			Text = "",
			Font = Enum.Font.GothamBold,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromScale(0.13, 0.15),
			Size = UDim2.fromScale(0.62, 0.7),
			ZIndex = 4,
		})
		local nights = label(rowFrame, {
			Text = "",
			TextColor3 = MEDALS[index] or accent,
			Position = UDim2.fromScale(0.78, 0.1),
			Size = UDim2.fromScale(0.18, 0.8),
			ZIndex = 4,
		})
		table.insert(rows, { frame = rowFrame, medal = medal, rank = rank, names = names, nights = nights })
	end
	label(root, {
		Text = footer,
		TextColor3 = MARBLE,
		Font = Enum.Font.GothamBold,
		Position = UDim2.fromScale(0.1, 0.919),
		Size = UDim2.fromScale(0.8, 0.04),
		ZIndex = 2,
	})
	local status = label(root, {
		Text = "Loading records...",
		TextColor3 = MARBLE,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.58),
		Size = UDim2.fromScale(0.84, 0.09),
		BackgroundTransparency = 0.1,
		BackgroundColor3 = NAVY,
		ZIndex = 6,
	})
	corner(status, UDim.new(0.3, 0))
	return { kind = kind, scope = scope, rows = rows, status = status, subtitle = sub }
end

-- Имена игроков (DisplayName) одним запросом на всех, кого ещё не знаем.
local function fetchNames(userIds: { number })
	local unknown = {}
	for _, id in userIds do
		if not nameCache[id] and not table.find(unknown, id) then
			table.insert(unknown, id)
		end
	end
	if #unknown == 0 then
		return
	end
	local ok, infos = pcall(UserService.GetUserInfosByUserIdsAsync, UserService, unknown)
	if not ok or typeof(infos) ~= "table" then
		warn("[LeaderboardService] Не удалось получить имена игроков: " .. tostring(infos))
		return
	end
	for _, info in infos do
		if typeof(info) == "table" and typeof(info.Id) == "number" then
			nameCache[info.Id] = tostring(info.DisplayName or info.Username or "Guard")
		end
	end
end

local function showStatus(board: Board, text: string?)
	board.status.Visible = text ~= nil
	for _, row in board.rows do
		row.frame.Visible = text == nil and row.names.Text ~= ""
	end
	if text then
		board.status.Text = text
	end
end

-- Replicate a complete page at once, including its difficulty. Reading a tab never calls DataStore.
local function publish(board: Board, level: string, entries: {any}?, message: string?)
	local key = "Records" .. board.scope .. (if board.kind == "teams" then level else "")
	local data = {}
	local current: {any} = entries or {}
	for index, entry in current do
		local row = board.rows[index]
		if row then
			table.insert(data, {name = row.names.Text, score = row.nights.Text, ids = entry.userIds or {entry.userId}})
		end
	end
	ReplicatedStorage:SetAttribute(key, HttpService:JSONEncode({rows=data, message=message, updated=os.time()}))
end

local function setUnavailable(board: Board, err: string?, level: string)
	if not RunService:IsStudio() then
		warn(("[LeaderboardService] Доска %s недоступна: %s"):format(board.scope, tostring(err)))
	end
	showStatus(board, if RunService:IsStudio() then "Leaderboard unavailable in Studio" else "Leaderboard unavailable — try again later")
	publish(board, level, nil, board.status.Text)
	for _, row in board.rows do
		row.names.Text = ""
		row.nights.Text = ""
	end
end

-- Перечитывает все доски. false — хранилище недоступно.
local function refresh(level: string, teamsOnly: boolean?): boolean
	local allOk = true
	for _, board in boards do
		if board.kind == "arrests" then
			if teamsOnly then continue end
			local entries, err = RecordStore.topArrests(Settings.Top)
			if not entries then
				allOk = false
				setUnavailable(board, err, level)
				continue
			end
			local ids = {}
			for _, entry in entries do
				table.insert(ids, entry.userId)
			end
			fetchNames(ids)
			for index, row in board.rows do
				local entry = entries[index]
				local podium=podiums[index]
				if podium then
					podium:SetAttribute("GuardId",if entry then entry.userId else nil)
				end
				if entry then
					row.names.Text = nameCache[entry.userId] or "Guard"
					row.nights.Text = tostring(entry.arrests)
				else
					row.names.Text = ""
					row.nights.Text = ""
				end
			end
			publish(board, level, entries, nil)
			showStatus(board, if #entries == 0 then "No arrests recorded yet!" else nil)
			continue
		end
		local entries, err = RecordStore.top(board.scope, Settings.Top, level)

		if not entries then
			allOk = false
			board.subtitle.Text = string.upper(level)
			setUnavailable(board, err, level)
			continue
		end
		local ids = {}
		for _, entry in entries do
			for _, id in entry.userIds do
				table.insert(ids, id)
			end
		end
		fetchNames(ids)
		for index, row in board.rows do
			local entry = entries[index]
			if entry then
				local names = {}
				for _, id in entry.userIds do
					table.insert(names, nameCache[id] or "Guard")
				end
				row.names.Text = table.concat(names, ", ")
				row.nights.Text = tostring(entry.nights)
			else
				row.names.Text = ""
				row.nights.Text = ""
			end
		end
		board.subtitle.Text = string.upper(level) .. "   /   TEAMS"
		publish(board, level, entries, nil)
		showStatus(board, if #entries == 0 then "No records yet — be the first team!" else nil)
	end
	return allOk
end

function LeaderboardService.init(map: Instance)
	for rank,slot in {2,1,3} do
		local podium=map:FindFirstChild("Podium"..slot)
		if podium then podiums[rank]=podium end
	end
	for _, spec in {
		{
			name = MapSchema.LeaderboardAllTime,
			kind = "teams" :: "teams",
			scope = "AllTime",
			title = "ALL TIME",
			subtitle = "TEAM RECORDS",
			col = "TEAM",
			val = "NIGHTS",
			footer = "Best run by each team",
		},
		{
			name = MapSchema.LeaderboardWeekly,
			kind = "teams" :: "teams",
			scope = "Weekly",
			title = "THIS WEEK",
			subtitle = "TEAM RECORDS",
			col = "TEAM",
			val = "NIGHTS",
			footer = "Starts over every Monday",
		},
		{
			name = MapSchema.LeaderboardArrests,
			kind = "arrests" :: "arrests",
			scope = "Arrests",
			title = "TOP ARRESTS",
			subtitle = "ALL TIME",
			col = "GUARD",
			val = "ARRESTS",
			footer = "Total arrests by each guard",
		},
	} do
		local part = map:FindFirstChild(spec.name, true)
		if part and part:IsA("BasePart") then
			table.insert(boards, buildBoard(part, spec.kind, spec.scope, spec.title, spec.subtitle, spec.col, spec.val, spec.footer))
		else
			warn("[LeaderboardService] Нет доски " .. spec.name)
		end
	end
	task.spawn(function()
		local level = "Normal"
		refresh("Hard", true)
		while true do
			local ok = refresh(level)
			level = if level == "Normal" then "Hard" else "Normal"
			if not ok and RunService:IsStudio() then
				break -- в Studio без доступа к API ответ не изменится; надпись уже на доске
			end
			task.wait(Settings.RefreshSeconds)
		end
	end)
end

return LeaderboardService
