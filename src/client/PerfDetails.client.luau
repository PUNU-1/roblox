--!strict
-- Скрытие мелких деталей ремодели (тег Detail) на расстоянии (этап 7, N1):
--   • Раз в Config.Perf.DetailCheckSeconds (0.5 сек) прячет детали (LocalTransparencyModifier = 1)
--     дальше DetailDistance (60 стадов), при SettingLowGraphics = true — дальше DetailDistanceLow (30 стадов).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))

local PerfCfg = Config.Perf
local PlayerAttr = GameState.PlayerAttr

local localPlayer = Players.LocalPlayer

local hiddenState: { [BasePart]: boolean } = {}
local parts: { BasePart } = {}

local function track(inst: Instance)
	if not inst:IsA("BasePart") or hiddenState[inst] ~= nil then
		return
	end
	hiddenState[inst] = false
	table.insert(parts, inst)
end

local function untrack(inst: Instance)
	if not inst:IsA("BasePart") or hiddenState[inst] == nil then
		return
	end
	if inst.Parent and hiddenState[inst] then
		inst.LocalTransparencyModifier = 0
	end
	hiddenState[inst] = nil
end

local function getOrigin(): Vector3?
	local cam = Workspace.CurrentCamera
	if cam then
		return cam.CFrame.Position
	end
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.Position
	end
	return nil
end

local function updateVisibility()
	local origin = getOrigin()
	if not origin then
		return
	end
	local low = localPlayer:GetAttribute(PlayerAttr.SettingLowGraphics) == true
	local limit = if low then PerfCfg.DetailDistanceLow else PerfCfg.DetailDistance
	local limitSq = limit * limit
	local ox, oy, oz = origin.X, origin.Y, origin.Z

	local i = 1
	while i <= #parts do
		local part = parts[i]
		if hiddenState[part] == nil or not part.Parent then
			hiddenState[part] = nil
			parts[i] = parts[#parts]
			parts[#parts] = nil
			continue
		end
		local pos = part.Position
		local dx = pos.X - ox
		local dy = pos.Y - oy
		local dz = pos.Z - oz
		local shouldHide = (dx * dx + dy * dy + dz * dz) > limitSq
		if hiddenState[part] ~= shouldHide then
			hiddenState[part] = shouldHide
			part.LocalTransparencyModifier = if shouldHide then 1 else 0
		end
		i += 1
	end
end

for _, inst in CollectionService:GetTagged(PerfCfg.DetailTag) do
	track(inst)
end

local addedConn = CollectionService:GetInstanceAddedSignal(PerfCfg.DetailTag):Connect(track)
local removedConn = CollectionService:GetInstanceRemovedSignal(PerfCfg.DetailTag):Connect(untrack)
local gfxConn = localPlayer:GetAttributeChangedSignal(PlayerAttr.SettingLowGraphics):Connect(updateVisibility)

local running = true
script.Destroying:Connect(function()
	running = false
	addedConn:Disconnect()
	removedConn:Disconnect()
	gfxConn:Disconnect()
	for part, isHidden in hiddenState do
		if isHidden and part.Parent then
			part.LocalTransparencyModifier = 0
		end
	end
	table.clear(hiddenState)
	table.clear(parts)
end)

task.spawn(function()
	while running do
		updateVisibility()
		task.wait(PerfCfg.DetailCheckSeconds)
	end
end)
