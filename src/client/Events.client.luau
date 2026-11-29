--!strict
-- Клиентские эффекты событий ночи (этап 7, M2, решение 93):
--   • Storm: 3–4 вспышки молнии (ColorCorrection ярче на 0,1 сек), гром, дождь, лёгкая тряска камеры (L5).
--   • FalseAlarm: фальшивый Карманник только для игроков с ViewingCameras = true — клонируется из ReplicatedStorage,
--     медленно ходит по выбранному залу и исчезает при закрытии камер или окончании события.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))

local CameraShake = require(script.Parent:WaitForChild("CameraShake"))
local Theme = require(script.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local Attr = GameState.Attr
local Phase = GameState.Phase
local PlayerAttr = GameState.PlayerAttr
local CamAttr = GameState.CameraAttr
local EventsCfg = Config.Events.List
local StormCfg = EventsCfg.Storm
local FalseAlarmCfg = EventsCfg.FalseAlarm
local Sounds = Config.Sounds

local localPlayer = Players.LocalPlayer
local connections: { RBXScriptConnection } = {}
local destroyed = false

local function track(conn: RBXScriptConnection)
	table.insert(connections, conn)
end

local function isLowGraphics(): boolean
	return localPlayer ~= nil and localPlayer:GetAttribute(PlayerAttr.SettingLowGraphics) == true
end

---------------------------------------------------------------- Гроза (Storm)

local lightningColor = Instance.new("ColorCorrectionEffect")
lightningColor.Name = "StormLightningColor"
lightningColor.Brightness = 0
lightningColor.Contrast = 0
lightningColor.Saturation = 0
lightningColor.TintColor = Color3.new(1, 1, 1)
lightningColor.Enabled = false
lightningColor.Parent = Lighting

local rainSound: Sound? = nil
if Sounds.Rain ~= "" then
	local sound = Instance.new("Sound")
	sound.Name = "StormRain"
	sound.SoundId = Sounds.Rain
	sound.Volume = Sounds.RainVolume
	sound.Looped = true
	sound.Parent = SoundService
	Theme.bindEffects(sound)
	rainSound = sound
end

local function playThunder()
	if Sounds.Thunder == "" or destroyed then
		return
	end
	local sound = Instance.new("Sound")
	sound.Name = "StormThunder"
	sound.SoundId = Sounds.Thunder
	sound.Volume = Sounds.ThunderVolume
	sound.Parent = SoundService
	Theme.bindEffects(sound)
	sound.Ended:Once(function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
	sound:Play()
	task.delay(10, function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
end

local stormActive = false
local stormToken = 0

local function shouldStorm(): boolean
	return not destroyed
		and GameState.phase() == Phase.Night
		and GameState.get(Attr.NightEvent) == "Storm"
end

local function stopStorm()
	stormActive = false
	stormToken += 1
	lightningColor.Enabled = false
	if rainSound and rainSound.IsPlaying then
		rainSound:Stop()
	end
end

local function triggerLightning(token: number)
	if stormToken ~= token or not shouldStorm() then
		return
	end
	local scale = if isLowGraphics() then StormCfg.LowGraphicsFlashScale else 1
	lightningColor.Brightness = StormCfg.LightningBrightness * scale
	lightningColor.Contrast = StormCfg.LightningContrast * scale
	lightningColor.TintColor = StormCfg.LightningTint
	lightningColor.Enabled = true

	playThunder()
	CameraShake.shake(Config.Shake.LightningStrength, Config.Shake.LightningSeconds)

	task.delay(StormCfg.FlashSeconds, function()
		if lightningColor.Parent then
			lightningColor.Enabled = false
		end
	end)
end

local function startStorm()
	if stormActive then
		return
	end
	stormActive = true
	stormToken += 1
	local token = stormToken

	if rainSound and not rainSound.IsPlaying then
		rainSound:Play()
	end

	task.spawn(function()
		local now = Workspace:GetServerTimeNow()
		local endsAt = tonumber(GameState.get(Attr.NightEventEndsAt)) or (now + StormCfg.Duration)
		local remaining = math.max(1.5, endsAt - now)
		local flashes = math.random(StormCfg.FlashesMin, StormCfg.FlashesMax)
		local window = math.max(0.6, remaining - 0.8)
		local interval = window / flashes

		for i = 1, flashes do
			if stormToken ~= token or not shouldStorm() then
				return
			end
			local delaySec = if i == 1
				then math.min(0.8, interval * 0.6)
				else interval * (0.7 + math.random() * 0.6)
			task.wait(delaySec)
			if stormToken ~= token or not shouldStorm() then
				return
			end
			triggerLightning(token)
		end
	end)
end

---------------------------------------------------------------- Ложная тревога (FalseAlarm)

local fakeModel: Model? = nil
local fakeToken = 0

local function shouldFakeAlarm(): boolean
	return not destroyed
		and GameState.phase() == Phase.Night
		and GameState.get(Attr.NightEvent) == "FalseAlarm"
		and localPlayer ~= nil
		and localPlayer:GetAttribute(PlayerAttr.ViewingCameras) == true
end

local function buildObstacleParams(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local ignore: { Instance } = {}
	for _, folderName in { MapSchema.Thieves, MapSchema.Tourists, MapSchema.Dogs, MapSchema.Sensors } do
		local found = Workspace:FindFirstChild(folderName)
		if found then
			table.insert(ignore, found)
		end
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	local map = Workspace:FindFirstChild(MapSchema.Root)
	local doors = map and map:FindFirstChild(MapSchema.Doors)
	if doors then
		table.insert(ignore, doors)
	end
	params.FilterDescendantsInstances = ignore
	return params
end

local function hallFloorAt(pos: Vector3, hall: string, params: RaycastParams): number?
	local result = Workspace:Raycast(Vector3.new(pos.X, pos.Y + 8, pos.Z), Vector3.new(0, -20, 0), params)
	local inst = result and result.Instance
	if inst and inst:IsA("BasePart") and inst:GetAttribute("Hall") == hall and inst:GetAttribute("Wander") ~= false then
		return result.Position.Y
	end
	return nil
end

local function pickWalkSegment(hall: string): (Vector3?, Vector3?)
	local map = Workspace:FindFirstChild(MapSchema.Root)
	if not map then
		return nil, nil
	end
	local geometry = map:FindFirstChild(MapSchema.Geometry)
	local floors: { BasePart } = {}
	local largestFloor: BasePart? = nil
	local largestArea = -1
	if geometry then
		for _, descendant in geometry:GetDescendants() do
			if descendant:IsA("BasePart") and descendant:GetAttribute("Hall") == hall and descendant:GetAttribute("Wander") ~= false then
				table.insert(floors, descendant)
				local area = descendant.Size.X * descendant.Size.Z
				if area > largestArea then
					largestArea = area
					largestFloor = descendant
				end
			end
		end
	end
	if #floors == 0 then
		return nil, nil
	end

	local params = buildObstacleParams()
	local cameras: { BasePart } = {}
	local camFolder = map:FindFirstChild(MapSchema.CameraPoints)
	if camFolder then
		for _, point in camFolder:GetChildren() do
			if point:IsA("BasePart")
				and point:GetAttribute(CamAttr.Hall) == hall
				and point:GetAttribute(CamAttr.Owned) == true
				and point:GetAttribute(CamAttr.Broken) ~= true
			then
				table.insert(cameras, point)
			end
		end
	end

	local halfSpan = FalseAlarmCfg.WalkDistance / 2
	for _, cam in cameras do
		local look = cam.CFrame.LookVector
		local origin = cam.Position + look * 0.6
		local hit = Workspace:Raycast(origin, look * 90, params)
		local anchor: Vector3? = nil
		if hit and hit.Instance:IsA("BasePart") and hit.Instance:GetAttribute("Hall") == hall then
			anchor = hit.Position
		else
			local ahead = cam.Position + look * 24
			local floorY = hallFloorAt(Vector3.new(ahead.X, 2, ahead.Z), hall, params)
			if floorY then
				anchor = Vector3.new(ahead.X, floorY, ahead.Z)
			end
		end
		if anchor then
			local flatLook = Vector3.new(look.X, 0, look.Z)
			local side = if flatLook.Magnitude > 0.01 then flatLook.Unit:Cross(Vector3.yAxis).Unit else Vector3.xAxis
			local dirs = { side, Vector3.xAxis, Vector3.zAxis }
			for _, dir in dirs do
				for _, span in { halfSpan, halfSpan * 0.6 } do
					local aXZ = anchor - dir * span
					local bXZ = anchor + dir * span
					local yA = hallFloorAt(aXZ, hall, params)
					local yB = hallFloorAt(bXZ, hall, params)
					if yA and yB then
						local a = Vector3.new(aXZ.X, yA + 3, aXZ.Z)
						local b = Vector3.new(bXZ.X, yB + 3, bXZ.Z)
						if Workspace:Raycast(a, b - a, params) == nil then
							local mid = (a + b) * 0.5
							if Workspace:Raycast(origin, mid - origin, params) == nil then
								return a, b
							end
						end
					end
				end
			end
		end
	end

	if largestFloor then
		local topY = largestFloor.Position.Y + largestFloor.Size.Y / 2 + 3
		local center = Vector3.new(largestFloor.Position.X, topY, largestFloor.Position.Z)
		local step = math.min(4, math.max(1, math.min(largestFloor.Size.X, largestFloor.Size.Z) * 0.25))
		return center - Vector3.new(step, 0, 0), center + Vector3.new(step, 0, 0)
	end
	return nil, nil
end

local function stopFakeAlarm()
	fakeToken += 1
	if fakeModel then
		fakeModel:Destroy()
		fakeModel = nil
	end
end

local function startFakeAlarm()
	if fakeModel then
		return
	end
	local template = ReplicatedStorage:FindFirstChild(FalseAlarmCfg.ModelName)
	local thievesFolder = Workspace:FindFirstChild(MapSchema.Thieves)
	if not (template and template:IsA("Model") and thievesFolder) then
		return
	end
	local rawHall = GameState.get(Attr.NightEventHall)
	local hall = if typeof(rawHall) == "string" and rawHall ~= "" then rawHall else GameState.Hall.Main
	local pointA, pointB = pickWalkSegment(hall)
	if not (pointA and pointB) then
		return
	end

	local clone = template:Clone()
	local humanoid = clone:FindFirstChildOfClass("Humanoid")
	local root = clone:FindFirstChild("HumanoidRootPart")
	if not (humanoid and root and root:IsA("BasePart")) then
		clone:Destroy()
		return
	end

	for _, part in clone:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
		end
	end
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.WalkSpeed = FalseAlarmCfg.WalkSpeed
	clone:SetAttribute(GameState.ThiefAttr.FakeAlarm, true)
	clone:SetAttribute(GameState.NpcAttr.AnimState, GameState.ThiefAnim.Sneak)
	clone:SetAttribute(GameState.NpcAttr.AnimStateAt, Workspace:GetServerTimeNow())
	clone:PivotTo(CFrame.lookAt(pointA, pointB))
	clone.Parent = thievesFolder

	fakeModel = clone
	fakeToken += 1
	local token = fakeToken

	task.spawn(function()
		local target = pointB
		local legStarted = os.clock()
		humanoid:MoveTo(target)
		while fakeToken == token and shouldFakeAlarm() and clone.Parent ~= nil do
			local dist = (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(target.X, 0, target.Z)).Magnitude
			if dist < 2 or os.clock() - legStarted > 6 then
				target = if target == pointB then pointA else pointB
				legStarted = os.clock()
			end
			humanoid:MoveTo(target)
			task.wait(0.25)
		end
	end)
end

---------------------------------------------------------------- обновление состояния

local function refreshEvents()
	if shouldStorm() then
		startStorm()
	else
		stopStorm()
	end

	if shouldFakeAlarm() then
		startFakeAlarm()
	else
		stopFakeAlarm()
	end
end

local folder = GameState.folder()
for _, attrName in { Attr.Phase, Attr.NightEvent, Attr.NightEventHall } do
	track(folder:GetAttributeChangedSignal(attrName):Connect(refreshEvents))
end
if localPlayer then
	track(localPlayer:GetAttributeChangedSignal(PlayerAttr.ViewingCameras):Connect(refreshEvents))
end

refreshEvents()

script.Destroying:Connect(function()
	destroyed = true
	stopStorm()
	stopFakeAlarm()
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
	if lightningColor.Parent then
		lightningColor:Destroy()
	end
	if rainSound then
		rainSound:Destroy()
		rainSound = nil
	end
end)
