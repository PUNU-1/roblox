--!strict
-- Общее состояние игры, которое видят все клиенты.
-- Хранится в атрибутах: ReplicatedStorage.GameState (состояние раунда) и у каждого Player.
-- Пишет только сервер, клиенты только читают.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(script.Parent:WaitForChild("Config"))

local GameState = {}

GameState.Phase = {
	Lobby = "Lobby",
	Day = "Day",
	Night = "Night",
	Results = "Results",
}

-- Классы игроков (блок 5, этап 9 S5): значение атрибута Role. Числа и умения — Config.Classes.
GameState.Role = {
	Patrol = "Patrol",
	Operator = "Operator",
	Medic = "Medic",
	Technician = "Technician",
	Scout = "Scout",
	DogHandler = "DogHandler",
	Assault = "Assault",
	Detective = "Detective",
	Keeper = "Keeper",
 Guide = "Guide",
 Engineer = "Engineer",
 Scientist = "Scientist",
 Curator = "Curator",
 Phantom = "Phantom",
 Timekeeper = "Timekeeper",

}

-- Описание класса из Config.Classes (Title, Ability, числа). nil — такого класса нет.
function GameState.classInfo(role: any): { [string]: any }?
	if typeof(role) ~= "string" or not table.find(Config.Classes.Order, role) then
		return nil
	end
	return (Config.Classes :: any)[role]
end

-- Класс игрока (если атрибута нет или он странный — класс по умолчанию).
function GameState.roleOf(player: Player): string
	local role = player:GetAttribute(GameState.PlayerAttr.Role)
	if GameState.classInfo(role) then
		return role :: string
	end
	return Config.Classes.Default
end

-- Сколько здоровья у охранника этого класса (Штурмовик — больше, Разведчик — меньше).
function GameState.maxHealthFor(player: Player): number
	local role = GameState.roleOf(player)
	if role == GameState.Role.Assault then
		return Config.Classes.Assault.AssaultHealth
	elseif role == GameState.Role.Scout then
		return Config.Classes.Scout.ScoutHealth
	end
	return Config.Health.Max
end

-- Базовая скорость шага этого класса (Разведчик быстрее на 10%).
function GameState.walkSpeedFor(player: Player): number
	if GameState.roleOf(player) == GameState.Role.Scout then
		return Config.Players.WalkSpeed * Config.Classes.Scout.SpeedBonus
	end
	return Config.Players.WalkSpeed
end

-- Сколько аптечек может нести охранник этого класса (Медик — до 3).
function GameState.maxMedkitsFor(player: Player): number
	if GameState.roleOf(player) == GameState.Role.Medic then
		return Config.Classes.Medic.MedkitMaxCarry
	end
	return Config.Weapons.Medkit.MaxCarry
end

-- Отдача оружия у этого класса (Штурмовик — меньше): множитель.
function GameState.recoilFor(player: Player): number
	if GameState.roleOf(player) == GameState.Role.Assault then
		return Config.Classes.Assault.AssaultRecoil
	end
	return 1
end

-- Атрибуты собаки кинолога (модель в Workspace.Dogs, блок 5). Пишет сервер, двигают собаку клиенты.
GameState.DogAttr = {
	Owner = "Owner", -- number, UserId хозяина
	SpawnPivot = "SpawnPivot", -- CFrame, где сервер поставил модель (от него клиенты считают положение деталей)
	PartCount = "PartCount", -- number, сколько деталей в модели (клиент ждёт, пока придут все)
	Alert = "Alert", -- boolean, рядом вор: собака смотрит на него, над ней «!» (вор — ObjectValue Target)
	BarkAt = "BarkAt", -- number, когда собака гавкнула (workspace:GetServerTimeNow())
}

-- Атрибуты датчика движения техника (модель в Workspace.Sensors, блок 5).
GameState.SensorAttr = {
	Owner = "Owner", -- number, UserId техника
	PlacedAt = "PlacedAt", -- number, когда поставили (анимация раскладывания)
	PingAt = "PingAt", -- number, когда рядом прошёл вор: писк и стрелка у всей охраны
	Radius = "Radius", -- number, докуда видит
}

-- Атрибуты экспоната (этап 9, S5: сейф Хранителя).
GameState.ExhibitAttr = {
	SafeUntil = "SafeUntil", -- number, до какого времени экспонат защищён сейфом (0 — нет)
}

-- Атрибуты круга-команды в хабе (Map.TeamPads.TeamPadN, блок 6). Пишет сервер (PadService), клиенты показывают.
GameState.PadAttr = {
	Index = "Index", -- number, номер круга 1..5
	Team = "Team", -- string, UserId команды через запятую, по порядку входа (первый — создатель)
	Access = "Access", -- string, кто может войти: "Everyone" | "Friends" | "OnlyMe" (этап 11, U3)
	Seats = "Seats", -- number, сколько мест ждёт фургон (1–5)
	Difficulty = "Difficulty", -- string, сложность забега (Easy | Normal | Hard)
	Mode = "Mode", -- string, "New" | "Continue"
	SaveNight = "SaveNight", -- number, CONTINUE: с какой ночи (0 — новая игра)
	EndsAt = "EndsAt", -- number, когда кончится отсчёт (workspace:GetServerTimeNow()); 0 — отсчёта нет
	State = "State", -- string, GameState.PadState
	Message = "Message", -- string, надпись на табличке («Teleport works only in the published game»)
}

GameState.PadState = {
	Creating = "Creating",
	Open = "Open", -- ждёт игроков, идёт отсчёт
	Launching = "Launching", -- команда телепортируется
	Blocked = "Blocked", -- телепорт не работает (Studio) или не удался: надпись, потом снова Open
}

-- Команда круга хаба из атрибута Team: список UserId.
function GameState.padTeam(pad: Instance): { number }
	local ids = {}
	local text = pad:GetAttribute(GameState.PadAttr.Team)
	if typeof(text) == "string" then
		for piece in string.gmatch(text, "-?%d+") do
			table.insert(ids, tonumber(piece) :: number)
		end
	end
	return ids
