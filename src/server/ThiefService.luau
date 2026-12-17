-- Воры (блок 3). У каждого вора есть вид (Config.ThiefTypes, внешний вид — ThiefKinds) и приказ от волны
-- (Options, WaveService): через какую дверь войти, что сделать до кражи, ждать ли во входном холле.
-- Обычный путь: дверь без охраны -> (задание) -> (ждёт) -> экспонат подальше от охраны -> кража 3 сек ->
-- бегом с экспонатом над головой к ближайшей двери. Замечает охранника — прячется за укрытием (блок R3),
-- потом идёт к цели другим путём; фонарик в лицо пугает; Карманник бросает дым, Тень исчезает в темноте.
-- Пока один вор несёт (или снимает) Мону Лизу, остальные загораживают путь охране.
-- Всё поведение считает сервер; руки и ноги двигают клиенты (NpcAnimator) по атрибуту AnimState.

local Debris = game:GetService("Debris")
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local Difficulty = require(Shared:WaitForChild("Difficulty"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Server = script.Parent
local ModelLibrary = require(Server:WaitForChild("ModelLibrary"))
local ExhibitService = require(Server:WaitForChild("ExhibitService"))
local CameraService = require(Server:WaitForChild("CameraService"))
local ScoreService = require(Server:WaitForChild("ScoreService"))
local RoleService = require(Server:WaitForChild("RoleService"))
local Audio = require(Server:WaitForChild("Audio"))
local HeistFx = require(Server:WaitForChild("HeistFx"))
local ThiefKinds = require(Server:WaitForChild("ThiefKinds"))
local BlackoutService = require(Server:WaitForChild("BlackoutService"))
local WingService = require(Server:WaitForChild("WingService"))
local GateService = require(Server:WaitForChild("GateService"))

local ThiefConfig = Config.Thief
local Smart = Config.Smart
local Anim = GameState.ThiefAnim

local ThiefService = {}

-- Вор вынес картину из музея. GameLoop заканчивает ночь.
ThiefService.Escaped = Instance.new("BindableEvent")
-- Появился новый вор (model). CatchService вешает на него кнопку ареста.
ThiefService.Spawned = Instance.new("BindableEvent")

-- Приказ вору от волны (WaveService и планы Tactics). Всё необязательно.
export type Options = {
	kind: string?, -- вид вора (Config.ThiefTypes), по умолчанию Pickpocket
	entrance: BasePart?, -- через какую дверь войти (nil — сам выберет дверь без охраны)
	target: string?, -- "Main" — Мона Лиза, "Cheap" — дешёвый экспонат подальше от неё, nil — сам по охране
	task: string?, -- задание до кражи: "Lure" — пнуть витрину вдали от охраны, "Smash" — разбить её (Громила),
	-- "Camera" — сломать камеру
	hold: (() -> boolean)?, -- ждать во входном холле, пока не вернёт true
	holdTimeout: number?, -- но не дольше стольки секунд
	silent: boolean?, -- шагов не слышно
	loud: boolean?, -- бежит и громко топает (приманка)
	noFlee: boolean?, -- не убегает от охраны
	cameras: { BasePart }?, -- задание "Camera": какие камеры сломать (план «Ослепление»)
	disguise: Player?, -- Фальшивый охранник: копия этого игрока
	golden: boolean?, -- Золотой вор (этап 7, M2): быстрее на 35%, ×3 денег, +1 💎
	plan: string?, -- какой план (для отладки)
}

-- Шахтёр и Стекольщик приходят не через дверь: у них своя часть пути (подкоп, крыша, верёвка).
type Special = {
	started: number, -- когда началась текущая часть (вылезает, режет, ждёт, спускается, лезет вверх)
	floorY: number, -- высота корня, когда вор стоит на полу
	floor: number, -- высота самого пола
	-- Шахтёр
	digUntil: number, -- когда вылезет
	digPoint: Vector3, -- где вылезет (точка на полу)
	hole: HeistFx.Hole?,
	-- Стекольщик
	cut: HeistFx.Cut?,
	holeCenter: Vector3, -- центр дыры на стекле
	landPoint: Vector3, -- где он на полу под дырой (туда же бежит с добычей)
	roofY: number, -- высота корня на крыше
}

-- Укрытие (блок R3): точка на полу за перегородкой, колонной, высоким предметом или в тёмном углу комнаты.
type Cover = { position: Vector3, hall: string, corner: boolean }

type Thief = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	path: Path,
	kind: string,
	info: any, -- Config.ThiefTypes[kind]
	options: Options,
	state: string, -- Approach | GoTask | Task | Hold | Steal | Escape | Flee | Block | Arrested | Escaped
	-- Шахтёр: Dig (под полом, его не видно) -> Emerge; Стекольщик: Roof -> RoofWait -> Descend ... Ascend
	waypoints: { PathWaypoint },
	waypointIndex: number,
	pathTarget: Vector3?,
	pathTime: number,
	computing: boolean,
	escapeAt: number,
	stealStarted: number,
	target: ExhibitService.Exhibit?, -- какой экспонат крадёт
	fleeUntil: number,
	fleeTarget: Vector3,
	-- задание до кражи
	task: string?,
	taskDone: boolean,
	taskStarted: number,
	taskCase: HeistFx.Case?, -- витрина, которую пинает
	cameraQueue: { BasePart }, -- камеры, которые надо сломать
	autoCamera: boolean, -- взломщик без приказа: сам находит ближайшую работающую камеру (одну)
	-- ожидание во входном холле
	holdPoint: Vector3,
	holdStarted: number,
	holdDone: boolean,
	holdArrived: boolean,
	-- удар Громилы
	punchStarted: number, -- 0 — не бьёт
	punchTarget: Player?,
	punchHit: boolean,
	nextPunch: number,
	special: Special?, -- подкоп или крыша
	stunUntil: number, -- шокер (блок 4): лежит до этого времени
	downUntil: number, -- подкат (блок R): лежит до этого времени
	immuneUntil: number, -- вскочил после подката: до этого времени увёртывается от нового
	-- блок R3: прячется, пугается, свой побег
	cover: Cover?, -- укрытие, к которому бежит или за которым прячется
	hideUntil: number,
	panicUntil: number, -- в панике бежит быстрее
	via: Vector3?, -- после пряток идёт к цели через эту точку («другим путём»)
	viaUntil: number,
	startleUntil: number,
	litTime: number, -- сколько секунд подряд в луче фонарика
	scareReadyAt: number,
	smokeUsed: boolean,
	vanishReadyAt: number,
	jamReadyAt: number, -- босс Mastermind: когда снова выключит камеру (S11)
	standing: boolean,
	footsteps: Sound?,
	connections: { RBXScriptConnection },
}

local thieves: { [Model]: Thief } = {}
local covers: { Cover } = {}
local folder: Folder
local active = false
local updateConnection: RBXScriptConnection? = nil
local random = Random.new()
local currentNight = 1
local speedMultiplier = 1

local bannerRemote = Remotes.get(Remotes.Names.Banner)

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function flatDistance(a: Vector3, b: Vector3): number
	return flat(a - b).Magnitude
end

local function kindInfo(kind: string): any
	return (Config.ThiefTypes :: any)[kind] or Config.ThiefTypes.Pickpocket
end

---------------------------------------------------------------- охранники рядом

-- Где сейчас охранники (живые участники смены).
function ThiefService.guardPositions(): { Vector3 }
	local list = {}
	for _, player in RoleService.participants() do
  if (tonumber(player:GetAttribute("VeilUntil")) or 0) > now() then continue end
  local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		-- Лежащий без сил охранник воров не пугает и не сторожит (блок 4)
		if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 and not RoleService.isDowned(player) then
			table.insert(list, root.Position)
		end
	end
	return list
end

local function nearestGuard(position: Vector3): (Vector3?, number)
	local bestPosition, bestDistance = nil, math.huge
	for _, guard in ThiefService.guardPositions() do
		local distance = flatDistance(guard, position)
		if distance < bestDistance then
			bestPosition, bestDistance = guard, distance
		end
	end
	return bestPosition, bestDistance
end

---------------------------------------------------------------- двери

-- Входы музея сейчас (этап 5, блок B): у закрытого крыла — дверь центра, у купленного — наружная дверь крыла.
local function openEntrances(): { BasePart }
	return WingService.entrances()
end

function ThiefService.entrances(): { BasePart }
	return openEntrances()
end

-- Куда бежать с добычей (блок R2): ближайший выход, путь к которому не закрыт решёткой оператора.
-- Все закрыты — ближайший выход и false (вор ждёт у решётки или сдаётся).
local function escapeExit(position: Vector3): (Vector3?, boolean)
	local zone = GateService.zoneOf(position)
	local best, bestDistance = nil, math.huge
	local blocked, blockedDistance = nil, math.huge
	for _, entrance in openEntrances() do
		local distance = flatDistance(entrance.Position, position)
		if GateService.routeBlocked(position, entrance, zone) then
			if distance < blockedDistance then
				blocked, blockedDistance = entrance.Position, distance
			end
		elseif distance < bestDistance then
			best, bestDistance = entrance.Position, distance
		end
	end
	if best then
		return best, true
	end
	return blocked, false
end

-- Дверь для вора (воры следят за охраной): у которой нет охранника ближе EntranceGuardRadius.
-- Таких несколько — любая из них; все под охраной — та, где охрана дальше всего. exclude — уже занятые двери волны.
function ThiefService.pickEntrance(exclude: { BasePart }?): BasePart?
	local open = openEntrances()
	local pool = {}
	for _, entrance in open do
		if not (exclude and table.find(exclude, entrance)) then
			table.insert(pool, entrance)
		end
	end
	if #pool == 0 then
		pool = open -- все двери уже заняты волной — можно и вдвоём через одну
	end
	if #pool == 0 then
		return nil
	end
	local guards = ThiefService.guardPositions()
	local free, best, bestDistance = {}, nil, -1
	for _, entrance in pool do
		local distance = math.huge
		for _, guard in guards do
			distance = math.min(distance, flatDistance(guard, entrance.Position))
		end
		if distance >= Smart.EntranceGuardRadius then
			table.insert(free, entrance)
		end
		if distance > bestDistance then
			best, bestDistance = entrance, distance
		end
	end
	if #free > 0 then
		return free[random:NextInteger(1, #free)]
	end
	return best
end

-- Место ожидания во входном холле: чуть за дверью, немного вбок.
local function holdPointFor(entrance: BasePart): Vector3
	local cframe = entrance.CFrame
	-- У двери центра свои числа: ждут в тамбуре, а не в самом центре (атрибуты точки входа)
	local inside = tonumber(entrance:GetAttribute(GameState.EntranceAttr.HoldInside)) or Smart.HoldInside
	local spread = tonumber(entrance:GetAttribute(GameState.EntranceAttr.HoldSpread)) or Smart.HoldSpread
	local point = cframe.Position + flat(cframe.LookVector).Unit * inside
		+ flat(cframe.RightVector).Unit * random:NextNumber(-spread, spread)
	return Vector3.new(point.X, entrance.Position.Y, point.Z)
end

---------------------------------------------------------------- анимации и шаги

-- Сами движения рук и ног делает каждый клиент (NpcAnimator.client.luau).
-- Сервер только сообщает, что вор сейчас делает.
local function animFor(thief: Thief): string
	local state = thief.state
	if state == "Arrested" then
		return Anim.Arrest
	elseif state == "Stunned" then
		return Anim.Stunned
	elseif state == "Tackled" then
		return Anim.Tackled
	elseif state == "Cornered" then
		return Anim.Surrender
	elseif state == "Hide" then
		return Anim.Hide
	elseif state == "Startled" then
		return Anim.Startled
	elseif state == "ToCover" then
		return thief.info.RunAnim or Anim.Run
	elseif state == "Emerge" or state == "Ascend" then
		return Anim.Climb
	elseif state == "Roof" then
		return Anim.Cut
	elseif state == "RoofWait" then
		return Anim.Hold
	elseif state == "Descend" then
		return Anim.Rappel
	elseif thief.punchStarted > 0 then
		return Anim.Punch
	elseif state == "Steal" then
		return Anim.Steal
	elseif state == "Escape" or state == "Escaped" then
		return Anim.Carry
	elseif state == "Flee" or state == "Block" then
		return thief.info.RunAnim or Anim.Run
	elseif state == "Task" then
		if thief.task == "Lure" then
			return Anim.Kick
		elseif thief.task == "Smash" then
			return Anim.Smash
		elseif thief.task == "Fuse" then
			return Anim.Work
		end
		return Anim.Steal
	elseif state == "Hold" and thief.holdArrived then
		return Anim.Hold
	elseif thief.standing and (state == "Approach" or state == "Block") and not thief.options.disguise then
		return Anim.Idle
	end
	-- Идёт: приманка бежит, у Громилы и Тени своя походка, остальные крадутся
	if thief.options.loud then
		return Anim.Run
	end
	return thief.info.WalkAnim or Anim.Sneak
end

local function syncAnim(thief: Thief)
	local anim = animFor(thief)
	if thief.model:GetAttribute(GameState.NpcAttr.AnimState) ~= anim then
		thief.model:SetAttribute(GameState.NpcAttr.AnimStateAt, now())
		thief.model:SetAttribute(GameState.NpcAttr.AnimState, anim)
	end
end

local function setupFootsteps(thief: Thief)
	if thief.options.silent or thief.info.Silent then
		return -- Тень и тихие воры планов ходят без звука
	end
	local sounds = Config.Sounds
	local loud = thief.options.loud == true
	local volume = sounds.StepVolume * (if loud then ThiefConfig.LoudStepMultiplier else 1)
	local footsteps = Audio.create(sounds.ThiefStep, thief.root, volume, true)
	if not footsteps then
		return
	end
	footsteps.RollOffMaxDistance = sounds.StepRollOff * (if loud then ThiefConfig.LoudStepMultiplier else 1)
	thief.footsteps = footsteps
	table.insert(
		thief.connections,
		thief.humanoid.Running:Connect(function(speed)
			local moving = speed > 0.5
			if moving and not footsteps.IsPlaying then
				footsteps:Play()
			elseif not moving and footsteps.IsPlaying then
				footsteps:Stop()
			end
		end)
	)
end

---------------------------------------------------------------- движение по пути

local function computePath(thief: Thief, target: Vector3)
	thief.computing = true
	task.spawn(function()
		local ok = pcall(function()
			thief.path:ComputeAsync(thief.root.Position, target)
		end)
		thief.computing = false
		if not thieves[thief.model] then
			return
		end
		if ok and thief.path.Status == Enum.PathStatus.Success then
			thief.waypoints = thief.path:GetWaypoints()
			thief.waypointIndex = 2 -- первая точка — там, где вор уже стоит
		else
			thief.waypoints = {}
			thief.waypointIndex = 1
		end
		thief.pathTarget = target
		thief.pathTime = now()
	end)
end

local function moveTowards(thief: Thief, target: Vector3, speed: number)
	thief.standing = false
	thief.humanoid.WalkSpeed = speed
	local needPath = thief.pathTarget == nil
		or (thief.pathTarget :: Vector3 - target).Magnitude > ThiefConfig.PathRecomputeDistance
		or now() - thief.pathTime > ThiefConfig.PathRecomputeSeconds
	if needPath and not thief.computing then
		computePath(thief, target)
	end

	local waypoint = thief.waypoints[thief.waypointIndex]
	if waypoint and flatDistance(waypoint.Position, thief.root.Position) < ThiefConfig.WaypointReachDistance then
		thief.waypointIndex += 1
		waypoint = thief.waypoints[thief.waypointIndex]
	end
	thief.humanoid:MoveTo(if waypoint then waypoint.Position else target)
end

local function stand(thief: Thief)
	thief.standing = true
	thief.humanoid:MoveTo(thief.root.Position)
end

local function face(thief: Thief, point: Vector3)
	local position = thief.root.Position
	if flatDistance(position, point) > 0.1 then
		thief.root.CFrame = CFrame.lookAt(position, Vector3.new(point.X, position.Y, point.Z))
	end
end

---------------------------------------------------------------- поведение

local function speedFor(thief: Thief, base: number): number
	local speed = base * speedMultiplier * (thief.info.SpeedMul or 1)
	if thief.state == "Escape" and thief.info.EscapeSpeedMul then
		speed *= thief.info.EscapeSpeedMul
	end
	if thief.options.golden then
		speed *= Config.Events.List.GoldenThief.SpeedMultiplier
	end
	if GameState.get(GameState.Attr.NightTwist) == "DoubleBounty" then
		speed *= Config.NightTwists.List.DoubleBounty.SpeedMul
	end
	local slowedUntil = thief.model:GetAttribute("SlowedUntil")
	if typeof(slowedUntil) == "number" and slowedUntil > now() then
		local slowMult = tonumber(thief.model:GetAttribute("SlowMultiplier")) or ThiefConfig.SlowMultiplier
		return speed * slowMult
	end
	return speed
end

-- Скорость, пока вор идёт к цели: крадётся, приманка бежит, Фальшивый охранник идёт спокойно.
local function walkSpeed(thief: Thief): number
	if thief.info.WalkSpeed then
		return speedFor(thief, thief.info.WalkSpeed)
	end
	return speedFor(thief, if thief.options.loud then ThiefConfig.RunSpeed else ThiefConfig.SneakSpeed)
end

-- Фальшивого охранника кто-то из охраны видит: ближе WatchRadius и между ними нет стены.
local function watched(thief: Thief): boolean
	local head = thief.model:FindFirstChild("Head")
	local from = if head and head:IsA("BasePart") then head.Position else thief.root.Position
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local ignore: { Instance } = { folder }
	local eyes = {}
	for _, player in RoleService.participants() do
  if (tonumber(player:GetAttribute("VeilUntil")) or 0) > now() then continue end
  local character = player.Character
		if character then
			table.insert(ignore, character)
			local guardHead = character:FindFirstChild("Head")
			if guardHead and guardHead:IsA("BasePart") and not RoleService.isDowned(player)
				and (guardHead.Position - from).Magnitude <= thief.info.WatchRadius
			then
				table.insert(eyes, guardHead.Position)
			end
		end
	end
	params.FilterDescendantsInstances = ignore
	for _, eye in eyes do
		if not Workspace:Raycast(eye, from - eye, params) then
			return true
		end
	end
	return false
end

-- «!» над головой: вор заметил охранника. Сквозь стены не видно.
local function showSpotted(thief: Thief)
	local head = thief.model:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) then
		return
	end
	local old = head:FindFirstChild("SpottedAlert")
	if old then
		old:Destroy()
	end
	local spotted = Config.Effects.Spotted
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "SpottedAlert"
	billboard.Size = UDim2.fromScale(spotted.Size, spotted.Size)
	billboard.StudsOffset = Vector3.new(0, spotted.Height, 0)
	billboard.MaxDistance = spotted.MaxDistance
	billboard.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = "!"
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = spotted.Color
	label.TextStrokeTransparency = 0
	label.Parent = billboard
	billboard.Parent = head
	Debris:AddItem(billboard, spotted.Seconds)
end

local function startEscape(thief: Thief, exhibit: ExhibitService.Exhibit)
	thief.state = "Escape"
	if thief.options.disguise then
		-- С экспонатом в руках он уже не охранник: кнопка становится обычным арестом (CatchService)
		thief.model:SetAttribute(GameState.ThiefAttr.Disguise, nil)
	end
	syncAnim(thief)
	bannerRemote:FireAllClients(("THE %s IS STOLEN!"):format(string.upper(exhibit.title)), "danger")
	Audio.alarmBeep()
end

-- Что делать дальше, когда вор свободен: задание, ожидание в холле или кража.
local function nextState(thief: Thief): string
	if thief.task and not thief.taskDone then
		return "GoTask"
	elseif thief.options.hold and not thief.holdDone then
		return "Hold"
	end
	return "Approach"
end

local function finishTask(thief: Thief)
	thief.taskDone = true
	thief.state = nextState(thief)
end

-- Где вору делать задание. nil — делать нечего (витрин нет, камеры уже сломаны), задание закончено.
local function taskPoint(thief: Thief): Vector3?
	if thief.task == "Lure" or thief.task == "Smash" then
		local case = thief.taskCase
		if not case or case.cracked or case.broken then
			case = HeistFx.pickCase(ThiefService.guardPositions())
			thief.taskCase = case
		end
		return if case then case.stand else nil
	elseif thief.task == "Camera" then
		while #thief.cameraQueue > 0 and not CameraService.isWorking(thief.cameraQueue[1]) do
			table.remove(thief.cameraQueue, 1)
		end
		local camera = thief.cameraQueue[1]
		if not camera and thief.autoCamera then
			-- Взломщик без приказа: ближайшая работающая камера
			camera = CameraService.nearestWorking(thief.root.Position)
			if camera then
				table.insert(thief.cameraQueue, camera)
			end
		end
		return if camera then CameraService.standPoint(camera) else nil
	elseif thief.task == "Fuse" then
		-- Светорез: к щитку POWER, если свет ещё есть
		return if BlackoutService.isOut() then nil else BlackoutService.standPoint()
	end
	return nil
end

local function taskSeconds(thief: Thief): number
	if thief.task == "Lure" then
		return Smart.LureSeconds
	elseif thief.task == "Smash" then
		return thief.info.SmashSeconds or Smart.LureSeconds
	elseif thief.task == "Fuse" then
		return thief.info.WorkSeconds or 4
	end
	return thief.info.BreakSeconds or 2
end

-- Задание сделано: витрина в трещинах (или разбита) с тревогой, или сломанная камера.
local function completeTask(thief: Thief)
	if thief.task == "Lure" or thief.task == "Smash" then
		local case = thief.taskCase
		if case and thief.task == "Smash" then
			HeistFx.smashCase(case)
		elseif case then
			HeistFx.caseAlarm(case)
		end
		finishTask(thief)
	elseif thief.task == "Camera" then
		local camera = table.remove(thief.cameraQueue, 1)
		if camera then
			CameraService.breakCamera(camera)
		end
		thief.autoCamera = false -- сам ломает только одну камеру
		if #thief.cameraQueue == 0 then
			finishTask(thief)
		else
			thief.state = "GoTask"
		end
	elseif thief.task == "Fuse" then
		BlackoutService.cut() -- свет и камеры гаснут во всём музее
		finishTask(thief)
	end
end

---------------------------------------------------------------- удар Громилы

-- Охранник стоит перед вором (ближе range и в конусе PunchCone) и ещё на ногах.
local function inFront(thief: Thief, player: Player, range: number): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and humanoid and humanoid.Health > 0) or RoleService.isKnocked(player)
		or RoleService.isDowned(player)
	then
		return false
	end
	local offset = flat(root.Position - thief.root.Position)
	if offset.Magnitude > range then
		return false
	end
	if offset.Magnitude < 0.5 then
		return true
	end
	return flat(thief.root.CFrame.LookVector).Unit:Dot(offset.Unit) >= thief.info.PunchCone
end

-- Кого бить: ближайший охранник спереди.
local function guardToPunch(thief: Thief): Player?
	local best, bestDistance = nil, math.huge
	for _, player in RoleService.participants() do
  if (tonumber(player:GetAttribute("VeilUntil")) or 0) > now() then continue end
  local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") and inFront(thief, player, thief.info.PunchRange) then
			local distance = flatDistance(root.Position, thief.root.Position)
			if distance < bestDistance then
				best, bestDistance = player, distance
			end
		end
	end
	return best
end

local function knockDown(thief: Thief, player: Player)
	local seconds = thief.info.KnockSeconds
	if not RoleService.knockDown(player, seconds) then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	local sounds = Config.Sounds
	Audio.playOnce(sounds.Punch, root, sounds.PunchVolume, nil, sounds.PunchSpeed)
	Audio.playOnce(sounds.GuardFall, root, sounds.GuardFallVolume)
	task.delay(math.max(0, seconds - Config.Knockdown.RiseSeconds), function()
		if root.Parent then
			Audio.playOnce(sounds.GuardGetUp, root, sounds.GuardGetUpVolume)
		end
	end)
end

-- Громила бьёт охранника, который подошёл спереди: замах, удар, охранник падает на KnockSeconds.
-- Пока бьёт, стоит на месте (кража и задание ждут). Возвращает true, если сейчас занят ударом.
local function updatePunch(thief: Thief): boolean
	local info = thief.info
	if not info.PunchRange or thief.state == "Arrested" or thief.state == "Escaped" then
		return false
	end
	local time = now()
	if thief.punchStarted > 0 then
		local elapsed = time - thief.punchStarted
		if not thief.punchHit and elapsed >= info.PunchWindup then
			thief.punchHit = true
			local player = thief.punchTarget
			-- Охранник мог отскочить, пока Громила замахивался
			if player and inFront(thief, player, info.PunchRange + 1.5) then
				knockDown(thief, player)
			end
		end
		if elapsed < info.PunchSeconds then
			stand(thief)
			return true
		end
		-- Удар закончен: кража и задание продолжаются с того же места
		thief.punchStarted = 0
		thief.punchTarget = nil
		thief.stealStarted += info.PunchSeconds
		thief.taskStarted += info.PunchSeconds
		return false
	end
	if time < thief.nextPunch then
		return false
	end
	local player = guardToPunch(thief)
	if not player then
		return false
	end
	thief.punchStarted = time
	thief.punchTarget = player
	thief.punchHit = false
	thief.nextPunch = time + info.PunchCooldown
	stand(thief)
	return true
end

---------------------------------------------------------------- побег, подкоп, крыша

-- Вор вынес экспонат из музея (через дверь или по верёвке на крышу). Мона Лиза — игра окончена,
-- дешёвый экспонат пропадает, вор уходит. Возвращает true, если вора уже убрали.
local function getAway(thief: Thief, carried: ExhibitService.Exhibit): boolean
	if now() < thief.escapeAt then
		stand(thief)
		return false
	end
	Audio.siren()
	if carried.isMain then
		thief.state = "Escaped"
		stand(thief)
		ThiefService.Escaped:Fire(thief.model)
		return false
	end
	bannerRemote:FireAllClients(("THE %s IS GONE!"):format(string.upper(carried.title)), "danger")
	ExhibitService.lose(carried)
	ThiefService.remove(thief.model)
	return true
end

local function rootHeight(thief: Thief): number
	return thief.humanoid.HipHeight + thief.root.Size.Y / 2
end

-- Ставит закреплённого вора (в дыре, на верёвке) в точку, лицом к цели.
local function anchoredAt(thief: Thief, x: number, y: number, z: number)
	local position = Vector3.new(x, y, z)
	local target = thief.target
	local look = if target then Vector3.new(target.look.X, y, target.look.Z) else position + flat(thief.root.CFrame.LookVector)
	if flatDistance(position, look) > 0.1 then
		thief.root.CFrame = CFrame.lookAt(position, look)
	else
		thief.root.CFrame = CFrame.new(position) * thief.root.CFrame.Rotation
	end
end

-- Вор встал на пол: дальше ходит сам, как обычный.
local function land(thief: Thief)
	thief.root.Anchored = false
	pcall(function()
		thief.root:SetNetworkOwner(nil)
	end)
	thief.holdDone = true
	thief.state = nextState(thief)
end

local function guardNear(point: Vector3, radius: number): boolean
	for _, guard in ThiefService.guardPositions() do
		if flatDistance(guard, point) < radius then
			return true
		end
	end
	return false
end

local function smoothStep(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Шахтёр под полом: за CrackSeconds до появления пол трескается, потом он вылезает из дыры.
local function updateDig(thief: Thief)
	local special = thief.special :: Special
	local info = thief.info
	local time = now()
	if not special.hole and time >= special.digUntil - info.CrackSeconds then
		special.hole = HeistFx.crackFloor(special.digPoint)
	end
	if time < special.digUntil then
		return
	end
	local hole = special.hole
	if hole then
		HeistFx.openHole(hole)
	end
	local point = special.digPoint
	thief.model:PivotTo(CFrame.new(point.X, special.floorY - info.EmergeDepth, point.Z))
	thief.model.Parent = folder
	thief.state = "Emerge"
	special.started = time
	anchoredAt(thief, point.X, special.floorY - info.EmergeDepth, point.Z)
	syncAnim(thief)
	setupFootsteps(thief)
	ScoreService.addSpawned()
	ThiefService.Spawned:Fire(thief.model)
end

-- Части пути Шахтёра и Стекольщика, пока они закреплены: вылезает из дыры, режет стекло, ждёт на крыше,
-- спускается и поднимается на верёвке.
local SPECIAL_STATES = { Emerge = true, Roof = true, RoofWait = true, Descend = true, Ascend = true }

local function updateSpecial(thief: Thief)
	local special = thief.special :: Special
	local info = thief.info
	local state = thief.state
	local elapsed = now() - special.started
	local cut = special.cut
	if state == "Emerge" then
		local t = math.clamp(elapsed / info.EmergeSeconds, 0, 1)
		local k = 1 - (1 - t) * (1 - t) -- быстро вначале, плавно в конце
		local point = special.digPoint
		anchoredAt(thief, point.X, special.floorY - info.EmergeDepth * (1 - k), point.Z)
		if t >= 1 then
			land(thief)
		end
	elseif state == "Roof" then
		if cut then
			HeistFx.cutProgress(cut, elapsed / info.CutSeconds)
		end
		if elapsed >= info.CutSeconds then
			if cut then
				HeistFx.finishCut(cut)
			end
			thief.state = "RoofWait"
			special.started = now()
		end
	elseif state == "RoofWait" then
		-- Ждёт, пока охрана отойдёт от места спуска (и сигнала своего плана), но не дольше WaitMax
		local hold = thief.options.hold
		local ready = (not hold or hold()) and not guardNear(special.landPoint, info.ClearRadius)
		if ready or elapsed >= info.WaitMax then
			thief.state = "Descend"
			special.started = now()
			anchoredAt(thief, special.holeCenter.X, special.roofY, special.holeCenter.Z)
		end
	elseif state == "Descend" then
		local t = math.clamp(elapsed / info.DescendSeconds, 0, 1)
		local y = special.roofY + (special.floorY - special.roofY) * smoothStep(t)
		anchoredAt(thief, special.landPoint.X, y, special.landPoint.Z)
		if cut then
			HeistFx.setRope(cut, y + 0.8)
		end
		if t >= 1 then
			if cut then
				HeistFx.setRope(cut, special.floor + 0.2) -- верёвка висит до пола
			end
			land(thief)
		end
	elseif state == "Ascend" then
		local t = math.clamp(elapsed / info.ClimbSeconds, 0, 1)
		local y = special.floorY + (special.roofY - special.floorY) * t
		anchoredAt(thief, special.landPoint.X, y, special.landPoint.Z)
		if cut then
			HeistFx.setRope(cut, y + 0.8)
		end
		if t >= 1 then
			local carried = ExhibitService.getCarried(thief.model)
			if carried then
				getAway(thief, carried)
			else
				ThiefService.remove(thief.model)
			end
		end
	end
end

-- Вор встал (подкат или шокер кончились): нажатия наручников сбрасываются (блок R).
local function clearCuff(thief: Thief)
	thief.model:SetAttribute(GameState.ThiefAttr.CuffTaps, nil)
	thief.model:SetAttribute(GameState.ThiefAttr.CuffStartedAt, nil)
end

---------------------------------------------------------------- укрытия, испуг, свой побег (блок R3)

local function sightParams(): RaycastParams
	local ignore: { Instance } = { folder }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	local tourists = Workspace:FindFirstChild(MapSchema.Tourists)
	if tourists then
		table.insert(ignore, tourists)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	return params
end

-- Присевшего в этой точке не видно ни одному охраннику (между ними стена, перегородка, колонна).
local function hiddenFrom(point: Vector3, guards: { Vector3 }, params: RaycastParams): boolean
	local target = point + Vector3.new(0, 2.2, 0)
	for _, guard in guards do
		local eye = guard + Vector3.new(0, 1.5, 0)
		if not Workspace:Raycast(eye, target - eye, params) then
			return false
		end
	end
	return true
end

local function coverTaken(cover: Cover, by: Thief): boolean
	for _, other in thieves do
		if other ~= by and other.cover == cover and (other.state == "ToCover" or other.state == "Hide") then
			return true
		end
	end
	return false
end

-- Укрытие от охранника threat: не дальше CoverSearchRadius, не ближе CoverMinFromGuard к охраннику, не в его
-- сторону; за ним не видно ни одного охранника (тёмный угол — если охрана далеко). nil — подходящего нет.
local function chooseCover(thief: Thief, threat: Vector3, exclude: Cover?): Cover?
	local position = thief.root.Position
	local away = flat(position - threat)
	local awayUnit = if away.Magnitude > 0.1 then away.Unit else nil
	type Candidate = { cover: Cover, score: number, toThreat: number }
	local candidates: { Candidate } = {}
	for _, cover in covers do
		if cover ~= exclude and GameState.isHallOpen(cover.hall) and not coverTaken(cover, thief) then
			local fromThief = flatDistance(cover.position, position)
			local toThreat = flatDistance(cover.position, threat)
			if fromThief >= 3 and fromThief <= ThiefConfig.CoverSearchRadius and toThreat >= ThiefConfig.CoverMinFromGuard then
				local towardThreat = 0
				if awayUnit then
					local dir = flat(cover.position - position)
					towardThreat = if dir.Magnitude > 0.1 then -dir.Unit:Dot(awayUnit) else 0
				end
				if towardThreat < 0.4 then
					table.insert(candidates, { cover = cover, score = fromThief + towardThreat * 15, toThreat = toThreat })
				end
			end
		end
	end
	table.sort(candidates, function(a, b)
		return a.score < b.score
	end)
	local guards = ThiefService.guardPositions()
	local params = sightParams()
	for index, candidate in candidates do
		if index > 12 then
			break -- лучей не больше дюжины
		end
		local hidden = hiddenFrom(candidate.cover.position, guards, params)
		if hidden or (candidate.cover.corner and candidate.toThreat >= ThiefConfig.CornerDarkDistance) then
			return candidate.cover
		end
	end
	return nil
end

-- Убегает от ближайшего охранника (укрытия нет); добежал — прячется прямо там.
local function fleeFrom(thief: Thief, guardPosition: Vector3?)
	local position = thief.root.Position
	thief.state = "Flee"
	thief.fleeUntil = now() + ThiefConfig.FleeSeconds
	local away = if guardPosition then flat(position - guardPosition) else flat(thief.root.CFrame.LookVector)
	if away.Magnitude < 0.1 then
		away = Vector3.new(1, 0, 0)
	end
	thief.fleeTarget = position + away.Unit * ThiefConfig.FleeDistance
	showSpotted(thief)
end

-- Заметил охранника — бежит к укрытию (нет укрытия — просто прочь).
local function seekCover(thief: Thief, threat: Vector3?, panic: boolean?)
	local previous = thief.cover
	local cover = if threat then chooseCover(thief, threat, if panic then previous else nil) else nil
	if not cover then
		thief.cover = nil
		fleeFrom(thief, threat)
		return
	end
	thief.cover = cover
	thief.state = "ToCover"
	thief.via = nil
	thief.panicUntil = if panic then now() + ThiefConfig.PanicSeconds else 0
	showSpotted(thief)
end

-- Посидел в укрытии — к цели другим путём: цель выбирается заново (подальше от охраны), а сначала — точка сбоку,
-- не по прямой к цели и не рядом с охраной.
local function leaveCover(thief: Thief)
	thief.cover = nil
	thief.state = nextState(thief)
	local position = thief.root.Position
	local guards = ThiefService.guardPositions()
	if thief.state == "Approach" then
		thief.target = ExhibitService.pickTarget(thief.model, thief.options.target, guards) or thief.target
	end
	local goal = if thief.state == "GoTask" then taskPoint(thief) elseif thief.target then thief.target.stand else nil
	if not goal then
		return
	end
	local direct = flat(goal - position)
	if direct.Magnitude < 15 then
		return
	end
	local best, bestScore = nil, -math.huge
	for _, cover in covers do
		local distance = flatDistance(cover.position, position)
		if distance >= ThiefConfig.DetourMin and distance <= ThiefConfig.DetourMax and GameState.isHallOpen(cover.hall) then
			local dot = flat(cover.position - position).Unit:Dot(direct.Unit)
			if dot > -0.2 and dot < 0.6 and flatDistance(cover.position, goal) < direct.Magnitude + 5 then
				local guardDistance = math.huge
				for _, guard in guards do
					guardDistance = math.min(guardDistance, flatDistance(guard, cover.position))
				end
				if guardDistance >= 12 and guardDistance > bestScore then
					best, bestScore = cover.position, guardDistance
				end
			end
		end
	end
	thief.via = best
	thief.viaUntil = now() + ThiefConfig.DetourSeconds
end

-- Охранник светит фонариком на вора: фонарик горит, вор ближе ScareRange, в конусе ScareAngle от взгляда
-- (по HumanoidRootPart) и между ними нет стены. Возвращает позицию охранника или nil.
local SCARE_COS = math.cos(math.rad(ThiefConfig.ScareAngle))
local function litBy(thief: Thief): Vector3?
	local body = thief.model:FindFirstChild("UpperTorso") or thief.root
	if not body:IsA("BasePart") then
		return nil
	end
	local params: RaycastParams? = nil
	for _, player in RoleService.participants() do
  if (tonumber(player:GetAttribute("VeilUntil")) or 0) > now() then continue end
  local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local head = character and character:FindFirstChild("Head")
		if player:GetAttribute(GameState.PlayerAttr.FlashlightOn) == true and not RoleService.isDowned(player)
			and root and root:IsA("BasePart") and head and head:IsA("BasePart")
		then
			local offset = body.Position - head.Position
			local flatOffset = flat(offset)
			local look = flat(root.CFrame.LookVector)
			if offset.Magnitude <= ThiefConfig.ScareRange and flatOffset.Magnitude > 0.1 and look.Magnitude > 0.1
				and flatOffset.Unit:Dot(look.Unit) >= SCARE_COS
			then
				params = params or sightParams()
				if not Workspace:Raycast(head.Position, offset, params) then
					return root.Position
				end
			end
		end
	end
	return nil
end

local function startle(thief: Thief)
	thief.state = "Startled"
	thief.startleUntil = now() + ThiefConfig.StartleSeconds
	thief.scareReadyAt = now() + ThiefConfig.ScareCooldown
	thief.litTime = 0
	thief.cover = nil
	ExhibitService.cancelSteal(thief.model)
	stand(thief)
	showSpotted(thief)
	syncAnim(thief)
end

-- Состояния, в которых вор живой и всё замечает: фонарик пугает, Карманник бросает дым, Тень исчезает.
local SENSE_STATES = { Approach = true, GoTask = true, Hold = true, Flee = true, ToCover = true, Hide = true, Steal = true, Escape = true, Task = true }

-- Чувства вора за один шаг (dt). true — вор вздрогнул (дальше в этом шаге ничего не делает).
local function updateSenses(thief: Thief, dt: number): boolean
	if not SENSE_STATES[thief.state] or thief.options.disguise or thief.options.noFlee or thief.info.NoFlee then
		return false
	end
	local time = now()
	local model = thief.model
	local lit = litBy(thief)
	thief.litTime = if lit then thief.litTime + dt else 0
	-- Тень (решение 117): в темноте, не в луче, раз в VanishCooldown почти невидима; луч фонарика её выдаёт
	if thief.info.Vanish then
		local vanishUntil = tonumber(model:GetAttribute(GameState.ThiefAttr.VanishUntil)) or 0
		if lit and vanishUntil > time then
			model:SetAttribute(GameState.ThiefAttr.VanishUntil, time)
		elseif not lit and time >= thief.vanishReadyAt then
			thief.vanishReadyAt = time + ThiefConfig.VanishCooldown
			model:SetAttribute(GameState.ThiefAttr.VanishUntil, time + ThiefConfig.VanishSeconds)
		end
	end
	-- Карманник: охранник близко — один раз бросает дымовую шашку себе под ноги и убегает
	if thief.info.Smoke and not thief.smokeUsed and thief.state ~= "Hide" then
		local guardPosition, guardDistance = nearestGuard(thief.root.Position)
		if guardPosition and guardDistance < ThiefConfig.SmokeRadius then
			thief.smokeUsed = true
			HeistFx.smokeCloud(thief.root.Position - Vector3.new(0, rootHeight(thief), 0), ThiefConfig.SmokeSeconds, ThiefConfig.SmokeCloudRadius)
			if thief.state ~= "Escape" then
				ExhibitService.cancelSteal(model)
				seekCover(thief, guardPosition, true)
			end
			return false
		end
	end
	-- Фонарик в лицо (решение 117): вздрагивает и замирает, потом к укрытию
	if lit and thief.litTime >= ThiefConfig.ScareSeeSeconds and time >= thief.scareReadyAt then
		startle(thief)
		return true
	end
	return false
end

-- Состояния, в которых вор замечает охранника и прячется.
local FLEE_STATES = { Approach = true, GoTask = true, Hold = true }
-- Состояния, из которых вор бросается загораживать того, кто несёт Мону Лизу.
local BLOCK_STATES = { Approach = true, GoTask = true, Hold = true, Flee = true, Block = true, ToCover = true, Hide = true }

local function updateThief(thief: Thief)
	if thief.state == "Arrested" or thief.state == "Escaped" then
		return
	end
	if thief.state == "Stunned" then
		-- Шокер: лежит, его можно арестовать; время вышло — встаёт и продолжает своё
		if now() >= thief.stunUntil then
			thief.humanoid.WalkSpeed = ThiefConfig.SneakSpeed
			thief.state = nextState(thief)
			clearCuff(thief)
			syncAnim(thief)
		else
			stand(thief)
		end
		return
	end
	if thief.state == "Cornered" then
		-- Зажат решётками (блок R2): стоит с поднятыми руками, его заковывают. Охрана ушла, а выход открылся — убегает.
		stand(thief)
		local guardPosition, guardDistance = nearestGuard(thief.root.Position)
		local _, open = escapeExit(thief.root.Position)
		if open and guardDistance > Config.Gates.CornerRadius * 1.5 then
			thief.humanoid.WalkSpeed = ThiefConfig.SneakSpeed
			clearCuff(thief)
			seekCover(thief, guardPosition, true)
			syncAnim(thief)
		end
		return
	end
	if thief.state == "Startled" then
		-- Фонарик (блок R3): замер; потом с добычей — дальше к выходу, без неё — к укрытию
		stand(thief)
		if now() >= thief.startleUntil then
			if ExhibitService.getCarried(thief.model) then
				thief.state = "Escape"
			else
				seekCover(thief, (nearestGuard(thief.root.Position)))
			end
			syncAnim(thief)
		end
		return
	end
	if thief.state == "Tackled" then
		-- Подкат (блок R): лежит, его заковывают; не успели — вскакивает и убегает
		if now() >= thief.downUntil then
			thief.humanoid.WalkSpeed = ThiefConfig.SneakSpeed
			thief.immuneUntil = now() + Config.Catch.GetUpImmune
			clearCuff(thief)
			if thief.options.noFlee or thief.info.NoFlee then
				thief.state = nextState(thief)
			else
				seekCover(thief, (nearestGuard(thief.root.Position)), true)
			end
			syncAnim(thief)
		else
			stand(thief)
		end
		return
	end
	if updatePunch(thief) then
		syncAnim(thief)
		return
	end
	if SPECIAL_STATES[thief.state] then
		updateSpecial(thief)
		if thieves[thief.model] then
			syncAnim(thief)
		end
		return
	end
	if updateSenses(thief, ThiefConfig.UpdateSeconds) then
		return
	end
	if thief.info.IsBoss and SENSE_STATES[thief.state] and now() >= thief.jamReadyAt then
		local camera = CameraService.nearestWorking(thief.root.Position)
		if camera then
			CameraService.disableTemporarily(camera, Config.Boss.CameraDisableSeconds)
			thief.jamReadyAt = now() + Config.Boss.CameraDisableInterval
		else
			thief.jamReadyAt = now() + 2
		end
	end
	local model = thief.model
	local position = thief.root.Position
	local carried = ExhibitService.getCarried(model)
	local mainBusy = ExhibitService.mainBusyBy() -- кто снимает или несёт Мону Лизу

	-- Выбираем, что делать
	if carried then
		thief.state = "Escape"
	elseif mainBusy and mainBusy ~= model and BLOCK_STATES[thief.state] and not thief.options.disguise and not thief.info.IsBoss then
		thief.state = "Block"
	elseif thief.state == "Block" or thief.state == "Escape" then
		thief.state = nextState(thief)
	elseif thief.state == "Flee" and now() >= thief.fleeUntil then
		-- Отбежал (укрытия не нашлось) — прячется прямо тут, а не идёт сразу назад
		thief.state = "Hide"
		thief.cover = nil
		thief.hideUntil = now() + random:NextNumber(ThiefConfig.HideMinSeconds, ThiefConfig.HideMaxSeconds)
	end

	if FLEE_STATES[thief.state] and not (thief.options.noFlee or thief.info.NoFlee) then
		local guardPosition, guardDistance = nearestGuard(position)
		if guardPosition and guardDistance < ThiefConfig.FleeRadius then
			seekCover(thief, guardPosition) -- заметил охранника — к укрытию
		end
	end

	-- Делаем
	local state = thief.state
	if (state == "Approach" or state == "GoTask") and thief.via then
		-- Другим путём (блок R3): сначала точка сбоку
		local via = thief.via :: Vector3
		if flatDistance(position, via) < 3 or now() >= thief.viaUntil then
			thief.via = nil
		else
			moveTowards(thief, via, walkSpeed(thief))
			syncAnim(thief)
			return
		end
	end
	if state == "GoTask" then
		local point = taskPoint(thief)
		if not point then
			finishTask(thief)
		elseif flatDistance(position, point) < (if thief.taskCase then Smart.CaseReach else ThiefConfig.StealReachDistance) then
			thief.state = "Task"
			thief.taskStarted = now()
			stand(thief)
			local look = if thief.taskCase
				then thief.taskCase.model:GetPivot().Position
				elseif thief.cameraQueue[1] then thief.cameraQueue[1].Position
				elseif thief.task == "Fuse" then BlackoutService.lookPoint() or point
				else point
			face(thief, look)
			if thief.task == "Fuse" then
				BlackoutService.sparks(taskSeconds(thief)) -- искры, пока возится с проводами
			end
		else
			moveTowards(thief, point, walkSpeed(thief))
		end
	elseif state == "Task" then
		stand(thief)
		if now() - thief.taskStarted >= taskSeconds(thief) then
			completeTask(thief)
		end
	elseif state == "Hold" then
		local hold = thief.options.hold
		if thief.holdStarted <= 0 then
			thief.holdStarted = now()
		end
		local timeout = thief.options.holdTimeout or Smart.HoldTimeout
		if not hold or hold() or now() - thief.holdStarted >= timeout then
			thief.holdDone = true
			thief.holdArrived = false
			thief.state = "Approach"
		elseif flatDistance(position, thief.holdPoint) > 2.5 then
			thief.holdArrived = false
			moveTowards(thief, thief.holdPoint, walkSpeed(thief))
		else
			thief.holdArrived = true
			stand(thief)
		end
	elseif state == "Approach" then
		-- Цель пропала (её унёс другой вор или снимает другой) — выбираем новую, подальше от охраны
		local target = thief.target
		if not target or not ExhibitService.isFree(target, model) then
			target = ExhibitService.pickTarget(model, thief.options.target, ThiefService.guardPositions())
			if not target and thief.options.target ~= nil then
				target = ExhibitService.pickTarget(model, nil, ThiefService.guardPositions())
			end
			thief.target = target
		end
		local near = target ~= nil and flatDistance(position, target.stand) < ThiefConfig.StealReachDistance
		if not target then
			stand(thief)
		elseif near and thief.options.disguise and watched(thief) then
			stand(thief) -- Фальшивый охранник ждёт у экспоната, пока на него никто не смотрит
		elseif near and ExhibitService.tryStartSteal(target, model) then
			thief.state = "Steal"
			thief.stealStarted = now()
			stand(thief)
			face(thief, target.look)
		else
			moveTowards(thief, target.stand, walkSpeed(thief))
		end
	elseif state == "Steal" then
		stand(thief)
		local target = thief.target
		if not target or target.stealer ~= model then
			ExhibitService.cancelSteal(model)
			thief.state = "Approach"
		elseif now() - thief.stealStarted >= target.model:GetAttribute("StealDuration") then
			if ExhibitService.take(target, model) then
				startEscape(thief, target)
			else
				ExhibitService.cancelSteal(model)
				thief.state = "Approach"
			end
		end
	elseif state == "Escape" then
		-- Стекольщик убегает к своей верёвке, остальные — к ближайшей двери
		local special = thief.special
		local rope = special and special.cut and special.landPoint
		local exit, open = rope, true
		if not rope then
			exit, open = escapeExit(position)
		end
		if exit and carried and not open then
			-- Все выходы закрыты решётками (блок R2): охранник рядом — сдаётся, иначе ждёт у решётки
			local _, guardDistance = nearestGuard(position)
			if guardDistance < Config.Gates.CornerRadius then
				ThiefService.corner(model)
				return
			elseif flatDistance(position, exit) < Config.Gates.WaitDistance then
				stand(thief)
			else
				moveTowards(thief, exit, speedFor(thief, ThiefConfig.CarrySpeed))
			end
		elseif exit and carried then
			-- Keep the carrier inside the playable area during the response window.
			if now()<thief.escapeAt and flatDistance(position,exit)<(if rope then 5 else 19) then
				stand(thief)
			elseif flatDistance(position, exit) < ThiefConfig.EscapeReachDistance then
				if rope and special then
					thief.state = "Ascend" -- лезет по верёвке на крышу с добычей
					special.started = now()
					thief.root.Anchored = true
					stand(thief)
				elseif getAway(thief, carried) then
					return
				end
			else
				moveTowards(thief, exit, speedFor(thief, ThiefConfig.CarrySpeed))
			end
		end
	elseif state == "Flee" then
		moveTowards(thief, thief.fleeTarget, speedFor(thief, ThiefConfig.RunSpeed))
	elseif state == "ToCover" then
		-- К укрытию (блок R3); охранник уже у укрытия — паника, к другому
		local cover = thief.cover
		if not cover then
			thief.state = nextState(thief)
		elseif guardNear(cover.position, ThiefConfig.PanicRadius) then
			seekCover(thief, (nearestGuard(position)), true)
		elseif flatDistance(position, cover.position) < 2 then
			thief.state = "Hide"
			thief.hideUntil = now() + random:NextNumber(ThiefConfig.HideMinSeconds, ThiefConfig.HideMaxSeconds)
			stand(thief)
		else
			local speed = ThiefConfig.RunSpeed * (if now() < thief.panicUntil then ThiefConfig.PanicSpeedMul else 1)
			moveTowards(thief, cover.position, speedFor(thief, speed))
		end
	elseif state == "Hide" then
		-- Присел за укрытием (блок R3): патрулю за перегородкой не видно, оператору на камере — видно
		stand(thief)
		local guardPosition, guardDistance = nearestGuard(position)
		if guardPosition and guardDistance < ThiefConfig.PanicRadius then
			seekCover(thief, guardPosition, true)
		elseif now() >= thief.hideUntil then
			leaveCover(thief)
		end
	elseif state == "Block" then
		-- Встаёт между охранником и тем, кто снимает или несёт Мону Лизу
		local protected = mainBusy
		local protectedRoot = protected and protected:FindFirstChild("HumanoidRootPart")
		if protectedRoot and protectedRoot:IsA("BasePart") then
			local base = protectedRoot.Position
			local guardPosition = nearestGuard(base)
			local target
			if guardPosition and flat(guardPosition - base).Magnitude > 0.1 then
				target = base + flat(guardPosition - base).Unit * ThiefConfig.BlockDistance
			else
				target = base - protectedRoot.CFrame.LookVector * ThiefConfig.BlockDistance
			end
			moveTowards(thief, target, speedFor(thief, ThiefConfig.RunSpeed))
		else
			stand(thief)
		end
	end
	syncAnim(thief)
end

---------------------------------------------------------------- появление и удаление

-- Сколько воров сейчас занимают место в музее (пойманные, которые вот-вот исчезнут, не считаются).
function ThiefService.aliveCount(): number
	local count = 0
	for _, thief in thieves do
		if thief.state ~= "Arrested" then
			count += 1
		end
	end
	return count
end

-- Шахтёр: выбирает экспонат подальше от охраны (не тот, у которого уже копает другой) и место рядом.
local function setupMiner(thief: Thief): boolean
	local info = thief.info
	local guards = ThiefService.guardPositions()
	local avoid = {}
	for _, other in thieves do
		if other.kind == "Miner" and (other.state == "Dig" or other.state == "Emerge") and other.target then
			table.insert(avoid, other.target)
		end
	end
	local target = ExhibitService.pickTarget(nil, thief.options.target, guards, avoid)
	if not target and #avoid > 0 then
		target = ExhibitService.pickTarget(nil, thief.options.target, guards)
	end
	if not target then
		return false
	end
	local point = HeistFx.digPoint(target.stand, target.look, info.EmergeDistance, guards)
	if not point then
		return false
	end
	thief.target = target
	local height = rootHeight(thief)
	thief.special = {
		started = now(),
		floorY = point.Y + height,
		floor = point.Y,
		digUntil = now() + info.DigSeconds + random:NextNumber(-info.DigJitter, info.DigJitter),
		digPoint = point,
		hole = nil,
		cut = nil,
		holeCenter = point,
		landPoint = point,
		roofY = point.Y + height,
	}
	thief.root.Anchored = true
	thief.state = "Dig" -- его не видно, пока не вылезет (модель ещё не в мире)
	return true
end

-- Стекольщик: место спуска перед экспонатом (чаще Мона Лиза) под стеклянным потолком, на крыше рядом с ним.
local function setupGlazier(thief: Thief): boolean
	local info = thief.info
	local target = ExhibitService.pickTarget(thief.model, thief.options.target or "Main", ThiefService.guardPositions())
	if not target then
		return false
	end
	local away = flat(target.stand - target.look)
	away = if away.Magnitude > 0.1 then away.Unit else Vector3.new(0, 0, 1)
	local top = HeistFx.skylightPoint(target.stand + away * info.LandOffset, info.SkylightMargin + info.HoleRadius)
	if not top then
		return false
	end
	local floorPoint = HeistFx.floorAt(Vector3.new(top.X, target.stand.Y, top.Z))
	local floor = if floorPoint then floorPoint.Y else target.stand.Y - 3
	local height = rootHeight(thief)
	local roofY = top.Y + height
	thief.target = target
	thief.special = {
		started = now(),
		floorY = floor + height,
		floor = floor,
		digUntil = 0,
		digPoint = top,
		hole = nil,
		cut = HeistFx.startCut(top, info.HoleRadius),
		holeCenter = top,
		landPoint = Vector3.new(top.X, floor + height, top.Z),
		roofY = roofY,
	}
	thief.root.Anchored = true
	local kneel = top + Vector3.new(info.HoleRadius + 0.9, 0, 0)
	thief.model:PivotTo(CFrame.lookAt(Vector3.new(kneel.X, roofY, kneel.Z), Vector3.new(top.X, roofY, top.Z)))
	thief.model.Parent = folder
	thief.state = "Roof"
	return true
end

-- Новый вор по приказу волны. Возвращает модель или nil (нет дверей, Roblox не собрал персонажа, ночь кончилась).
function ThiefService.spawnSpecial(options: Options): Model?
	if not active then
		return nil
	end
	local kind = options.kind or "Pickpocket"
	local info = kindInfo(kind)
	-- Шахтёр приходит из-под пола, Стекольщик — по крыше (если у музея есть стеклянный потолок)
	local special = kind == "Miner" or (kind == "Glazier" and HeistFx.skylight() ~= nil)
	local entrance = if special then nil else (options.entrance or ThiefService.pickEntrance())
	if not special and not entrance then
		return nil
	end
	local model = ThiefKinds.build(kind, options.disguise, options.golden)
	if not model then
		return nil
	end
	if options.golden then
		model:SetAttribute(GameState.ThiefAttr.Golden, true)
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	if not active or not (humanoid and root and root:IsA("BasePart")) then
		model:Destroy() -- ночь кончилась, пока собирался персонаж, или он собрался без частей
		return nil
	end
	if options.disguise then
		-- Ник игрока над головой, как у настоящих охранников
		humanoid.DisplayName = options.disguise.DisplayName
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
		model:SetAttribute(GameState.ThiefAttr.Disguise, options.disguise.DisplayName)
	else
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	humanoid.WalkSpeed = ThiefConfig.SneakSpeed
	ModelLibrary.setCollisionGroup(model, ModelLibrary.Groups.Thieves)
	if entrance then
		model:PivotTo(entrance.CFrame)
		model.Parent = folder
		pcall(function()
			root:SetNetworkOwner(nil) -- воров двигает только сервер
		end)
	end

	local taskName = options.task
	if taskName == nil and kind == "Breaker" then
		taskName = "Camera" -- взломщик сначала ломает ближайшую камеру
	elseif taskName == nil and kind == "Brute" and random:NextNumber() < info.SmashChance then
		taskName = "Smash" -- Громила иногда сначала разбивает витрину вдали от охраны
	elseif taskName == nil and kind == "Cutter" and not BlackoutService.isOut() and BlackoutService.standPoint() then
		taskName = "Fuse" -- Светорез сначала вырубает свет у щитка
	end
	local thief: Thief = {
		model = model,
		humanoid = humanoid,
		root = root,
		path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = false, WaypointSpacing = 4 }),
		kind = kind,
		info = info,
		options = options,
		state = "Approach",
		waypoints = {},
		waypointIndex = 1,
		pathTarget = nil,
		pathTime = 0,
		computing = false,
		escapeAt = ExhibitService.escapeDeadline(),
		stealStarted = 0,
		target = nil,
		fleeUntil = 0,
		fleeTarget = root.Position,
		task = taskName,
		taskDone = false,
		taskStarted = 0,
		taskCase = nil,
		cameraQueue = if options.cameras then table.clone(options.cameras) else {},
		autoCamera = taskName == "Camera" and options.task == nil,
		holdPoint = if entrance then holdPointFor(entrance) else root.Position,
		holdStarted = 0,
		holdDone = false,
		holdArrived = false,
		punchStarted = 0,
		punchTarget = nil,
		punchHit = false,
		nextPunch = 0,
		special = nil,
		stunUntil = 0,
		downUntil = 0,
		immuneUntil = 0,
		cover = nil,
		hideUntil = 0,
		panicUntil = 0,
		via = nil,
		viaUntil = 0,
		startleUntil = 0,
		litTime = 0,
		scareReadyAt = 0,
		smokeUsed = false,
		vanishReadyAt = now() + random:NextNumber(4, ThiefConfig.VanishCooldown),
		jamReadyAt = now() + Config.Boss.CameraDisableFirstDelay,
		standing = false,
		footsteps = nil,
		connections = {},
	}
	thief.state = nextState(thief)
	if kind == "Miner" then
		if not setupMiner(thief) then
			model:Destroy()
			return nil
		end
		thieves[model] = thief -- копает: место в музее занимает, но появится позже (Spawned — когда вылезет)
		return model
	elseif special then
		if not setupGlazier(thief) then
			model:Destroy()
			return nil
		end
	end
	thieves[model] = thief
	syncAnim(thief)
	setupFootsteps(thief)
	ScoreService.addSpawned()
	ThiefService.Spawned:Fire(model)
	return model
