-- Живые воры на экране (блок R3, решение 117): Тень в темноте почти невидима (атрибут VanishUntil пишет сервер).
-- Прозрачность — только у себя (LocalTransparencyModifier): тот, кто смотрит камеры (оператор, пульт), Тень видит —
-- главная идея игры: камеры видят то, чего не видит патруль.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))

local localPlayer = Players.LocalPlayer
local ThiefAttr = GameState.ThiefAttr
local FADE_SPEED = 4 -- доля в секунду: проявляется и тает плавно

local folder = Workspace:WaitForChild(MapSchema.Thieves)
local amounts: { [Model]: number } = {}

local function apply(model: Model, amount: number)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") or descendant:IsA("Decal") then
			descendant.LocalTransparencyModifier = amount
		end
	end
end

RunService.Heartbeat:Connect(function(dt)
	local time = Workspace:GetServerTimeNow()
	local onCameras = localPlayer:GetAttribute(GameState.PlayerAttr.ViewingCameras) == true
	for model in amounts do
		if not model.Parent then
			amounts[model] = nil
		end
	end
	for _, model in folder:GetChildren() do
		if not model:IsA("Model") then
			continue
		end
		local vanishUntil = model:GetAttribute(ThiefAttr.VanishUntil)
		local hidden = typeof(vanishUntil) == "number" and vanishUntil > time and not onCameras
		local current = amounts[model] or 0
		local target = if hidden then Config.Thief.VanishTransparency else 0
		if current == target then
			continue
		end
		local step = FADE_SPEED * dt
		local nextAmount = if target > current then math.min(target, current + step) else math.max(target, current - step)
		if onCameras then
			nextAmount = 0 -- на камере видно сразу
		end
		apply(model, nextAmount)
		amounts[model] = if nextAmount > 0 then nextAmount else nil
	end
end)