end

-- Атрибуты модели NPC (вор, турист): сервер пишет, что он сейчас делает, клиенты по этому двигают руки и ноги.
GameState.NpcAttr = {
	AnimState = "AnimState", -- string, одна из GameState.ThiefAnim или GameState.TouristAnim
	AnimStateAt = "AnimStateAt", -- number, workspace:GetServerTimeNow(), когда началось это состояние
}

GameState.ThiefAnim = {
	Idle = "Idle", -- стоит и оглядывается (голова и плечи влево-вправо)
	Sneak = "Sneak", -- крадётся к экспонату на цыпочках
	Run = "Run", -- убегает от охранника или загораживает путь
	Steal = "Steal", -- оглядывается и снимает экспонат
	Carry = "Carry", -- несёт экспонат над головой
	Arrest = "Arrest", -- руки вверх, потом руки вперёд в наручники
	-- блок 3
	Kick = "Kick", -- пинает витрину (шумит, чтобы выманить охрану)
	Hold = "Hold", -- присел и ждёт во входном холле, выглядывает
	Stomp = "Stomp", -- Громила: тяжёлая походка вразвалку
	Punch = "Punch", -- Громила: замах и удар правой
	Smash = "Smash", -- Громила: бьёт витрину двумя руками сверху
	Prowl = "Prowl", -- Тень: крадётся на полусогнутых
	Climb = "Climb", -- Шахтёр вылезает из дыры, Стекольщик лезет вверх по верёвке
	Rappel = "Rappel", -- Стекольщик спускается на верёвке
	Cut = "Cut", -- Стекольщик на коленях режет круг в стекле
	Work = "Work", -- Светорез возится у щитка с кусачками
	Patrol = "Patrol", -- Фальшивый охранник: спокойно ходит и стоит, руки за спиной
	-- блок 4
	Stunned = "Stunned", -- шокер: упал на спину, дёргается, звёздочки
	-- грабители налёта (у модели атрибут RobberGun: "Pistol" | "Rifle" | "" — у хватальщика дубинка)
	Advance = "Advance", -- бежит к укрытию, оружие у груди
	Aim = "Aim", -- целится и стреляет (выглянул из-за укрытия)
	Cover = "Cover", -- сидит за укрытием, оружие стволом вверх, выглядывает
	Throw = "Throw", -- кидает дымовую шашку
	Strike = "Strike", -- удар дубинкой (хватальщик) или прикладом (стрелок)
	Surrender = "Surrender", -- сдался: руки вверх
	Knockout = "Knockout", -- «убит»: упал на спину со звёздочками
	-- блок R: поимка
	Tackled = "Tackled", -- сбит толчком: лежит лицом вниз и барахтается, его арестовывают одним нажатием (решение 121)
	Hide = "Hide", -- блок R3: прячется за укрытием, присев, выглядывает
	Startled = "Startled", -- блок R3: фонарик в лицо — вздрогнул и замер
}

-- Атрибуты модели вора (пишет сервер).
GameState.ThiefAttr = {
	Kind = "ThiefKind", -- string, вид вора (Config.ThiefTypes)
	Disguise = "Disguise", -- string?, Фальшивый охранник: чей ник у него над головой (пока он не схватил экспонат)
	Robber = "Robber", -- boolean, грабитель налёта (блок 4): в него попадают пули
	RobberRole = "RobberRole", -- string, "Gunner" | "Grabber"
	Surrendered = "Surrendered", -- boolean, сдался полиции: руки вверх
	CarrySmall = "CarrySmall", -- boolean?, несёт маленький экспонат под мышкой (иначе — над головой)
	ArrestedBy = "ArrestedBy", -- number?, UserId охранника, который арестовал (этап 7, L3: только он видит «+$...»)
	Golden = "Golden", -- boolean?, золотой вор события ночи (этап 7, M2)
	FakeAlarm = "FakeAlarm", -- boolean?, клиентский фальшивый вор ложной тревоги (этап 7, M2)
	-- блок R: наручники (пишет CatchService, стирают ThiefService и RobberService, когда вор встал)
	CuffTaps = "CuffTaps", -- number?, сколько раз уже нажали «наручники» (Config.Catch.CuffTaps — арест)
	CuffStartedAt = "CuffStartedAt", -- number?, время сервера первого нажатия (окно Config.Catch.CuffWindow)
	VanishUntil = "VanishUntil", -- number?, Тень почти невидима до этого времени (блок R3; рисуют клиенты)
	-- блок R4: арест
	ArrestReward = "ArrestReward", -- number?, сколько долларов получил тот, кто заковал (с бонусом серии)
	Plea = "Plea", -- string?, что кричит вор в наручниках (пузырь над головой)
	PoliceAt = "PoliceAt", -- number?, время сервера: полиция забирает вора (сине-красная вспышка, потом его нет)
}

-- Залы музея. Главный (центр, коридоры, входные холлы) открыт всегда,
-- 4 зала по углам открываются за деньги (вскладчину).
GameState.Hall = {
	Main = "Main",
	Sculptures = "Sculptures",
	Dinosaurs = "Dinosaurs",
	Jewelry = "Jewelry",
	Space = "Space",
}

-- Залы за деньги по порядку цены (для подсказок и проверок).
GameState.PaidHalls = { "Sculptures", "Dinosaurs", "Jewelry", "Space" }

-- Крылья (этап 5, блок B): коридор + входной холл стороны. Покупаются (WingService); открыто ли — тот же атрибут
-- «зал открыт» (HallOpen_WingSouth), поэтому пол, камеры и входы крыла работают через GameState.isHallOpen.
GameState.Wings = {
	South = "WingSouth",
	West = "WingWest",
	North = "WingNorth",
	East = "WingEast",
}
GameState.WingOrder = { "WingSouth", "WingWest", "WingNorth", "WingEast" }
function GameState.isWing(name: any): boolean
	return typeof(name) == "string" and table.find(GameState.WingOrder, name) ~= nil