end

-- Убирает вора совсем (после ареста или в конце ночи).
function ThiefService.remove(model: Model)
	local thief = thieves[model]
	if thief then
		for _, connection in thief.connections do
			connection:Disconnect()
		end
		thieves[model] = nil
	end
	ExhibitService.cancelSteal(model)
	local carried = ExhibitService.getCarried(model)
	if carried then
		ExhibitService.returnHome(carried)
	end
	model:Destroy()
end

function ThiefService.isThief(instance: Instance): boolean
	return instance:IsA("Model") and thieves[instance] ~= nil
end

function ThiefService.isArrested(model: Model): boolean
	local thief = thieves[model]
	return thief == nil or thief.state == "Arrested"
end

-- Вора больше нет в музее: пойман, убежал или исчез.
function ThiefService.isGone(model: Model?): boolean
	if not model then
		return false
	end
	local thief = thieves[model]
	return thief == nil or thief.state == "Arrested" or thief.state == "Escaped"
end

-- Задание вора сделано (витрина, камеры…) — или вора уже нет.
function ThiefService.taskDone(model: Model?): boolean
	if not model then
		return false
	end
	local thief = thieves[model]
	return thief == nil or thief.task == nil or thief.taskDone
end

-- Вор несёт экспонат.
function ThiefService.isCarrying(model: Model?): boolean
	return model ~= nil and ExhibitService.getCarried(model) ~= nil
