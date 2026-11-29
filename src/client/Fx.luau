--!strict
-- Эффекты боя на клиенте (блок 4): трассер пули, вспышка у ствола, искры и пыль на месте попадания,
-- провода шокера с разрядом, звуки выстрелов. Только картинка: кто попал и сколько ранил, решает сервер.
-- Без крови: попадание в грабителя — белая вспышка-звёздочка.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Difficulty = require(Shared:WaitForChild("Difficulty"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))

local localPlayer = Players.LocalPlayer
local Effects = Config.Effects
local Weapons = Config.Weapons
local Sounds = Config.Sounds

local Fx = {}

local function isLowGraphics(): boolean
	return localPlayer ~= nil and localPlayer:GetAttribute(GameState.PlayerAttr.SettingLowGraphics) == true
end

local function particleCount(baseCount: number): number
	if isLowGraphics() then
		return math.max(1, math.floor(baseCount * Effects.LowGraphicsParticleScale + 0.5))
	end
	return baseCount
end

local folder = Instance.new("Folder")
folder.Name = "LocalFx"
folder.Parent = Workspace

local function quietPart(name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = folder
	return part
end

local function fade(part: BasePart, seconds: number, grow: Vector3?)
	local goal: { [string]: any } = { Transparency = 1 }
	if grow then
		goal.Size = grow
	end
	TweenService:Create(part, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal):Play()
	Debris:AddItem(part, seconds + 0.05)
end

-- Трассер: светящаяся полоска от ствола до точки попадания, гаснет за доли секунды.
function Fx.tracer(from: Vector3, to: Vector3, color: Color3?, width: number?)
	local offset = to - from
	local length = offset.Magnitude
	if length < 0.5 then
		return
	end
	-- Короткий «хвост», летящий к цели, читается лучше, чем линия на всю длину
	local w = width or Weapons.TracerWidth
	local piece = math.min(length, 18)
	local start = from + offset.Unit * math.max(0, length - piece) * 0.15
	local part = quietPart("Tracer", Vector3.new(w, w, piece), CFrame.lookAt(start, to) * CFrame.new(0, 0, -piece / 2), color or Weapons.TracerColor)
	part.Transparency = 0.15
	TweenService:Create(part, TweenInfo.new(Weapons.TracerSeconds, Enum.EasingStyle.Linear), {
		CFrame = CFrame.lookAt(to - offset.Unit * piece, to) * CFrame.new(0, 0, -piece / 2),
	}):Play()
	fade(part, Weapons.TracerSeconds * 1.6)
end

-- Вспышка у ствола: яркий шарик и короткий свет.
function Fx.muzzleFlash(at: CFrame, scale: number?)
	local s = scale or 1
	local flash = quietPart("MuzzleFlash", Vector3.new(0.45, 0.45, 0.7) * s, at * CFrame.new(0, 0, -0.25 * s), Color3.fromHex("FFD27A"))
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = flash
	local light = Instance.new("PointLight")
	light.Color = Color3.fromHex("FFC266")
	light.Range = 10 * s
	light.Brightness = 3
	light.Parent = flash
	fade(flash, 0.06)
	Debris:AddItem(light, 0.05)
end

local function emitSparks(
	position: Vector3,
	colorStart: Color3,
	colorEnd: Color3,
	count: number,
	speed: number?,
	lifetime: number?,
	size: number?,
	spreadAngle: number?,
	texture: string?
)
	local s = speed or 12
	local life = lifetime or 0.25
	local sz = size or 0.18
	local spread = spreadAngle or 70
	local holder = quietPart("Sparks", Vector3.new(0.1, 0.1, 0.1), CFrame.new(position), Color3.new(1, 1, 1))
	holder.Transparency = 1
	local sparks = Instance.new("ParticleEmitter")
	if texture then
		sparks.Texture = texture
	end
	sparks.Color = ColorSequence.new(colorStart, colorEnd)
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, sz), NumberSequenceKeypoint.new(1, 0) })
	sparks.Lifetime = NumberRange.new(life * 0.45, life)
	sparks.Speed = NumberRange.new(s * 0.6, s)
	sparks.SpreadAngle = Vector2.new(spread, spread)
	sparks.Acceleration = Vector3.new(0, -36, 0)
	sparks.Rate = 0
	sparks.Parent = holder
	sparks:Emit(particleCount(count))
	Debris:AddItem(holder, life + 0.25)
end