end
-- Зал угла открывается только из своего крыла: купить зал можно, когда крыло открыто.
GameState.HallWing = {
	Sculptures = "WingSouth",
	Dinosaurs = "WingWest",
	Jewelry = "WingNorth",
	Space = "WingEast",
}

-- Атрибуты точек входа (Map.Entrances): у двери центра и у наружной двери крыла.
GameState.EntranceAttr = {
	UntilWing = "UntilWing", -- string, крыло: вход работает, пока оно закрыто (дверь центра)
	HoldInside = "HoldInside", -- number, на сколько стадов за дверью воры ждут (иначе Config.Waves.Smart.HoldInside)
	HoldSpread = "HoldSpread", -- number, разброс места ожидания вбок
	DoorPoint = "DoorPoint", -- Vector3, середина двери этого входа на полу (этап 5, блок E: туристы уходят за неё)
	DoorOutward = "DoorOutward", -- Vector3, направление из музея наружу через эту дверь (по полу, длина 1)
}

-- Работает ли сейчас вход (точка в Map.Entrances): его зал открыт, а крыло, пока закрыто которое он работает, — закрыто.
function GameState.isEntranceOpen(marker: Instance): boolean
	local untilWing = marker:GetAttribute(GameState.EntranceAttr.UntilWing)
	if typeof(untilWing) == "string" and GameState.isHallOpen(untilWing) then
		return false
	end
	return GameState.isHallOpen(marker:GetAttribute("Hall"))
end

-- Атрибуты точки камеры (Map.CameraPoints.CameraN). Пишет только сервер.
GameState.CameraAttr = {
	Index = "Index", -- number, номер камеры (1..N)
	Hall = "Hall", -- string, зал: камера закрытого зала не работает
	Owned = "Owned", -- boolean, камера куплена (первая — бесплатная)
	Broken = "Broken", -- boolean, сломал вор-взломщик
	DisabledUntil = "DisabledUntil", -- number?, время сервера, до которого камеру временно выключил босс (S11)
	StandPoint = "StandPoint", -- Vector3, где на полу встаёт взломщик, чтобы сломать камеру
}

-- Атрибуты двери, которая открывается сама (Map.Doors): сервер решает, клиенты двигают створки.
GameState.DoorAttr = {
	Open = "Open", -- boolean, у модели двери
	SlideX = "SlideX", -- number, у створки: на сколько она сдвигается вдоль своей оси X, когда дверь открыта
	Wing = "Wing", -- string, у двери центра (этап 5, блок B): крыло куплено — дверь открыта всегда (арка)
}

-- Атрибуты модели решётки (Map.Gates, блок R2). Пишет MapBuilder (Side, Kind, Camera) и GateService (остальное).
GameState.GateAttr = {
	Side = "Side", -- string, сторона: "South" | "West" | "North" | "East"
	Kind = "Kind", -- string, "Center" — в двери центра, "Outer" — в наружной двери крыла
	Camera = "Camera", -- number, из вида какой камеры её опускают
	Closed = "Closed", -- boolean, решётка опущена (твёрдая)
	Pending = "Pending", -- boolean, оператор нажал, решётка ждёт, пока из проёма уйдут
	ClosedUntil = "ClosedUntil", -- number, время сервера, когда поднимется
	ReadyAt = "ReadyAt", -- number, время сервера, когда её снова можно опустить
}

-- Атрибут GameState «зал открыт»: HallOpen_Jewelry и т.д.
function GameState.hallOpenAttr(hall: string): string
	return "HallOpen_" .. hall
end

-- Открыт ли зал (атрибут Hall у детали карты; без атрибута — главный зал).
function GameState.isHallOpen(hall: any): boolean
	if hall == nil or hall == GameState.Hall.Main then
		return true
	end
	return GameState.get(GameState.hallOpenAttr(hall)) == true
end

-- Название зала для надписей (этап 7, M2: «MOTION DETECTED: <ЗАЛ>»).
function GameState.hallTitle(hall: any): string
	if hall == nil or hall == "" or hall == GameState.Hall.Main then
		return "CENTER HALL"
	end
	local key = tostring(hall)
	local hallCfg = (Config.Halls :: any)[key]
	if typeof(hallCfg) == "table" and typeof(hallCfg.Title) == "string" then
		return hallCfg.Title
	end
	local wingTitle = (Config.Wings.Titles :: any)[key]
	if typeof(wingTitle) == "string" then
		return wingTitle
	end
	return string.upper(key)
end

GameState.TouristAnim = {
	Stroll = "Stroll", -- спокойно гуляет
	Admire = "Admire", -- стоит у экспоната, руки за спиной
	Photo = "Photo", -- фотографирует экспонат
	Sit = "Sit", -- сидит на скамейке
	Point = "Point", -- показывает пальцем на экспонат
	Skip = "Skip", -- ребёнок идёт вприпрыжку или бежит вокруг взрослого
}

-- Кнопки покупки (Purchase.luau на сервере, BuyPrompts.client на клиенте): тег и атрибуты ProximityPrompt.
GameState.BuyPrompt = {
	Tag = "BuyPrompt",
	Price = "BuyPrice", -- number, полная цена
	Paid = "BuyPaid", -- number, сколько уже вложили вскладчину
	-- блок 4: личные покупки оружейной (без складчины)
	Item = "BuyItem", -- string, товар из Config.Armory.Goods
	Open = "BuyOpen", -- boolean, покупать сейчас можно (днём); видна ли кнопка игроку, решает его клиент по своим вещам
}

