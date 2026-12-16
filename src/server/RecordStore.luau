-- Рекорды команд (блок 6): сколько ночей продержалась команда. Два OrderedDataStore — за всё время и за
-- текущую неделю (своё хранилище на каждую неделю, поэтому «за неделю» само начинается с нуля по понедельникам).
-- Ключ — состав команды (UserId по возрастанию), значение — лучший результат этой команды.
-- Музей записывает рекорд в конце забега, хаб показывает топ-10 на доске. Общий модуль (hub.project.json).
-- Все запросы — в pcall с повтором (Retry). В Studio рекорды не пишутся: тестовые забеги не попадут на доску.

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Retry = require(script.Parent:WaitForChild("Retry"))

local Settings = Config.Leaderboard
local WEEK_SECONDS = 7 * 24 * 60 * 60
local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"

local RecordStore = {}
local inflight = 0

if not RunService:IsStudio() then
	game:BindToClose(function()
		local deadline = os.clock() + Config.Diamonds.CloseWaitSeconds
		task.wait(0.1)
		while inflight > 0 and os.clock() < deadline do
			task.wait(0.2)
		end
	end)
end

export type Entry = {
	key: string,
	nights: number,
	userIds: { number },
}

export type ArrestEntry = {
	userId: number,
	arrests: number,
}

local function base36(value: number): string
	local n = math.floor(value)
	if n <= 0 then
		return "0"
	end
	local out = ""
	while n > 0 do
		local digit = n % 36
		out = string.sub(DIGITS, digit + 1, digit + 1) .. out
		n = n // 36
	end
	return out
end

-- Ключ команды: UserId по возрастанию в 36-ричной записи через «_» (5 игроков — около 40 символов, лимит 50).
function RecordStore.teamKey(userIds: { number }): string
	local sorted = table.clone(userIds)
	table.sort(sorted)
	local parts = {}
	for _, id in sorted do
		table.insert(parts, base36(id))
	end
	return table.concat(parts, "_")
end

function RecordStore.decodeKey(key: string): { number }
	local ids = {}
	for piece in string.gmatch(key, "[^_]+") do
		local id = tonumber(piece, 36)
		if id then
			table.insert(ids, id)
		end
	end
	return ids
end

-- Номер недели: неделя начинается в понедельник 00:00 UTC.
function RecordStore.weekNumber(time: number?): number
	return math.floor(((time or os.time()) - Settings.WeekOffsetSeconds) / WEEK_SECONDS)
end

local function storeName(scope: string, level: string?): string
 local suffix = if level == "Hard" then "_Hard" else "_Normal"
	if scope == "Weekly" then
		return Settings.WeeklyStorePrefix .. tostring(RecordStore.weekNumber()) .. suffix
	end
	return Settings.AllTimeStore .. suffix
end

-- Музей, конец забега: команда продержалась nights ночей. Остаётся лучший результат команды (UpdateAsync).
function RecordStore.submit(userIds: { number }, nights: number, level: string?): boolean
	if #userIds == 0 or nights < Settings.MinNights or RunService:IsStudio() then
		return false
	end
	local key = RecordStore.teamKey(userIds)
	local allOk = true
	for _, scope in { "AllTime", "Weekly" } do
		local name = storeName(scope, level)
		local ok, err = Retry.call(Settings.Retries, Settings.RetryDelay, function()
			local store = DataStoreService:GetOrderedDataStore(name)
			store:UpdateAsync(key, function(old: any): any
				local best = tonumber(old) or 0
				if nights <= best then
					return nil -- было не хуже — не переписываем
				end
				return math.floor(nights)
			end)
			return true
		end)
		if not ok then
			allOk = false
			warn(("[RecordStore] Не удалось записать рекорд в %s: %s"):format(name, tostring(err)))
		end
	end
	return allOk
end

