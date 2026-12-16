--!strict
-- События ночи (этап 7, задание M2, решение 93):
--   • с 3-й ночи — одно случайное событие за ночь между 25% и 65% длины ночи;
--   • не повторяет событие прошлой ночи (если доступно больше одного);
--   • если идёт блэкаут (BlackoutService), ждёт его окончания;
--   • Storm (10 сек): камеры не работают («NO SIGNAL»), молнии, гром, дождь, тряска, баннер «STORM! CAMERAS DOWN»;
--   • FalseAlarm (15 сек): фальшивый Карманник только на клиентах с ViewingCameras = true, у оператора «MOTION DETECTED: <ЗАЛ>»;
--   • GoldenThief: золотой Карманник от WaveService (×1,35 скорость, ×3 долларов, +1 💎 за арест), баннер «GOLDEN THIEF!».

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Server = script.Parent
local BlackoutService = require(Server:WaitForChild("BlackoutService"))
local CameraService = require(Server:WaitForChild("CameraService"))
local ModelLibrary = require(Server:WaitForChild("ModelLibrary"))
local RoleService = require(Server:WaitForChild("RoleService"))
local ThiefKinds = require(Server:WaitForChild("ThiefKinds"))
local ThiefService = require(Server:WaitForChild("ThiefService"))
local WaveService = require(Server:WaitForChild("WaveService"))

local Attr = GameState.Attr
local EventsCfg = Config.Events

local EventService = {}

local random = Random.new()
local bannerRemote = Remotes.get(Remotes.Names.Banner)

local cameraPoints: { BasePart } = {}
local active = false
local thread: thread? = nil
local lastEvent: string? = nil

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function clearEventAttrs()
	GameState.set(Attr.NightEvent, "")
	GameState.set(Attr.NightEventEndsAt, 0)
	GameState.set(Attr.NightEventHall, "")
end

-- Копия модели Карманника в ReplicatedStorage (не в Workspace): её клонируют только клиенты с ViewingCameras = true.
local function ensureFakeTemplate()
	local modelName = EventsCfg.List.FalseAlarm.ModelName
	local existing = ReplicatedStorage:FindFirstChild(modelName)
	if existing then
		return
	end
	local model = ThiefKinds.build("Pickpocket")
	if not model then
		warn("[EventService] Не удалось собрать шаблон фальшивого вора для FalseAlarm")
		return
	end
	model.Name = modelName
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	ModelLibrary.setCollisionGroup(model, ModelLibrary.Groups.Thieves)
	model:SetAttribute(GameState.ThiefAttr.FakeAlarm, true)
	model:SetAttribute(GameState.NpcAttr.AnimState, GameState.ThiefAnim.Sneak)
	model.Parent = ReplicatedStorage
end