-- Окно магазина в музее (этап 4, блок 1b): товары лежат в ReplicatedStorage.Shop.<вкладка>.<id> (Configuration,
-- внутри — модель Preview для 3D-картинки). Пишет только сервер (ShopService), окно (Shop.client) читает.
GameState.ShopFolder = "Shop"
GameState.ShopAttr = {
	Title = "Title", -- string, название товара
	Info = "Info", -- string, одна строка описания
	Order = "Order", -- number, место во вкладке
	Price = "Price", -- number, полная цена
	Hall = "Hall", -- string, зал товара ("" — не привязан к залу): закрыт — HALL CLOSED
	Item = "Item", -- string, товар оружейной (Config.Armory.Goods): у каждого свой, что можно купить — GameState.armoryOffer
	Paid = "Paid", -- number, сколько уже вложили вскладчину (общие товары)
	Owned = "Owned", -- boolean, куплено (зал — открыт)
	Missing = "Missing", -- string, почему сейчас нельзя купить, кроме денег и зала («NO EXHIBIT»); "" — можно
}

-- Ответ сервера на покупку из окна (Remote ShopReply)
GameState.ShopReply = {
	Bought = "Bought", -- куплено: «Bought: Golden Vase»
	PutIn = "PutIn", -- деньги ушли в полоску складчины
	Fail = "Fail", -- не вышло (денег нет, зал закрыт, ночь…)
}

-- Что будет, если удержать кнопку покупки (решение 67): хватает денег на остаток — «Buy $остаток»,
-- не хватает — «Put in $все деньги», денег нет совсем — «Need $остаток».
function GameState.buyActionText(remaining: number, money: number): string
	local left = math.max(0, math.floor(remaining))
	local cash = math.max(0, math.floor(money))
	if cash >= left then
		return ("Buy $%d"):format(left)
	elseif cash > 0 then
		return ("Put in $%d"):format(cash)
	end
	return ("Need $%d"):format(left)
end

-- Атрибуты ReplicatedStorage.GameState
GameState.Attr = {
	Phase = "Phase", -- string, одна из GameState.Phase
	PhaseEndsAt = "PhaseEndsAt", -- number, workspace:GetServerTimeNow(); 0 — таймера нет
	NightStartedAt = "NightStartedAt", -- number, для часов 00:00 -> 06:00
	PaintingStolen = "PaintingStolen", -- boolean, картину сейчас несёт вор
	StealEndsAt = "StealEndsAt", -- number, когда вор снимет картину; 0 — никто не снимает
	Caught = "Caught", -- number, поймано воров за ночь
	ThievesSpawned = "ThievesSpawned", -- number, сколько воров уже пришло
	Solo = "Solo", -- boolean, в игре один игрок
	NightNumber = "NightNumber", -- number, какая по счёту ночь идёт (или будет после этого дня)
	BestNights = "BestNights", -- number, рекорд сервера: сколько ночей продержались
	TouristsToday = "TouristsToday", -- number, сколько туристов пришло за день
	Blackout = "Blackout", -- boolean, Светорез вырубил свет и камеры (блок 3)
	Danger = "Danger", -- boolean, вор с экспонатом близко к выходу (этап 7, L4)
	Raid = "Raid", -- boolean, идёт налёт: огнестрел стреляет (блок 4, этап 8 — решение 97)
	PoliceAt = "PoliceAt", -- number, когда приедет полиция (0 — налёта нет); вверху POLICE: 60
	PoliceArrived = "PoliceArrived", -- boolean, полиция приехала: грабители сдаются
	-- блок 6: команда из хаба
	HubArrival = "HubArrival", -- boolean, музей ждёт команду из хаба (круг START SHIFT не работает)
	HubArrived = "HubArrived", -- number, сколько из команды уже прилетело
	HubExpected = "HubExpected", -- number, сколько всего в команде
	-- уровень сложности забега ("Easy" | "Normal" | "Hard"; этап 11, U2 — приходит из хаба, без хаба Normal)
	Difficulty = "Difficulty",
	-- этап 7, M2: события ночи ("Storm" | "FalseAlarm" | "GoldenThief" | "")
	NightEvent = "NightEvent",
	NightEventEndsAt = "NightEventEndsAt",
	NightEventHall = "NightEventHall",
	-- этап 9, S10: событие недели ("BruteWeek" | "GoldenWeek" | "BlackoutWeek" | "DoubleXpWeek")
	WeeklyEvent = "WeeklyEvent",
	DayReadyCount = "DayReadyCount", -- number, сколько охранников нажали READY днём
	DayReadyTotal = "DayReadyTotal", -- number, сколько всего охранников в забеге
	NightTwist = "NightTwist", -- string, активный модификатор ночи ("ThickFog" | "DoubleBounty" | "SilentShadows" | "LaserOvercharge" | "")
}