end

-- Арест: вор замирает (руки вверх, потом в наручники — анимация на клиентах). Картина, если была у него, возвращается на стену.
-- Возвращает true, если арест получился.
function ThiefService.arrest(model: Model): boolean
	local thief = thieves[model]
	if not thief or thief.state == "Arrested" or thief.state == "Escaped" then
		return false
	end
	thief.state = "Arrested"
	thief.humanoid.WalkSpeed = 0
	stand(thief)
	thief.root.Anchored = true
	syncAnim(thief)
	if thief.footsteps then
		thief.footsteps:Stop()
	end
	ExhibitService.cancelSteal(model)
	local carried = ExhibitService.getCarried(model)
	if carried then
		ExhibitService.returnHome(carried)
	end
	return true
end

-- Шокер (блок 4): вор падает на спину на seconds секунд, дёргается, его можно арестовать.
-- Что нёс — роняет (экспонат возвращается на место). Фальшивый охранник при этом выдаёт себя.
-- Шахтёра под полом и Стекольщика на верёвке шокер не берёт. Возвращает true, если оглушил.
function ThiefService.stun(model: Model, seconds: number): boolean
	local thief = thieves[model]
	if not thief or thief.state == "Arrested" or thief.state == "Escaped" or thief.state == "Dig" or SPECIAL_STATES[thief.state] then
		return false
	end
	local wasStunned = thief.state == "Stunned"
	thief.state = "Stunned"
	thief.cover = nil
	thief.via = nil
	thief.stunUntil = now() + seconds
	thief.punchStarted = 0
	thief.punchTarget = nil
	thief.humanoid.WalkSpeed = 0
	stand(thief)
	if thief.footsteps then
		thief.footsteps:Stop()
	end
	ExhibitService.cancelSteal(model)
	local carried = ExhibitService.getCarried(model)
	if carried then
		ExhibitService.returnHome(carried)
	end
	if thief.options.disguise then
		model:SetAttribute(GameState.ThiefAttr.Disguise, nil)
	end
	if not wasStunned then
		syncAnim(thief) -- лежал уже — не падает заново
	end
	HeistFx.stunEffect(model, seconds)
	return true