local function spawnHitStar(position: Vector3)
	local star = quietPart("HitStar", Vector3.new(0.3, 0.3, 0.3), CFrame.new(position), Color3.new(1, 1, 1))
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = star
	fade(star, Weapons.ImpactSeconds, Vector3.new(1.4, 1.4, 1.4))
end

-- Попадание: в стену — искры и облачко пыли; в грабителя — белая звёздочка и яркие искры (без крови).
function Fx.impact(position: Vector3, onTarget: boolean)
	local hitSparks = Effects.HitSparks
	if onTarget then
		spawnHitStar(position)
		emitSparks(position, hitSparks.BulletColorStart, hitSparks.BulletColorEnd, hitSparks.BulletCount, 12, 0.22, 0.16, 120)
		return
	end
	local dust = quietPart("Dust", Vector3.new(0.3, 0.3, 0.3), CFrame.new(position), Color3.fromHex("BFB6A3"))
	dust.Material = Enum.Material.SmoothPlastic
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = dust
	dust.Transparency = 0.3
	fade(dust, Weapons.ImpactSeconds * 1.4, Vector3.new(1, 1, 1))
	emitSparks(position, hitSparks.WallColorStart, hitSparks.WallColorEnd, hitSparks.WallCount, 14, 0.25, 0.18, 70)
end

-- Провода шокера: две ломаные голубые линии от электродов до цели, мерцают и гаснут + электрические искры при попадании.
function Fx.wire(from: Vector3, to: Vector3, color: Color3?, hasHit: boolean?)
	local offset = to - from
	local length = offset.Magnitude
	if length < 0.5 then
		return
	end
	local wireColor = color or Weapons.Taser.Color
	local basis = CFrame.lookAt(from, to)
	for side = -1, 1, 2 do
		local points = {}
		local segments = math.clamp(math.floor(length / 2), 4, 14)
		for index = 0, segments do
			local t = index / segments
			local jitter = if index == 0 or index == segments then Vector3.zero
				else Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * 0.5
			points[index] = (basis * CFrame.new(side * 0.06 * (1 - t) + jitter.X, jitter.Y, -length * t)).Position
		end
		for index = 1, segments do
			local a, b = points[index - 1], points[index]
			local piece = (b - a).Magnitude
			local part = quietPart("TaserWire", Vector3.new(0.05, 0.05, piece), CFrame.lookAt(a, b) * CFrame.new(0, 0, -piece / 2), wireColor)
			fade(part, 0.35)
		end
	end
	if hasHit ~= false then
		spawnHitStar(to)
		emitSparks(to, wireColor, Effects.HitSparks.TaserColorEnd, Effects.HitSparks.TaserCount, 12, 0.24, 0.18, 160)
	end
end

-- Арест (этап 7, L3): звёздочки и вспышка над пойманным вором.
function Fx.arrest(model: Model)
	local head = model:FindFirstChild("Head")
	local root = model:FindFirstChild("HumanoidRootPart")
	local centerPos: Vector3? = if head and head:IsA("BasePart")
		then head.Position + Vector3.new(0, 1.0, 0)
		elseif root and root:IsA("BasePart") then root.Position + Vector3.new(0, 2.5, 0)
		else nil
	if not centerPos then
		return
	end
	local cfg = Effects.ArrestFx
	local flash = quietPart("ArrestFlash", Vector3.new(0.5, 0.5, 0.5), CFrame.new(centerPos), cfg.FlashColor)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = flash
	flash.Transparency = 0.15
	if not isLowGraphics() then
		local light = Instance.new("PointLight")
		light.Color = cfg.FlashColor
		light.Range = 9
		light.Brightness = 2.5
		light.Parent = flash
		Debris:AddItem(light, cfg.FlashSeconds)
	end
	fade(flash, cfg.FlashSeconds, Vector3.new(cfg.FlashSize, cfg.FlashSize, cfg.FlashSize))
	emitSparks(
		centerPos,
		cfg.StarColor,
		Color3.new(1, 1, 1),
		cfg.StarCount,
		cfg.StarSpeed,
		cfg.StarLifetime,
		0.55,
		180,
		"rbxasset://textures/particles/sparkles_main.dds"
	)
end

