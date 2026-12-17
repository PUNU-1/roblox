--!strict
-- Living museum motion: animates Space orbits/planets, fountain water shimmer, Jewelry centerpiece,
-- and bought exhibit details (AncientClock pendulum, Diamond core) while honoring SettingLowGraphics.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MapSchema = require(Shared:WaitForChild("MapSchema"))
local GameState = require(Shared:WaitForChild("GameState"))

local localPlayer = Players.LocalPlayer
local map = Workspace:WaitForChild(MapSchema.Root)
local decor = map:WaitForChild("Decor")
local exhibitsFolder = map:WaitForChild(MapSchema.Exhibits)

local motions: { Tween } = {}
local planets: { BasePart } = {}
local waters: { { part: BasePart, baseCF: CFrame, phase: number } } = {}
local pendulums: { { part: BasePart, pivotCF: CFrame, offsetCF: CFrame } } = {}
local gemCores: { BasePart } = {}

local function isLowGraphics(): boolean
	return localPlayer:GetAttribute(GameState.PlayerAttr.SettingLowGraphics) == true
end

local function registerDecor(item: Instance)
	if not item:IsA("BasePart") then
		return
	end
	if item.Name == "CrystalCore" then
		local motion = TweenService:Create(item, TweenInfo.new(5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
			CFrame = item.CFrame * CFrame.Angles(0, math.pi / 2, 0),
		})
		table.insert(motions, motion)
		if not isLowGraphics() then
			motion:Play()
		end
	elseif item.Name == "OrbitNode" or item.Name == "CeilingOrbit" then
		local goalColor = if item.Name == "OrbitNode" then Color3.fromHex("5AE5FF") else item.Color:Lerp(Color3.new(1, 1, 1), 0.35)
		local motion = TweenService:Create(item, TweenInfo.new(if item.Name == "OrbitNode" then 5 else 3.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
			Color = goalColor,
		})
		table.insert(motions, motion)
		if not isLowGraphics() then
			motion:Play()
		end
	elseif item.Name == "Planet" then
		table.insert(planets, item)
	elseif item.Name == "Water" then
		table.insert(waters, { part = item, baseCF = item.CFrame, phase = #waters * 1.1 })
	end
end

local function registerExhibitPart(item: Instance)
	if not item:IsA("BasePart") then
		return
	end
	local model = item:FindFirstAncestorOfClass("Model")
	if not model then
		return
	end
	local lname = string.lower(model.Name)
	if string.find(lname, "ancientclock", 1, true) and (item.Name == "Pendulum" or item.Name == "PendulumRod") then
		-- Top pivot inside clock cabinet (~1.16 studs above pendulum bob)
		local bobCF = item.CFrame
		local topY = if item.Name == "PendulumRod" then bobCF.Position.Y + 0.2 else bobCF.Position.Y + 0.45
		local pivotCF = CFrame.new(bobCF.Position.X, topY, bobCF.Position.Z) * bobCF.Rotation
		table.insert(pendulums, { part = item, pivotCF = pivotCF, offsetCF = pivotCF:ToObjectSpace(bobCF) })
	elseif string.find(lname, "diamond", 1, true) and item.Name == "Core" then
		table.insert(gemCores, item)
	end
end

for _, item in decor:GetDescendants() do
	registerDecor(item)
end
decor.DescendantAdded:Connect(registerDecor)

for _, item in exhibitsFolder:GetDescendants() do
	registerExhibitPart(item)
end
exhibitsFolder.DescendantAdded:Connect(registerExhibitPart)

local propsFolder = map:FindFirstChild(MapSchema.Props)
if propsFolder then
	for _, item in propsFolder:GetDescendants() do
		registerDecor(item)
	end
	propsFolder.DescendantAdded:Connect(registerDecor)
end

local function syncTweens()
	local low = isLowGraphics()
	for _, motion in motions do
		if low then
			motion:Pause()
		else
			motion:Play()
		end
	end
end
localPlayer:GetAttributeChangedSignal(GameState.PlayerAttr.SettingLowGraphics):Connect(syncTweens)

local clock = 0
RunService.Heartbeat:Connect(function(dt: number)
	if isLowGraphics() then
		return
	end
	clock += dt
	local spinStep = dt * 0.22
	for i = #planets, 1, -1 do
		local p = planets[i]
		if p.Parent then
			p.CFrame *= CFrame.Angles(0, spinStep, 0)
		else
			table.remove(planets, i)
		end
	end
	for i = #waters, 1, -1 do
		local w = waters[i]
		if w.part.Parent then
			w.part.CFrame = w.baseCF * CFrame.new(0, math.sin(clock * 2.1 + w.phase) * 0.035, 0)
		else
			table.remove(waters, i)
		end
	end
	local swingAngle = math.rad(10) * math.sin(clock * 2.2)
	for i = #pendulums, 1, -1 do
		local pd = pendulums[i]
		if pd.part.Parent then
			pd.part.CFrame = pd.pivotCF * CFrame.Angles(0, 0, swingAngle) * pd.offsetCF
		else
			table.remove(pendulums, i)
		end
	end
	local gemSpin = dt * 0.9
	for i = #gemCores, 1, -1 do
		local g = gemCores[i]
		if g.Parent then
			g.CFrame *= CFrame.Angles(0, gemSpin, 0)
		else
			table.remove(gemCores, i)
		end
	end
end)