end

-- Охранник за спиной вора: в дуге Catch.BehindArc градусов позади него (решение 121).
local function guardBehind(thief: Thief, guardPosition: Vector3): boolean
	local look = thief.root.CFrame.LookVector
	local toGuard = guardPosition - thief.root.Position
	local flatLook = Vector3.new(look.X, 0, look.Z)
	local flatTo = Vector3.new(toGuard.X, 0, toGuard.Z)
	if flatLook.Magnitude < 0.01 or flatTo.Magnitude < 0.01 then
		return false
	end
	return flatLook.Unit:Dot(flatTo.Unit) <= -math.cos(math.rad(Config.Catch.BehindArc / 2))
end

-- Толчок охранника (блок R, решение 121). "hit" — вор упал и лежит Catch.DownSeconds (его можно арестовать), что нёс —
-- роняет; "bounce" — Громила или босс оттолкнул (толкать только сзади или когда несёт добычу, иначе сначала шокер);
-- "dodge" — только что вскочил и увернулся; "none" — нельзя (арестован, сбежал, под полом, на крыше, уже лежит,
-- переодет охранником). Шахтёра, вылезающего из дыры, и Стекольщика на верёвке толчок стаскивает на пол.
function ThiefService.tackle(model: Model, guardPosition: Vector3?): string
	local thief = thieves[model]
	if not thief then
		return "none"
	end
	local state = thief.state
	if state == "Arrested" or state == "Escaped" or state == "Dig" or state == "Roof" or state == "RoofWait"
		or state == "Tackled" or state == "Stunned" or state == "Cornered" or thief.options.disguise
	then
		return "none"
	end
	if thief.info.NoTackle then
		local carrying = ExhibitService.getCarried(model) ~= nil
		if not carrying and not (guardPosition and guardBehind(thief, guardPosition)) then
			return "bounce"
		end
	end
	if now() < thief.immuneUntil then
		return "dodge"
	end
	local special = thief.special
	if SPECIAL_STATES[state] and special then
		-- Стащил с верёвки или из дыры: вор дальше ходит по полу, как обычный
		local point = if state == "Emerge" then special.digPoint else special.landPoint
		thief.root.CFrame = CFrame.new(point.X, special.floorY, point.Z) * thief.root.CFrame.Rotation
		thief.root.Anchored = false
		pcall(function()
			thief.root:SetNetworkOwner(nil)
		end)
		thief.holdDone = true
		if special.cut then
			HeistFx.setRope(special.cut, special.floor + 0.2) -- верёвка висит до пола, по ней он потом полезет
		end
	end
	thief.state = "Tackled"
	thief.cover = nil
	thief.via = nil
	thief.downUntil = now() + Config.Catch.DownSeconds
	thief.punchStarted = 0
	thief.punchTarget = nil
	thief.humanoid.WalkSpeed = 0
	stand(thief)
	if thief.footsteps then
		thief.footsteps:Stop()
	end
	ExhibitService.cancelSteal(model)
	local carried = ExhibitService.getCarried(model)
	if carried then
		ExhibitService.returnHome(carried)
	end
	clearCuff(thief)
	syncAnim(thief)
	return "hit"