-- Награда за арест («+$5»): видит только тот, кто поймал вора.
function Fx.arrestReward(model: Model, amount: number)
	local head = model:FindFirstChild("Head") or model:FindFirstChild("HumanoidRootPart")
	if not (head and head:IsA("BasePart")) then
		return
	end
	local reward = Effects.Reward
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "Reward"
	billboard.Size = UDim2.fromScale(reward.Width, reward.Height)
	billboard.StudsOffset = Vector3.new(0, reward.StartHeight, 0)
	billboard.MaxDistance = reward.MaxDistance
	billboard.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = "+$" .. tostring(amount)
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = reward.Color
	label.TextStrokeTransparency = 0
	label.Parent = billboard
	billboard.Parent = head
	local seconds = Config.Thief.ArrestSeconds
	TweenService:Create(billboard, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		StudsOffset = Vector3.new(0, reward.EndHeight, 0),
	}):Play()
	TweenService:Create(label, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	Debris:AddItem(billboard, seconds + 0.05)
end

local function closestPointOnSegment(point: Vector3, a: Vector3, b: Vector3): Vector3
	local ab = b - a
	local lenSq = ab:Dot(ab)
	if lenSq < 0.0001 then
		return a
	end
	local t = math.clamp((point - a):Dot(ab) / lenSq, 0, 1)
	return a + ab * t
end

local function laserContactPoint(rootPos: Vector3): Vector3
	local security = Workspace:FindFirstChild("Security")
	if not security then
		return rootPos
	end
	local bestPoint = rootPos
	local bestDist = 10
	for _, descendant in security:GetDescendants() do
		if descendant:IsA("Beam") and descendant.Attachment0 and descendant.Attachment1 then
			local a = descendant.Attachment0.WorldPosition
			local b = descendant.Attachment1.WorldPosition
			local candidate = closestPointOnSegment(rootPos, a, b)
			local dist = (candidate - rootPos).Magnitude
			if dist < bestDist then
				bestDist = dist
				bestPoint = candidate
			end
		end
	end
	return bestPoint
end

-- Лазер (этап 7, L3): вор задел сетку — искры и короткая вспышка в точке касания.
function Fx.laserSparks(model: Model)
	local root = model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("UpperTorso")
	if not (root and root:IsA("BasePart")) then
		return
	end
	local contact = laserContactPoint(root.Position)
	local cfg = Effects.LaserSparks
	local flash = quietPart("LaserFlash", Vector3.new(0.35, 0.35, 0.35), CFrame.new(contact), cfg.ColorStart)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = flash
	flash.Transparency = 0.2
	fade(flash, cfg.FlashSeconds, Vector3.new(cfg.FlashSize, cfg.FlashSize, cfg.FlashSize))
	emitSparks(contact, cfg.ColorStart, cfg.ColorEnd, cfg.Count, cfg.Speed, cfg.Lifetime, 0.22, 160)
end

local watchingThieves = false
type ThiefWatch = {
	conns: { RBXScriptConnection },
	arrested: boolean,
	rewardShown: boolean,
	lastSlowedUntil: number,
}
local watched: { [Model]: ThiefWatch } = {}

local function unwatchThief(model: Model)
	local entry = watched[model]
	if not entry then
		return
	end
	for _, conn in entry.conns do
		conn:Disconnect()
	end
	watched[model] = nil
end

local function watchThief(instance: Instance)
	if not instance:IsA("Model") or watched[instance] then
		return
	end
	if instance:GetAttribute(GameState.ThiefAttr.FakeAlarm) == true then
		return -- клиентский вор ложной тревоги (этап 7, M2): ареста и лазеров нет
	end
	local entry: ThiefWatch = {
		conns = {},
		arrested = false,
		rewardShown = false,
		lastSlowedUntil = tonumber(instance:GetAttribute("SlowedUntil")) or 0,
	}
	watched[instance] = entry

	if instance:GetAttribute(GameState.ThiefAttr.Golden) == true then
		local goldCfg = Config.Events.List.GoldenThief
		local attachPart = instance:FindFirstChild("UpperTorso") or instance:FindFirstChild("HumanoidRootPart")
		if attachPart and attachPart:IsA("BasePart") then
			local emitter = Instance.new("ParticleEmitter")
			emitter.Name = "GoldenSparkles"
			emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			emitter.Color = ColorSequence.new(goldCfg.Color, Color3.new(1, 1, 1))
			emitter.LightEmission = 1
			emitter.LightInfluence = 0
			emitter.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.35),
				NumberSequenceKeypoint.new(1, 0),
			})
			emitter.Lifetime = NumberRange.new(0.4, 0.8)
			emitter.Speed = NumberRange.new(1.5, 3.5)
			emitter.SpreadAngle = Vector2.new(180, 180)
			emitter.Rate = particleCount(goldCfg.SparkleRate)
			emitter.Parent = attachPart
			if localPlayer then
				table.insert(entry.conns, localPlayer:GetAttributeChangedSignal(GameState.PlayerAttr.SettingLowGraphics):Connect(function()
					if emitter.Parent then
						emitter.Rate = particleCount(goldCfg.SparkleRate)
					end
				end))
			end
		end
	end

	local function checkArrest()
		if instance:GetAttribute(GameState.NpcAttr.AnimState) ~= GameState.ThiefAnim.Arrest then
			return
		end
		if not entry.arrested then
			entry.arrested = true
			Fx.arrest(instance)
		end
		if not entry.rewardShown and localPlayer and instance:GetAttribute(GameState.ThiefAttr.ArrestedBy) == localPlayer.UserId then
			entry.rewardShown = true
			local mult = if instance:GetAttribute(GameState.ThiefAttr.Golden) == true
				then Config.Events.List.GoldenThief.MoneyMultiplier
				else 1
			Fx.arrestReward(instance, Difficulty.scaleReward(Config.Money.PerArrest * mult, GameState.get(GameState.Attr.Difficulty)))
		end
	end

	table.insert(entry.conns, instance:GetAttributeChangedSignal(GameState.NpcAttr.AnimState):Connect(checkArrest))
	table.insert(entry.conns, instance:GetAttributeChangedSignal(GameState.ThiefAttr.ArrestedBy):Connect(checkArrest))
	table.insert(entry.conns, instance:GetAttributeChangedSignal("SlowedUntil"):Connect(function()
		local val = instance:GetAttribute("SlowedUntil")
		if typeof(val) == "number" and val > entry.lastSlowedUntil and val > Workspace:GetServerTimeNow() then
			entry.lastSlowedUntil = val
			Fx.laserSparks(instance)
		end
	end))

	if instance:GetAttribute(GameState.NpcAttr.AnimState) == GameState.ThiefAnim.Arrest then
		local startedAt = instance:GetAttribute(GameState.NpcAttr.AnimStateAt)
		if typeof(startedAt) == "number" and Workspace:GetServerTimeNow() - startedAt < 0.5 then
			checkArrest()
		else
			entry.arrested = true
			entry.rewardShown = true
		end
	end