-- Открытый зал, в котором сейчас работает хотя бы одна камера (чтобы фальшивого вора можно было увидеть).
local function pickAlarmHall(): string
	local halls: { string } = {}
	local seen: { [string]: boolean } = {}
	for _, point in cameraPoints do
		if CameraService.isWorking(point) then
			local rawHall = point:GetAttribute(GameState.CameraAttr.Hall)
			local hall = if typeof(rawHall) == "string" and rawHall ~= "" then rawHall else GameState.Hall.Main
			if GameState.isHallOpen(hall) and not seen[hall] then
				seen[hall] = true
				table.insert(halls, hall)
			end
		end
	end
	if #halls > 0 then
		return halls[random:NextInteger(1, #halls)]
	end
	return GameState.Hall.Main
end

type EventCandidate = {
	name: string,
	weight: number,
	duration: number,
}

local function pickEvent(night: number): EventCandidate?
	local eligible: { EventCandidate } = {}
	for name, entry in EventsCfg.List :: { [string]: { [string]: any } } do
		local weight = tonumber(entry.Weight) or 0
		local fromNight = tonumber(entry.FromNight) or 1
		if entry.Enabled ~= false and weight > 0 and night >= fromNight then
			table.insert(eligible, {
				name = name,
				weight = weight,
				duration = tonumber(entry.Duration) or 0,
			})
		end
	end
	if #eligible == 0 then
		return nil
	end

	local pool: { EventCandidate } = {}
	for _, item in eligible do
		if #eligible == 1 or item.name ~= lastEvent then
			table.insert(pool, item)
		end
	end
	if #pool == 0 then
		pool = eligible
	end

	local totalWeight = 0
	for _, item in pool do
		totalWeight += item.weight
	end
	if totalWeight <= 0 then
		return pool[1]
	end
	local roll = random:NextNumber() * totalWeight
	local acc = 0
	for _, item in pool do
		acc += item.weight
		if roll <= acc then
			return item
		end
	end
	return pool[#pool]
end

local function waitWhileActive(seconds: number)
	local endsAt = now() + seconds
	while active and now() < endsAt do
		task.wait(math.min(EventsCfg.BlackoutPollSeconds, math.max(0.05, endsAt - now())))
	end
end

local function runStorm(duration: number)
	local length = math.max(1, duration)
	GameState.set(Attr.NightEventHall, "")
	GameState.set(Attr.NightEvent, "Storm")
	GameState.set(Attr.NightEventEndsAt, now() + length)
	bannerRemote:FireAllClients("STORM! CAMERAS DOWN", "danger")
	waitWhileActive(length)
	if active then
		clearEventAttrs()
	end
end

local function runFalseAlarm(duration: number)
	local length = math.max(1, duration)
	local hall = pickAlarmHall()
	GameState.set(Attr.NightEventHall, hall)
	GameState.set(Attr.NightEvent, "FalseAlarm")
	GameState.set(Attr.NightEventEndsAt, now() + length)

	local text = "MOTION DETECTED: " .. GameState.hallTitle(hall)
	for _, player in RoleService.participants() do
		if GameState.roleOf(player) == GameState.Role.Operator then
			bannerRemote:FireClient(player, text, "danger")
		end
	end

	waitWhileActive(length)
	if active then
		clearEventAttrs()
	end
end

local function runGoldenThief(duration: number)
	local model = WaveService.spawnGoldenThief()
	if not model then
		return
	end
	local endsAt = if duration > 0 then now() + duration else 0
	GameState.set(Attr.NightEventHall, "")
	GameState.set(Attr.NightEvent, "GoldenThief")
	GameState.set(Attr.NightEventEndsAt, endsAt)
	bannerRemote:FireAllClients("GOLDEN THIEF!", "info")

	while active and model.Parent ~= nil and not ThiefService.isGone(model) do
		if endsAt > 0 and now() >= endsAt then
			break
		end
		task.wait(EventsCfg.BlackoutPollSeconds)
	end
	if active then
		clearEventAttrs()
	end
end

local function runPowerSurge()
	if BlackoutService.isOut() then
		return
	end
	local canManualRestore = BlackoutService.standPoint() ~= nil
	BlackoutService.cut()
	if not canManualRestore then
		waitWhileActive(Config.WeeklyEvents.AutoBlackoutSeconds)
		if active and BlackoutService.isOut() and BlackoutService.standPoint() == nil then
			BlackoutService.restore(true)
		end
	end
end

function EventService.init(map: Instance)
	table.clear(cameraPoints)
	local folder = map:FindFirstChild(MapSchema.CameraPoints)
	if folder then
		for _, child in folder:GetChildren() do
			if child:IsA("BasePart") then
				table.insert(cameraPoints, child)
			end
		end
	end
	ensureFakeTemplate()
	clearEventAttrs()
end

function EventService.beginNight(night: number, nightLength: number)
	EventService.endNight()
	local weeklyEvent = GameState.weeklyEventId(os.time())
	local chosen: EventCandidate? = nil
	if weeklyEvent == "GoldenWeek" and night >= Config.WeeklyEvents.GoldenFromNight and EventsCfg.List.GoldenThief.Enabled ~= false then
		chosen = {
			name = "GoldenThief",
			weight = 1,
			duration = tonumber(EventsCfg.List.GoldenThief.Duration) or 0,
		}
	elseif weeklyEvent == "BlackoutWeek" and night >= 2 and random:NextNumber() < Config.WeeklyEvents.BlackoutEventChance then
		chosen = {
			name = "PowerSurge",
			weight = 1,
			duration = 0,
		}
	else
		chosen = pickEvent(night)
	end
	if not chosen then
		return
	end

	active = true
	local delaySeconds = math.max(1, nightLength * random:NextNumber(EventsCfg.MinProgress, EventsCfg.MaxProgress))
	thread = task.spawn(function()
		waitWhileActive(delaySeconds)
		while active and BlackoutService.isOut() do
			task.wait(EventsCfg.BlackoutPollSeconds)
		end
		if not active then
			return
		end

		lastEvent = chosen.name
		if chosen.name == "Storm" then
			runStorm(chosen.duration)
		elseif chosen.name == "FalseAlarm" then
			runFalseAlarm(chosen.duration)
		elseif chosen.name == "GoldenThief" then
			runGoldenThief(chosen.duration)
		elseif chosen.name == "PowerSurge" then
			runPowerSurge()
		end
	end)
end

function EventService.pending(): boolean
 return thread ~= nil and coroutine.status(thread) ~= "dead"
end

function EventService.endNight()
	active = false
	if thread then
		pcall(task.cancel, thread)
		thread = nil
	end
	clearEventAttrs()
end

function EventService.resetRun()
	EventService.endNight()
	lastEvent = nil
end

return EventService
