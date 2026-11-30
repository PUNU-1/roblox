-- Прогресс игрока (этап 6, блок H1, решение 85): опыт, уровни и звания, ежедневные задания, достижения.
-- Общий для хаба и музея (hub.project.json подключает этот файл). Сервисы музея сообщают, что произошло
-- (arrest, nightEnded, teamBought, revived, stunned, cameraRepaired, runStarted), этот модуль превращает это
-- в опыт и счётчики заданий и отдаёт ProfileStore (тот сохраняет разницей, внутри UpdateAsync).
-- Игроку — Remote ProgressEvent: LEVEL UP, «Quest done», новое достижение. Над головой — плашка «LV 7 GUARD».
-- Клиенту не доверяем ничего: всё считает сервер.
-- Достижения (Config.Badges) засчитываются в профиле всегда; если у достижения есть номер значка Roblox (BadgeId),
-- после записи профиля — BadgeService:AwardBadgeAsync в pcall с повтором (уже есть значок — не выдаём). Так и те,
-- кто заработал достижение до того, как владелец создал значок, получат его при следующей записи профиля.

local BadgeService = game:GetService("BadgeService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Progress = require(Shared:WaitForChild("Progress"))
local ProfileStore = require(script.Parent:WaitForChild("ProfileStore"))
local Retry = require(script.Parent:WaitForChild("Retry"))

local Settings = Config.Progress
local PlayerAttr = GameState.PlayerAttr
local Status = GameState.ProfileStatus

local ProgressService = {}

local PLATE_NAME = "RankPlate"

local started = false
local hideOwnPlate = false -- музей: от первого лица своя плашка мешала бы смотреть вверх
local eventRemote: RemoteEvent
local connections: { [Player]: { RBXScriptConnection } } = {}
local wingsRun: { [Player]: number } = {} -- в сколько крыльев игрок вложил за этот забег (достижение Shop Lover)
local badgeAsked: { [Player]: { [number]: boolean } } = {} -- какие значки Roblox уже выданы или выдаются в этот вход
local joinedAt: { [Player]: number } = {}

local okFont, pixelFont = pcall(Font.new, Config.PixelUI.Font)
local PLATE_FONT = if okFont then pixelFont else Font.fromEnum(Enum.Font.Arcade)

---------------------------------------------------------------- плашка над головой

-- Текст, цвет и престиж плашки: «LV 7 GUARD». nil — профиль ещё не загружен (плашки нет).
local function plateInfo(player: Player): (string?, Color3, number)
	local status = player:GetAttribute(PlayerAttr.ProfileStatus)
	if status ~= Status.Ready and status ~= Status.Offline then
		return nil, Color3.new(1, 1, 1), 0
	end
	local level = tonumber(player:GetAttribute(PlayerAttr.Level)) or 1
	local prestige = math.clamp(math.floor(tonumber(player:GetAttribute(PlayerAttr.Prestige)) or 0), 0, Config.Prestige.Max)
	local rank = Progress.rankOf(level)
	return ("LV %d %s"):format(level, rank.Name), rank.Color, prestige
end

local STAR_ROWS = {
	"....K....",
	"...KhK...",
	"KKKKKKKKK",
	"KhhYYYYYK",
	".KYYYYYK.",
	"..KYYYK..",
	"..KYKYK..",
	".KYK.KYK.",
	".KK...KK.",
}
local STAR_OUTLINE = Color3.fromHex("141420")

local function buildPrestigeStar(color: Color3, cell: number): Frame
	local cols = #STAR_ROWS[1]
	local rows = #STAR_ROWS
	local root = Instance.new("Frame")
	root.Name = "PrestigeStar"
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Size = UDim2.fromOffset(cols * cell, rows * cell)
	local highlight = color:Lerp(Color3.new(1, 1, 1), 0.45)
	for y, row in STAR_ROWS do
		local x = 1
		while x <= #row do
			local ch = string.sub(row, x, x)
			if ch == "." then
				x += 1
			else
				local run = 1
				while x + run <= #row and string.sub(row, x + run, x + run) == ch do
					run += 1
				end
				local px = Instance.new("Frame")
				px.BorderSizePixel = 0
				px.BackgroundColor3 = if ch == "K" then STAR_OUTLINE elseif ch == "h" then highlight else color
				px.Position = UDim2.fromOffset((x - 1) * cell, (y - 1) * cell)
				px.Size = UDim2.fromOffset(run * cell, cell)
				px.Parent = root
				x += run
			end
		end
	end
	return root
end

local function buildPlate(text: string, color: Color3, prestige: number): BillboardGui
	local plate = Settings.Plate
	local hasPrestige = prestige > 0
	local prestigeColor = if hasPrestige then Progress.prestigeColor(prestige) else color
	local prestigeTag = if hasPrestige then Progress.prestigeLabel(prestige) else ""
	local starSize = 18
	local tagW = if hasPrestige then #prestigeTag * plate.TextSize + 2 else 0
	local textX = if hasPrestige then 6 + starSize + 4 + tagW + 4 else 0
	local width = if hasPrestige
		then textX + #text * plate.TextSize + 8
		else #text * plate.TextSize + 16
	local height = if hasPrestige then plate.TextSize + 14 else plate.TextSize + 10

	local billboard = Instance.new("BillboardGui")
	billboard.Name = PLATE_NAME
	billboard.Size = UDim2.fromOffset(width, height)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, plate.Height, 0)
	billboard.MaxDistance = plate.MaxDistance
	billboard.LightInfluence = 0
	billboard.ResetOnSpawn = false
	local frame = Instance.new("Frame")
	frame.Name = "Box"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.fromHex("151821")
	frame.BackgroundTransparency = 0.2
	frame.BorderSizePixel = 0
	frame.Parent = billboard
	local stroke = Instance.new("UIStroke")
	stroke.Color = prestigeColor
	stroke.Thickness = if hasPrestige then 3 else 2
	stroke.LineJoinMode = Enum.LineJoinMode.Miter
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame
	if hasPrestige then
		local star = buildPrestigeStar(prestigeColor, 2)
		star.AnchorPoint = Vector2.new(0, 0.5)
		star.Position = UDim2.new(0, 6, 0.5, 0)
		star.Parent = frame
		local tagLabel = Instance.new("TextLabel")
		tagLabel.Name = "Prestige"
		tagLabel.Position = UDim2.fromOffset(6 + starSize + 4, 0)
		tagLabel.Size = UDim2.new(0, tagW, 1, 0)
		tagLabel.BackgroundTransparency = 1
		tagLabel.FontFace = PLATE_FONT
		tagLabel.TextSize = plate.TextSize
		tagLabel.TextColor3 = prestigeColor
		tagLabel.TextXAlignment = Enum.TextXAlignment.Left
		tagLabel.Text = prestigeTag
		tagLabel.Parent = frame
	end
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Position = if hasPrestige then UDim2.fromOffset(textX, 0) else UDim2.new()
	label.Size = if hasPrestige then UDim2.new(1, -textX - 4, 1, 0) else UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.FontFace = PLATE_FONT
	label.TextSize = plate.TextSize
	label.TextColor3 = color
	label.TextXAlignment = if hasPrestige then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
	label.Text = text
	label.Parent = frame
	return billboard