end

-- Вора можно заковывать: лежит после подката или шокера (блок R), сдался, зажатый решётками (блок R2).
function ThiefService.isCuffable(model: Model): boolean
	local thief = thieves[model]
	return thief ~= nil and (thief.state == "Tackled" or thief.state == "Stunned" or thief.state == "Cornered")
end

-- Вор с добычей зажат решётками, охранник рядом (блок R2): бросает добычу (она возвращается на место) и сдаётся.
function ThiefService.corner(model: Model)
	local thief = thieves[model]
	if not thief or thief.state == "Arrested" or thief.state == "Escaped" then
		return
	end
	thief.state = "Cornered"
	thief.humanoid.WalkSpeed = 0
	stand(thief)
	if thief.footsteps then
		thief.footsteps:Stop()
	end
	ExhibitService.cancelSteal(model)
	local carried = ExhibitService.getCarried(model)
	if carried then
		ExhibitService.returnHome(carried)
	end
	clearCuff(thief)
	syncAnim(thief)
	bannerRemote:FireAllClients("THIEF CORNERED — ARREST HIM!", "info")
end

---------------------------------------------------------------- ночь

-- Сколько воров придёт за ночь (решение 70): в 1-ю ночь 3 на игрока, каждую следующую +1 на игрока,
-- но только до 5-й ночи — дальше сложность растёт за счёт видов воров и планов (блок 3).
function ThiefService.countForNight(playerCount: number, night: number): number
	local players = math.max(1, playerCount)
	local grownNights = math.clamp(night, 1, ThiefConfig.GrowUntilNight) - 1
	return players * (ThiefConfig.PerPlayerFirstNight + grownNights * ThiefConfig.PerPlayerGrowth)
