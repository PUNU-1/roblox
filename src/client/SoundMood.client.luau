--!strict
-- Клиентский звук музея (этап 7, L4):
--   1. Эхо: в залах и коридорах музея SoundService.AmbientReverb = ConcertHall / Hallway, в комнате охраны и снаружи — NoReverb.
--   2. Шаги по мрамору: если Config.Sounds.FootstepMarble не пустой, ставит его звуку Running в HumanoidRootPart у всех персонажей, привязывает к группе Effects.
--   3. Тревожная музыка: при GameState.Attr.Danger == true за 1,5 сек плавно меняет ночную музыку на TenseMusic и обратно (группа Music).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))

local Theme = require(script.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local Sounds = Config.Sounds
local Phase = GameState.Phase
local Attr = GameState.Attr

local localPlayer = Players.LocalPlayer
local connections: { RBXScriptConnection } = {}
local playerConnections: { [Player]: { RBXScriptConnection } } = {}
local charConnections: { [Player]: { RBXScriptConnection } } = {}

local function track(conn: RBXScriptConnection)
	table.insert(connections, conn)
end

local function clearList(list: { RBXScriptConnection }?)
	if not list then
		return
	end
	for _, conn in list do
		conn:Disconnect()
	end
end

---------------------------------------------------------------- 1. Эхо в залах музея

local map = Workspace:WaitForChild(MapSchema.Root)
local geometry = map:WaitForChild(MapSchema.Geometry, 10)
local hallFloors: { Instance } = {}
local floorParams = RaycastParams.new()
floorParams.FilterType = Enum.RaycastFilterType.Include

local function rebuildFloorFilter()
	table.clear(hallFloors)
	if geometry then
		for _, descendant in geometry:GetDescendants() do
			if descendant:IsA("BasePart") and descendant:GetAttribute("Hall") ~= nil then
				table.insert(hallFloors, descendant)
			end
		end
	end
	floorParams.FilterDescendantsInstances = hallFloors
end

rebuildFloorFilter()
if geometry then
	track(geometry.DescendantAdded:Connect(function(descendant)
		if descendant:IsA("BasePart") and descendant:GetAttribute("Hall") ~= nil then
			rebuildFloorFilter()
		end
	end))
	track(geometry.DescendantRemoving:Connect(function(descendant)
		if descendant:IsA("BasePart") and table.find(hallFloors, descendant) then
			task.defer(rebuildFloorFilter)
		end
	end))
end

local currentReverb = SoundService.AmbientReverb

local function detectReverb(): Enum.ReverbType
	if #hallFloors == 0 then
		return Enum.ReverbType.NoReverb
	end
	local character = localPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return Enum.ReverbType.NoReverb
	end
	local result = Workspace:Raycast(root.Position + Vector3.new(0, 3, 0), Vector3.new(0, -40, 0), floorParams)
	local floor = result and result.Instance
	if not floor then
		return Enum.ReverbType.NoReverb
	end
	local hall = floor:GetAttribute("Hall")
	local area = floor:GetAttribute(MapSchema.AreaAttribute)
	if area == "CENTER HALL" or (typeof(hall) == "string" and hall ~= GameState.Hall.Main) then
		return Enum.ReverbType.ConcertHall
	end
	return Enum.ReverbType.Hallway
end

local function updateReverb()
	local targetReverb = detectReverb()
	if targetReverb ~= currentReverb then
		currentReverb = targetReverb
		SoundService.AmbientReverb = targetReverb
	end
end

---------------------------------------------------------------- 2. Шаги по мрамору (Running)

local function applyRunningSound(sound: Sound)
	Theme.bindEffects(sound)
	if Sounds.FootstepMarble ~= "" then
		sound.SoundId = Sounds.FootstepMarble
		task.defer(function()
			if sound.Parent and Sounds.FootstepMarble ~= "" and sound.SoundId ~= Sounds.FootstepMarble then
				sound.SoundId = Sounds.FootstepMarble
			end
		end)
	end
end

local function watchRoot(player: Player, root: BasePart, list: { RBXScriptConnection })
	local existing = root:FindFirstChild("Running")
	if existing and existing:IsA("Sound") then
		applyRunningSound(existing)
	end
	table.insert(list, root.ChildAdded:Connect(function(child)
		if child.Name == "Running" and child:IsA("Sound") then
			applyRunningSound(child)
		end
	end))
end

local function watchCharacter(player: Player, character: Model)
	clearList(charConnections[player])
	local list: { RBXScriptConnection } = {}
	charConnections[player] = list

	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		watchRoot(player, root, list)
	end
	table.insert(list, character.ChildAdded:Connect(function(child)
		if child.Name == "HumanoidRootPart" and child:IsA("BasePart") then
			watchRoot(player, child, list)
		end
	end))
end

local function watchPlayer(player: Player)
	clearList(playerConnections[player])
	local list: { RBXScriptConnection } = {}
	playerConnections[player] = list

	if player.Character then
		watchCharacter(player, player.Character)
	end
	table.insert(list, player.CharacterAdded:Connect(function(character)
		watchCharacter(player, character)
	end))
end

for _, player in Players:GetPlayers() do
	watchPlayer(player)
end
track(Players.PlayerAdded:Connect(watchPlayer))
track(Players.PlayerRemoving:Connect(function(player)
	clearList(charConnections[player])
	charConnections[player] = nil
	clearList(playerConnections[player])
	playerConnections[player] = nil
end))

---------------------------------------------------------------- 3. Плавная смена ночной музыки на TenseMusic

local museumMusic: Sound? = nil
local tenseMusic: Sound? = nil

if Sounds.TenseMusic ~= "" then
	local sound = Instance.new("Sound")
	sound.Name = "TenseMusic"
	sound.SoundId = Sounds.TenseMusic
	sound.Volume = 0
	sound.Looped = true
	sound.Parent = SoundService
	Theme.bindMusic(sound)
	tenseMusic = sound
end

local existingMusic = Workspace:FindFirstChild("MuseumMusic")
if existingMusic and existingMusic:IsA("Sound") then
	museumMusic = existingMusic
end

track(Workspace.ChildAdded:Connect(function(child: Instance)
	if child.Name == "MuseumMusic" and child:IsA("Sound") then
		museumMusic = child
	end
end))
track(Workspace.ChildRemoved:Connect(function(child: Instance)
	if child == museumMusic then
		museumMusic = nil
	end
end))

local tenseAlpha = 0
local reverbTimer = 0

local function stopTenseImmediate()
	tenseAlpha = 0
	if tenseMusic then
		tenseMusic.Volume = 0
		if tenseMusic.IsPlaying then
			tenseMusic:Stop()
		end
	end
end

local function updateMusicCrossfade(dt: number)
	if not tenseMusic then
		return
	end
	if GameState.phase() ~= Phase.Night then
		if tenseAlpha > 0 or tenseMusic.IsPlaying then
			stopTenseImmediate()
		end
		return
	end
	local target = if GameState.get(Attr.Danger) == true then 1 else 0
	if tenseAlpha ~= target then
		local fadeSeconds = math.max(0.05, Sounds.DangerFadeSeconds)
		local step = dt / fadeSeconds
		if target > tenseAlpha then
			tenseAlpha = math.min(1, tenseAlpha + step)
		else
			tenseAlpha = math.max(0, tenseAlpha - step)
		end
	end

	local baseVolume = Sounds.MusicVolume
	if tenseAlpha > 0 then
		if not tenseMusic.IsPlaying then
			tenseMusic:Play()
		end
		tenseMusic.Volume = baseVolume * tenseAlpha
	else
		tenseMusic.Volume = 0
		if tenseMusic.IsPlaying then
			tenseMusic:Stop()
		end
	end

	local night = museumMusic
	if night and night.Parent then
		night.Volume = baseVolume * (1 - tenseAlpha)
	end
end

track(RunService.Heartbeat:Connect(function(dt: number)
	reverbTimer += dt
	if reverbTimer >= Sounds.ReverbCheckSeconds then
		reverbTimer = 0
		updateReverb()
	end
	updateMusicCrossfade(dt)
end))

updateReverb()

script.Destroying:Connect(function()
	for _, conn in connections do
		conn:Disconnect()
	end
	for player, list in charConnections do
		clearList(list)
		charConnections[player] = nil
	end
	for player, list in playerConnections do
		clearList(list)
		playerConnections[player] = nil
	end
	if tenseMusic then
		tenseMusic:Destroy()
		tenseMusic = nil
	end
	SoundService.AmbientReverb = Enum.ReverbType.NoReverb
end)