end

-- Плашка на модели (персонаж игрока; копия — у Фальшивого охранника, она не обновляется).
local function setPlate(model: Model, text: string?, color: Color3, prestige: number, hideFrom: Player?)
	local head = model:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) then
		return
	end
	local old = head:FindFirstChild(PLATE_NAME)
	if old then
		old:Destroy()
	end
	if not text then
		return
	end
	local plate = buildPlate(text, color, prestige)
	plate.PlayerToHideFrom = hideFrom
	plate.Adornee = head
	plate.Parent = head
end

local function refreshPlate(player: Player)
	local character = player.Character
	if not character then
		return
	end
	local text, color, prestige = plateInfo(player)
	setPlate(character, text, color, prestige, if hideOwnPlate then player else nil)
end

-- Фальшивый охранник (план FakeGuard) — копия игрока, поэтому и плашка как у него: иначе его видно сразу.
function ProgressService.attachPlate(model: Model, player: Player)
	local text, color, prestige = plateInfo(player)
	setPlate(model, text, color, prestige, nil)
end

---------------------------------------------------------------- салют и надписи

-- Салют над игроком (видят все): разноцветные искры вверх и вниз.
local function salute(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	local fx = Settings.Salute
	local attachment = Instance.new("Attachment")
	attachment.Name = "LevelUpSalute"
	attachment.Position = Vector3.new(0, 3, 0)
	attachment.Parent = root
	local keys = {}
	for index, color in fx.Colors do
		table.insert(keys, ColorSequenceKeypoint.new((index - 1) / math.max(1, #fx.Colors - 1), color))
	end
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(keys)
	emitter.LightEmission = 0.8
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 0.1) })
	emitter.Lifetime = NumberRange.new(1.2, 1.9)
	emitter.Speed = NumberRange.new(16, 28)
	emitter.SpreadAngle = Vector2.new(40, 40)
	emitter.Acceleration = Vector3.new(0, -32, 0)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-200, 200)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Rate = 0
	emitter.Parent = attachment
	emitter:Emit(fx.Particles)
	Debris:AddItem(attachment, 3)
