--!strict
-- Уровни сложности забега (этап 7, задание M1, решение 92).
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

-- Название уровня для интерфейса ("EASY" / "NORMAL" / "HARDCORE").
function Difficulty.title(level: any): string
	local info = infoOf(level) or (Settings :: any)[Settings.Default]
	return if info then tostring(info.Title) else "NORMAL"
end

-- Считается ли этот уровень в рекорды (bestRun, рекорды друзей, таблица лидеров хаба).
function Difficulty.countsForRecords(level: any): boolean
	local info = infoOf(level) or (Settings :: any)[Settings.Default]
	return info == nil or info.CountsForRecords ~= false
end

-- Множитель сложности: what = "thieves" | "reward" (регистр не важен). Неизвестный уровень -> 1.
function Difficulty.multiplier(level: any, what: string): number
	local info = infoOf(level) or (Settings :: any)[Settings.Default]
	if not info then
		return 1
	end
	local kind = string.lower(what)
	if kind == "thieves" then
		return tonumber(info.Thieves) or 1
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

-- Можно ли игроку с рекордом bestRun выбрать этот уровень сложности.
function Difficulty.canPick(level: any, bestRun: number?): boolean
	local info = infoOf(level)
	if not info then
		return false
	end
	local need = tonumber(info.UnlockBestRun) or 0
	if need <= 0 then
		return true
	end
	return (tonumber(bestRun) or 0) >= need
end

-- Итог голосования: уровень с наибольшим числом голосов; ничья -> более лёгкий; 0 голосов -> Normal.
function Difficulty.pickWinner(votes: { [any]: any }?): string
	if typeof(votes) ~= "table" then
		return Settings.Default
	end
	local counts: { [string]: number } = {}
	local total = 0
	for _, level in votes do
		if infoOf(level) then
			local key = level :: string
			counts[key] = (counts[key] or 0) + 1
			total += 1
		end
	end
	if total == 0 then
		return Settings.Default
	end
	local winner = Settings.Default
	local bestCount = -1
	-- Order идёт от лёгкого к сложному, поэтому строгое > при равенстве оставляет более лёгкий уровень
	for _, level in Settings.Order do
		local c = counts[level] or 0
		if c > bestCount then
			bestCount = c
			winner = level
		end
	end
	return winner
end

return Difficulty