-- То же, но не ждём ответа (игровой цикл не стоит, пока DataStore отвечает).
function RecordStore.submitAsync(userIds: { number }, nights: number, level: string?)
	if #userIds == 0 or nights < Settings.MinNights or RunService:IsStudio() then
		return
	end
	inflight += 1
	local copy = table.clone(userIds)
	task.spawn(function()
		pcall(RecordStore.submit, copy, nights, level)
		inflight -= 1
	end)
end

-- Хаб: лучшие команды. scope — "AllTime" или "Weekly". nil и текст ошибки — хранилище недоступно
-- (например, Studio без доступа к API).
function RecordStore.top(scope: string, count: number, level: string?): ({ Entry }?, string?)
	local name = storeName(scope, level)
	-- В Studio без доступа к API ошибка сразу и навсегда — повторять незачем
	local attempts = if RunService:IsStudio() then 1 else Settings.Retries
	local ok, result = Retry.call(attempts, Settings.RetryDelay, function()
		local store = DataStoreService:GetOrderedDataStore(name)
		local pages = store:GetSortedAsync(false, count)
		return pages:GetCurrentPage()
	end)
	if not ok or typeof(result) ~= "table" then
		return nil, tostring(result)
	end
	local entries: { Entry } = {}
	for _, item in result do
		if typeof(item) == "table" and typeof(item.key) == "string" then
			table.insert(entries, {
				key = item.key,
				nights = tonumber(item.value) or 0,
				userIds = RecordStore.decodeKey(item.key),
			})
		end
	end
	return entries, nil
end

-- Музей, конец забега: добавляет игроку аресты за забег к общему счёту за всё время (UpdateAsync).
function RecordStore.addArrests(userId: number, count: number): boolean
	local add = math.floor(count)
	if userId <= 0 or add <= 0 or RunService:IsStudio() then
		return false
	end
	local ok, err = Retry.call(Settings.Retries, Settings.RetryDelay, function()
		local store = DataStoreService:GetOrderedDataStore(Settings.ArrestsStore)
		store:UpdateAsync(tostring(userId), function(old: any): any
			return (tonumber(old) or 0) + add
		end)
		return true
	end)
	if not ok then
		warn(("[RecordStore] Не удалось записать аресты игрока %d: %s"):format(userId, tostring(err)))
		return false
	end
	return true
end

-- То же, но асинхронно для всей команды (игровой цикл не ждёт).
function RecordStore.addArrestsAsync(arrestsByUser: { [number]: number })
	if RunService:IsStudio() then
		return
	end
	local batch: { { userId: number, count: number } } = {}
	for userId, count in arrestsByUser do
		local add = math.floor(count)
		if userId > 0 and add > 0 then
			table.insert(batch, { userId = userId, count = add })
		end
	end
	if #batch == 0 then
		return
	end
	inflight += 1
	task.spawn(function()
		for _, item in batch do
			pcall(RecordStore.addArrests, item.userId, item.count)
		end
		inflight -= 1
	end)
end

-- Хаб: топ игроков по арестам за всё время. nil и текст ошибки — хранилище недоступно.
function RecordStore.topArrests(count: number): ({ ArrestEntry }?, string?)
	local attempts = if RunService:IsStudio() then 1 else Settings.Retries
	local ok, result = Retry.call(attempts, Settings.RetryDelay, function()
		local store = DataStoreService:GetOrderedDataStore(Settings.ArrestsStore)
		local pages = store:GetSortedAsync(false, count)
		return pages:GetCurrentPage()
	end)
	if not ok or typeof(result) ~= "table" then
		return nil, tostring(result)
	end
	local entries: { ArrestEntry } = {}
	for _, item in result do
		if typeof(item) == "table" and typeof(item.key) == "string" then
			local userId = tonumber(item.key)
			if userId and userId > 0 then
				table.insert(entries, {
					userId = userId,
					arrests = tonumber(item.value) or 0,
				})
			end
		end
	end
	return entries, nil
end

return RecordStore
