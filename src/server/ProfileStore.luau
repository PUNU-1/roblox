-- Профиль игрока (этап 4, блок 1, решение 74): алмазы 💎 и купленные классы — навсегда. Общий для хаба и музея
-- (hub.project.json подключает этот файл). DataStore Config.Diamonds.Store, ключ — UserId,
-- данные { diamonds = 120, ownedClasses = { Patrol = true, Operator = true }, giftDay = 20418, giftStreak = 3 }.
-- Этап 5, блок A: ежедневный подарок (giftDay — номер дня UTC, когда забрал, giftStreak — день серии 1–7)
-- забирается тоже внутри UpdateAsync, как покупка класса.
-- Этап 5, блок C: настройка «обучение выключено» (tutorialOff) — Remote SetTutorial, хаб и музей.
-- Этап 6, блок H1: прогресс (опыт, уровни, задания, счётчики, достижения, пробный забег — поля shared/Progress).
-- Пишется так же разницей: что произошло, копится в pendingProgress, UpdateAsync применяет это к сохранённому
-- (Progress.apply) — уровни, задания и их алмазы считаются по сохранённым данным, дважды не выдаются. Новый
-- профиль (в DataStore ещё ничего нет) сразу получает подарок новичку: алмазы и бесплатный забег.
--
-- Правило 5 из CLAUDE.md: только UpdateAsync в pcall с повтором (Retry). Каждое изменение сохраняется сразу:
-- алмазы — разницей (pending), поэтому, даже если запись не удалась, ничего не теряется — она уйдёт со следующей
-- попыткой (новое начисление, выход игрока, закрытие сервера). Покупка класса — тоже внутри UpdateAsync:
-- цена и «уже куплен» проверяются по сохранённым данным, а не по кэшу.
--
-- Клиенты видят профиль атрибутами игрока (Diamonds, OwnedClasses, ProfileStatus, GiftDay, GiftStreak, TutorialOff,
-- Xp, Level, Quests, Stats, FreeTries), пишет их
-- только этот модуль.
-- Studio без доступа к API: все классы открыты, алмазы считаются в памяти и не сохраняются (статус Offline).

local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Progress = require(Shared:WaitForChild("Progress"))
local AnalyticsService = require(script.Parent:WaitForChild("AnalyticsService"))
local Retry = require(script.Parent:WaitForChild("Retry"))

local Settings = Config.Diamonds
local Prefs = Config.Settings
local InviteCfg = Config.Invite
local PlayerAttr = GameState.PlayerAttr
local Status = GameState.ProfileStatus

local ProfileStore = {}

export type PlayerSettings = {
	music: number,
	effects: number,
	sensitivity: number,
	lowGraphics: boolean,
}

type OwnedSkins = { [string]: { [string]: boolean } }
type EquippedSkins = { [string]: string }

type Profile = {
	player: Player,
	userId: number,
	diamonds: number, -- сколько видит игрок (сохранённое + ещё не записанное)
	owned: { [string]: boolean },
	ownedSkins: OwnedSkins, -- купленные скины по категориям (этап 9, S7)
	equippedSkins: EquippedSkins, -- надетые скины по категориям (этап 9, S7)
	giftDay: number, -- номер дня UTC, когда последний раз забрал подарок (0 — никогда)
	giftStreak: number, -- какой это был день серии (1–7)
	tutorialOff: boolean, -- игрок выключил обучение (этап 5, блок C)
	settings: PlayerSettings, -- настройки звука, чувствительности и графики (этап 6, блок J1)
	settingsSaved: boolean, -- сохранял ли игрок настройки хотя бы раз (этап 7, N1)
	settingsSeq: number,
	progress: Progress.Data, -- опыт, задания, счётчики, достижения, пробные забеги (этап 6, блок H1)
	redeemedCodes: { [string]: boolean }, -- использованные промокоды (этап 9, S4)
	receiptIds: { string }, -- последние 50 PurchaseId (этап 9, S8)
	inviterId: number?, -- UserId пригласившего из LaunchData при входе (этап 9, S6)
	status: string, -- GameState.ProfileStatus
	pending: number, -- алмазы, которые ещё не записаны в DataStore
	pendingProgress: Progress.Delta, -- прогресс, который ещё не записан
	saveScheduled: boolean, -- запись прогресса уже запланирована (Config.Progress.SaveDelay)
	busy: boolean, -- идёт запрос к DataStore (запросы одного игрока — по очереди)
}

local profiles: { [Player]: Profile } = {}
local offline = false -- Studio без доступа к API: всё только в памяти
local inflight = 0 -- сколько запросов к DataStore идёт сейчас (BindToClose ждёт их)
local started = false
local lastToggle: { [Player]: number } = {} -- когда игрок последний раз менял настройку обучения (SetTutorial)
local lastSettingsSave: { [Player]: number } = {} -- когда игрок последний раз сохранял настройки (SaveSettings)
-- Кто хочет знать о каждой удачной записи (ProgressService: значки Roblox, «Welcome» новичку, награда за приглашение)
type SavedListener = (player: Player, progress: Progress.Data, created: boolean, inviteeBonus: number, claimedInvite: number) -> ()
local savedListeners: { SavedListener } = {}

local function key(userId: number): string
	return tostring(userId)
end

-- Сохранённые данные профиля после проверки
type Data = {
	diamonds: number,
	owned: { [string]: boolean },
	ownedSkins: OwnedSkins,
	equippedSkins: EquippedSkins,
	giftDay: number,
	giftStreak: number,
	tutorialOff: boolean,
	settings: PlayerSettings,
	settingsSaved: boolean,
	progress: Progress.Data,
	redeemedCodes: { [string]: boolean },
	invitedUsers: { [string]: boolean },
	pendingInviteRewards: number,
	receiptIds: { string },
	econVersion: number,
}