end

-- Показать игроку, что случилось (надписи рисует клиент: UI/ProgressFx).
local function announce(player: Player, events: Progress.Events)
	if not player.Parent then
		return
	end
	if #events.levels > 0 then
		local level = events.levels[#events.levels]
		local rank = events.ranks[#events.ranks] or ""
		local diamonds = #events.levels * Settings.LevelDiamonds + #events.ranks * Settings.RankDiamonds
		eventRemote:FireClient(player, "LevelUp", level, rank, diamonds)
		salute(player)
	end
	for _, quest in events.quests do
		eventRemote:FireClient(player, "Quest", Progress.questText(quest), quest.r)
	end
	if events.weeklyDone then
		local info = GameState.weeklyEventInfo(events.weeklyDone.e)
		local text = if info then tostring(info.QuestText) else string.upper(events.weeklyDone.k)
		eventRemote:FireClient(player, "WeeklyQuest", text, events.weeklyDone.r)
	end
	for _, id in events.badges do
		local info = (Config.Badges :: any)[id]
		eventRemote:FireClient(player, "Badge", if info then tostring(info.Title) else id)
	end
	-- Коллекция (этап 6, блок H2): «NEW IN COLLECTION: SHADOW!», собрал всех — «+100»
	for _, card in events.cards do
		local group = string.match(card, "^(%a+):") or "Thief"
		eventRemote:FireClient(player, "Card", Progress.cardTitle(card), group)
	end
	for _, name in events.collections do
		local diamonds = if name == "thieves" then Config.Collection.ThievesDiamonds else Config.Collection.ExhibitsDiamonds
		eventRemote:FireClient(player, "Collection", name, diamonds)
	end
end

local function send(player: Player, delta: Progress.Delta)
	local nowTime = os.time()
	if delta.xp > 0 then
		delta.xp *= GameState.weeklyXpMultiplier(nowTime)
		if delta.weeklyWeek == 0 then
			delta.weeklyWeek = GameState.weekNumber(nowTime)
		end
	end
	local events = ProfileStore.addProgress(player, delta)
	if events then
		announce(player, events)
	end
end

local function questCount(delta: Progress.Delta, key: string, amount: number)
	delta.questDay = GameState.dayNumber(os.time())
	delta.quest[key] = (delta.quest[key] or 0) + amount
end

local function weeklyCount(delta: Progress.Delta, key: string, amount: number)
	delta.weeklyWeek = GameState.weekNumber(os.time())
	delta.weekly[key] = (delta.weekly[key] or 0) + amount
end

function ProgressService.previewXp(player: Player, baseXp: number): number
	local scaled = math.max(0, math.floor(baseXp)) * GameState.weeklyXpMultiplier(os.time())
	local prestige = tonumber(player:GetAttribute(PlayerAttr.Prestige)) or 0
	return Progress.scaleXp(scaled, prestige)
end

---------------------------------------------------------------- значки Roblox

-- Выдать значок badgeId (pcall с повтором). Не вышло — забываем, что пробовали: повторим при следующей записи.
local function awardBadge(player: Player, badgeId: number)
	local asked = badgeAsked[player]
	if not asked or asked[badgeId] then
		return
	end
	asked[badgeId] = true
	local attempts = if RunService:IsStudio() then 1 else Config.Badges.Retries
	local ok, err = Retry.call(attempts, Config.Badges.RetryDelay, function()
		if BadgeService:UserHasBadgeAsync(player.UserId, badgeId) then
			return true
		end
		return BadgeService:AwardBadgeAsync(player.UserId, badgeId)
	end)
	if not ok then
		warn(("[ProgressService] Не удалось выдать значок %d игроку %d: %s"):format(badgeId, player.UserId, tostring(err)))
		if badgeAsked[player] == asked then
			asked[badgeId] = nil
		end
	end
end

-- Профиль записан: всем достижениям из сохранённых данных с номером значка — значок Roblox.
-- created — профиль только что создан (новичок): подарок уже в профиле, говорим о нём игроку.
-- inviteeBonus — доп. алмазы новичку за приглашение; claimedInvite — награда пригласившему.
local function onSaved(player: Player, progress: Progress.Data, created: boolean, inviteeBonus: number, claimedInvite: number)
	if not player.Parent then
		return
	end
	if created then
		local totalDiamonds = Settings.NewbieDiamonds + inviteeBonus
		task.delay(3, function() -- клиент успевает загрузиться и подписаться на ProgressEvent
			if player.Parent then
				eventRemote:FireClient(player, "Newbie", totalDiamonds, progress.freeTries)
			end
		end)
	end
	if claimedInvite > 0 then
		local delaySec = if not joinedAt[player] or os.clock() - joinedAt[player] < 4 then 3 else 0
		task.delay(delaySec, function()
			if player.Parent then
				eventRemote:FireClient(player, "InviteReward", claimedInvite)
			end
		end)
	end
	for _, id in Config.Badges.Order do
		local info = (Config.Badges :: any)[id]
		local badgeId = if typeof(info) == "table" then tonumber(info.BadgeId) or 0 else 0
		if progress.badges[id] and badgeId > 0 then
			task.spawn(awardBadge, player, badgeId)
		end
	end
end

---------------------------------------------------------------- что произошло (музей)

-- Свой арест (вор, сдавшийся или оглушённый грабитель). kind — вид вора (ThiefAttr.Kind), если есть.
-- Вид открывает карточку коллекции (этап 6, блок H2), Фальшивый охранник — тоже. golden — Золотой вор (S10).
function ProgressService.arrest(player: Player, kind: any, golden: boolean?)
	local delta = Progress.newDelta()
	delta.xp = Settings.XpArrest
	delta.stats.arrests = 1
	questCount(delta, "Arrest", 1)
	if kind == "Brute" then
		weeklyCount(delta, "ArrestBrute", 1)
	end
	if golden == true then
		weeklyCount(delta, "ArrestGolden", 1)
	end
	if typeof(kind) == "string" and table.find(Config.Collection.Thieves, kind) then
		delta.kinds[kind] = true
	end
	send(player, delta)
end

-- Поймали босса Mastermind (этап 9, S11): опыт, карточка коллекции и достижение MASTERMIND CAUGHT всей команде.
function ProgressService.bossCaught(player: Player)
	local delta = Progress.newDelta()
	delta.xp = Config.Boss.RewardXp
	delta.stats.bosses = 1
	delta.kinds.Mastermind = true
	send(player, delta)
end

-- Ночь кончилась, игрок был на смене. survived — пережили; raided — этой ночью был налёт.
function ProgressService.nightEnded(player: Player, survived: boolean, raided: boolean)
	local delta = Progress.newDelta()
	questCount(delta, "PlayClass:" .. GameState.roleOf(player), 1) -- «сыграй ночь за класс» — и проигранная считается
	if survived then
		delta.xp = Settings.XpNight
		delta.stats.nights = 1
		questCount(delta, "Survive", 1)
		weeklyCount(delta, "Survive", 1)
		if raided then
			delta.stats.raids = 1
		end
	end
	send(player, delta)
end

-- Покупка для команды (кнопка F или окно магазина, складчина) закончена. backers — все, кто вкладывал.
-- what: "Wing" | "Hall" | "Exhibit" | "Camera" | "Trap". id — какой экспонат (карточка коллекции, этап 6, блок H2).
function ProgressService.teamBought(backers: { Player }, what: string, id: string?)
	for _, player in backers do
		if player.Parent then
			local delta = Progress.newDelta()
			delta.xp = Settings.XpTeamBuy
			if what == "Wing" then
				questCount(delta, "BuyWing", 1)
				wingsRun[player] = (wingsRun[player] or 0) + 1
				delta.best.wingsRun = wingsRun[player]
			elseif what == "Exhibit" then
				questCount(delta, "BuyExhibit", 1)
				if id and table.find(Config.Exhibits.Slots, id) then
					delta.exhibits[id] = true
				end
			end
			send(player, delta)
		end
	end
end

-- Поднял лежащего друга.
function ProgressService.revived(reviver: Player)
	local delta = Progress.newDelta()
	delta.xp = Settings.XpRevive
	delta.stats.revives = 1
	questCount(delta, "Revive", 1)
	send(reviver, delta)
end

-- Попал шокером в вора или грабителя.
function ProgressService.stunned(player: Player)
	local delta = Progress.newDelta()
	questCount(delta, "Taser", 1)
	send(player, delta)
end

-- Починил камеру (у её таблички).
function ProgressService.cameraRepaired(player: Player)
	local delta = Progress.newDelta()
	questCount(delta, "Repair", 1)
	send(player, delta)
end

-- Опыт из внешнего источника (сундук после ночи и т.п.).
function ProgressService.addXp(player: Player, xp: number)
	local amount = math.max(0, math.floor(xp))
	if amount <= 0 or not player.Parent then
		return
	end
	local delta = Progress.newDelta()
	delta.xp = amount
	send(player, delta)
end

-- Престиж (этап 9, S9, решение 112): сброс уровня/опыта в ProfileStore, салют и надпись игроку.
function ProgressService.prestige(player: Player): (boolean, number, number, string)
	local ok, newPrestige, diamonds, message = ProfileStore.prestige(player)
	if ok and player.Parent then
		refreshPlate(player)
		salute(player)
		if eventRemote then
			eventRemote:FireClient(player, "Prestige", newPrestige, diamonds)
		end
	end
	return ok, newPrestige, diamonds, message
end

-- Забег кончился (GAME OVER): личный рекорд — больше всего ночей за забег (этап 6, блок H2).
-- Возвращает userId (строкой) -> рекорд ДО этого забега (для «1 night to beat your record!»).
-- countsForRecords = false (сложность Easy): bestRun не обновляется.
function ProgressService.runEnded(players: { Player }, nights: number, countsForRecords: boolean?): { [string]: number }
	local before: { [string]: number } = {}
	local saveBest = countsForRecords ~= false
	for _, player in players do
		local progress = ProfileStore.progress(player)
		before[tostring(player.UserId)] = if progress then progress.stats.bestRun or 0 else 0
		if saveBest and nights > 0 then
			local delta = Progress.newDelta()
			delta.best.bestRun = nights
			send(player, delta)
		end
	end
	return before
end

-- Начался забег (достижение Night Owl — 10 забегов).
function ProgressService.runStarted(players: { Player })
	for _, player in players do
		wingsRun[player] = 0
		local delta = Progress.newDelta()
		delta.stats.runs = 1
		send(player, delta)
	end
end

---------------------------------------------------------------- запуск

local function onPlayerAdded(player: Player)
	if connections[player] then
		return
	end
	joinedAt[player] = os.clock()
	badgeAsked[player] = {}
	connections[player] = {
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("Head", 10)
			if character.Parent then
				refreshPlate(player)
			end
		end),
		player:GetAttributeChangedSignal(PlayerAttr.Level):Connect(function()
			refreshPlate(player)
		end),
		player:GetAttributeChangedSignal(PlayerAttr.Prestige):Connect(function()
			refreshPlate(player)
		end),
		player:GetAttributeChangedSignal(PlayerAttr.ProfileStatus):Connect(function()
			refreshPlate(player)
		end),
	}
	if player.Character then
		refreshPlate(player)
	end
end

local function onPlayerRemoving(player: Player)
	local list = connections[player]
	if list then
		for _, connection in list do
			connection:Disconnect()
		end
		connections[player] = nil
	end
	wingsRun[player] = nil
	badgeAsked[player] = nil
	joinedAt[player] = nil
end

-- options.hideOwnPlate — своя плашка не видна самому игроку (музей, вид от первого лица).
function ProgressService.init(options: { hideOwnPlate: boolean? }?)
	if started then
		return
	end
	started = true
	hideOwnPlate = options ~= nil and options.hideOwnPlate == true
	eventRemote = Remotes.get(Remotes.Names.ProgressEvent)
	ProfileStore.onSaved(onSaved)
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	-- Новый день (00:00 UTC) — новые задания и у тех, кто сидит в игре
	task.spawn(function()
		while true do
			task.wait(Settings.DayCheckSeconds)
			for _, player in Players:GetPlayers() do
				ProfileStore.refreshDay(player)
			end
		end
	end)
end

return ProgressService