end

-- night — какая по счёту ночь: чем дальше, тем воры быстрее. Когда и кто приходит, решает WaveService.
function ThiefService.beginNight(night: number)
	ThiefService.endNight()
	currentNight = math.max(1, night)
	local difficulty = Config.Difficulty
	speedMultiplier = math.min(difficulty.MaxSpeedMultiplier, 1 + (currentNight - 1) * difficulty.SpeedGrowthPerNight)
		* Difficulty.multiplier(GameState.get(GameState.Attr.Difficulty), "speed") -- этап 11, U2: Easy ×0,9, Hard ×1,1
	active = true
	local accumulator = 0
	updateConnection = RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator < ThiefConfig.UpdateSeconds then
			return
		end
		accumulator = 0
		for _, thief in thieves do
			if thief.state == "Dig" then
				updateDig(thief) -- Шахтёр под полом: модели ещё нет в мире
			elseif thief.model.Parent then
				updateThief(thief)
			end
		end
	end)
end

function ThiefService.endNight()
	active = false
	if updateConnection then
		updateConnection:Disconnect()
		updateConnection = nil
	end
	-- Сначала экспонаты на место, потом убираем воров, иначе экспонаты упадут вместе с ними
	ExhibitService.returnAll()
	local models = {}
	for model in thieves do
		table.insert(models, model)
	end
	for _, model in models do
		ThiefService.remove(model)
	end
