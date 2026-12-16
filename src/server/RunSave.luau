-- Сохранение забега (этап 11, U4, решение 135): DataStore RunSave_v1, ключ — UserId создателя фургона, один слот.
-- Общий для музея и хаба (hub.project.json подключает этот файл): хаб читает только итог (ночь и сложность)
-- для кнопки CONTINUE, музей пишет в начале каждого дня, читает при CONTINUE и стирает в конце игры.
-- Все запросы — через pcall + Retry (Config.RunSave). В Studio без доступа к API — не сохраняется (offline).

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Retry = require(script.Parent:WaitForChild("Retry"))

local Settings = Config.RunSave

local RunSave = {}

-- Что лежит в слоте. Ключи таблиц — строки (DataStore не хранит смешанные ключи).
export type Data = {
	version: number,
	night: number, -- номер следующей ночи (день перед ней)
	difficulty: string, -- "Easy" | "Normal" | "Hard"
	savedAt: number, -- os.time()
	participation: { [string]: number }?,
 deposits: { [string]: number }?,
	money: { [string]: number }, -- UserId -> деньги
	wings: { string }, -- купленные крылья по порядку покупки
	halls: { string }, -- купленные залы по порядку покупки
	exhibits: { string }, -- экспонаты на постаментах (у каждого постамента свой экспонат)
	cameras: { string }, -- купленные камеры (точки)
	lasers: { string }, -- лазерные сетки (точки)
	alarm: boolean, -- сигнализация куплена
	gear: { [string]: { [string]: any } }, -- UserId -> оружие, патроны, броня, аптечки
}

export type Summary = { night: number, difficulty: string }

local offline = false
local summaries: { [number]: Summary | false } = {} -- кэш итога для окна фургона (false — сохранения нет)

local function store(): DataStore
	return DataStoreService:GetDataStore(Settings.Store)
end

local function key(userId: number): string
	return tostring(userId)
end

-- Первый неудачный запрос в Studio — дальше без DataStore (как ProfileStore).
local function failed(what: string, err: any)
	if RunService:IsStudio() then
		if not offline then
			offline = true
			print("[RunSave] DataStore недоступен в Studio — забег не сохраняется")
		end
	else
		warn(("[RunSave] Не удалось %s: %s"):format(what, tostring(err)))
	end
end

local function clean(raw: any): Data?
	if typeof(raw) ~= "table" or raw.version ~= Settings.Version then
		return nil
	end
	local night = tonumber(raw.night)
	if not night or night < 1 then
		return nil
	end
	local difficulty = if typeof(raw.difficulty) == "string" and table.find(Config.DifficultyLevels.Order, raw.difficulty)
		then raw.difficulty
		else Config.DifficultyLevels.Default
	local function list(value: any): { string }
		local out = {}
		if typeof(value) == "table" then
			for _, item in value do
				if typeof(item) == "string" then
					table.insert(out, item)
				end
			end
		end
		return out
	end
	local function map(value: any): { [string]: any }
		local out = {}
		if typeof(value) == "table" then
			for k, v in value do
				if typeof(k) == "string" then
					out[k] = v
				end
			end
		end
		return out
	end
	return {
		version = Settings.Version,
		night = math.floor(night),
		difficulty = difficulty,
		savedAt = tonumber(raw.savedAt) or 0,
		participation = map(raw.participation),
  deposits = map(raw.deposits),
	money = map(raw.money) :: any,
		wings = list(raw.wings),
		halls = list(raw.halls),
		exhibits = list(raw.exhibits),
		cameras = list(raw.cameras),
		lasers = list(raw.lasers),
		alarm = raw.alarm == true,
		gear = map(raw.gear) :: any,
	}
end

function RunSave.isOffline(): boolean
	return offline
end

-- Прочитать слот. ok = false — DataStore не ответил (или Studio без API); data = nil — сохранения нет.
function RunSave.load(userId: number): (boolean, Data?)
	if offline or userId <= 0 then
		return false, nil
	end
	local ok, result = Retry.call(Settings.Retries, Settings.RetryDelay, function()
		return store():GetAsync(key(userId))
	end)
	if not ok then
		failed(("прочитать забег %d"):format(userId), result)
		return false, nil
	end
	local data = clean(result)
	if result ~= nil and not data then return false, nil end
	summaries[userId] = if data then { night = data.night, difficulty = data.difficulty } else false
	return true, data
end

-- Итог слота для окна фургона: { night, difficulty } или nil. Первый раз читает DataStore (может подождать),
-- дальше — из кэша; fresh = true — прочитать заново.
function RunSave.summary(userId: number, fresh: boolean?): (Summary?, boolean)
	local cached = summaries[userId]
	if cached == nil or fresh then
		local ok = RunSave.load(userId)
		if not ok then return nil, offline or (userId <= 0 and RunService:IsStudio()) end
		cached = summaries[userId]
	end
	return (if cached then cached else nil), true
end

-- Записать слот (UpdateAsync: последняя запись побеждает, но не трогает чужой формат).
function RunSave.save(userId: number, data: Data): boolean
	if offline or userId <= 0 then
		return false
	end
	data.version = Settings.Version
	data.savedAt = os.time()
	local ok, err = Retry.call(Settings.Retries, Settings.RetryDelay, function()
		store():UpdateAsync(key(userId), function(_old: any)
			return data
		end)
	end)
	if not ok then
		failed(("сохранить забег %d"):format(userId), err)
		return false
	end
	summaries[userId] = { night = data.night, difficulty = data.difficulty }
	return true
end

-- Стереть слот (конец игры или NEW GAME поверх сохранения).
function RunSave.clear(userId: number): boolean
	if offline or userId <= 0 then
		return false
	end
	local ok, err = Retry.call(Settings.Retries, Settings.RetryDelay, function()
		store():RemoveAsync(key(userId))
	end)
	if not ok then
		failed(("стереть забег %d"):format(userId), err)
		return false
	end
	summaries[userId] = false
	return true
end

-- Игрок ушёл с сервера хаба — итог больше не нужен.
function RunSave.forget(userId: number)
	summaries[userId] = nil
end

return RunSave
