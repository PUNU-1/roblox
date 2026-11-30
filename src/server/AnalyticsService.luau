-- Аналитика игры (этап 9, S12, решение 115): воронка новичка, экономика алмазов и свои события.
-- Только сервер, все вызовы AnalyticsService в pcall (в Studio без публикации ошибок не выдаёт).
-- Общий модуль для хаба и музея (подключён в hub.project.json).

local Analytics = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local AnalyticsService = {}

export type FunnelStep = {
	Step: number,
	Name: string,
}

local isStudio = RunService:IsStudio()
local funnelLogged: { [Player]: { [number]: boolean } } = {}

Players.PlayerRemoving:Connect(function(player: Player)
	funnelLogged[player] = nil
end)

local function isValidPlayer(player: Player?): boolean
	return player ~= nil and player.Parent ~= nil and player.UserId > 0
end

local function safeCall(fn: () -> ())
	local ok, err = pcall(fn)
	if not ok and not isStudio then
		warn(("[AnalyticsService] %s"):format(tostring(err)))
	end
end

-- Шаг воронки новичка (LogOnboardingFunnelStepEvent). Повторы в одной сессии пропускаются.
function AnalyticsService.funnelStep(player: Player, stepInfo: FunnelStep, customFields: { [string]: any }?)
	if not isValidPlayer(player) then
		return
	end
	local seen = funnelLogged[player]
	if seen and seen[stepInfo.Step] then
		return
	end
	if not seen then
		seen = {}
		funnelLogged[player] = seen
	end
	seen[stepInfo.Step] = true
	safeCall(function()
		Analytics:LogOnboardingFunnelStepEvent(player, stepInfo.Step, stepInfo.Name, customFields)
	end)
end

-- Шаг воронки новичка для всей команды.
function AnalyticsService.funnelStepForPlayers(players: { Player }, stepInfo: FunnelStep, customFields: { [string]: any }?)
	for _, player in players do
		AnalyticsService.funnelStep(player, stepInfo, customFields)
	end
end

-- Начисление алмазов (LogEconomyEvent, Source).
function AnalyticsService.economySource(
	player: Player,
	amount: number,
	endingBalance: number,
	transactionType: string,
	itemSku: string,
	customFields: { [string]: any }?
)
	local value = math.floor(tonumber(amount) or 0)
	if value <= 0 or not isValidPlayer(player) then
		return
	end
	local balance = math.max(0, math.floor(tonumber(endingBalance) or 0))
	safeCall(function()
		Analytics:LogEconomyEvent(
			player,
			Enum.AnalyticsEconomyFlowType.Source,
			Config.Analytics.Currency,
			value,
			balance,
			transactionType,
			itemSku,
			customFields
		)
	end)
end

-- Трата алмазов (LogEconomyEvent, Sink).
function AnalyticsService.economySink(
	player: Player,
	amount: number,
	endingBalance: number,
	transactionType: string,
	itemSku: string,
	customFields: { [string]: any }?
)
	local value = math.floor(tonumber(amount) or 0)
	if value <= 0 or not isValidPlayer(player) then
		return
	end
	local balance = math.max(0, math.floor(tonumber(endingBalance) or 0))
	safeCall(function()
		Analytics:LogEconomyEvent(
			player,
			Enum.AnalyticsEconomyFlowType.Sink,
			Config.Analytics.Currency,
			value,
			balance,
			transactionType,
			itemSku,
			customFields
		)
	end)
end

-- Своё событие для игрока (LogCustomEvent).
function AnalyticsService.custom(player: Player, eventName: string, value: number?, customFields: { [string]: any }?)
	if not isValidPlayer(player) then
		return
	end
	safeCall(function()
		Analytics:LogCustomEvent(player, eventName, value, customFields)
	end)
end

-- Своё событие для списка игроков (например, всей команды в музее).
function AnalyticsService.customForPlayers(players: { Player }, eventName: string, value: number?, customFields: { [string]: any }?)
	for _, player in players do
		AnalyticsService.custom(player, eventName, value, customFields)
	end
end

return AnalyticsService