end

-- Укрытия (блок R3): у каждой стороны перегородок, колонн и высоких предметов (не стеклянных витрин) — точка на полу
-- (у длинной стороны — три), и тёмные углы комнат (углы полов). Заняты ли стены — проверяется коробкой.
local function buildCovers(map: Instance)
	table.clear(covers)
	local overlap = OverlapParams.new()
	overlap.RespectCanCollide = true
	local function addPoint(point: Vector3, corner: boolean)
		local floor = HeistFx.floorAt(point + Vector3.new(0, 3, 0))
		if not floor then
			return
		end
		if #Workspace:GetPartBoundsInBox(CFrame.new(floor + Vector3.new(0, 2.6, 0)), Vector3.new(1.4, 3, 1.4), overlap) > 0 then
			return
		end
		local _, hall = HeistFx.areaAt(floor)
		table.insert(covers, { position = floor, hall = hall, corner = corner })
	end
	local objects: { { cframe: CFrame, size: Vector3 } } = {}
	local props = map:FindFirstChild(MapSchema.Props)
	if props then
		for _, child in props:GetDescendants() do
			if child:IsA("Model") and child.Parent and not child.Parent:IsA("Model") and child.Name ~= MapSchema.Models.DisplayCase then
				local ok, cframe, size = pcall(function()
					return child:GetBoundingBox()
				end)
				if ok then
					table.insert(objects, { cframe = cframe, size = size })
				end
			end
		end
	end
	for _, part in map:GetDescendants() do
		if part:IsA("BasePart") and part.Name == "ColumnShaft" then
			-- Колонна лежит цилиндром на боку: её высота — Size.X
			table.insert(objects, { cframe = CFrame.new(part.Position), size = Vector3.new(part.Size.Y, part.Size.X, part.Size.Z) })
		end
	end
	for _, object in objects do
		local size = object.size
		local bottom = object.cframe.Position.Y - size.Y / 2
		if size.Y >= ThiefConfig.CoverMinHeight and math.min(size.X, size.Z) >= 0.8 and math.max(size.X, size.Z) <= 16 and bottom < 2 then
			local center = flat(object.cframe.Position)
			local right = flat(object.cframe.RightVector)
			local look = flat(object.cframe.LookVector)
			right = if right.Magnitude > 0.1 then right.Unit else Vector3.xAxis
			look = if look.Magnitude > 0.1 then look.Unit else Vector3.zAxis
			local sides = {
				{ normal = right, half = size.X / 2, across = look, width = size.Z / 2 },
				{ normal = -right, half = size.X / 2, across = look, width = size.Z / 2 },
				{ normal = look, half = size.Z / 2, across = right, width = size.X / 2 },
				{ normal = -look, half = size.Z / 2, across = right, width = size.X / 2 },
			}
			for _, side in sides do
				local base = center + side.normal * (side.half + ThiefConfig.CoverGap)
				if side.width >= 4 then
					for _, t in { -0.6, 0, 0.6 } do
						addPoint(base + side.across * side.width * t, false)
					end
				else
					addPoint(base, false)
				end
			end
		end
	end
	local geometry = map:FindFirstChild(MapSchema.Geometry)
	if geometry then
		local inset = ThiefConfig.CornerInset
		for _, part in geometry:GetChildren() do
			if part:IsA("BasePart") and typeof(part:GetAttribute("Hall")) == "string" and part.Size.X >= 10 and part.Size.Z >= 10 then
				local halfX, halfZ = part.Size.X / 2 - inset, part.Size.Z / 2 - inset
				for _, sx in { -1, 1 } do
					for _, sz in { -1, 1 } do
						addPoint(part.CFrame:PointToWorldSpace(Vector3.new(sx * halfX, 0, sz * halfZ)), true)
					end
				end
			end
		end
	end
end

function ThiefService.init(map: Instance)
	buildCovers(map)
	local existing = Workspace:FindFirstChild(MapSchema.Thieves)
	if existing and existing:IsA("Folder") then
		folder = existing
	else
		local created = Instance.new("Folder")
		created.Name = MapSchema.Thieves
		created.Parent = Workspace
		folder = created
	end
	if not map:FindFirstChild(MapSchema.Entrances) then
		warn("[ThiefService] На карте нет входов для воров")
	end
end

return ThiefService