-- Атрибуты Player
GameState.PlayerAttr = {
	Role = "Role", -- string, GameState.Role — класс игрока (блок 5)
	InTeam = "InTeam", -- boolean, стоит в круге START SHIFT в лобби и попал в команду (не больше 5)
	InRound = "InRound", -- boolean, игрок участвует в текущей ночи
	ViewingCameras = "ViewingCameras", -- boolean, открыт телефон или пульт
	ViewSource = "ViewSource", -- string: "Phone" | "Console"
	Money = "Money", -- number, доллары за этот забег
	JoinStatus = "JoinStatus", -- string?, опоздавший: Voting | Approved | Rejected | Full
	KnockedAt = "KnockedAt", -- number, когда Громила сбил охранника с ног (workspace:GetServerTimeNow())
	KnockedUntil = "KnockedUntil", -- number, до какого времени охранник лежит
	-- блок 4: здоровье (пишет HealthService)
	Health = "Health", -- number, здоровье охранника (0..MaxHealth)
	MaxHealth = "MaxHealth", -- number
	Armor = "Armor", -- number, броня бронежилета (0 — жилета нет)
	Downed = "Downed", -- boolean, здоровье кончилось: лежит и ползёт, ждёт друга
	AdminGod = "AdminGod", -- boolean, админка: охранник не получает урона (ставит только AdminService)
	DownedAt = "DownedAt", -- number, когда упал (для анимации)
	RevivedAt = "RevivedAt", -- number, когда друг поднял (анимация «встаёт»)
	ReviveTarget = "ReviveTarget", -- number, UserId друга, которого этот игрок сейчас поднимает (0 — никого)
	RevivedBy = "RevivedBy", -- number, UserId того, кто поднимает лежащего (0 — никто)
	ReviveStartedAt = "ReviveStartedAt", -- number, когда начали поднимать (полоска у лежащего)
	ReviveDuration = "ReviveDuration", -- number, сколько длится текущий подъём (у Медика вдвое быстрее)
	-- блок 4: стойка (пишет WeaponService по просьбе клиента)
	Crouch = "Crouch", -- boolean, присел
	Lean = "Lean", -- number, наклон: -1 влево, 0 нет, 1 вправо
	AimPitch = "AimPitch", -- number?, наклон взгляда (радианы, ±Stance.AimPitchMax): руки с оружием у других (этап 10, решение 123)
	-- блок 4: оружие (пишет WeaponService); патроны — атрибуты GameState.ammoAttr / reserveAttr
	HasTaser = "HasTaser", -- boolean
	HasPistol = "HasPistol", -- boolean
	Primary = "Primary", -- string: "" | "Rifle" | "Shotgun"
	Medkits = "Medkits", -- number, аптечек с собой
	Equipped = "Equipped", -- string, что в руках: "" | "Rifle" | "Shotgun" | "Pistol" | "Taser" | "Medkit"
	TaserReadyAt = "TaserReadyAt", -- number, когда шокер снова заряжен
	ReloadUntil = "ReloadUntil", -- number, перезарядка кончится (0 — не перезаряжает)
	HealUntil = "HealUntil", -- number, аптечка подействует (0 — не лечится)
	-- этап 8, блок O: действие для анимации (пишет сервер, позы рисуют клиенты — Weapons.client и Guards.client)
	Action = "Action", -- string: "" | "Vest" (надевает бронежилет) | "Buy" (берёт товар в оружейной) | "Repair" (отвёртка у камеры или щитка) | "Arrest" (наручники)
	ActionUntil = "ActionUntil", -- number, время сервера, когда действие кончится
	-- этап 8, блок P: игры в хабе (без наград, пишет HubGames)
	RangeUntil = "RangeUntil", -- number, тир: этот игрок стреляет до этого времени (0 — не стреляет)
	RangeScore = "RangeScore", -- number, тир: попаданий в этой стрельбе
	CourseStartedAt = "CourseStartedAt", -- number, полоса препятствий: когда ушёл со старта (0 — не бежит)
	CourseLast = "CourseLast", -- number, полоса препятствий: время последнего забега (сек)
	-- блок 5: умение класса (пишет AbilityService)
	AbilityReadyAt = "AbilityReadyAt", -- number, когда умение снова можно использовать (0 — готово)
	AbilityUntil = "AbilityUntil", -- number, умение действует до этого времени (рывок)
	AbilityCharges = "AbilityCharges", -- number, сколько раз ещё можно этой ночью (датчики техника)
	-- блок 6
	Pad = "Pad", -- number, в каком круге хаба стоит игрок и попал в команду (0 — ни в каком)
	EndChoice = "EndChoice", -- string, выбор в конце забега: "" | "PlayAgain" | "Lobby"
	-- этап 4, блок 1: профиль игрока (пишет ProfileStore; сохраняется навсегда)
	Diamonds = "Diamonds", -- number, алмазы 💎
	OwnedClasses = "OwnedClasses", -- string, купленные классы через запятую: "Patrol,Operator"
	ProfileStatus = "ProfileStatus", -- string, GameState.ProfileStatus
	-- этап 5, блок A: ежедневные подарки (пишет ProfileStore; сохраняется навсегда)
	GiftDay = "GiftDay", -- number, номер дня (UTC), когда игрок последний раз забрал подарок (0 — никогда)
	GiftStreak = "GiftStreak", -- number, какой это был день серии: 1–7
	-- этап 5, блок C: обучение со стрелками
	TutorialOff = "TutorialOff", -- boolean, игрок выключил обучение (пишет ProfileStore; сохраняется навсегда)
	RunSpent = "RunSpent", -- number, сколько долларов игрок потратил за забег (пишет Purchase; шаг «купи»)
	RunArrests = "RunArrests", -- number, сколько воров игрок арестовал за забег (пишет ScoreService; шаг «арестуй»)
	NightArrests = "NightArrests", -- number, сколько воров игрок арестовал за текущую ночь (пишет ScoreService; этап 6, блок I2)
	RunRevives = "RunRevives", -- number, сколько раз игрок поднял товарища за забег (пишет HealthService; этап 6, блок I2)
	ShopOpen = "ShopOpen", -- boolean, ТОЛЬКО НА КЛИЕНТЕ: открыто окно магазина (пишет Shop.client, читает Tutorial)
	Spectating = "Spectating", -- boolean, ТОЛЬКО НА КЛИЕНТЕ: игрок в режиме зрителя (пишет Spectate.client)
	-- этап 6, блок H1: прогресс игрока (пишет ProfileStore; сохраняется навсегда, shared/Progress)
	Xp = "Xp", -- number, весь опыт
	Level = "Level", -- number, уровень (по опыту)
	Prestige = "Prestige", -- number, звезда престижа (0 — нет, 1..10 — P1..P10; этап 9, S9)
	Quests = "Quests", -- string, JSON: день и 3 задания дня с прогрессом (Progress.decodeQuests)
	WeeklyQuest = "WeeklyQuest", -- string, JSON: неделя, событие и задание недели с прогрессом (Progress.decodeWeekly)
	Stats = "Stats", -- string, JSON: счётчики, виды арестованных воров, достижения (Progress.decodeStats)
	FreeTries = "FreeTries", -- number, сколько осталось бесплатных забегов некупленным классом (подарок новичку)
	-- этап 6, блок H2: рекорды друзей (пишет FriendService) — JSON [{ n = имя, v = ночей }] по убыванию; "" — скрыто
	FriendRecords = "FriendRecords",
	TrialClass = "TrialClass", -- string, музей: класс этого забега взят на пробу (после забега снова закрыт); "" — нет
	-- этап 6, блок J1: настройки игрока (пишет ProfileStore; сохраняются навсегда)
	SettingMusic = "SettingMusic", -- number, громкость музыки 0..1
	SettingEffects = "SettingEffects", -- number, громкость эффектов 0..1
	SettingSensitivity = "SettingSensitivity", -- number, чувствительность камеры 0.3..2.0
	SettingLowGraphics = "SettingLowGraphics", -- boolean, низкое качество графики
	SettingsSaved = "SettingsSaved", -- boolean, есть ли у игрока сохранённые настройки (N1: авто-low на телефоне)
	-- этап 9, S7: скины за алмазы (пишет ProfileStore; сохраняются навсегда)
	OwnedSkins = "OwnedSkins", -- string, "Uniform:Navy,Uniform:Black,Badge:Star"
	SkinUniform = "SkinUniform", -- string, выбранный цвет формы ("Navy" | "Black" | "Red" | "Green" | "Gold")
	SkinFlashlight = "SkinFlashlight", -- string, выбранный цвет луча фонарика ("Warm" | "White" | "Blue" | "Green" | "Purple")
	SkinBadge = "SkinBadge", -- string, выбранный значок на груди ("" | "Star" | "Shield" | "Crown")
	SkinHandcuffs = "SkinHandcuffs", -- string, выбранные наручники ("Silver" | "Gold" | "Neon")
	-- этап 7, L1: фонарик (решение 91)
	FlashlightOn = "FlashlightOn", -- boolean, включён ли фонарик у охранника ночью
	-- блок R: подкат (пишет CatchService)
	TackleAt = "TackleAt", -- number, время сервера, когда охранник сделал подкат (поза у других — Guards.client)
	StumbleUntil = "StumbleUntil", -- number, промах или Громила оттолкнул: охранник спотыкается до этого времени
	TackleLocalAt = "TackleLocalAt", -- number, ТОЛЬКО НА КЛИЕНТЕ: свой подкат (руки и вид — Weapons.client, Guards.client)
	CatchClaimLocal = "CatchClaimLocal", -- boolean?, ТОЛЬКО НА КЛИЕНТЕ: ЛКМ сейчас толкает или арестует (Catch.client), а не стреляет (Weapons.client)
	HitStopUntil = "HitStopUntil", -- number, ТОЛЬКО НА КЛИЕНТЕ: стоп-кадр после попавшего подката (NpcAnimator, блок R4)
	DayReady = "DayReady", -- boolean, игрок нажал READY / SKIP DAY днём
}

