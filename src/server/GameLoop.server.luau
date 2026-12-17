-- Игровой цикл — забег на выживание: Лобби -> (День -> Ночь -> Итог) x N -> снова Лобби.
-- Цель — продержаться как можно больше ночей. Мону Лизу вынесли — игра окончена, всё с нуля.
-- Сервер решает всё: когда начинается ночь, кто участвует, чем она закончилась.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Difficulty = require(Shared:WaitForChild("Difficulty"))
local GameState = require(Shared:WaitForChild("GameState"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Server = script.Parent
local ModelLibrary = require(Server:WaitForChild("ModelLibrary"))
local MapBuilder = require(Server:WaitForChild("MapBuilder"))
local MapOptimizer = require(Server:WaitForChild("MapOptimizer"))
local RoleService = require(Server:WaitForChild("RoleService"))
local LobbyService = require(Server:WaitForChild("LobbyService"))
local ScoreService = require(Server:WaitForChild("ScoreService"))
local ExhibitService = require(Server:WaitForChild("ExhibitService"))
local ThiefService = require(Server:WaitForChild("ThiefService"))
local WaveService = require(Server:WaitForChild("WaveService"))
local HeistFx = require(Server:WaitForChild("HeistFx"))
local BlackoutService = require(Server:WaitForChild("BlackoutService"))
local CatchService = require(Server:WaitForChild("CatchService"))
local HealthService = require(Server:WaitForChild("HealthService"))
local WeaponService = require(Server:WaitForChild("WeaponService"))
local ArmoryService = require(Server:WaitForChild("ArmoryService"))
local RobberService = require(Server:WaitForChild("RobberService"))
local AbilityService = require(Server:WaitForChild("AbilityService"))
local TrapService = require(Server:WaitForChild("TrapService"))
local CommsService = require(Server:WaitForChild("CommsService"))
local TouristService = require(Server:WaitForChild("TouristService"))
local HallService = require(Server:WaitForChild("HallService"))
local WingService = require(Server:WaitForChild("WingService"))
local CameraService = require(Server:WaitForChild("CameraService"))
local DoorService = require(Server:WaitForChild("DoorService"))
local GateService = require(Server:WaitForChild("GateService"))
local EventService = require(Server:WaitForChild("EventService"))
local VoteService = require(Server:WaitForChild("VoteService"))
local HubLink = require(Server:WaitForChild("HubLink"))
local RunSave = require(Server:WaitForChild("RunSave"))
local RecordStore = require(Server:WaitForChild("RecordStore"))
local Audio = require(Server:WaitForChild("Audio"))
local ProfileStore = require(Server:WaitForChild("ProfileStore"))
local ProgressService = require(Server:WaitForChild("ProgressService"))
local AnalyticsService = require(Server:WaitForChild("AnalyticsService"))
local Purchase = require(Server:WaitForChild("Purchase"))
local ShopService = require(Server:WaitForChild("ShopService"))
local FriendService = require(Server:WaitForChild("FriendService"))
local AdminService = require(Server:WaitForChild("AdminService"))

local Phase = GameState.Phase
local Attr = GameState.Attr

-- Этап 11 (U2–U4): выбор создателя фургона для этого забега (nil — команда не из хаба)
local hubRun: { difficulty: string, mode: string, saveOwner: number }? = nil
local saveOwner = 0 -- в чей слот RunSave_v1 сохраняется забег (0 — не сохраняем: не из хаба)
local pendingMoney: { [string]: number } = {} -- деньги и вещи для своих из хаба, долетевших позже на CONTINUE
local pendingGear: { [string]: { [string]: any } } = {}

ProfileStore.init() -- алмазы 💎 и купленные классы (этап 4, блок 1): грузятся сразу, как игрок вошёл
-- Опыт, уровни, задания, достижения (этап 6, блок H1). От первого лица своя плашка над головой не видна
ProgressService.init({ hideOwnPlate = true })
FriendService.startRecords() -- рекорды друзей для GAME OVER (этап 6, блок H2)
ModelLibrary.setupCollisionGroups()
-- Тени и реалистичная графика в музее: мягкие тени, отражения, bloom, цветокоррекция и лёгкая дымка
Lighting.GlobalShadows = true
Lighting.ShadowSoftness = 0.35

local function getOrCreate<T>(className: string, name: string): T
	local existing = Lighting:FindFirstChild(name)
	if existing and existing:IsA(className) then
		return existing :: any
	end
	local created = Instance.new(className)
	created.Name = name
	created.Parent = Lighting
	return created :: any
end

local museumBloom: BloomEffect = getOrCreate("BloomEffect", "MuseumBloom")
museumBloom.Size = 18

local museumColor: ColorCorrectionEffect = getOrCreate("ColorCorrectionEffect", "MuseumColor")
museumColor.Brightness = 0

local museumAtmosphere: Atmosphere = getOrCreate("Atmosphere", "MuseumAtmosphere")
museumAtmosphere.Offset = 0.25
museumAtmosphere.Glare = 0.15
museumAtmosphere.Haze = 0.6
local map = MapBuilder.build()
ShopService.init(map) -- окно магазина (этап 4, блок 1b): товары регистрируют сервисы ниже
RoleService.init(map)
LobbyService.init(map)
ExhibitService.init(map)
HeistFx.init(map)
BlackoutService.init(map)
ThiefService.init(map)
CatchService.init()
HealthService.init()
WeaponService.init()
ArmoryService.init(map)
RobberService.init(map)
AbilityService.init(map) -- умения классов: рывок, датчик движения, собака (блок 5)
-- Шокер берёт и обычных воров (пули — только грабителей, их добавляет RobberService)
WeaponService.addTargets({
	owns = ThiefService.isThief,
	stun = function(model: Model)
		local seconds = if model:GetAttribute(GameState.ThiefAttr.Kind) == "Mastermind"
			then Config.Boss.StunSeconds
			else Config.Weapons.Taser.StunThief
		return ThiefService.stun(model, seconds)
	end,
})
TrapService.init(map)
CommsService.init(map)
TouristService.init(map)
WingService.init(map) -- крылья (этап 5, блок B): до залов — зал угла открывается из своего крыла
HallService.init(map)
CameraService.init(map)
EventService.init(map)
DoorService.init(map)
GateService.init(map) -- решётки оператора (блок R2)
MapOptimizer.apply(map)
MapOptimizer.logCounts(map)
VoteService.init()
HubLink.init() -- блок 6: команда и классы из хаба
AdminService.init() -- админка владельца (решение 130)
VoteService.setAutoApprove(HubLink.isLateTeammate)
VoteService.setIgnoreJoiner(HubLink.isLeaving)

-- Что смотрят туристы: Мону Лизу и купленные экспонаты в открытых залах.
TouristService.setAttractions(ExhibitService.attractions)

local resultsRemote = Remotes.get(Remotes.Names.NightResults)
local bannerRemote = Remotes.get(Remotes.Names.Banner)

local bestNights = 0 -- рекорд сервера
GameState.set(Attr.BestNights, 0)
GameState.set(Attr.NightNumber, 0)
GameState.set(Attr.Danger, false)
GameState.set(Attr.Difficulty, Config.DifficultyLevels.Default)
GameState.set(Attr.NightEvent, "")
GameState.set(Attr.NightEventEndsAt, 0)
GameState.set(Attr.NightEventHall, "")
GameState.set(Attr.WeeklyEvent, GameState.weeklyEventId(os.time()))
GameState.set(Attr.NightTwist, "")

local lastNightTwist: string? = nil
local twistRng = Random.new()

local function pickNightTwist(night: number): string
	if night < Config.NightTwists.FromNight then
		return ""
	end
	if night % Config.Boss.EveryNights == 0 then
		return ""
	end
	if night >= Config.MiniBoss.Night and (night - Config.MiniBoss.Night) % Config.MiniBoss.EveryNights == 0 then
		return ""
	end
	local keys: { string } = {}
	for id in Config.NightTwists.List :: { [string]: any } do
		if id ~= lastNightTwist then
			table.insert(keys, id)
		end
	end
	if #keys == 0 then
		return ""
	end
	local chosen = keys[twistRng:NextInteger(1, #keys)]
	lastNightTwist = chosen
	return chosen
end

local function isDangerNearExit(): boolean
	local limitSq = Config.Sounds.DangerDistance * Config.Sounds.DangerDistance
	local entrances = WingService.entrances()
	if #entrances == 0 then
		return false
	end
	for _, exhibit in ExhibitService.list() do
		local carrier = exhibit.carrier
		if carrier and carrier.Parent then
			local root = carrier:FindFirstChild("HumanoidRootPart")
			local pos = if root and root:IsA("BasePart") then root.Position else carrier:GetPivot().Position
			for _, entrance in entrances do
				local dx = pos.X - entrance.Position.X
				local dz = pos.Z - entrance.Position.Z
				if dx * dx + dz * dz <= limitSq then
					return true
				end
			end
		end
	end
	return false
end

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function setPhase(phase: string, duration: number?)
	GameState.set(Attr.Phase, phase)
	GameState.set(Attr.PhaseEndsAt, if duration then now() + duration else 0)
end

local dayStartedAt = 0
local daySkipTriggered = false
local dayReadyCooldown: { [Player]: number } = {}

local function syncDayReady(): (number, number)
	local participants = RoleService.participants()
	local ready = 0
	for _, participant in participants do
		if participant:GetAttribute(GameState.PlayerAttr.DayReady) == true then
			ready += 1
		end
	end
	GameState.set(Attr.DayReadyCount, ready)
	GameState.set(Attr.DayReadyTotal, #participants)
	return ready, #participants
end

local function resetDayReady()
	daySkipTriggered = false
	for _, player in Players:GetPlayers() do
		player:SetAttribute(GameState.PlayerAttr.DayReady, false)
	end
	GameState.set(Attr.DayReadyCount, 0)
	GameState.set(Attr.DayReadyTotal, 0)
end

Remotes.get(Remotes.Names.DayReady).OnServerEvent:Connect(function(player)
	if GameState.phase() ~= Phase.Day or daySkipTriggered then
		return
	end
	if not table.find(RoleService.participants(), player) then
		return
	end
	local t = now()
	local last = dayReadyCooldown[player]
	if last and t - last < Config.Phases.DaySkipCooldown then
		return
	end
	dayReadyCooldown[player] = t
	if t - dayStartedAt < Config.Phases.DaySkipMinElapsed or GameState.secondsLeft() <= 3 then
		return
	end
	local current = player:GetAttribute(GameState.PlayerAttr.DayReady) == true
	player:SetAttribute(GameState.PlayerAttr.DayReady, not current)
	local ready, total = syncDayReady()
	if total > 0 and ready >= total then
		daySkipTriggered = true
		TouristService.closeMuseum()
		TouristService.fadeAll()
		bannerRemote:FireAllClients("ALL READY! NIGHT FALLS...", "info")
		GameState.set(Attr.PhaseEndsAt, now() + 1.5)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	dayReadyCooldown[player] = nil
end)

local function tick()
	task.wait(Config.Phases.TickSeconds)
end

local function anyoneLeft(): boolean
	return #RoleService.participants() > 0
end

-- Длина дня и ночи растёт с каждым днём забега (решения 66, 77): день 45 -> 60 сек, ночь 2 -> 5 мин.
local function daySeconds(day: number): number
	local phases = Config.Phases
	return math.min(phases.DayMaxSeconds, phases.DayFirstSeconds + (day - 1) * phases.DayGrowSeconds)
end

local function nightSeconds(night: number): number
	local phases = Config.Phases
	return math.min(phases.NightMaxSeconds, phases.NightFirstSeconds + (night - 1) * phases.NightGrowSeconds)
end

local lightingTweens: { Tween } = {}

local function playLightingTween(target: Instance, info: TweenInfo, props: { [string]: any })
	local tween = TweenService:Create(target, info, props)
	table.insert(lightingTweens, tween)
	tween:Play()
end

local function setLighting(settings: { [string]: any })
	for _, active in lightingTweens do
		active:Cancel()
	end
	table.clear(lightingTweens)

	Lighting.ClockTime = settings.ClockTime
	local duration = Config.Lighting.TransitionSeconds or Config.Lighting.AtmosphereTweenSeconds or 1.8
	local info = TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)

	local lightingProps: { [string]: any } = {
		Brightness = settings.Brightness,
		Ambient = settings.Ambient,
		OutdoorAmbient = settings.OutdoorAmbient,
	}
	if settings.DiffuseScale ~= nil then
		lightingProps.EnvironmentDiffuseScale = settings.DiffuseScale
	end
	if settings.SpecularScale ~= nil then
		lightingProps.EnvironmentSpecularScale = settings.SpecularScale
	end
	playLightingTween(Lighting, info, lightingProps)

	if settings.BloomIntensity ~= nil then
		playLightingTween(museumBloom, info, {
			Intensity = settings.BloomIntensity,
			Threshold = settings.BloomThreshold or 1.1,
		})
	end
	if settings.Contrast ~= nil then
		playLightingTween(museumColor, info, {
			Contrast = settings.Contrast,
			Saturation = settings.Saturation or 0,
			TintColor = settings.TintColor or Color3.new(1, 1, 1),
		})
	end
	if settings.AtmosphereDensity ~= nil then
		playLightingTween(museumAtmosphere, info, {
			Density = settings.AtmosphereDensity,
			Color = settings.AtmosphereColor or Color3.fromRGB(200, 200, 210),
		})
	end
end

-- Лобби: ждём, пока в круге START SHIFT кто-то постоит до конца отсчёта (LobbyService).
-- Возвращает команду из круга — она и идёт на смену.
-- Блок 6: команда прилетела из хаба — круг не нужен, ждём всю команду (HubLink) и сразу в музей.
local function runLobby(): { Player }
	setLighting(Config.Lighting.Lobby)
	setPhase(Phase.Lobby, nil)
	RoleService.setConsoleEnabled(false)
	LobbyService.open()
	while true do
		if HubLink.teamPending() then
			LobbyService.takeTeam() -- круг START SHIFT закрыт, пока ждём команду из хаба
			local hubTeam = HubLink.waitForTeam()
			if #hubTeam > 0 then
				-- этап 11, U2: сложность выбрал создатель фургона в хабе
				local run = HubLink.runInfo()
				hubRun = run
				GameState.set(Attr.Difficulty, if run then run.difficulty else Config.DifficultyLevels.Default)
				return hubTeam
			end
			LobbyService.open() -- никто не долетел — лобби как обычно
		end
		if LobbyService.teamReady() then
			local team = LobbyService.takeTeam()
			if #team > 0 then
				return team
			end
			LobbyService.open() -- вся команда успела уйти с сервера — ждём заново
		end
		tick()
	end
end

local restoreAdmittedPlayers: ({ Player }) -> ()

-- День: светло, туристы, покупки. Возвращает false, если все ушли.
local Contracts = require(Server:WaitForChild("Contracts"))
local function runDay(night: number, startBanner: string?, startBannerKind: string?): boolean
	restoreAdmittedPlayers(VoteService.admitApproved()) -- кого пустили голосованием, входят с утра
	AbilityService.beginDay() -- умения готовы, у техника снова есть датчик
	ExhibitService.returnAll()
	HeistFx.resetForDay() -- следы воров убраны: витрины, дыры в полу, дыра в стеклянном потолке
	BlackoutService.reset() -- утром свет снова есть
	setLighting(Config.Lighting.Day)
	MapBuilder.setDayLights(map, true) -- днём горят люстры
	GameState.set(Attr.NightNumber, night)
	local length = daySeconds(night)
	resetDayReady()
	dayStartedAt = now()
	setPhase(Phase.Day, length)
	syncDayReady()
	RoleService.setConsoleEnabled(true)
	TrapService.beginDay()
	ScoreService.beginDay()
	Contracts.beginDay(night)
	if night == 1 then
		AnalyticsService.customForPlayers(RoleService.participants(), "FirstDayStarted", 1)
	elseif night == 2 then
		AnalyticsService.customForPlayers(RoleService.participants(), "SecondDayStarted", 1)
	end
	local counts: { [string]: number } = {}
 local busiest = 0
 for _, item in ExhibitService.list() do
  if not item.isMain and GameState.isHallOpen(item.hall) then
   counts[item.hall] = (counts[item.hall] or 0) + 1
   busiest = math.max(busiest, counts[item.hall])
  end
 end
 local bonus = 0
 for _, player in RoleService.participants() do
  local role = GameState.roleOf(player)
  if role == "Guide" then bonus += 4 end
  if role == "Curator" then bonus += math.min(4, busiest) end
 end
 TouristService.beginDay(ExhibitService.totalAppeal(), length, bonus)
	WingService.setDayActive(true)
	HallService.setDayActive(true)
	ExhibitService.setDayActive(true)
	CameraService.setDayActive(true)
	ArmoryService.setDayActive(true)
	ShopService.setDayActive(true)
	bannerRemote:FireAllClients(startBanner or ("DAY %d"):format(night), startBannerKind or "info")
	if night == 1 then
		local weeklyId = GameState.weeklyEventId(os.time())
		GameState.set(Attr.WeeklyEvent, weeklyId)
		local weeklyInfo = GameState.weeklyEventInfo(weeklyId)
		if weeklyInfo then
			task.delay(Config.WeeklyEvents.RunBannerDelay, function()
				if GameState.phase() == Phase.Day and GameState.get(Attr.NightNumber) == 1 and anyoneLeft() then
					bannerRemote:FireAllClients(("WEEKLY EVENT: %s - %s"):format(tostring(weeklyInfo.Title), tostring(weeklyInfo.Rule)), "info")
				end
			end)
		end
	end
	Audio.startMusic(Config.Sounds.DayMusic)
	local closing = false
	local touristsGone = false
	while GameState.secondsLeft() > 0 do
		Contracts.offer()
		if not anyoneLeft() then
			resetDayReady()
			return false
		end
		syncDayReady()
		-- За 10 секунд до ночи музей закрывается: туристы идут к выходу, а не пропадают с наступлением ночи
		if not daySkipTriggered and not closing and GameState.secondsLeft() <= Config.Tourists.LeaveBeforeNightSeconds then
			closing = true
			TouristService.closeMuseum()
			bannerRemote:FireAllClients("THE MUSEUM IS CLOSING", "info")
		end
		-- За секунду до ночи все, кто не успел выйти, плавно тают (этап 5, блок E): к ночи туристов нет
		if not daySkipTriggered and not touristsGone and GameState.secondsLeft() <= Config.Tourists.FadeBeforeNightSeconds then
			touristsGone = true
			TouristService.fadeAll()
		end
		tick()
	end
	resetDayReady()
	return true
end

-- Ночь. Возвращает: survived (картина на месте), aborted (все ушли).
local played: { [string]: number } = {}
local perfect = true
local function runNight(night: number): (boolean, boolean)
	Contracts.dusk()
	TouristService.endDay()
	WingService.setDayActive(false)
	HallService.setDayActive(false)
	ExhibitService.setDayActive(false)
	CameraService.setDayActive(false)
	ArmoryService.setDayActive(false)
	ShopService.setDayActive(false)
	setLighting(Config.Lighting.Night)
	MapBuilder.setDayLights(map, false) -- ночью только дежурные лампы и фонарики
	local nightTwist = pickNightTwist(night)
	GameState.set(Attr.NightTwist, nightTwist)
	if nightTwist == "ThickFog" then
		local fog = Config.NightTwists.List.ThickFog
		playLightingTween(museumAtmosphere, TweenInfo.new(2.2, Enum.EasingStyle.Sine), {
			Density = fog.FogDensity,
			Haze = fog.FogHaze,
		})
	else
		museumAtmosphere.Haze = 0.6
	end
	local length = nightSeconds(night)
	GameState.set(Attr.NightStartedAt, now())
	setPhase(Phase.Night, length)
	TrapService.beginNight()
	RoleService.gatherAtPainting() -- ночь начинается: все охранники у Моны Лизы
	RoleService.beginNight() -- у всех на смене фонарик включён (этап 7, L1)
	AbilityService.beginNight()
	local participants = RoleService.participants()
	ScoreService.beginNight(participants)
	if night == 1 then
		for _, guard in participants do
			local spent = tonumber(guard:GetAttribute(GameState.PlayerAttr.RunSpent)) or 0
			AnalyticsService.custom(guard, if spent > 0 then "FirstDayContributed" else "FirstDayNoPurchase", 1)
		end
		AnalyticsService.funnelStepForPlayers(participants, Config.Analytics.Funnel.Night1Started)
	end
	Audio.startMusic(Config.Sounds.NightMusic)

	local survived, aborted, monaLisaEscaped = true, false, false
	local escapedConnection = ThiefService.Escaped.Event:Connect(function()
		survived = false
		monaLisaEscaped = true
	end)
	-- Грабитель налёта вынес Мону Лизу — тоже конец (блок 4)
	local robberConnection = RobberService.Escaped.Event:Connect(function()
		survived = false
		monaLisaEscaped = true
	end)
	ThiefService.beginNight(night)
	RobberService.beginNight()
	WaveService.beginNight(#participants, night, length) -- волны воров и их планы
	if WaveService.allowEvent() then EventService.beginNight(night, length) end -- события ночи (этап 7, M2)
	CatchService.beginNight(night) -- кнопки Check ID на охранниках (с ночи Фальшивого охранника)
	GateService.beginNight() -- все решётки подняты, перезарядки сброшены (блок R2)
	bannerRemote:FireAllClients(("NIGHT %d"):format(night), "danger")

	local danger = false
	local dangerCheckedAt = 0
 local clearAt: number? = nil
 perfect = true
 local loss = ExhibitService.Lost.Event:Connect(function(exhibit)
  if perfect then
   for _, player in RoleService.participants() do
    if GameState.roleOf(player) == "Keeper" then
     local item = (Config.Exhibits.Kinds :: any)[exhibit.id]
     if item then
      local refund = math.floor(item.Price / 2)
      ScoreService.addIncome(refund, true)
      bannerRemote:FireAllClients(("INSURANCE  +$%d"):format(refund), "info")
     end
     break
    end
   end
  end
  perfect = false
 end)
	GameState.set(Attr.Danger, false)

	while survived and GameState.secondsLeft() > 0 do
		if not anyoneLeft() then
			aborted = true
			break
		end
		if HealthService.allDown() then
			-- Лежат все охранники: грабители забирают всё, игра проиграна (блок 4)
			survived = false
			bannerRemote:FireAllClients("ALL GUARDS ARE DOWN!", "danger")
			break
		end
		local t = now()
		if WaveService.isClear() and not EventService.pending() then
   clearAt = clearAt or t
   if t - (clearAt :: number) >= 5 then break end
  else
   clearAt = nil
  end
  if t - dangerCheckedAt >= Config.Sounds.DangerCheckSeconds then
			dangerCheckedAt = t
			local nextDanger = isDangerNearExit()
			if nextDanger ~= danger then
				danger = nextDanger
				GameState.set(Attr.Danger, danger)
			end
		end
		tick()
	end

	GameState.set(Attr.Danger, false)
	GameState.set(Attr.NightTwist, "")
	museumAtmosphere.Haze = 0.6

	loss:Disconnect()
	Contracts.dawn(survived and not aborted)
 escapedConnection:Disconnect()
	robberConnection:Disconnect()
	CatchService.endNight()
	GateService.endNight()
	EventService.endNight()
	WaveService.endNight()
	RobberService.endNight()
	ThiefService.endNight()
	BlackoutService.reset()
	HealthService.endNight() -- кто пролежал до утра, встаёт
	AbilityService.endNight() -- датчики убираются, собаки успокаиваются
	WeaponService.endNight() -- оружие из рук
	Audio.stopMusic()
	if not aborted then
		local activeGuards = RoleService.participants()
		local nightField = { [Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = ("Night%d"):format(night) }
		if monaLisaEscaped then
			AnalyticsService.customForPlayers(activeGuards, Config.Analytics.Custom.MonaLisaStolen, night, nightField)
		end
		if not survived then
			AnalyticsService.customForPlayers(activeGuards, Config.Analytics.Custom.NightLost, night, nightField)
		elseif night == 1 then
			AnalyticsService.funnelStepForPlayers(activeGuards, Config.Analytics.Funnel.Night1Survived)
		elseif night == 3 then
			AnalyticsService.funnelStepForPlayers(activeGuards, Config.Analytics.Funnel.Night3Survived)
		end
	end
	return survived, aborted
end

-- Итог ночи. Конец забега (картину вынесли) — экран GAME OVER с кнопками Play again / Lobby (блок 6):
-- возвращает тех, кто нажал Play again (с ними сразу новый забег), остальные идут в лобби.
local function runResults(survived: boolean, night: number): { Player }
	RoleService.closeAllViews()
	local gameOver = not survived
	setPhase(Phase.Results, if gameOver then Config.GameOver.ChoiceSeconds else Config.Phases.ResultsSeconds)
	-- Был ли этой ночью налёт (достижение Raid Survivor)
	local raided = table.find(WaveService.usedPlans(), Config.Raid.Title) ~= nil
	if survived and raided then
		local nightField = { [Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = ("Night%d"):format(night) }
		AnalyticsService.customForPlayers(RoleService.participants(), Config.Analytics.Custom.RaidSurvived, night, nightField)
	end
	local results = ScoreService.finish(survived, raided, perfect)
 local ids = {}
 for _, player in RoleService.participants() do
  table.insert(ids, player.UserId)
  local key = tostring(player.UserId)
  if survived then played[key] = (played[key] or 0) + 1 end
 end
 local teamKey = "team/" .. RecordStore.teamKey(ids)
 if survived then played[teamKey] = (played[teamKey] or 0) + 1 end
	local countsForRecords = Difficulty.countsForRecords(GameState.get(Attr.Difficulty))
	local nightsSurvived = if survived then night else night - 1
	if not survived then
		if countsForRecords then
			bestNights = math.max(bestNights, nightsSurvived)
			GameState.set(Attr.BestNights, bestNights)
			-- Рекорд команды — на общую доску рекордов в хабе (блок 6; в Studio не пишется)
			RecordStore.submitAsync(ids, played[teamKey] or 0, GameState.get(Attr.Difficulty))
		end
		RecordStore.addArrestsAsync(ScoreService.flushRunArrests())
	end
	-- Личный рекорд каждого (этап 6, блок H2): на GAME OVER — «1 night to beat your record!» (Easy не считается)
	results.personalBest = if gameOver then ProgressService.runEnded(RoleService.participants(), played, countsForRecords) else nil
	results.played = played
 results.perfect = perfect and survived
 results.night = night
	results.gameOver = not survived
	results.nightsSurvived = nightsSurvived
	results.best = bestNights
	results.plans = WaveService.usedPlans() -- «Thieves used: …» — единственная подсказка о планах воров
	results.choice = gameOver -- кнопки Play again / Lobby
	-- Сундук после пережитой ночи (этап 6, блок H2): только бесплатно, случай считает сервер
	resultsRemote:FireAllClients(results)
	if gameOver then
		return HubLink.runGameOverChoice(RoleService.participants(), nightsSurvived)
	end
	while GameState.secondsLeft() > 0 do
		tick()
	end
	return {}
end

-- Конец забега: всех обратно в комнату охраны, музей с нуля.
local function finishRun()
	RecordStore.addArrestsAsync(ScoreService.flushRunArrests())
	Audio.stopMusic()
	VoteService.setRunActive(false)
	Contracts.dusk()
	TouristService.endDay()
	WingService.setDayActive(false)
	WingService.reset() -- новый забег: снова открыт только центр
	HallService.setDayActive(false)
	HallService.reset()
	CameraService.setDayActive(false)
	CameraService.reset() -- остаётся только бесплатная камера на Мону Лизу
	ArmoryService.setDayActive(false)
	ShopService.setDayActive(false)
	EventService.resetRun()
	WaveService.endNight()
	RobberService.endNight()
	RobberService.resetRun()
	AbilityService.resetRun()
	ThiefService.endNight()
	GateService.endNight()
	HeistFx.resetForDay()
	BlackoutService.reset()
	TrapService.clear()
	RoleService.endRound()
	RoleService.setConsoleEnabled(false)
	ExhibitService.setDayActive(false)
	ExhibitService.reset()
	Purchase.clearBackers()
	-- Класс на пробу (этап 6, блок H1) — только на один забег: снова Patrol, если так и не купил
	for _, player in Players:GetPlayers() do
		local trial = player:GetAttribute(GameState.PlayerAttr.TrialClass)
		if typeof(trial) == "string" and trial ~= "" then
			player:SetAttribute(GameState.PlayerAttr.TrialClass, "")
			if GameState.roleOf(player) == trial and not ProfileStore.owns(player, trial) then
				player:SetAttribute(GameState.PlayerAttr.Role, Config.Classes.Default)
			end
		end
	end -- вклады в недокупленное забыты: в новом забеге всё с нуля
	table.clear(pendingMoney)
	table.clear(pendingGear)
	setLighting(Config.Lighting.Lobby)
	MapBuilder.setDayLights(map, false)
	GameState.set(Attr.NightNumber, 0)
	GameState.set(Attr.Danger, false)
	GameState.set(Attr.NightTwist, "")
	museumAtmosphere.Haze = 0.6
end

---------------------------------------------------------------- сохранение забега (этап 11, U4, решение 135)

-- Всё, что сохраняется: ночь, сложность, деньги, крылья, залы, экспонаты, камеры, сетки, сигнализация, вещи.
-- Сломанные камеры, воров и туристов не сохраняем.
local function snapshotRun(night: number): RunSave.Data
	local money = table.clone(pendingMoney)
 local gear = table.clone(pendingGear)
	for _, player in RoleService.participants() do
		local key = tostring(player.UserId)
		money[key] = math.max(0, math.floor(tonumber(player:GetAttribute(GameState.PlayerAttr.Money)) or 0))
		gear[key] = WeaponService.snapshot(player)
	end
	local deposits = {}
 deposits.SharedRemainder = ScoreService.remainder()
 WingService.saveDeposits(deposits)
 HallService.saveDeposits(deposits)
 ExhibitService.saveDeposits(deposits)
 CameraService.saveDeposits(deposits)
 TrapService.saveDeposits(deposits)
 local lasers, alarm = TrapService.snapshot()
	return {
		version = 0, -- RunSave.save ставит свою
		night = night,
		difficulty = tostring(GameState.get(Attr.Difficulty) or Config.DifficultyLevels.Default),
		savedAt = 0,
		money = money,
		deposits = deposits,
  participation = table.clone(played),
		wings = WingService.snapshot(),
		halls = HallService.snapshot(),
		exhibits = ExhibitService.snapshot(),
		cameras = CameraService.snapshot(),
		lasers = lasers,
		alarm = alarm,
		gear = gear,
	}
end

-- Начало дня после пережитой ночи: сохранить в слот создателя (запись — в фоне, снимок — сейчас).
local function saveRun(night: number)
	if saveOwner == 0 then
		return
	end
	local owner = saveOwner
	local data = snapshotRun(night)
	if not RunSave.save(owner, data) then
  bannerRemote:FireAllClients("Checkpoint not saved", "danger")
 end
end

local function restoreSavedPlayer(player: Player, deferGear: boolean)
	local key = tostring(player.UserId)
	local money = pendingMoney[key]
	local gear = pendingGear[key]
	pendingMoney[key] = nil
	pendingGear[key] = nil
	if money ~= nil then
		player:SetAttribute(GameState.PlayerAttr.Money, math.max(0, math.floor(tonumber(money) or 0)))
	end
	if gear == nil then
		return
	end
	if deferGear then
		task.spawn(function()
			task.wait() -- InRound только что включился и WeaponService очистил вещи — свои ставим после
			if player.Parent and RoleService.isParticipant(player) then
				WeaponService.restore(player, gear)
			end
		end)
	else
		WeaponService.restore(player, gear)
	end
end

restoreAdmittedPlayers = function(admitted: { Player })
	if next(pendingMoney) == nil and next(pendingGear) == nil then
		return
	end
	for _, player in admitted do
		if player.Parent then
			restoreSavedPlayer(player, true)
		end
	end
end

-- CONTINUE: музей как в сохранении, до первого дня. Возвращает ночь и стартовую надпись (1 — новая игра).
-- Деньги игрока, которого нет в сохранении, — $0 (ScoreService.beginRun уже обнулил).
local function restoreRun(participants: { Player }): (number, string?, string?)
	table.clear(pendingMoney)
	table.clear(pendingGear)
	local ok, data = RunSave.load(saveOwner)
	if not data then
		saveOwner = 0
		return 1, if ok then "Save missing - practice only" else "Load failed - practice only. Your save is safe.", "danger"
	end
	GameState.set(Attr.Difficulty, data.difficulty)
	WingService.restore(data.wings)
	HallService.restore(data.halls)
	ExhibitService.restore(data.exhibits)
 if data.deposits then
  ScoreService.restoreRemainder(data.deposits.SharedRemainder)
  WingService.restoreDeposits(data.deposits)
  HallService.restoreDeposits(data.deposits)
  ExhibitService.restoreDeposits(data.deposits)
 end
	CameraService.restore(data.cameras)
	TrapService.restore(data.lasers, data.alarm)
 if data.deposits then
  CameraService.restoreDeposits(data.deposits)
  TrapService.restoreDeposits(data.deposits)
 end
 for key, count in data.participation or {} do
  if typeof(count) == "number" then played[key] = math.clamp(math.floor(count), 0, data.night - 1) end
 end
	pendingMoney = table.clone(data.money)
	pendingGear = table.clone(data.gear)
	task.wait() -- InRound только что включился и WeaponService очистил вещи — свои ставим после
	for _, player in participants do
		if player.Parent then
			restoreSavedPlayer(player, false)
		end
	end
	return data.night, ("CONTINUE - NIGHT %d"):format(data.night), "info"
end

local playAgain: { Player } = {} -- кто нажал Play again: с ними новый забег без лобби (блок 6)
while true do
	local team: { Player } = {}
	for _, player in playAgain do
		if player.Parent then
			table.insert(team, player)
		end
	end
	playAgain = {}
	if #team == 0 then
		hubRun = nil
		team = runLobby()
		saveOwner = if hubRun then hubRun.saveOwner else 0 -- Play again — тот же слот, новая игра
	end
	local participants = RoleService.startRound(team)
	GameState.set(Attr.WeeklyEvent, GameState.weeklyEventId(os.time()))
	GameState.set(Attr.NightTwist, "")
	lastNightTwist = nil
	table.clear(played)
 ScoreService.beginRun(participants)
	VoteService.setRunActive(true)
	local startNight = 1
	local startBanner: string? = nil
	local startBannerKind: string? = nil
	if hubRun and hubRun.mode == "Continue" and saveOwner ~= 0 then
		startNight, startBanner, startBannerKind = restoreRun(participants)
	elseif saveOwner ~= 0 then
		RunSave.clear(saveOwner) -- NEW GAME: старое сохранение пропадает (окно фургона предупреждало)
	end
	hubRun = nil
	local night = startNight - 1
	while true do
		night += 1
		if night > startNight then
			saveRun(night) -- этап 11, U4: сохраняемся в начале каждого дня после пережитой ночи
		end
		if not runDay(night, if night == startNight then startBanner else nil, if night == startNight then startBannerKind else nil) then
			break
		end
		local survived, aborted = runNight(night)
		if aborted then
			break
		end
		if not survived and saveOwner ~= 0 then
			RunSave.clear(saveOwner) -- конец игры стирает сохранение до телепорта Lobby в runResults
		end
		local again = runResults(survived, night)
		if not survived then
			playAgain = again
			break
		end
	end
	finishRun()
end