end

-- Следит за ворами и грабителями в мире: арест и задетая лазерная сетка запускают клиентские эффекты.
function Fx.watchThieves()
	if watchingThieves then
		return
	end
	watchingThieves = true
	task.spawn(function()
		local thieves = Workspace:WaitForChild(MapSchema.Thieves)
		thieves.ChildAdded:Connect(watchThief)
		thieves.ChildRemoved:Connect(function(child)
			if child:IsA("Model") then
				unwatchThief(child)
			end
		end)
		for _, child in thieves:GetChildren() do
			watchThief(child)
		end
	end)
end

local function bindEffects(sound: Sound)
	local group = SoundService:FindFirstChild("Effects")
	if group and group:IsA("SoundGroup") then
		sound.SoundGroup = group
	end
end

-- Звук выстрела. at — где (3D, слышно издалека); nil — у самого игрока (свой выстрел).
function Fx.shotSound(weapon: string, at: Vector3?)
	local info = (Sounds.Shots :: any)[weapon]
	if not info or info.Id == "" then
		return
	end
	local parent: Instance
	if at then
		local holder = quietPart("ShotSound", Vector3.new(0.1, 0.1, 0.1), CFrame.new(at), Color3.new(1, 1, 1))
		holder.Transparency = 1
		Debris:AddItem(holder, 3)
		parent = holder
	else
		parent = folder
	end
	local sound = Instance.new("Sound")
	sound.SoundId = info.Id
	sound.Volume = info.Volume
	sound.PlaybackSpeed = info.Speed * (0.95 + math.random() * 0.1)
	sound.RollOffMaxDistance = Sounds.ShotRollOff
	bindEffects(sound)
	sound.Parent = parent
	sound:Play()
	Debris:AddItem(sound, 3)
end

-- Звук действия только у этого игрока (аптечка, бронежилет, отвёртка — этап 8, блок O). Пустой адрес — тишина.
function Fx.sound(id: string, volume: number?)
	if id == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = volume or Sounds.ActionVolume
	bindEffects(sound)
	sound.Parent = folder
	sound:Play()
	Debris:AddItem(sound, 4)
end

-- Короткий щелчок (перезарядка, пустой магазин, попадание): только у этого игрока.
function Fx.click(speed: number, volume: number?)
	if Sounds.Click == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = Sounds.Click
	sound.Volume = volume or Sounds.ClickVolume
	sound.PlaybackSpeed = speed
	bindEffects(sound)
	sound.Parent = folder
	sound:Play()
	Debris:AddItem(sound, 2)
end

return Fx