-- Профиль игрока (этап 4, блок 1): загружен ли он из DataStore.
GameState.ProfileStatus = {
	Loading = "Loading", -- ещё грузится: пока открыты только бесплатные классы
	Ready = "Ready", -- загружен и сохраняется
	Offline = "Offline", -- Studio без доступа к API: все классы открыты, алмазы не сохраняются
	Error = "Error", -- Roblox не ответил: пробуем снова, пока открыты только бесплатные классы
}

-- Цена класса в алмазах 💎 (0 — бесплатный).
function GameState.classPrice(role: any): number
	local info = GameState.classInfo(role)
	return if info then math.max(0, tonumber(info.Price) or 0) else 0
end

-- Есть ли у игрока этот класс (по атрибутам профиля, их пишет только сервер). Бесплатный — есть у всех.
-- Для клиента — показать замок; сервер решает сам (ProfileStore.owns) по тем же правилам.
function GameState.ownsClass(player: Player, role: any): boolean
	if not GameState.classInfo(role) then
		return false
	end
	if GameState.classPrice(role) <= 0 then
		return true
	end
	if player:GetAttribute(GameState.PlayerAttr.ProfileStatus) == GameState.ProfileStatus.Offline then
		return true
	end
	local owned = player:GetAttribute(GameState.PlayerAttr.OwnedClasses)
	if typeof(owned) ~= "string" then
		return false
	end
	for name in string.gmatch(owned, "[^,]+") do
		if name == role then
			return true
		end
	end
	return false
end

-- Номер дня по UTC для времени seconds (os.time() на сервере, workspace:GetServerTimeNow() на клиенте).
function GameState.dayNumber(seconds: number): number
	return math.floor(seconds / Config.DailyGift.DaySeconds)
end

-- Номер недели по UTC (понедельник 00:00 UTC) и активное событие недели (этап 9, S10).
function GameState.weekNumber(seconds: number): number
	return math.floor((seconds - Config.Leaderboard.WeekOffsetSeconds) / Config.WeeklyEvents.WeekSeconds)
end

function GameState.weekEndsAt(week: number): number
	return (week + 1) * Config.WeeklyEvents.WeekSeconds + Config.Leaderboard.WeekOffsetSeconds
end