local function snapSetting(value: any, minVal: number, maxVal: number, step: number, fallback: number): number
	if typeof(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return fallback
	end
	local clamped = math.clamp(value, minVal, maxVal)
	local snapped = math.round(clamped / step) * step
	return math.clamp(math.round(snapped * 100) / 100, minVal, maxVal)
end

local function cleanSettings(raw: any): PlayerSettings
	if typeof(raw) ~= "table" then
		return {
			music = Prefs.DefaultMusic,
			effects = Prefs.DefaultEffects,
			sensitivity = Prefs.DefaultSensitivity,
			lowGraphics = Prefs.DefaultLowGraphics,
		}
	end
	return {
		music = snapSetting(raw.music, Prefs.MinMusic, Prefs.MaxMusic, Prefs.VolumeStep, Prefs.DefaultMusic),
		effects = snapSetting(raw.effects, Prefs.MinEffects, Prefs.MaxEffects, Prefs.VolumeStep, Prefs.DefaultEffects),
		sensitivity = snapSetting(raw.sensitivity, Prefs.MinSensitivity, Prefs.MaxSensitivity, Prefs.SensitivityStep, Prefs.DefaultSensitivity),
		lowGraphics = if typeof(raw.lowGraphics) == "boolean" then raw.lowGraphics else Prefs.DefaultLowGraphics,
	}
end

-- Данные из DataStore → алмазы, классы и подарки. Чужие и сломанные поля отбрасываются.
local function clean(data: any): Data
	local diamonds = 0
	local owned: { [string]: boolean } = {}
	local ownedSkins: OwnedSkins = {}
	local equippedSkins: EquippedSkins = {}
	for _, cat in Config.Skins.CategoryOrder do
		ownedSkins[cat] = {}
	end
	local giftDay, giftStreak = 0, 0
	local tutorialOff = false
	local settingsRaw: any = nil
	local econVersion = 0
	local redeemedCodes: { [string]: boolean } = {}
	local invitedUsers: { [string]: boolean } = {}
	local pendingInviteRewards = 0
	local receiptIds: { string } = {}
	local seenReceipts: { [string]: boolean } = {}
	if typeof(data) == "table" then
		tutorialOff = data.tutorialOff == true
		settingsRaw = data.settings
		diamonds = math.max(0, math.floor(tonumber(data.diamonds) or 0))
		giftDay = math.max(0, math.floor(tonumber(data.giftDay) or 0))
		giftStreak = math.clamp(math.floor(tonumber(data.giftStreak) or 0), 0, #Config.DailyGift.Rewards)
		econVersion = math.max(0, math.floor(tonumber(data.econVersion) or 0))
		pendingInviteRewards = math.max(0, math.floor(tonumber(data.pendingInviteRewards) or 0))
		if typeof(data.ownedClasses) == "table" then
			for name, value in data.ownedClasses do
				if value == true and GameState.classInfo(name) then
					owned[name] = true
				end
			end
		end
		if typeof(data.ownedSkins) == "table" then
			for _, cat in Config.Skins.CategoryOrder do
				local rawCat = data.ownedSkins[cat]
				if typeof(rawCat) == "table" then
					for skinId, value in rawCat do
						if value == true and GameState.skinInfo(cat, skinId) then
							ownedSkins[cat][skinId] = true
						end
					end
				end
			end
		end
		if typeof(data.redeemedCodes) == "table" then
			for codeKey, value in data.redeemedCodes do
				if value == true and typeof(codeKey) == "string" and #codeKey > 0 and #codeKey <= Config.CodeSettings.MaxLength then
					redeemedCodes[string.upper(codeKey)] = true
				end
			end
		end
		if typeof(data.invitedUsers) == "table" then
			for uidKey, value in data.invitedUsers do
				if value == true then
					local uidStr = tostring(uidKey)
					if string.match(uidStr, "^%d+$") and #uidStr <= InviteCfg.MaxUserIdDigits then
						invitedUsers[uidStr] = true
					end
				end
			end
		end
		if typeof(data.receiptIds) == "table" then
			for _, rawId in data.receiptIds do
				if typeof(rawId) == "string" and rawId ~= "" and #rawId <= 128 and not seenReceipts[rawId] then
					seenReceipts[rawId] = true
					table.insert(receiptIds, rawId)
				end
			end
			while #receiptIds > Config.RobuxProducts.MaxReceiptHistory do
				table.remove(receiptIds, 1)
			end
		end
	end
	for _, name in Config.Classes.Order do
		if GameState.classPrice(name) <= 0 then
			owned[name] = true -- бесплатные классы есть у всех
		end
	end
	for _, cat in Config.Skins.CategoryOrder do
		local catInfo = GameState.skinCategoryInfo(cat)
		if catInfo and typeof(catInfo.Order) == "table" then
			for _, skinId in catInfo.Order do
				if GameState.skinPrice(cat, skinId) <= 0 then
					ownedSkins[cat][skinId] = true -- бесплатные скины есть у всех
				end
			end
		end
		local fallback = if catInfo and typeof(catInfo.Default) == "string" then catInfo.Default else ""
		local chosen = if typeof(data) == "table" and typeof(data.equippedSkins) == "table" then data.equippedSkins[cat] else nil
		if typeof(chosen) == "string" and (chosen == "" and catInfo and catInfo.AllowUnequip or (GameState.skinInfo(cat, chosen) ~= nil and ownedSkins[cat][chosen] == true)) then
			equippedSkins[cat] = chosen
		else
			equippedSkins[cat] = fallback
		end
	end
	return {
		diamonds = diamonds,
		owned = owned,
		ownedSkins = ownedSkins,
		equippedSkins = equippedSkins,
		giftDay = giftDay,
		giftStreak = giftStreak,
		tutorialOff = tutorialOff,
		settings = cleanSettings(settingsRaw),
		settingsSaved = typeof(settingsRaw) == "table",
		progress = Progress.clean(data), -- поля прогресса лежат в той же таблице; у старых профилей их нет
		redeemedCodes = redeemedCodes,
		invitedUsers = invitedUsers,
		pendingInviteRewards = pendingInviteRewards,
		receiptIds = receiptIds,
		econVersion = econVersion,
	}
end

-- Купленные классы по порядку карточек (для задания «сыграй за класс»).
local function ownedList(owned: { [string]: boolean }): { string }
	local list = {}
	for _, name in Config.Classes.Order do
		if owned[name] then
			table.insert(list, name)
		end
	end
	return list
end

local function pack(data: Data): { [string]: any }
	local classes = {}
	for name in data.owned do
		classes[name] = true
	end
	local skins: { [string]: { [string]: boolean } } = {}
	for _, cat in Config.Skins.CategoryOrder do
		local bucket: { [string]: boolean } = {}
		local src = data.ownedSkins[cat]
		if src then
			for skinId in src do
				bucket[skinId] = true
			end
		end
		skins[cat] = bucket
	end
	local equipped: { [string]: string } = {}
	for _, cat in Config.Skins.CategoryOrder do
		equipped[cat] = data.equippedSkins[cat] or ""
	end
	local codes = {}
	for codeKey in data.redeemedCodes do
		codes[codeKey] = true
	end
	local invited = {}
	for uidKey in data.invitedUsers do
		invited[uidKey] = true
	end
	local receipts = {}
	for _, receiptId in data.receiptIds do
		table.insert(receipts, receiptId)
	end
	local packed = Progress.pack(data.progress)
	packed.diamonds = math.max(0, math.floor(data.diamonds))
	packed.ownedClasses = classes
	packed.ownedSkins = skins
	packed.equippedSkins = equipped
	packed.giftDay = data.giftDay
	packed.giftStreak = data.giftStreak
	packed.tutorialOff = data.tutorialOff
	packed.redeemedCodes = codes
	packed.invitedUsers = invited
	packed.pendingInviteRewards = math.max(0, math.floor(data.pendingInviteRewards))
	packed.receiptIds = receipts
	packed.econVersion = data.econVersion
	packed.settings = {
		music = data.settings.music,
		effects = data.settings.effects,
		sensitivity = data.settings.sensitivity,
		lowGraphics = data.settings.lowGraphics,
	}
	return packed
end

-- Профиль → атрибуты игрока (их видят клиенты: алмазы вверху, замки на карточках, витрина).
local function publish(player: Player, profile: Profile)
	if not player.Parent then
		return
	end
	local names = {}
	for _, name in Config.Classes.Order do
		if profile.owned[name] then
			table.insert(names, name)
		end
	end
	player:SetAttribute(PlayerAttr.Diamonds, profile.diamonds)
	player:SetAttribute(PlayerAttr.OwnedClasses, table.concat(names, ","))
	local skinNames = {}
	for _, cat in Config.Skins.CategoryOrder do
		local catInfo = GameState.skinCategoryInfo(cat)
		local bucket = profile.ownedSkins[cat]
		if catInfo and typeof(catInfo.Order) == "table" and bucket then
			for _, skinId in catInfo.Order do
				if bucket[skinId] then
					table.insert(skinNames, cat .. ":" .. skinId)
				end
			end
		end
		local attrName = GameState.skinAttrName(cat)
		if attrName then
			player:SetAttribute(attrName, profile.equippedSkins[cat] or "")
		end
	end
	player:SetAttribute(PlayerAttr.OwnedSkins, table.concat(skinNames, ","))
	player:SetAttribute(PlayerAttr.GiftDay, profile.giftDay)
	player:SetAttribute(PlayerAttr.GiftStreak, profile.giftStreak)
	player:SetAttribute(PlayerAttr.TutorialOff, profile.tutorialOff)
	player:SetAttribute(PlayerAttr.SettingMusic, profile.settings.music)
	player:SetAttribute(PlayerAttr.SettingEffects, profile.settings.effects)
	player:SetAttribute(PlayerAttr.SettingSensitivity, profile.settings.sensitivity)
	player:SetAttribute(PlayerAttr.SettingLowGraphics, profile.settings.lowGraphics)
	player:SetAttribute(PlayerAttr.SettingsSaved, profile.settingsSaved)
	local progress = profile.progress
	player:SetAttribute(PlayerAttr.Xp, progress.xp)
	player:SetAttribute(PlayerAttr.Level, (Progress.levelOf(progress.xp)))
	player:SetAttribute(PlayerAttr.Prestige, progress.prestige)
	player:SetAttribute(PlayerAttr.Quests, Progress.encodeQuests(progress))
	player:SetAttribute(PlayerAttr.WeeklyQuest, Progress.encodeWeekly(progress))
	player:SetAttribute(PlayerAttr.Stats, Progress.encodeStats(progress))
	player:SetAttribute(PlayerAttr.FreeTries, progress.freeTries)
	player:SetAttribute(PlayerAttr.ProfileStatus, profile.status)
end

-- Запросы к DataStore одного игрока идут по очереди: начисление не перебьёт покупку.
local function lock(profile: Profile)
	inflight += 1
	while profile.busy do
		task.wait(0.1)
	end
	profile.busy = true
end

local function unlock(profile: Profile)
	profile.busy = false
	inflight -= 1
end

local function parseInviterId(joinData: any, selfUserId: number): number?
	if selfUserId <= 0 or typeof(joinData) ~= "table" then
		return nil
	end
	local launchData = joinData.LaunchData
	if typeof(launchData) ~= "string" or launchData == "" then
		return nil
	end
	local digits = string.match(launchData, "^%s*(%d+)%s*$")
	if not digits or #digits > InviteCfg.MaxUserIdDigits then
		return nil
	end
	local inviterId = tonumber(digits)
	if not inviterId or inviterId <= 0 or inviterId ~= math.floor(inviterId) or inviterId == selfUserId then
		return nil
	end
	return inviterId
end

local function inviteCount(invitedUsers: { [string]: boolean }): number
	local count = 0
	for _ in invitedUsers do
		count += 1
	end
	return count
end

local grantInviterReward: (inviterId: number, inviteeUserId: number) -> ()

local function hasPaidClass(owned: { [string]: boolean }): boolean
	for name, value in owned do
		if value == true and GameState.classPrice(name) > 0 then
			return true
		end
	end
	return false
end

local function logProgressDiamonds(player: Player, events: Progress.Events, endingBalance: number)
	if events.diamonds <= 0 then
		return
	end
	local sources = Config.Analytics.Sources
	local txType = Enum.AnalyticsEconomyTransactionType.Gameplay.Name
	local levelDiamonds = #events.levels * Config.Progress.LevelDiamonds + #events.ranks * Config.Progress.RankDiamonds
	if levelDiamonds > 0 then
		AnalyticsService.economySource(player, levelDiamonds, endingBalance, txType, sources.LevelUp)
	end
	local questDiamonds = 0
	for _, q in events.quests do
		questDiamonds += q.r
	end
	if questDiamonds > 0 then
		AnalyticsService.economySource(player, questDiamonds, endingBalance, txType, sources.DailyQuest)
	end
	if events.weeklyDone and events.weeklyDone.r > 0 then
		AnalyticsService.economySource(player, events.weeklyDone.r, endingBalance, txType, sources.WeeklyQuest)
	end
	local collectionDiamonds = 0
	for _, name in events.collections do
		collectionDiamonds += if name == "thieves" then Config.Collection.ThievesDiamonds else Config.Collection.ExhibitsDiamonds
	end
	if collectionDiamonds > 0 then
		AnalyticsService.economySource(player, collectionDiamonds, endingBalance, txType, sources.Collection)
	end
end

-- Один UpdateAsync: прибавляет ещё не записанные алмазы (pending), применяет ещё не записанный прогресс
-- (pendingProgress — уровни и задания с их алмазами, новый день заданий) и, если надо, что-то меняет (change).
-- В DataStore ещё ничего нет — это новый игрок: подарок новичку (и бонус по приглашению). После удачи кэш берётся
-- из сохранённых данных. Возвращает, удалось ли.
local function update(profile: Profile, change: ((data: Data) -> number?)?): (boolean, string?)
	local delta = profile.pending
	local sent = Progress.copyDelta(profile.pendingProgress)
	local nowTime = os.time()
	local today = GameState.dayNumber(nowTime)
	local week = GameState.weekNumber(nowTime)
	local created = false
	local newbieBonus = 0
	local inviteeBonus = 0
	local claimedInvite = 0
	local invitedFromThisJoin = false
	local progressEvents: Progress.Events? = nil
	local endingDiamonds = 0
	local attempts = if RunService:IsStudio() then 1 else Settings.Retries -- в Studio без API ошибка сразу и навсегда
	local ok, result = Retry.call(attempts, Settings.RetryDelay, function()
		local store = DataStoreService:GetDataStore(Settings.Store)
		return store:UpdateAsync(key(profile.userId), function(old: any): any
			local data = clean(old)
			created = old == nil
			newbieBonus = 0
			inviteeBonus = 0
			claimedInvite = 0
			invitedFromThisJoin = false
			progressEvents = nil
			if created then
				-- Подарок новичку (этап 6, блок H1): только один раз — следующий UpdateAsync уже найдёт профиль
				data.diamonds += Config.Progress.NewbieDiamonds
				newbieBonus = Config.Progress.NewbieDiamonds
				if profile.inviterId then
					data.diamonds += InviteCfg.InviteeDiamonds
					inviteeBonus = InviteCfg.InviteeDiamonds
					invitedFromThisJoin = true
				end
				data.progress.freeTries = Config.Progress.NewbieFreeTries
				data.econVersion = Settings.EconVersion
			elseif data.econVersion < Settings.EconVersion then
				-- Переход на экономику 1 💎 за ночь (этап 9, S1): старый баланс делится на 10 вверх один раз
				if data.diamonds > 0 then
					data.diamonds = math.ceil(data.diamonds / Settings.EconDivisor)
				end
				Progress.migrateEcon(data.progress)
				data.econVersion = Settings.EconVersion
			end
			if data.pendingInviteRewards > 0 then
				claimedInvite += data.pendingInviteRewards
				data.diamonds += data.pendingInviteRewards
				data.pendingInviteRewards = 0
			end
			data.diamonds = math.max(0, data.diamonds + delta)
			local events = Progress.apply(data.progress, sent, today, profile.userId, ownedList(data.owned), week)
			data.diamonds += events.diamonds
			progressEvents = events
			if change then
				local extraInvite = change(data)
				if typeof(extraInvite) == "number" and extraInvite > 0 then
					claimedInvite += extraInvite
				end
			end
			endingDiamonds = data.diamonds
			return pack(data)
		end)
	end)
	if not ok then
		return false, tostring(result)
	end
	local inviterToReward = if invitedFromThisJoin then profile.inviterId else nil
	profile.inviterId = nil
	profile.pending -= delta
	Progress.subtract(profile.pendingProgress, sent)
	local data = clean(result)
	profile.diamonds = data.diamonds + profile.pending
	profile.owned = data.owned
	profile.ownedSkins = data.ownedSkins
	profile.equippedSkins = data.equippedSkins
	profile.giftDay = data.giftDay
	profile.giftStreak = data.giftStreak
	profile.tutorialOff = data.tutorialOff
	profile.settings = data.settings
	profile.settingsSaved = data.settingsSaved
	profile.progress = data.progress
	profile.redeemedCodes = data.redeemedCodes
	profile.receiptIds = data.receiptIds
	profile.status = Status.Ready
	local sources = Config.Analytics.Sources
	if newbieBonus > 0 then
		AnalyticsService.economySource(profile.player, newbieBonus, endingDiamonds, Enum.AnalyticsEconomyTransactionType.Onboarding.Name, sources.NewbieGift)
	end
	if inviteeBonus > 0 then
		AnalyticsService.economySource(profile.player, inviteeBonus, endingDiamonds, Enum.AnalyticsEconomyTransactionType.Onboarding.Name, sources.InviteBonus)
	end
	if claimedInvite > 0 then
		AnalyticsService.economySource(profile.player, claimedInvite, endingDiamonds, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, sources.InviteReward)
	end
	if progressEvents then
		logProgressDiamonds(profile.player, progressEvents, endingDiamonds)
	end
	for _, listener in savedListeners do
		task.spawn(listener, profile.player, Progress.copy(data.progress), created, inviteeBonus, claimedInvite)
	end
	if inviterToReward then
		task.spawn(grantInviterReward, inviterToReward, profile.userId)
	end
	return true, nil
end

-- Есть ли что-то, что ещё не записано.
local function hasPending(profile: Profile): boolean
	return profile.pending ~= 0 or not Progress.isEmpty(profile.pendingProgress)
end

-- Записать ещё не записанные алмазы и прогресс (и заодно загрузить профиль, если он ещё не загружен).
-- force — записать, даже если нечего (начался новый день: новые задания).
local function sync(player: Player, profile: Profile, force: boolean?)
	if offline or profile.status == Status.Offline then
		return
	end
	lock(profile)
	if force or hasPending(profile) or profile.status ~= Status.Ready then
		local ok, err = update(profile, nil)
		if not ok then
			if profile.status == Status.Loading then
				if RunService:IsStudio() then
					-- Studio без доступа к API: дальше всё в памяти, все классы открыты
					offline = true
					print("[ProfileStore] DataStore недоступен в Studio — алмазы не сохраняются, все классы открыты")
				else
					profile.status = Status.Error
					warn(("[ProfileStore] Не удалось загрузить профиль %d: %s"):format(profile.userId, tostring(err)))
				end
			else
				warn(("[ProfileStore] Не удалось сохранить профиль %d (повторим позже): %s"):format(profile.userId, tostring(err)))
			end
			if offline then
				profile.status = Status.Offline
			end
		end
	end
	unlock(profile)
	publish(player, profile)
end

local function newProfile(player: Player, inviterId: number?): Profile
	local data = clean(nil)
	Progress.rollWeekly(data.progress, GameState.weekNumber(os.time()))
	return {
		player = player,
		userId = player.UserId,
		diamonds = data.diamonds,
		owned = data.owned,
		ownedSkins = data.ownedSkins,
		equippedSkins = data.equippedSkins,
		giftDay = data.giftDay,
		giftStreak = data.giftStreak,
		tutorialOff = data.tutorialOff,
		settings = data.settings,
		settingsSaved = false,
		settingsSeq = 0,
		progress = data.progress,
		redeemedCodes = data.redeemedCodes,
		receiptIds = data.receiptIds,
		inviterId = inviterId,
		status = if offline then Status.Offline else Status.Loading,
		pending = 0,
		pendingProgress = Progress.newDelta(),
		saveScheduled = false,
		busy = false,
	}
end

grantInviterReward = function(inviterId: number, inviteeUserId: number)
	if offline or inviterId <= 0 or inviteeUserId <= 0 or inviterId == inviteeUserId then
		return
	end
	local inviteeKey = tostring(inviteeUserId)
	local inviterPlayer = Players:GetPlayerByUserId(inviterId)
	local inviterProfile = if inviterPlayer then profiles[inviterPlayer] else nil
	if inviterPlayer and inviterProfile and inviterProfile.status ~= Status.Offline then
		lock(inviterProfile)
		if profiles[inviterPlayer] == inviterProfile and inviterProfile.status == Status.Ready then
			local ok = update(inviterProfile, function(data: Data): number?
				if data.invitedUsers[inviteeKey] or inviteCount(data.invitedUsers) >= InviteCfg.MaxRewards then
					return nil
				end
				data.invitedUsers[inviteeKey] = true
				data.diamonds += InviteCfg.InviterDiamonds
				return InviteCfg.InviterDiamonds
			end)
			unlock(inviterProfile)
			publish(inviterPlayer, inviterProfile)
			if ok then
				return
			end
		else
			unlock(inviterProfile)
		end
	end

	-- Пригласившего нет на сервере (или профиль ещё не готов): награда ждёт в pendingInviteRewards
	local attempts = if RunService:IsStudio() then 1 else Settings.Retries
	inflight += 1
	local ok, err = Retry.call(attempts, Settings.RetryDelay, function()
		local store = DataStoreService:GetDataStore(Settings.Store)
		return store:UpdateAsync(key(inviterId), function(old: any): any
			if old == nil then
				return nil -- не создаём профиль несуществующему или не игравшему игроку
			end
			local data = clean(old)
			if data.invitedUsers[inviteeKey] or inviteCount(data.invitedUsers) >= InviteCfg.MaxRewards then
				return nil
			end
			data.invitedUsers[inviteeKey] = true
			data.pendingInviteRewards += InviteCfg.InviterDiamonds
			return pack(data)
		end)
	end)
	inflight -= 1
	if not ok then
		warn(("[ProfileStore] Не удалось начислить награду за приглашение %d (друг %d): %s"):format(inviterId, inviteeUserId, tostring(err)))
	end
end

local function onPlayerAdded(player: Player)
	if profiles[player] then
		return
	end
	local okJoin, joinData = pcall(player.GetJoinData, player)
	local inviterId = if okJoin then parseInviterId(joinData, player.UserId) else nil
	local profile = newProfile(player, inviterId)
	profiles[player] = profile
	publish(player, profile)
	sync(player, profile)
	-- Roblox не ответил — пробуем снова, пока игрок на сервере
	while player.Parent and profiles[player] == profile and profile.status == Status.Error do
		task.wait(Settings.ReloadSeconds)
		if player.Parent and profiles[player] == profile then
			sync(player, profile)
		end
	end
end

local function onPlayerRemoving(player: Player)
	local profile = profiles[player]
	if not profile then
		return
	end
	-- Последняя попытка записать то, что не записалось; профиль забываем после неё
	if hasPending(profile) and profile.status ~= Status.Offline and not offline then
		sync(player, profile)
	end
	if profiles[player] == profile then
		profiles[player] = nil
	end
	lastToggle[player] = nil
	lastSettingsSave[player] = nil
end

---------------------------------------------------------------- для других сервисов

function ProfileStore.init()
	if started then
		return
	end
	started = true
	MarketplaceService.ProcessReceipt = function(receiptInfo: { [string]: any }): Enum.ProductPurchaseDecision
		return ProfileStore.processReceipt(receiptInfo)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	-- Обучение вкл / выкл (этап 5, блок C): аргумент — только boolean, не чаще раза в ToggleCooldown сек
	Remotes.get(Remotes.Names.SetTutorial).OnServerEvent:Connect(function(player: Player, on: any)
		if typeof(on) ~= "boolean" then
			return
		end
		local now = os.clock()
		if lastToggle[player] and now - lastToggle[player] < Config.Tutorial.ToggleCooldown then
			return
		end
		lastToggle[player] = now
		ProfileStore.setTutorial(player, on)
	end)
	-- Настройки звука, чувствительности и графики (этап 6, блок J1): проверка типов, диапазонов и лимит по времени
	Remotes.get(Remotes.Names.SaveSettings).OnServerEvent:Connect(function(player: Player, music: any, effects: any, sensitivity: any, lowGraphics: any)
		if typeof(music) ~= "number" or typeof(effects) ~= "number" or typeof(sensitivity) ~= "number" or typeof(lowGraphics) ~= "boolean" then
			return
		end
		if music ~= music or effects ~= effects or sensitivity ~= sensitivity then
			return
		end
		local now = os.clock()
		if lastSettingsSave[player] and now - lastSettingsSave[player] < Prefs.SaveCooldown then
			return
		end
		lastSettingsSave[player] = now
		ProfileStore.setSettings(player, {
			music = music,
			effects = effects,
			sensitivity = sensitivity,
			lowGraphics = lowGraphics,
		})
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	-- Сервер закрывается: дописать всё, что не записано, и дождаться идущих запросов
	game:BindToClose(function()
		for player, profile in profiles do
			if hasPending(profile) and not offline and profile.status ~= Status.Offline then
				task.spawn(sync, player, profile)
			end
		end
		local deadline = os.clock() + Settings.CloseWaitSeconds
		task.wait(0.1)
		while inflight > 0 and os.clock() < deadline do
			task.wait(0.2)
		end
	end)
end

-- Алмазы в памяти и не сохраняются (Studio без доступа к API).
function ProfileStore.isOffline(): boolean
	return offline
end

-- Ждёт, пока профиль загрузится (или станет ясно, что не загрузится), не дольше timeout. true — загружен.
function ProfileStore.waitLoaded(player: Player, timeout: number): boolean
	local deadline = os.clock() + timeout
	while player.Parent and os.clock() < deadline do
		local profile = profiles[player]
		if profile and profile.status ~= Status.Loading then
			break
		end
		task.wait(0.2)
	end
	local profile = profiles[player]
	return profile ~= nil and (profile.status == Status.Ready or profile.status == Status.Offline)
end

-- Есть ли у игрока класс. Бесплатный — у всех; пока профиль не загружен — только бесплатные;
-- в Studio без доступа к API — все.
function ProfileStore.owns(player: Player, role: any): boolean
	if not GameState.classInfo(role) then
		return false
	end
	if GameState.classPrice(role) <= 0 then
		return true
	end
	local profile = profiles[player]
	if not profile then
		return false
	end
	if offline or profile.status == Status.Offline then
		return true
	end
	return profile.status == Status.Ready and profile.owned[role] == true
end

function ProfileStore.diamonds(player: Player): number
	local profile = profiles[player]
	return if profile then profile.diamonds else 0
end

-- Начислить алмазы (итог ночи). Игрок видит их сразу, запись в DataStore — тут же, в фоне.
function ProfileStore.addDiamonds(player: Player, amount: number, itemSku: string?, transactionType: string?)
	local profile = profiles[player]
	local value = math.floor(tonumber(amount) or 0)
	if not profile or value <= 0 then
		return
	end
	profile.diamonds += value
	if not offline and profile.status ~= Status.Offline then
		profile.pending += value
		task.spawn(sync, player, profile)
	end
	publish(player, profile)
	AnalyticsService.economySource(
		player,
		value,
		profile.diamonds,
		transactionType or Enum.AnalyticsEconomyTransactionType.Gameplay.Name,
		itemSku or Config.Analytics.Sources.Night
	)
end

-- Купить класс за алмазы. Цена и «уже куплен» проверяются по сохранённым данным внутри UpdateAsync.
-- Возвращает (удалось, текст для игрока).
function ProfileStore.buyClass(player: Player, role: any): (boolean, string)
	local info = GameState.classInfo(role)
	if not info then
		return false, "Unknown class"
	end
	local title = tostring(info.Title)
	local price = GameState.classPrice(role)
	local profile = profiles[player]
	if not profile then
		return false, "Try again in a moment"
	end
	if price <= 0 or ProfileStore.owns(player, role) then
		return false, title .. " is already yours"
	end
	if offline or profile.status == Status.Offline then
		return false, title .. " is already yours" -- в Studio без API все классы открыты
	end
	if profile.status ~= Status.Ready then
		return false, "Diamonds are loading — try again in a moment"
	end
	if profile.diamonds < price then
		return false, ("You need %d more 💎"):format(price - profile.diamonds)
	end

	lock(profile)
	local outcome = "error"
	local hadPaidBefore = false
	local ok = update(profile, function(data: Data)
		hadPaidBefore = hasPaidClass(data.owned)
		if data.owned[role] then
			outcome = "owned"
			return
		elseif data.diamonds < price then
			outcome = "poor"
			return
		end
		outcome = "bought"
		data.owned[role] = true
		data.diamonds -= price
	end)
	unlock(profile)
	publish(player, profile)

	if not ok then
		return false, "The shop is not responding — try again"
	elseif outcome == "owned" then
		return false, title .. " is already yours"
	elseif outcome == "poor" then
		return false, ("You need %d more 💎"):format(math.max(1, price - profile.diamonds))
	end
	AnalyticsService.economySink(player, price, profile.diamonds, Enum.AnalyticsEconomyTransactionType.Shop.Name, Config.Analytics.Sinks.ClassPrefix .. role)
	if not hadPaidBefore then
		AnalyticsService.funnelStep(player, Config.Analytics.Funnel.BoughtFirstClass)
	end
	return true, title .. " unlocked!"
end

function ProfileStore.ownsSkin(player: Player, category: any, skinId: any): boolean
	if not GameState.skinInfo(category, skinId) then
		return false
	end
	if GameState.skinPrice(category, skinId) <= 0 then
		return true
	end
	local profile = profiles[player]
	if not profile then
		return false
	end
	local bucket = profile.ownedSkins[category]
	return bucket ~= nil and bucket[skinId] == true
end

-- Купить скин за алмазы (этап 9, S7). Цена и «уже куплен» проверяются по сохранённым данным внутри UpdateAsync.
-- Покупка сразу надевает купленный скин. Возвращает (удалось, текст для игрока).
function ProfileStore.buySkin(player: Player, category: any, skinId: any): (boolean, string)
	local catInfo = GameState.skinCategoryInfo(category)
	local info = GameState.skinInfo(category, skinId)
	if not catInfo or not info then
		return false, "Unknown skin"
	end
	local title = ("%s %s"):format(tostring(info.Title), string.lower(tostring(catInfo.Title)))
	local price = GameState.skinPrice(category, skinId)
	local profile = profiles[player]
	if not profile then
		return false, "Try again in a moment"
	end
	if price <= 0 or ProfileStore.ownsSkin(player, category, skinId) then
		return false, title .. " is already yours"
	end
	if offline or profile.status == Status.Offline then
		if profile.diamonds < price then
			return false, ("You need %d more 💎"):format(price - profile.diamonds)
		end
		profile.diamonds -= price
		profile.ownedSkins[category][skinId] = true
		profile.equippedSkins[category] = skinId
		publish(player, profile)
		AnalyticsService.economySink(player, price, profile.diamonds, Enum.AnalyticsEconomyTransactionType.Shop.Name, ("%s%s_%s"):format(Config.Analytics.Sinks.SkinPrefix, category, skinId))
		return true, title .. " unlocked! (not saved in Studio)"
	end
	if profile.status ~= Status.Ready then
		return false, "Diamonds are loading — try again in a moment"
	end
	if profile.diamonds < price then
		return false, ("You need %d more 💎"):format(price - profile.diamonds)
	end

	lock(profile)
	local outcome = "error"
	local ok = update(profile, function(data: Data)
		if data.ownedSkins[category][skinId] then
			outcome = "owned"
			return
		elseif data.diamonds < price then
			outcome = "poor"
			return
		end
		outcome = "bought"
		data.ownedSkins[category][skinId] = true
		data.equippedSkins[category] = skinId
		data.diamonds -= price
	end)
	unlock(profile)
	publish(player, profile)

	if not ok then
		return false, "The shop is not responding — try again"
	elseif outcome == "owned" then
		return false, title .. " is already yours"
	elseif outcome == "poor" then
		return false, ("You need %d more 💎"):format(math.max(1, price - profile.diamonds))
	end
	AnalyticsService.economySink(player, price, profile.diamonds, Enum.AnalyticsEconomyTransactionType.Shop.Name, ("%s%s_%s"):format(Config.Analytics.Sinks.SkinPrefix, category, skinId))
	return true, title .. " unlocked!"
end

-- Надеть купленный скин (или "" для снятия значка). Проверяет владение на сервере.
function ProfileStore.equipSkin(player: Player, category: any, skinId: any): (boolean, string)
	local catInfo = GameState.skinCategoryInfo(category)
	if not catInfo or typeof(skinId) ~= "string" then
		return false, "Unknown skin"
	end
	local unequipping = skinId == "" and catInfo.AllowUnequip == true
	local info = if unequipping then nil else GameState.skinInfo(category, skinId)
	if not unequipping and not info then
		return false, "Unknown skin"
	end
	local profile = profiles[player]
	if not profile then
		return false, "Try again in a moment"
	end
	if not unequipping and not ProfileStore.ownsSkin(player, category, skinId) then
		return false, "Buy this skin first"
	end
	if profile.equippedSkins[category] == skinId then
		return true, if unequipping then "Standard badge equipped" else (tostring((info :: any).Title) .. " already equipped")
	end

	local label = if unequipping then "Standard badge equipped" else (tostring((info :: any).Title) .. " equipped!")
	if offline or profile.status == Status.Offline then
		profile.equippedSkins[category] = skinId
		publish(player, profile)
		return true, label
	end
	if profile.status ~= Status.Ready then
		return false, "Skins are loading — try again in a moment"
	end

	lock(profile)
	local outcome = "error"
	local ok = update(profile, function(data: Data)
		if not unequipping and GameState.skinPrice(category, skinId) > 0 and not data.ownedSkins[category][skinId] then
			outcome = "notOwned"
			return
		end
		outcome = "equipped"
		data.equippedSkins[category] = skinId
	end)
	unlock(profile)
	publish(player, profile)

	if not ok then
		return false, "Skins are not responding — try again"
	elseif outcome == "notOwned" then
		return false, "Buy this skin first"
	end
	return true, label
end

-- Забрать ежедневный подарок (этап 5, блок A). День и серия проверяются по сохранённым данным внутри UpdateAsync
-- (не по кэшу): забрать дважды за день нельзя, даже с двух серверов сразу. День — по времени сервера (UTC).
-- Возвращает (удалось, сколько алмазов, какой день серии, текст для игрока).
function ProfileStore.claimGift(player: Player): (boolean, number, number, string)
	local profile = profiles[player]
	if not profile then
		return false, 0, 0, "Try again in a moment"
	end
	local rewards = Config.DailyGift.Rewards
	local today = GameState.dayNumber(os.time())

	-- Studio без доступа к API: как алмазы — в памяти, не сохраняется
	if offline or profile.status == Status.Offline then
		local can, streak = GameState.giftNext(profile.giftDay, profile.giftStreak, today)
		if not can then
			return false, 0, profile.giftStreak, "Come back tomorrow for the next gift"
		end
		local reward = rewards[streak]
		profile.giftDay = today
		profile.giftStreak = streak
		profile.diamonds += reward
		publish(player, profile)
		AnalyticsService.economySource(player, reward, profile.diamonds, Enum.AnalyticsEconomyTransactionType.TimedReward.Name, Config.Analytics.Sources.DailyGift)
		return true, reward, streak, ("Day %d: +%d 💎 (not saved in Studio)"):format(streak, reward)
	end
	if profile.status ~= Status.Ready then
		return false, 0, 0, "Diamonds are loading — try again in a moment"
	end
	if not GameState.giftNext(profile.giftDay, profile.giftStreak, today) then
		return false, 0, profile.giftStreak, "Come back tomorrow for the next gift"
	end

	lock(profile)
	local outcome = "error"
	local reward, day = 0, 0
	local ok = update(profile, function(data: Data)
		local can, streak = GameState.giftNext(data.giftDay, data.giftStreak, today)
		if not can then
			outcome = "claimed"
			return
		end
		outcome = "gift"
		reward = rewards[streak]
		day = streak
		data.diamonds += reward
		data.giftDay = today
		data.giftStreak = streak
	end)
	unlock(profile)
	publish(player, profile)

	if not ok then
		return false, 0, 0, "Gifts are not responding — try again"
	elseif outcome ~= "gift" then
		return false, 0, profile.giftStreak, "Come back tomorrow for the next gift"
	end
	AnalyticsService.economySource(player, reward, profile.diamonds, Enum.AnalyticsEconomyTransactionType.TimedReward.Name, Config.Analytics.Sources.DailyGift)
	return true, reward, day, ("Day %d: +%d 💎"):format(day, reward)
end

type CodeInfo = { Diamonds: number, Expires: string? }

local function findCode(code: string): (string?, CodeInfo?)
	local codes = (Config.Codes :: any) :: { [string]: CodeInfo }
	if codes[code] then
		return code, codes[code]
	end
	for key, info in codes do
		if string.upper(key) == code then
			return string.upper(key), info
		end
	end
	return nil, nil
end

local function isCodeExpired(expires: any, nowSeconds: number): boolean
	if typeof(expires) ~= "string" or expires == "" then
		return false
	end
	local yStr, mStr, dStr = string.match(expires, "^(%d%d%d%d)-(%d%d)-(%d%d)$")
	local expY, expM, expD = tonumber(yStr), tonumber(mStr), tonumber(dStr)
	if not expY or not expM or not expD then
		return true
	end
	local utc = DateTime.fromUnixTimestamp(nowSeconds):ToUniversalTime()
	if utc.Year ~= expY then
		return utc.Year > expY
	end
	if utc.Month ~= expM then
		return utc.Month > expM
	end
	return utc.Day > expD
end

-- Активировать промокод (этап 9, S4): проверка кода, срока действия и одноразовости по сохранённым данным
-- внутри UpdateAsync. Возвращает (удалось, сколько алмазов, текст ответа игроку).
function ProfileStore.redeemCode(player: Player, rawCode: string): (boolean, number, string)
	local trimmed = string.match(rawCode, "^%s*(.-)%s*$") or ""
	local code = string.upper(trimmed)
	if code == "" or #code > Config.CodeSettings.MaxLength then
		return false, 0, "INVALID CODE"
	end
	local canonical, info = findCode(code)
	if not canonical or not info then
		return false, 0, "INVALID CODE"
	end
	if isCodeExpired(info.Expires, os.time()) then
		return false, 0, "CODE EXPIRED"
	end
	local reward = math.max(0, math.floor(tonumber(info.Diamonds) or 0))
	local profile = profiles[player]
	if not profile then
		return false, 0, "TRY AGAIN IN A MOMENT"
	end

	-- Studio без доступа к API: как алмазы — в памяти, не сохраняется
	if offline or profile.status == Status.Offline then
		if profile.redeemedCodes[canonical] then
			return false, 0, "ALREADY USED"
		end
		profile.redeemedCodes[canonical] = true
		profile.diamonds += reward
		publish(player, profile)
		AnalyticsService.economySource(player, reward, profile.diamonds, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, Config.Analytics.Sources.CodePrefix .. canonical)
		return true, reward, ("+%d 💎!"):format(reward)
	end
	if profile.status ~= Status.Ready then
		return false, 0, "CODES ARE LOADING - TRY AGAIN"
	end
	if profile.redeemedCodes[canonical] then
		return false, 0, "ALREADY USED"
	end

	lock(profile)
	local outcome = "error"
	local ok = update(profile, function(data: Data)
		if data.redeemedCodes[canonical] then
			outcome = "used"
			return
		end
		outcome = "redeemed"
		data.redeemedCodes[canonical] = true
		data.diamonds += reward
	end)
	unlock(profile)
	publish(player, profile)

	if not ok then
		return false, 0, "CODES ARE NOT RESPONDING - TRY AGAIN"
	elseif outcome == "used" then
		return false, 0, "ALREADY USED"
	end
	AnalyticsService.economySource(player, reward, profile.diamonds, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, Config.Analytics.Sources.CodePrefix .. canonical)
	return true, reward, ("+%d 💎!"):format(reward)
end

-- Включить / выключить обучение навсегда (этап 5, блок C). Игрок видит сразу (атрибут TutorialOff), запись — в фоне.
-- Профиль ещё не загрузился или Roblox не ответил — настройка действует только до выхода (это не деньги, повторять
-- запись не стоит: игрок просто выключит ещё раз).
function ProfileStore.setTutorial(player: Player, on: boolean)
	local profile = profiles[player]
	if not profile then
		return
	end
	local off = not on
	profile.tutorialOff = off
	publish(player, profile)
	if offline or profile.status == Status.Offline then
		return -- Studio без доступа к API: только в памяти
	end
	task.spawn(function()
		lock(profile)
		if profile.status == Status.Ready then
			local ok, err = update(profile, function(data: Data)
				data.tutorialOff = off
			end)
			if not ok then
				warn(("[ProfileStore] Не удалось сохранить настройку обучения %d: %s"):format(profile.userId, tostring(err)))
			end
		end
		profile.tutorialOff = off -- последнее нажатие игрока важнее того, что пришло из DataStore
		unlock(profile)
		publish(player, profile)
	end)
end

-- Сохранить настройки звука, чувствительности и графики (этап 6, блок J1). Игрок видит сразу (атрибуты), запись — в фоне.
function ProfileStore.setSettings(player: Player, rawSettings: any)
	local profile = profiles[player]
	if not profile then
		return
	end
	local cleaned = cleanSettings(rawSettings)
	profile.settingsSeq += 1
	local seq = profile.settingsSeq
	profile.settings = cleaned
	profile.settingsSaved = true
	publish(player, profile)
	if offline or profile.status == Status.Offline then
		return -- Studio без доступа к API: только в памяти
	end
	task.spawn(function()
		lock(profile)
		if profile.status == Status.Ready then
			local ok, err = update(profile, function(data: Data)
				data.settings = {
					music = cleaned.music,
					effects = cleaned.effects,
					sensitivity = cleaned.sensitivity,
					lowGraphics = cleaned.lowGraphics,
				}
			end)
			if not ok then
				warn(("[ProfileStore] Не удалось сохранить настройки %d: %s"):format(profile.userId, tostring(err)))
			end
		end
		if profile.settingsSeq == seq then
			profile.settings = cleaned
		end
		unlock(profile)
		publish(player, profile)
	end)
end

---------------------------------------------------------------- прогресс (этап 6, блок H1)

-- Прогресс игрока сейчас (копия; nil — профиля нет). Пока профиль не загружен — пустой.
function ProfileStore.progress(player: Player): Progress.Data?
	local profile = profiles[player]
	return if profile then Progress.copy(profile.progress) else nil
end

-- Профиль загружен (или Studio без API) — прогресс в памяти настоящий.
local function progressReady(profile: Profile): boolean
	return offline or profile.status == Status.Offline or profile.status == Status.Ready
end

-- Что-то произошло (опыт, задание, счётчик). Игрок видит сразу, запись — тут же, в фоне, разницей.
-- Возвращает события (новый уровень, задание, достижение) — их показывает ProgressService. nil — профиль ещё
-- грузится: всё копится и запишется после загрузки, но без надписей.
function ProfileStore.addProgress(player: Player, delta: Progress.Delta): Progress.Events?
	local profile = profiles[player]
	if not profile or Progress.isEmpty(delta) then
		return nil
	end
	local nowTime = os.time()
	local today = GameState.dayNumber(nowTime)
	local week = GameState.weekNumber(nowTime)
	if offline or profile.status == Status.Offline then
		-- Studio без доступа к API: как алмазы — в памяти, не сохраняется
		local events = Progress.apply(profile.progress, delta, today, profile.userId, ownedList(profile.owned), week)
		profile.diamonds += events.diamonds
		publish(player, profile)
		logProgressDiamonds(player, events, profile.diamonds)
		return events
	end
	Progress.merge(profile.pendingProgress, delta)
	local events: Progress.Events? = nil
	if profile.status == Status.Ready then
		-- Показываем сразу по кэшу; алмазы за уровни и задания сохранит UpdateAsync по сохранённым данным
		local shown = Progress.apply(profile.progress, delta, today, profile.userId, ownedList(profile.owned), week)
		profile.diamonds += shown.diamonds
		events = shown
	end
	-- Аресты идут подряд, а один ключ DataStore можно писать не чаще раза в 6 сек: копим и пишем одним запросом.
	-- Выход игрока и закрытие сервера дописывают сразу (onPlayerRemoving, BindToClose).
	if not profile.saveScheduled then
		profile.saveScheduled = true
		task.delay(Config.Progress.SaveDelay, function()
			profile.saveScheduled = false
			if profiles[player] == profile then
				sync(player, profile)
			end
		end)
	end
	publish(player, profile)
	return events
end

-- Начался новый день или новая неделя UTC — новые задания (ProgressService проверяет раз в минуту).
function ProfileStore.refreshDay(player: Player)
	local profile = profiles[player]
	if not profile or not progressReady(profile) then
		return
	end
	local nowTime = os.time()
	local today = GameState.dayNumber(nowTime)
	local week = GameState.weekNumber(nowTime)
	local sameDay = profile.progress.questDay == today
	local sameWeek = profile.progress.weekly ~= nil and profile.progress.weekly.w == week
	if sameDay and sameWeek then
		return
	end
	if offline or profile.status == Status.Offline then
		Progress.rollQuests(profile.progress, profile.userId, today, ownedList(profile.owned))
		Progress.rollWeekly(profile.progress, week)
		publish(player, profile)
		return
	end
	task.spawn(sync, player, profile, true) -- новые задания выберет UpdateAsync по сохранённым данным
end

-- Сколько бесплатных забегов некупленным классом осталось (подарок новичку). Пока профиль не загружен — 0.
function ProfileStore.freeTries(player: Player): number
	local profile = profiles[player]
	if not profile or not progressReady(profile) then
		return 0
	end
	return profile.progress.freeTries
end

-- Потратить бесплатный забег (музей, класс из хаба не куплен). Проверяется по сохранённым данным внутри
-- UpdateAsync: один забег не потратить дважды даже с двух серверов. true — можно играть этим классом.
function ProfileStore.useFreeTry(player: Player): boolean
	local profile = profiles[player]
	if not profile then
		return false
	end
	if offline or profile.status == Status.Offline then
		return true -- в Studio без API все классы и так открыты
	end
	if profile.status ~= Status.Ready or profile.progress.freeTries <= 0 then
		return false
	end
	lock(profile)
	local used = false
	local ok = update(profile, function(data: Data)
		used = data.progress.freeTries > 0
		if used then
			data.progress.freeTries -= 1
		end
	end)
	unlock(profile)
	publish(player, profile)
	return ok and used
end

-- Престиж (этап 9, S9, решение 112): на 30+ уровне сбрасывает уровень и опыт до 1 (классы, скины и алмазы
-- остаются), добавляет звезду P1..P10 и +5 💎 один раз за звезду внутри UpdateAsync.
function ProfileStore.prestige(player: Player): (boolean, number, number, string)
	local profile = profiles[player]
	if not profile then
		return false, 0, 0, "Try again in a moment"
	end
	local cfg = Config.Prestige
	if offline or profile.status == Status.Offline then
		local current = profile.progress.prestige
		if current >= cfg.Max then
			return false, current, 0, "MAX PRESTIGE REACHED"
		end
		local level = Progress.levelOf(profile.progress.xp)
		if level < cfg.Level then
			return false, current, 0, ("REACH LEVEL %d FIRST"):format(cfg.Level)
		end
		local nextStar = current + 1
		profile.progress.prestige = nextStar
		profile.progress.xp = 0
		profile.progress.levelPaid = 1
		profile.diamonds += cfg.DiamondsPerStar
		publish(player, profile)
		AnalyticsService.economySource(player, cfg.DiamondsPerStar, profile.diamonds, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, Config.Analytics.Sources.Prestige)
		return true, nextStar, cfg.DiamondsPerStar, ("PRESTIGE P%d! +%d 💎 (not saved in Studio)"):format(nextStar, cfg.DiamondsPerStar)
	end
	if profile.status ~= Status.Ready then
		return false, profile.progress.prestige, 0, "Profile is loading — try again in a moment"
	end
	if profile.progress.prestige >= cfg.Max then
		return false, profile.progress.prestige, 0, "MAX PRESTIGE REACHED"
	end
	if Progress.levelOf(profile.progress.xp) < cfg.Level then
		return false, profile.progress.prestige, 0, ("REACH LEVEL %d FIRST"):format(cfg.Level)
	end

	lock(profile)
	local outcome = "error"
	local newPrestige = profile.progress.prestige
	local reward = 0
	local ok = update(profile, function(data: Data)
		local p = data.progress
		if p.prestige >= cfg.Max then
			outcome = "max"
			newPrestige = p.prestige
			return
		end
		if Progress.levelOf(p.xp) < cfg.Level then
			outcome = "low"
			newPrestige = p.prestige
			return
		end
		outcome = "done"
		p.prestige += 1
		p.xp = 0
		p.levelPaid = 1
		data.diamonds += cfg.DiamondsPerStar
		newPrestige = p.prestige
		reward = cfg.DiamondsPerStar
	end)
	unlock(profile)
	publish(player, profile)

	if not ok then
		return false, profile.progress.prestige, 0, "Profile is not responding — try again"
	elseif outcome == "max" then
		return false, newPrestige, 0, "MAX PRESTIGE REACHED"
	elseif outcome == "low" then
		return false, newPrestige, 0, ("REACH LEVEL %d FIRST"):format(cfg.Level)
	end
	AnalyticsService.economySource(player, reward, profile.diamonds, Enum.AnalyticsEconomyTransactionType.Gameplay.Name, Config.Analytics.Sources.Prestige)
	return true, newPrestige, reward, ("PRESTIGE P%d! +%d 💎"):format(newPrestige, reward)
end

-- Позвать listener после каждой удачной записи профиля (прогресс по сохранённым данным; created — профиль
-- только что создан, это новичок).
function ProfileStore.onSaved(listener: SavedListener)
	table.insert(savedListeners, listener)
end

local function robuxSuccessMessage(product: GameState.RobuxProductInfo): string
	if product.kind == "Diamonds" then
		return ("+%d 💎!"):format(product.amount)
	end
	return product.title .. " unlocked!"
end

local function appendReceiptId(list: { string }, purchaseId: string)
	if table.find(list, purchaseId) then
		return
	end
	table.insert(list, purchaseId)
	while #list > Config.RobuxProducts.MaxReceiptHistory do
		table.remove(list, 1)
	end
end

-- Проверка перед открытием окна покупки Robux: профиль загружен, товар включён (ProductId > 0), класс ещё не куплен.
function ProfileStore.canPromptRobux(player: Player, kind: any, id: any): (boolean, number, string?)
	if typeof(kind) ~= "string" or typeof(id) ~= "string" then
		return false, 0, "Invalid item"
	end
	local productId = 0
	if kind == "Diamonds" then
		productId = GameState.robuxDiamondProductId(id)
	elseif kind == "Class" then
		productId = GameState.robuxClassProductId(id)
	else
		return false, 0, "Invalid item"
	end
	if productId <= 0 then
		return false, 0, "Coming soon!"
	end
	local profile = profiles[player]
	if not profile or profile.status == Status.Loading then
		return false, 0, "Profile is loading — try again in a moment"
	end
	if profile.status == Status.Error then
		return false, 0, "Profile is not responding — try again in a moment"
	end
	if kind == "Class" and ProfileStore.owns(player, id) then
		local info = GameState.classInfo(id)
		local title = if info then tostring(info.Title) else id
		return false, 0, title .. " is already yours"
	end
	return true, productId, nil
end

-- Обработка чека Developer Product (этап 9, S8):
--  • последние 50 PurchaseId в профиле (повторный чек не начисляет второй раз);
--  • профиль не загружен или запись не удалась -> NotProcessedYet;
--  • PurchaseGranted только после удачной записи;
--  • в Studio без API -> только в памяти.
function ProfileStore.processReceipt(receiptInfo: { [string]: any }): Enum.ProductPurchaseDecision
	if typeof(receiptInfo) ~= "table" then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local playerId = tonumber(receiptInfo.PlayerId)
	local productId = tonumber(receiptInfo.ProductId)
	local purchaseId = receiptInfo.PurchaseId
	if not playerId or not productId or typeof(purchaseId) ~= "string" or purchaseId == "" or #purchaseId > 128 then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local player = Players:GetPlayerByUserId(playerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local product = GameState.robuxProduct(productId)
	if not product then
		warn(("[ProfileStore] Неизвестный Robux-товар ProductId=%s"):format(tostring(productId)))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local profile = profiles[player]
	if profile and profile.status == Status.Loading then
		ProfileStore.waitLoaded(player, Settings.LoadWaitSeconds)
		profile = profiles[player]
	end
	if not player.Parent or not profile then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if profile.status == Status.Loading or profile.status == Status.Error then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	-- Studio без доступа к API: только в памяти
	if offline or profile.status == Status.Offline then
		if table.find(profile.receiptIds, purchaseId) then
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		local hadPaidBefore = hasPaidClass(profile.owned)
		if product.kind == "Diamonds" then
			profile.diamonds += product.amount
		elseif product.kind == "Class" then
			profile.owned[product.role] = true
		end
		appendReceiptId(profile.receiptIds, purchaseId)
		publish(player, profile)
		if product.kind == "Diamonds" then
			AnalyticsService.economySource(player, product.amount, profile.diamonds, Enum.AnalyticsEconomyTransactionType.IAP.Name, Config.Analytics.Sources.RobuxPrefix .. product.id)
		elseif product.kind == "Class" and not hadPaidBefore then
			AnalyticsService.funnelStep(player, Config.Analytics.Funnel.BoughtFirstClass)
		end
		if player.Parent then
			Remotes.get(Remotes.Names.StoreResult):FireClient(player, true, product.kind, product.id, robuxSuccessMessage(product))
		end
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	lock(profile)
	local alreadyGranted = false
	local hadPaidBefore = false
	local ok, err = update(profile, function(data: Data)
		alreadyGranted = false
		hadPaidBefore = hasPaidClass(data.owned)
		if table.find(data.receiptIds, purchaseId) then
			alreadyGranted = true
			return
		end
		if product.kind == "Diamonds" then
			data.diamonds += product.amount
		elseif product.kind == "Class" then
			data.owned[product.role] = true
		end
		appendReceiptId(data.receiptIds, purchaseId)
	end)
	unlock(profile)
	publish(player, profile)

	if not ok then
		warn(("[ProfileStore] Не удалось записать Robux-покупку %s (%s): %s"):format(purchaseId, tostring(playerId), tostring(err)))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	if not alreadyGranted then
		if product.kind == "Diamonds" then
			AnalyticsService.economySource(player, product.amount, profile.diamonds, Enum.AnalyticsEconomyTransactionType.IAP.Name, Config.Analytics.Sources.RobuxPrefix .. product.id)
		elseif product.kind == "Class" and not hadPaidBefore then
			AnalyticsService.funnelStep(player, Config.Analytics.Funnel.BoughtFirstClass)
		end
	end
	if not alreadyGranted and player.Parent then
		Remotes.get(Remotes.Names.StoreResult):FireClient(player, true, product.kind, product.id, robuxSuccessMessage(product))
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

return ProfileStore
