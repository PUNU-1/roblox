-- Умения классов (блок 5). Клиент только просит («UseAbility», имя умения), сервер решает всё сам:
-- подходит ли умение классу, идёт ли смена (день или ночь), может ли охранник действовать (не лежит,
-- не смотрит камеры), прошла ли перезарядка, где встанет датчик, кого учуяла собака.
--  • Patrol — рывок (Shift): несколько секунд бежит быстрее;
--  • Technician — датчик движения (G, 1 за ночь): вор прошёл рядом — у всей охраны писк и стрелка к датчику;
--    камеры у рубильника перезапускает мгновенно (Abilities.client убирает удержание у своей кнопки);
--  • Dog Handler — собака: модель ставит сервер (Workspace.Dogs), ходит и лает она у клиентов (DogAnimator);
--    сервер раз в CheckSeconds ищет ближайшего вора у хозяина (DogSenseRadius) и пишет Alert, Target и BarkAt;
--  • Operator — телефон с камерами (RoleService, CameraController);
--  • Assault — здоровье (HealthService) и отдача (Weapons.client).
-- Состояние умения — в атрибутах игрока (AbilityReadyAt, AbilityUntil, AbilityCharges): по ним клиент
-- рисует кнопку умения с полоской перезарядки (Abilities.client).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local ClassModels = require(Shared:WaitForChild("ClassModels"))
local WeaponModels = require(Shared:WaitForChild("WeaponModels"))

local Server = script.Parent
local RoleService = require(Server:WaitForChild("RoleService"))
local Audio = require(Server:WaitForChild("Audio"))
local ExhibitService = require(Server:WaitForChild("ExhibitService"))

local PlayerAttr = GameState.PlayerAttr
local Phase = GameState.Phase
local Classes = Config.Classes

local AbilityService = {}

type Handler = (player: Player, info: { [string]: any }, arg: any?) -> ()
local handlers: { [string]: Handler } = {}

type Sensor = { model: Model, owner: Player, position: Vector3, lastPing: number }
local sensors: { Sensor } = {}
local sensorsFolder: Folder
local map: Instance

type Dog = { model: Model, target: ObjectValue, lastBark: number }
local dogs: { [Player]: Dog } = {}
local dogsFolder: Folder
local connections: { [Player]: { RBXScriptConnection } } = {}
local markTokens: { [Model]: number } = {}

type SafeCast = { exhibit: ExhibitService.Exhibit, endsAt: number, info: { [string]: any } }
local safeCasts: { [Player]: SafeCast } = {}

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function onShiftPhase(): boolean
	local phase = GameState.phase()
	return phase == Phase.Day or phase == Phase.Night
end

local function readyAt(player: Player): number
	return tonumber(player:GetAttribute(PlayerAttr.AbilityReadyAt)) or 0
end

---------------------------------------------------------------- рывок патруля

-- Shift: SprintSeconds бежит со скоростью SprintSpeed (скорость считает RoleService.refreshMovement),
-- перезарядка SprintCooldown — после конца рывка. Присевший сначала встаёт (сам).
handlers.Dash = function(player: Player, info: { [string]: any })
	if player:GetAttribute(PlayerAttr.Crouch) == true then
		return
	end
	local endsAt = now() + info.SprintSeconds
	player:SetAttribute(PlayerAttr.AbilityUntil, endsAt)
	player:SetAttribute(PlayerAttr.AbilityReadyAt, endsAt + info.SprintCooldown)
	RoleService.refreshMovement(player)
	task.delay(info.SprintSeconds + 0.05, function()
		if player.Parent then
			RoleService.refreshMovement(player)
		end
	end)
end
handlers.SprintPlus = handlers.Dash

---------------------------------------------------------------- кого чуют датчики и собаки

local ASLEEP: { [string]: boolean } = { -- вор уже не опасен: арестован, сдался, «убит»
	[GameState.ThiefAnim.Arrest] = true,
	[GameState.ThiefAnim.Surrender] = true,
	[GameState.ThiefAnim.Knockout] = true,
}

type Seen = { model: Model, position: Vector3 }

