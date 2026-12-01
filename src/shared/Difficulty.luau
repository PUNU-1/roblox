--!strict
-- Уровни сложности забега (этап 7, M1; этап 11, U2: Easy / Normal / Hard, выбирает создатель фургона).
-- Только чистые функции, без game: можно проверять автотестами (N2).

local Config = require(script.Parent:WaitForChild("Config"))

local Settings = Config.DifficultyLevels

local Difficulty = {}

local function infoOf(level: any): { [string]: any }?
	if typeof(level) ~= "string" then
		return nil
	end
	if table.find(Settings.Order, level) == nil then
		return nil
	end
	return (Settings :: any)[level]
end

-- Список уровней сложности по порядку (от лёгкого к сложному).
function Difficulty.levels(): { string }
	return table.clone(Settings.Order)
end

-- Существует ли такой уровень сложности.
function Difficulty.isValid(level: any): boolean
	return infoOf(level) ~= nil
end

-- Название уровня для интерфейса ("EASY" / "NORMAL" / "HARD").
function Difficulty.title(level: any): string
	local info = infoOf(level) or (Settings :: any)[Settings.Default]
	return if info then tostring(info.Title) else "NORMAL"
end

-- Считается ли этот уровень в рекорды (bestRun, рекорды друзей, таблица лидеров хаба).
function Difficulty.countsForRecords(level: any): boolean
	local info = infoOf(level) or (Settings :: any)[Settings.Default]
	return info == nil or info.CountsForRecords ~= false
end

-- Множитель сложности: what = "thieves" | "speed" | "reward" (регистр не важен). Неизвестный уровень -> 1.
function Difficulty.multiplier(level: any, what: string): number
	local info = infoOf(level) or (Settings :: any)[Settings.Default]
	if not info then
		return 1
	end
	local kind = string.lower(what)
	if kind == "thieves" then
		return tonumber(info.Thieves) or 1
	elseif kind == "speed" then
		return tonumber(info.Speed) or 1
	elseif kind == "reward" then
		return tonumber(info.Reward) or 1
	end
	return 1
end

-- Число воров с учётом сложности: округление вверх, не меньше 1.
function Difficulty.scaleThieves(count: number, level: any): number
	local base = math.max(1, math.floor(count))
	return math.max(1, math.ceil(base * Difficulty.multiplier(level, "thieves")))
end

-- Награда (деньги за арест, билет туриста, алмазы за ночь) с учётом сложности.
function Difficulty.scaleReward(amount: number, level: any): number
	if amount <= 0 then
		return 0
	end
	return math.max(1, math.floor(amount * Difficulty.multiplier(level, "reward") + 0.5))
end

return Difficulty