function GameState.weeklyEventIdForWeek(week: number): string
	local order = Config.WeeklyEvents.Order
	return order[(week % #order) + 1]
end

function GameState.weeklyEventId(seconds: number): string
	return GameState.weeklyEventIdForWeek(GameState.weekNumber(seconds))
end

function GameState.weeklyEventInfo(id: any): { [string]: any }?
	if typeof(id) ~= "string" then
		return nil
	end
	local info = (Config.WeeklyEvents.List :: any)[id]
	return if typeof(info) == "table" then info else nil
end

function GameState.weeklyXpMultiplier(seconds: number): number
	if GameState.weeklyEventId(seconds) == "DoubleXpWeek" then
		return Config.WeeklyEvents.XpMultiplier
	end
	return 1
end

-- Ежедневный подарок (этап 5, блок A): можно ли забрать сегодня и какой это будет день серии.
-- Последний раз забрал вчера — серия +1 (после 7-го снова 1-й), раньше или никогда — снова 1-й.
-- Сервер проверяет по сохранённым данным (ProfileStore), клиент — по атрибутам, чтобы показать окно.
function GameState.giftNext(giftDay: number, giftStreak: number, today: number): (boolean, number)
	if today <= giftDay then
		return false, giftStreak
	end
	if today == giftDay + 1 and giftStreak >= 1 then
		return true, (giftStreak % #Config.DailyGift.Rewards) + 1
	end
	return true, 1
end

-- Алмазы игрока (атрибут профиля).
function GameState.diamondsOf(player: Player): number
	return tonumber(player:GetAttribute(GameState.PlayerAttr.Diamonds)) or 0
end

local SKIN_ATTRS: { [string]: string } = {
	Uniform = GameState.PlayerAttr.SkinUniform,
	Flashlight = GameState.PlayerAttr.SkinFlashlight,
	Badge = GameState.PlayerAttr.SkinBadge,
	Handcuffs = GameState.PlayerAttr.SkinHandcuffs,
}

function GameState.skinAttrName(category: any): string?
	if typeof(category) ~= "string" then
		return nil
	end
	return SKIN_ATTRS[category]
end

function GameState.skinCategoryInfo(category: any): { [string]: any }?
	if typeof(category) ~= "string" or not SKIN_ATTRS[category] then
		return nil
	end
	local info = (Config.Skins :: any)[category]
	return if typeof(info) == "table" then info else nil
end

function GameState.skinInfo(category: any, skinId: any): { [string]: any }?
	local cat = GameState.skinCategoryInfo(category)
	if not cat or typeof(skinId) ~= "string" then
		return nil
	end
	local item = cat.Items and cat.Items[skinId]
	return if typeof(item) == "table" then item else nil
end

function GameState.skinPrice(category: any, skinId: any): number
	local info = GameState.skinInfo(category, skinId)
	return if info then math.max(0, tonumber(info.Price) or 0) else 0
end

function GameState.ownsSkin(player: Player, category: any, skinId: any): boolean
	if not GameState.skinInfo(category, skinId) then
		return false
	end
	if GameState.skinPrice(category, skinId) <= 0 then
		return true
	end
	local owned = player:GetAttribute(GameState.PlayerAttr.OwnedSkins)
	if typeof(owned) ~= "string" then
		return false
	end
	local target = tostring(category) .. ":" .. tostring(skinId)
	for entry in string.gmatch(owned, "[^,]+") do
		if entry == target then
			return true
		end
	end
	return false
end

function GameState.equippedSkin(player: Player?, category: any): string
	local cat = GameState.skinCategoryInfo(category)
	local fallback = if cat and typeof(cat.Default) == "string" then cat.Default else ""
	if not player then
		return fallback
	end
	local attrName = GameState.skinAttrName(category)
	if not attrName then
		return fallback
	end
	local value = player:GetAttribute(attrName)
	if typeof(value) ~= "string" then
		return fallback
	end
	if value == "" and cat and cat.AllowUnequip then
		return ""
	end
	if GameState.skinInfo(category, value) then
		return value
	end
	return fallback
end

export type RobuxProductInfo = {
	kind: string, -- "Diamonds" | "Class"
	id: string, -- ключ набора ("Pack10") или имя класса ("Operator")
	productId: number,
	amount: number, -- количество алмазов для "Diamonds", 0 для "Class"
	role: string, -- имя класса для "Class", "" для "Diamonds"
	title: string,
}

local function validProductId(raw: any): number
	local num = tonumber(raw)
	if not num or num <= 0 or num ~= math.floor(num) then
		return 0
	end
	return num
end

function GameState.robuxDiamondProductId(packKey: any): number
	if typeof(packKey) ~= "string" then
		return 0
	end
	local pack = (Config.RobuxProducts.Diamonds :: any)[packKey]
	return if typeof(pack) == "table" then validProductId(pack.ProductId) else 0
end

function GameState.robuxClassProductId(role: any): number
	if typeof(role) ~= "string" or GameState.classPrice(role) <= 0 then
		return 0
	end
	return validProductId((Config.RobuxProducts.Classes :: any)[role])
end

function GameState.robuxProduct(productId: any): RobuxProductInfo?
	local pid = validProductId(productId)
	if pid <= 0 then
		return nil
	end
	for _, packKey in Config.RobuxProducts.DiamondOrder do
		local pack = (Config.RobuxProducts.Diamonds :: any)[packKey]
		if typeof(pack) == "table" and validProductId(pack.ProductId) == pid then
			local amount = math.max(0, math.floor(tonumber(pack.Amount) or 0))
			if amount > 0 then
				return {
					kind = "Diamonds",
					id = packKey,
					productId = pid,
					amount = amount,
					role = "",
					title = tostring(pack.Title or (amount .. " DIAMONDS")),
				}
			end
		end
	end
	for _, role in Config.Classes.Order do
		if GameState.classPrice(role) > 0 and GameState.robuxClassProductId(role) == pid then
			local info = GameState.classInfo(role)
			return {
				kind = "Class",
				id = role,
				productId = pid,
				amount = 0,
				role = role,
				title = if info then tostring(info.Title) else role,
			}
		end
	end
	return nil
end

function GameState.hasActiveRobuxProducts(): boolean
	for _, packKey in Config.RobuxProducts.DiamondOrder do
		if GameState.robuxDiamondProductId(packKey) > 0 then
			return true
		end
	end
	for _, role in Config.Classes.Order do
		if GameState.robuxClassProductId(role) > 0 then
			return true
		end
	end
	return false
end

-- Патронов в магазине и в запасе у оружия (Pistol, Rifle, Shotgun).
function GameState.ammoAttr(weapon: string): string
	return "Ammo" .. weapon
end

function GameState.reserveAttr(weapon: string): string
	return "Reserve" .. weapon
end

-- Можно ли игроку купить товар оружейной (блок 4) и что будет: "Buy" — купить, "Swap" — основное оружие
-- заменит другое (автомат ↔ дробовик). show = false — уже есть, полная броня, аптечек с собой максимум,
-- патроны к оружию, которого нет, или запас полный. Сервер проверяет этим же, клиент — прячет кнопку.
function GameState.armoryOffer(player: Player, item: string): (boolean, string)
	local good = (Config.Armory.Goods :: any)[item]
	if not good then
		return false, "Buy"
	end
	local attr = GameState.PlayerAttr
	if good.Kind == "Weapon" then
		if GameState.hasWeapon(player, item) then
			return false, "Buy"
		end
		local primary = player:GetAttribute(attr.Primary)
		if (item == "Rifle" or item == "Shotgun") and typeof(primary) == "string" and primary ~= "" then
			return true, "Swap"
		end
		return true, "Buy"
	elseif good.Kind == "Vest" then
		return (tonumber(player:GetAttribute(attr.Armor)) or 0) < Config.Weapons.Vest.Armor, "Buy"
	elseif good.Kind == "Medkit" then
		return (tonumber(player:GetAttribute(attr.Medkits)) or 0) < GameState.maxMedkitsFor(player), "Buy"
	elseif good.Kind == "Ammo" then
		local weapon = good.Weapon
		local info = (Config.Weapons :: any)[weapon]
		if not info or not GameState.hasWeapon(player, weapon) then
			return false, "Buy"
		end
		return (tonumber(player:GetAttribute(GameState.reserveAttr(weapon))) or 0) < info.MaxReserve, "Buy"
	end
	return false, "Buy"
end

-- Есть ли у игрока это оружие (Taser, Pistol, Rifle, Shotgun).
function GameState.hasWeapon(player: Player, weapon: string): boolean
	if weapon == "Taser" then
		return player:GetAttribute(GameState.PlayerAttr.HasTaser) == true
	elseif weapon == "Pistol" then
		return player:GetAttribute(GameState.PlayerAttr.HasPistol) == true
	end
	return weapon ~= "" and player:GetAttribute(GameState.PlayerAttr.Primary) == weapon
end

local FOLDER_NAME = "GameState"

local folder: Folder
if RunService:IsServer() then
	local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if existing and existing:IsA("Folder") then
		folder = existing
	else
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = ReplicatedStorage
	end
else
	folder = ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
end

function GameState.folder(): Folder
	return folder
end

function GameState.get(attr: string): any
	return folder:GetAttribute(attr)
end

-- Только на сервере.
function GameState.set(attr: string, value: any)
	assert(RunService:IsServer(), "GameState.set вызывается только на сервере")
	folder:SetAttribute(attr, value)
end

function GameState.phase(): string
	local value = folder:GetAttribute(GameState.Attr.Phase)
	if typeof(value) == "string" then
		return value
	end
	return GameState.Phase.Lobby
end

-- Команда в лобби: кто стоит в круге START SHIFT (атрибут InTeam ставит сервер, LobbyService).
function GameState.lobbyTeam(): { Player }
	local team = {}
	for _, player in Players:GetPlayers() do
		if player:GetAttribute(GameState.PlayerAttr.InTeam) == true then
			table.insert(team, player)
		end
	end
	return team
end

-- Какая часть ночи прошла: 0 — полночь, 1 — 06:00. Ночь бывает разной длины (решение 66),
-- поэтому длину берём из времени начала ночи и конца фазы.
function GameState.nightProgress(): number
	local started = folder:GetAttribute(GameState.Attr.NightStartedAt)
	local endsAt = folder:GetAttribute(GameState.Attr.PhaseEndsAt)
	if typeof(started) ~= "number" or typeof(endsAt) ~= "number" or endsAt <= started then
		return 0
	end
	return math.clamp((workspace:GetServerTimeNow() - started) / (endsAt - started), 0, 1)
end

function GameState.secondsLeft(): number
	local endsAt = folder:GetAttribute(GameState.Attr.PhaseEndsAt)
	if typeof(endsAt) ~= "number" or endsAt <= 0 then
		return 0
	end
	return math.max(0, endsAt - workspace:GetServerTimeNow())
end

-- Действие для анимации (этап 8, блок O). Только для сервера: пишет атрибуты Action / ActionUntil игрока.
function GameState.setAction(player: Player, kind: string, seconds: number)
	player:SetAttribute(GameState.PlayerAttr.Action, kind)
	player:SetAttribute(GameState.PlayerAttr.ActionUntil, workspace:GetServerTimeNow() + seconds)
end

-- Действие кончилось раньше (отпустил F). Стирает, только если сейчас идёт именно kind.
function GameState.clearAction(player: Player, kind: string)
	if player:GetAttribute(GameState.PlayerAttr.Action) == kind then
		player:SetAttribute(GameState.PlayerAttr.Action, "")
		player:SetAttribute(GameState.PlayerAttr.ActionUntil, 0)
	end
end

-- Пока игрок держит F у кнопки prompt — действие kind (ремонт, арест). Только для сервера.
function GameState.holdAction(prompt: ProximityPrompt, kind: string)
	prompt.PromptButtonHoldBegan:Connect(function(player)
		GameState.setAction(player, kind, prompt.HoldDuration + Config.Actions.HoldSlack)
	end)
	prompt.PromptButtonHoldEnded:Connect(function(player)
		GameState.clearAction(player, kind)
	end)
	prompt.Triggered:Connect(function(player)
		GameState.clearAction(player, kind)
	end)
end

return GameState