-- Воры, которые сейчас в музее и на ногах (обычные воры, грабители, Фальшивый охранник).
-- Шахтёра под полом ещё нет в мире — его не чуют.
local function livingThieves(): { Seen }
	local list = {}
	local folder = Workspace:FindFirstChild(MapSchema.Thieves)
	if not folder then
		return list
	end
	for _, model in folder:GetChildren() do
		if model:IsA("Model") and model:GetAttribute(GameState.ThiefAttr.Surrendered) ~= true then
			local state = model:GetAttribute(GameState.NpcAttr.AnimState)
			local root = model:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") and not (typeof(state) == "string" and ASLEEP[state]) then
				table.insert(list, { model = model, position = root.Position })
			end
		end
	end
	return list
end

---------------------------------------------------------------- датчик движения техника

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Луч по твёрдым деталям карты: без людей, воров, туристов, собак и датчиков.
local function mapRayParams(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local ignore: { Instance } = { sensorsFolder }
	for _, name in { MapSchema.Thieves, MapSchema.Tourists, MapSchema.Dogs } do
		local found = Workspace:FindFirstChild(name)
		if found then
			table.insert(ignore, found)
		end
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	return params
end

-- Круг на полу из светящихся чёрточек: докуда видит датчик.
local function addRing(model: Model, center: CFrame, radius: number)
	local settings = Classes.Sensor
	local ring = Instance.new("Model")
	ring.Name = "Range"
	local count = settings.RingSegments
	local length = 2 * math.pi * radius / count * 0.55
	for index = 1, count do
		local angle = index / count * math.pi * 2
		local position = center * Vector3.new(math.cos(angle) * radius, 0.06, math.sin(angle) * radius)
		local tangent = center:VectorToWorldSpace(Vector3.new(-math.sin(angle), 0, math.cos(angle)))
		local dash = Instance.new("Part")
		dash.Name = "Dash" .. index
		dash.Anchored = true
		dash.CanCollide = false
		dash.CanQuery = false
		dash.CanTouch = false
		dash.CastShadow = false
		dash.Material = Enum.Material.Neon
		dash.Color = settings.RingColor
		dash.Transparency = settings.RingTransparency
		dash.Size = Vector3.new(0.18, 0.04, length)
		dash.CFrame = CFrame.lookAt(position, position + tangent)
		dash.Parent = ring
	end
	ring.Parent = model
end

local function removeSensors()
	for _, sensor in sensors do
		sensor.model:Destroy()
	end
	table.clear(sensors)
end

local function hasSensor(player: Player): boolean
	for _, sensor in sensors do
		if sensor.owner == player then
			return true
		end
	end
	return false
end

-- G: датчик встаёт на пол на PlaceReach перед ногами (если там стена — прямо под ногами).
-- Ставить можно днём и ночью, SensorsPerNight раз за ночь; утром датчики убираются.
handlers.Sensor = function(player: Player, info: { [string]: any })
	local charges = tonumber(player:GetAttribute(PlayerAttr.AbilityCharges)) or 0
	local root = rootOf(player)
	if charges <= 0 or not root then
		return
	end
	local params = mapRayParams()
	local flat = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	local look = if flat.Magnitude > 0.01 then flat.Unit else Vector3.new(0, 0, -1)
	local spot = root.Position
	if not Workspace:Raycast(root.Position, look * (info.PlaceReach + 0.8), params) then
		spot += look * info.PlaceReach
	end
	local hit = Workspace:Raycast(spot + Vector3.new(0, 1, 0), Vector3.new(0, -12, 0), params)
	if not hit or not hit.Instance:IsDescendantOf(map) or root.Position.Y - hit.Position.Y > 6 then
		return -- под ногами нет пола (прыжок, край балкона)
	end
	for _, other in sensors do
		if (other.position - hit.Position).Magnitude < info.PlaceMinGap then
			return
		end
	end
	local pivot = CFrame.lookAt(hit.Position, hit.Position + look)
	local built = ClassModels.sensor()
	WeaponModels.anchor(built, pivot)
	local model = built.model
	model.Name = "Sensor_" .. player.UserId
	model:SetAttribute(GameState.SensorAttr.Owner, player.UserId)
	model:SetAttribute(GameState.SensorAttr.PlacedAt, now())
	model:SetAttribute(GameState.SensorAttr.PingAt, 0)
	model:SetAttribute(GameState.SensorAttr.Radius, info.SensorRadius)
	addRing(model, pivot, info.SensorRadius)
	model.Parent = sensorsFolder
	table.insert(sensors, { model = model, owner = player, position = hit.Position, lastPing = 0 })
	player:SetAttribute(PlayerAttr.AbilityCharges, charges - 1)
	player:SetAttribute(PlayerAttr.AbilityReadyAt, now() + 1)
	Audio.playOnce(Config.Sounds.SensorPlace, built.root, Config.Sounds.SensorPlaceVolume, nil, Config.Sounds.SensorPlaceSpeed)
end

-- Вор ближе SensorRadius к датчику — PingAt: у всей охраны писк и стрелка (Abilities.client).
-- Пока вор рядом, писк повторяется раз в PingSeconds.
local function checkSensors(thieves: { Seen })
	local settings = Classes.Technician
	local t = now()
	for _, sensor in sensors do
		if t - sensor.lastPing >= settings.PingSeconds then
			for _, thief in thieves do
				if (thief.position - sensor.position).Magnitude <= settings.SensorRadius then
					sensor.lastPing = t
					sensor.model:SetAttribute(GameState.SensorAttr.PingAt, t)
					break
				end
			end
		end
	end
end

---------------------------------------------------------------- собака кинолога

local DogAttr = GameState.DogAttr

local function removeDog(player: Player)
	local dog = dogs[player]
	if dog then
		dog.model:Destroy()
		dogs[player] = nil
	end
end

-- Собака есть у каждого кинолога (и в лобби): появляется, как только выбрал класс, исчезает, если сменил.
local function refreshDog(player: Player)
	local wants = GameState.roleOf(player) == GameState.Role.DogHandler
	if not wants then
		removeDog(player)
		return
	end
	if dogs[player] then
		return
	end
	local root = rootOf(player)
	local origin = if root then root.Position - Vector3.new(0, 3, 0) else Vector3.new(0, -50, 0)
	local pivot = CFrame.new(origin + Vector3.new(0, 0, 3))
	local built, pivots = ClassModels.dog()
	WeaponModels.anchor(built, pivot)
	local model = built.model
	model.Name = "Dog_" .. player.UserId
	local count = 0
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			count += 1
		end
	end
	model:SetAttribute(DogAttr.Owner, player.UserId)
	model:SetAttribute(DogAttr.SpawnPivot, pivot)
	model:SetAttribute(DogAttr.PartCount, count)
	model:SetAttribute(DogAttr.Alert, false)
	model:SetAttribute(DogAttr.BarkAt, 0)
	for name, position in pivots do
		model:SetAttribute("Bone_" .. name, position) -- точки вращения костей (у модели друга — свои)
	end
	local target = Instance.new("ObjectValue")
	target.Name = "Target"
	target.Parent = model
	model.Parent = dogsFolder
	dogs[player] = { model = model, target = target, lastBark = 0 }
end

-- Ближайший вор у хозяина ближе DogSenseRadius — собака смотрит на него и лает (раз в BarkCooldown).
-- Чует только на смене; хозяин может и лежать — собака всё равно лает.
local function checkDogs(thieves: { Seen })
	local settings = Classes.DogHandler
	local t = now()
	for player, dog in dogs do
		local root = rootOf(player)
		local best: Model? = nil
		local bestDistance = settings.DogSenseRadius
		if root and RoleService.isParticipant(player) then
			for _, thief in thieves do
				local distance = (thief.position - root.Position).Magnitude
				if distance <= bestDistance then
					best, bestDistance = thief.model, distance
				end
			end
		end
		if dog.target.Value ~= best then
			dog.target.Value = best
		end
		dog.model:SetAttribute(DogAttr.Alert, best ~= nil)
		if best and t - dog.lastBark >= settings.BarkCooldown then
			dog.lastBark = t
			dog.model:SetAttribute(DogAttr.BarkAt, t)
   local target = best:FindFirstChild("HumanoidRootPart")
   if root and target and target:IsA("BasePart") then
    local offset = root.CFrame:PointToObjectSpace(target.Position)
    local side = if math.abs(offset.X) > math.abs(offset.Z) then (if offset.X > 0 then "RIGHT" else "LEFT") else (if offset.Z > 0 then "BEHIND" else "AHEAD")
    Remotes.get(Remotes.Names.Banner):FireClient(player, "K-9  /  " .. side, "info")
   end
		end
	end
end

local function calmDogs()
	for _, dog in dogs do
		dog.target.Value = nil
		dog.model:SetAttribute(DogAttr.Alert, false)
	end
end

local function clearMarks()
	table.clear(markTokens)
	local folder = Workspace:FindFirstChild(MapSchema.Thieves)
	if not folder then
		return
	end
	for _, thief in folder:GetChildren() do
		local existing = thief:FindFirstChild("DetectiveMark")
		if existing then
			existing:Destroy()
		end
	end
end

local function placeDetectiveMark(thief: Model, duration: number, color: Color3)
	local existing = thief:FindFirstChild("DetectiveMark")
	if not (existing and existing:IsA("Highlight")) then
		local highlight = Instance.new("Highlight")
		highlight.Name = "DetectiveMark"
		highlight.Adornee = thief
		highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		highlight.FillColor = color
		highlight.FillTransparency = 0.45
		highlight.OutlineColor = Color3.new(1, 1, 1)
		highlight.OutlineTransparency = 0
		highlight.Parent = thief
	end
	local token = (markTokens[thief] or 0) + 1
	markTokens[thief] = token
	task.delay(duration, function()
		if markTokens[thief] == token then
			markTokens[thief] = nil
			local found = thief:FindFirstChild("DetectiveMark")
			if found then
				found:Destroy()
			end
		end
	end)
end

-- G (Detective): вор, на которого смотришь в пределах MarkRange (40 стадов), отмечается Highlight на 5 сек для всей команды.
handlers.Mark = function(player: Player, info: { [string]: any }, arg: any?)
	if GameState.phase() ~= Phase.Night then
		return
	end
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	local root = rootOf(player)
	local originPart = if head and head:IsA("BasePart") then head else root
	if not originPart then
		return
	end
	local dir = if typeof(arg) == "Vector3" and arg.Magnitude > 0.01 and arg.Magnitude < 100 then arg.Unit else originPart.CFrame.LookVector
	local origin = originPart.Position
	local params = mapRayParams()
	local bestThief: Model? = nil
	local bestDot = info.MinAimDot
	for _, thief in livingThieves() do
		local targetHead = thief.model:FindFirstChild("Head")
		local aimPos = if targetHead and targetHead:IsA("BasePart") then targetHead.Position else thief.position
		local offset = aimPos - origin
		local dist = offset.Magnitude
		if dist > 0.1 and dist <= info.MarkRange then
			local dot = dir:Dot(offset.Unit)
			if dot >= bestDot then
				local hit = Workspace:Raycast(origin, offset, params)
				if hit == nil then
					bestDot = dot
					bestThief = thief.model
				end
			end
		end
	end
	if not bestThief then
		return
	end
	player:SetAttribute(PlayerAttr.AbilityReadyAt, now() + info.Cooldown)
	bestThief:SetAttribute("MarkedBy", player.UserId)
 bestThief:SetAttribute("MarkedUntil", now() + info.MarkSeconds)
 placeDetectiveMark(bestThief, info.MarkSeconds, info.Color)
	Audio.playOnce(Config.Sounds.DetectiveMark, originPart, Config.Sounds.DetectiveMarkVolume)
end

local function clearSafeCast(player: Player)
	safeCasts[player] = nil
	if player.Parent then
		if GameState.roleOf(player) == GameState.Role.Keeper then
			player:SetAttribute(PlayerAttr.AbilityUntil, 0)
		end
		if player:GetAttribute(PlayerAttr.Action) == "Repair" then
			player:SetAttribute(PlayerAttr.Action, "")
			player:SetAttribute(PlayerAttr.ActionUntil, 0)
		end
	end
end

local function clearAllSafeCasts()
	local list = {}
	for player in safeCasts do
		table.insert(list, player)
	end
	for _, player in list do
		clearSafeCast(player)
	end
end

-- G (Keeper): подойти к экспонату (кроме Моны Лизы) и прятать CastSeconds (2 сек) — SafeSeconds (30 сек) в сейфе.
handlers.Safe = function(player: Player, info: { [string]: any })
	if safeCasts[player] then
		return
	end
	local root = rootOf(player)
	if not root then
		return
	end
	local exhibit = ExhibitService.findNear(root.Position, info.Range)
	if not exhibit then
		return
	end
	local endsAt = now() + info.CastSeconds
	safeCasts[player] = { exhibit = exhibit, endsAt = endsAt, info = info }
	player:SetAttribute(PlayerAttr.AbilityUntil, endsAt)
	player:SetAttribute(PlayerAttr.Action, "Repair")
	player:SetAttribute(PlayerAttr.ActionUntil, endsAt)
end

local function updateSafeCasts()
	local t = now()
	local completed: { { player: Player, cast: SafeCast } } = {}
	local cancelled: { Player } = {}
	for player, cast in safeCasts do
		local root = rootOf(player)
		local dist = if root then math.min((root.Position - cast.exhibit.home.Position).Magnitude, (root.Position - cast.exhibit.stand).Magnitude) else math.huge
		if
			not player.Parent
			or not onShiftPhase()
			or not RoleService.canAct(player)
			or not ExhibitService.canSafe(cast.exhibit)
			or dist > cast.info.Range + 3
		then
			table.insert(cancelled, player)
		elseif t >= cast.endsAt then
			table.insert(completed, { player = player, cast = cast })
		end
	end
	for _, player in cancelled do
		clearSafeCast(player)
	end
	for _, entry in completed do
		clearSafeCast(entry.player)
		if ExhibitService.putInSafe(entry.cast.exhibit, entry.cast.info.SafeSeconds) then
			entry.player:SetAttribute(PlayerAttr.AbilityReadyAt, now() + entry.cast.info.Cooldown)
		end
	end
end

local function onUseAbility(player: Player, name: any, arg: any?)
	if typeof(name) ~= "string" then
		return
	end
	local info = GameState.classInfo(GameState.roleOf(player))
	if not info or info.Ability ~= name then
		return -- умение не этого класса
	end
	local handler = handlers[name]
	if not handler or not onShiftPhase() or not RoleService.canAct(player) then
		return
	end
	if readyAt(player) > now() + Classes.AbilitySlack then
		return -- ещё перезаряжается
	end
	handler(player, info, arg)
end

-- Умение сброшено: готово, ничего не действует.
local function resetPlayer(player: Player)
	player:SetAttribute(PlayerAttr.AbilityReadyAt, 0)
	player:SetAttribute(PlayerAttr.AbilityUntil, 0)
	player:SetAttribute(PlayerAttr.AbilityCharges, 0)
end

---------------------------------------------------------------- фазы

-- Утро нового дня (и первый день забега): у техников снова есть датчики.
function AbilityService.beginDay()
	clearAllSafeCasts()
	clearMarks()
	ExhibitService.clearSafes()
	removeSensors()
	for _, player in Players:GetPlayers() do
		resetPlayer(player)
		if GameState.roleOf(player) == GameState.Role.Technician then
			player:SetAttribute(PlayerAttr.AbilityCharges, Classes.Technician.SensorsPerNight)
		end
	end
end

local CameraService = require(Server:WaitForChild("CameraService"))
local HealthService = require(Server:WaitForChild("HealthService"))
local ready: { [Player]: number } = {}
function AbilityService.beginNight()
 table.clear(ready)
 ExhibitService.armDecoy(false)
 for _, p in RoleService.participants() do
  if GameState.roleOf(p) == "Scientist" then ExhibitService.armDecoy(true) end
 end
end

local function passives(thieves: { Seen })
 local team = RoleService.participants()
 local t = now()
 for _, p in team do
  if t < (ready[p] or 0) or not RoleService.canAct(p) then continue end
  local role = GameState.roleOf(p)
  local root = rootOf(p)
  local message = ""
  if role == "Engineer" and CameraService.autoRepair(p) then
   ready[p] = math.huge
   message = "CAMERA RESTORED"
  elseif role == "Medic" and #team == 1 and HealthService.health(p) <= HealthService.maxHealth(p) / 2 then
   local amount = HealthService.heal(p, 30)
   if amount > 0 then
    HealthService.healEffect(p, amount)
    ready[p] = math.huge
    message = "FIRST AID  +" .. amount
   end
  elseif root and (role == "Phantom" or role == "Timekeeper") then
   for _, target in thieves do
    local d = (target.position - root.Position).Magnitude
    if role == "Phantom" and d <= 28 then
     p:SetAttribute("VeilUntil", t + 8)
     ready[p] = t + Classes.Phantom.Cooldown
     p:SetAttribute(PlayerAttr.AbilityReadyAt, ready[p])
     message = "VEIL  /  8s"
     break
    elseif role == "Timekeeper" and d <= 20 then
     local old = tonumber(target.model:GetAttribute("SlowedUntil")) or 0
     target.model:SetAttribute("SlowedUntil", math.max(old, t + 4))
     ready[p] = t + Classes.Timekeeper.Cooldown
     p:SetAttribute(PlayerAttr.AbilityReadyAt, ready[p])
     message = "TIME FIELD  /  4s"
    end
   end
  end
  if message ~= "" then Remotes.get(Remotes.Names.Banner):FireClient(p, message, "info") end
 end
end

-- Ночь кончилась: датчики и сейфы убираются, метки снимаются, собаки успокаиваются.
function AbilityService.endNight()
 ExhibitService.armDecoy(false)
 for _, p in Players:GetPlayers() do p:SetAttribute("VeilUntil", nil) end
	clearAllSafeCasts()
	clearMarks()
	ExhibitService.clearSafes()
	removeSensors()
	calmDogs()
	for _, player in Players:GetPlayers() do
		resetPlayer(player)
		RoleService.refreshMovement(player)
	end
end

-- Конец забега: всё убрать.
function AbilityService.resetRun()
	AbilityService.endNight()
end

local function folder(name: string): Folder
	local existing = Workspace:FindFirstChild(name)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = name
	created.Parent = Workspace
	return created
end

function AbilityService.init(builtMap: Instance)
	map = builtMap
	sensorsFolder = folder(MapSchema.Sensors)
	dogsFolder = folder(MapSchema.Dogs)
	Remotes.get(Remotes.Names.UseAbility).OnServerEvent:Connect(onUseAbility)

	-- Датчики и собаки проверяют воров раз в CheckSeconds, только ночью
	local accumulator = 0
	local calm = true
	RunService.Heartbeat:Connect(function(dt)
		if next(safeCasts) ~= nil then
			updateSafeCasts()
		end
		accumulator += dt
		if accumulator < Classes.CheckSeconds then
			return
		end
		accumulator = 0
		if GameState.phase() ~= Phase.Night then
			if not calm then
				calm = true
				calmDogs()
			end
			return
		end
		calm = false
		local thieves = livingThieves()
		passives(thieves)
  checkSensors(thieves)
		checkDogs(thieves)
	end)

	local function onPlayerAdded(player: Player)
		resetPlayer(player)
		connections[player] = {
			-- Выбрал Dog Handler — собака появляется, сменил класс — исчезает
			player:GetAttributeChangedSignal(PlayerAttr.Role):Connect(function()
				refreshDog(player)
				if
					onShiftPhase()
					and RoleService.isParticipant(player)
					and GameState.roleOf(player) == GameState.Role.Technician
					and not hasSensor(player)
					and (tonumber(player:GetAttribute(PlayerAttr.AbilityCharges)) or 0) <= 0
				then
					player:SetAttribute(PlayerAttr.AbilityCharges, Classes.Technician.SensorsPerNight)
				end
			end),
		}
		refreshDog(player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player)
		clearSafeCast(player)
		removeDog(player)
		local list = connections[player]
		if list then
			for _, connection in list do
				connection:Disconnect()
			end
			connections[player] = nil
		end
	end)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
end

return AbilityService
