--!strict
-- Все числа игры живут здесь. В логике чисел быть не должно.
-- Числа баланса пока поставил Claude (помечены «баланс»). Друг предложит свои — см. TEAM_PLAN.md.

-- Шаг обучения (этап 5, блок C): поля — в описании Config.Tutorial.
export type TutorialStep = {
	Text: string, -- short instruction on the guide ticket
	TouchText: string?,
	Icon: string,
	Target: string?, -- цель в мире: MonaLisa | ShopCounter | WingWall | FirstThief
	Done: string,
	Seconds: number?,
	Role: string?,
	Key: string?, -- этап 11, U5: мигающая клавиша рядом со стрелкой (только на компьютере)
	Mouse: boolean?, -- рядом с клавишей — мышь (ЛКМ)
	Button: string?, -- кнопка интерфейса — цель стрелки (Config.Tutorial.Buttons), и на компьютере, и на телефоне
	TouchButton: string?, -- на телефоне: кнопка, когда подошёл к цели (умная кнопка)
}

local Config = {
	Keys = { -- клавиши (решение 67, блок 4)
		Action = Enum.KeyCode.F, -- все кнопки у предметов (ProximityPrompt): покупка, арест, пульт, поднять друга; геймпад — как было (X)
		Phrases = Enum.KeyCode.T, -- открыть список готовых фраз (пока он открыт — цифры)
		Reload = Enum.KeyCode.R, -- перезарядка
		LeanLeft = Enum.KeyCode.Q, -- наклон влево (держать)
		LeanRight = Enum.KeyCode.E, -- наклон вправо (держать)
		Crouch = Enum.KeyCode.C, -- присесть / встать
		Flashlight = Enum.KeyCode.V, -- включить / выключить фонарик ночью (этап 7, L1, решение 91)
		Shop = Enum.KeyCode.B, -- окно магазина днём (этап 4, блок 1b)
		SkipTutorial = Enum.KeyCode.K, -- пропустить обучение в этом забеге (этап 5, блок C; на телефоне — кнопка SKIP)
		-- места с собой: 1 — основное (автомат или дробовик), 2 — пистолет, 3 — шокер, 4 — аптечка
		Slots = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four },
	},

	-- Классы (блок 5, этап 9 S5): у каждого своё умение. Выбирается в лобби (карточки, клавиши 1–9), до конца забега не меняется.
	-- Один класс могут взять сколько угодно игроков. Ability — какое умение (AbilityService), Keys — клавиши умения.
	Classes = {
		Order = { "Patrol", "Operator", "Medic", "Technician", "Scout", "DogHandler", "Assault", "Detective", "Keeper", "Guide", "Engineer", "Scientist", "Curator", "Phantom", "Timekeeper" }, -- порядок карточек и клавиш 1–9
		Default = "Patrol", -- с этим классом все начинают (он бесплатный: Price = 0)
		-- Price — цена в алмазах 💎 в магазине хаба (решение 74, этап 4, блок 1). 0 — класс бесплатный, есть у всех.
		AbilitySlack = 0.2, -- умение может прийти на столько секунд раньше конца перезарядки (часы клиента и сервера чуть расходятся)
		Patrol = {
			Title = "Patrol",
			Price = 0, -- бесплатный, с ним все начинают
			Ability = "Dash", -- рывок
			AbilityTitle = "DASH",
			KeyLabel = "Shift",
			Keys = { Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift, Enum.KeyCode.ButtonL3 }, -- геймпад — нажать левый стик
			Color = Color3.fromHex("3BC6C1"),
			SprintSpeed = 24, -- баланс: скорость в рывке (обычная — Players.WalkSpeed 16)
			SprintSeconds = 3, -- сколько длится рывок
			SprintCooldown = 10, -- перезарядка, считается после конца рывка
			FovKick = 12, -- свой вид в рывке шире на столько градусов
		},
		Operator = {
			Title = "Operator",
			Price = 25,
			Ability = "Phone", -- телефон с камерами (CameraController, RoleService)
			AbilityTitle = "CAMERA PHONE",
			KeyLabel = "Tab",
			Color = Color3.fromHex("6FA8FF"),
		},
		Medic = {
			Title = "Medic",
			Price = 35,
			Ability = "FirstAid", -- аптечка лечит и союзников рядом, подъём быстрее, 3 аптечки
			AbilityTitle = "FIRST AID",
			KeyLabel = "",
			Color = Color3.fromHex("3FB56B"),
			HealRadius = 8, -- лечит и тебя, и союзников в стольких стадах
			ReviveSpeedMultiplier = 2, -- подъём друга вдвое быстрее
			MedkitMaxCarry = 3, -- носит до 3 аптечек
		},
		Technician = {
			Title = "Technician",
			Price = 45,
			Ability = "Sensor", -- датчик движения
			AbilityTitle = "MOTION SENSOR",
			KeyLabel = "G",
			Keys = { Enum.KeyCode.G, Enum.KeyCode.ButtonY },
			Color = Color3.fromHex("F2C230"),
			SensorRadius = 12, -- баланс: вор ближе этого к датчику — писк у всей охраны
			SensorsPerNight = 1, -- сколько датчиков за ночь (ставить можно и днём; утром датчик убирается)
			PingSeconds = 4, -- стрелка и метка MOTION! держатся столько; пока вор рядом, писк повторяется так часто
			PlaceReach = 2, -- датчик встаёт на столько стадов перед ногами (если там нет стены)
			PlaceMinGap = 3, -- не ближе этого к другому датчику
			InstantCameraReset = true, -- рубильник CAMERA RESET срабатывает сразу, без удержания
		},
		Scout = {
			Title = "Scout",
			Price = 55,
			Ability = "SprintPlus", -- рывок вдвое чаще, скорость +10%, здоровье -20%
			AbilityTitle = "SPRINT+",
			KeyLabel = "Shift",
			Keys = { Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift, Enum.KeyCode.ButtonL3 },
			Color = Color3.fromHex("A6E22E"),
			SpeedBonus = 1.1, -- +10% к базовой скорости
			SprintSpeed = 26.4, -- 24 * 1.1 (+10% к скорости рывка)
			SprintSeconds = 3,
			SprintCooldown = 5, -- вдвое чаще, чем у Patrol (10 / 2)
			FovKick = 14,
			ScoutHealth = 80, -- здоровье -20% (от Health.Max = 100)
		},
		DogHandler = {
			Title = "Dog Handler",
			Price = 75,
			Ability = "Dog", -- собака ходит рядом и лает на воров (умение без клавиши)
			AbilityTitle = "K-9 DOG",
			KeyLabel = "",
			Color = Color3.fromHex("E8913A"),
			DogSenseRadius = 25, -- баланс: вор ближе этого к хозяину — собака лает и смотрит на него
			BarkCooldown = 3, -- лает не чаще
		},
		Assault = {
			Title = "Assault",
			Price = 90,
			Ability = "Tough", -- больше здоровья и меньше отдача (умение без клавиши)
			AbilityTitle = "TOUGH",
			KeyLabel = "",
			Color = Color3.fromHex("E0575B"),
			AssaultHealth = 125, -- баланс: здоровье Штурмовика (у остальных Health.Max)
			AssaultRecoil = 0.6, -- баланс: отдача оружия ×0.6
		},
		Detective = {
			Title = "Detective",
			Price = 110,
			Ability = "Mark", -- отметить вора по взгляду на 5 сек для всей команды (Highlight)
			AbilityTitle = "MARK",
			KeyLabel = "G",
			Keys = { Enum.KeyCode.G, Enum.KeyCode.ButtonY },
			Color = Color3.fromHex("B07CFF"),
			MarkRange = 40, -- максимальная дальность взгляда (стадов)
			MarkSeconds = 8, -- сколько держится метка
			Cooldown = 20, -- перезарядка
			MinAimDot = 0.88, -- допуск прицела по взгляду (~28°)
		},
		Keeper = {
			Title = "Keeper",
			Price = 125,
			Ability = "Safe", -- спрятать экспонат в сейф на 30 сек за 2 сек
			AbilityTitle = "SAFE",
			KeyLabel = "G",
			Keys = { Enum.KeyCode.G, Enum.KeyCode.ButtonY },
			Color = Color3.fromHex("D4A93A"),
			CastSeconds = 2, -- время закрытия в сейф
			SafeSeconds = 30, -- сколько экспонат в сейфе
			Cooldown = 60, -- перезарядка
			Range = 9, -- расстояние до экспоната
		},
  Guide = {
   Title = "Guide", Price = 60, Ability = "Passive", KeyLabel = "", AbilityTitle = "TOUR",
   Color = Color3.fromHex("B43B60"), Description = "Adds 4 ticket sales each morning.",
  },
  Engineer = {
   Title = "Engineer", Price = 100, Ability = "Passive", KeyLabel = "", AbilityTitle = "AUTO REPAIR",
   Color = Color3.fromHex("FB922F"), Description = "Restores one broken camera automatically each night.",
  },
  Scientist = {
   Title = "Scientist", Price = 140, Ability = "Passive", KeyLabel = "", AbilityTitle = "HOLOGRAM",
   Color = Color3.fromHex("41DBE2"), Description = "A hologram delays the first thief at a stand by 5 s.",
  },
  Curator = {
   Title = "Curator", Price = 160, Ability = "Passive", KeyLabel = "", AbilityTitle = "EXHIBITION",
   Color = Color3.fromHex("FFCA58"), Description = "Adds one ticket per exhibit in the busiest hall, up to 4.",
  },
  Phantom = {
   Title = "Phantom", Price = 200, Ability = "Passive", KeyLabel = "", AbilityTitle = "VEIL", Cooldown = 40,
   Color = Color3.fromHex("AA7EFF"), Description = "Approach within 28 studs to leave thief awareness for 8 s. Recharges in 40 s.",
  },
  Timekeeper = {
   Title = "Timekeeper", Price = 250, Ability = "Passive", KeyLabel = "", AbilityTitle = "TIME FIELD", Cooldown = 45,
   Color = Color3.fromHex("15C7BC"), Description = "Slows thieves within 20 studs for 4 s. Recharges in 45 s.",
  },
		CheckSeconds = 0.2, -- как часто сервер проверяет датчики и собак
		-- Датчик движения (вид; поведение — AbilityService)
		Sensor = {
			RingColor = Color3.fromHex("3BC6C1"), -- круг на полу: докуда видит датчик
			RingTransparency = 0.82,
			RingSegments = 28, -- из скольких чёрточек круг
			AlarmColor = Color3.fromHex("FF3B3B"), -- вор рядом
			LampColor = Color3.fromHex("3FD17A"), -- лампочка мигает зелёным, пока всё тихо
			BlinkSeconds = 1.2, -- лампочка мигает раз в столько секунд
			DeploySeconds = 0.5, -- датчик раскладывается на полу
			ArrowRadius = 150, -- стрелка к датчику: на столько пикселей от центра экрана
			MarkerMaxDistance = 600, -- метка MOTION! над датчиком видна сквозь стены до стольки стадов
			Beeps = 3, -- писк: столько коротких сигналов
			BeepGap = 0.16,
		},
		-- Собака кинолога (вид и походка; что она чует, решает сервер)
		Dog = {
			FollowDistance = 4.5, -- идёт по следу хозяина на столько стадов позади
			SideOffset = 1.2, -- и чуть левее его следа
			TrailStep = 0.7, -- след хозяина запоминается каждые столько стадов
			MaxSpeed = 30, -- быстрее рывка патруля, чтобы не отставала
			Catchup = 5, -- чем дальше от своего места, тем быстрее бежит (скорость = расстояние × это)
			SnapDistance = 35, -- хозяин дальше этого (перенос к Моне Лизе, в лобби) — собака появляется рядом
			SitDelay = 1.5, -- хозяин стоит столько секунд — собака садится
			RunSpeed = 13, -- быстрее этого — бежит галопом, а не рысью
			TrotStride = 1.15, -- радиан шага на стад пути
			GallopStride = 0.75,
			BlendSpeed = 10, -- как быстро поза перетекает в новую
			BarkSeconds = 0.55, -- «гав-гав»: два гавка за столько секунд
			-- Сидит (под размеры модели prop_dog_01): перед поднят на SitPitch радиан вокруг задних лап,
			-- туловище ниже на SitDrop, задние лапы подогнуты вперёд на SitBackLegs
			SitPitch = 0.54,
			SitDrop = 0.95,
			SitBackLegs = 0.65,
			AlertHeight = 1.5, -- «!» над головой собаки
			AlertSize = 1.4,
			AlertMaxDistance = 140,
			CullDistance = 220, -- дальше этого от камеры собаку не анимируем (только двигаем)
		},
	},

	Health = { -- здоровье охраны (блок 4): само не лечится, только аптечкой
		Max = 100,
		ReviveSeconds = 10, -- сколько держать F у лежащего друга
		ReviveHealth = 50, -- с таким здоровьем встаёт (и утром, если пролежал до утра)
		ReviveDistance = 7, -- с какого расстояния видно кнопку Revive
		ReviveSlack = 0.6, -- сервер принимает подъём, если F держали не меньше ReviveSeconds минус столько
		CrawlSpeed = 3.5, -- лежащий охранник медленно ползёт
		FallSeconds = 0.5, -- падает (анимация)
		RiseSeconds = 0.8, -- встаёт после подъёма (анимация)
		CameraDrop = 2.6, -- свой вид, пока лежишь: камера ниже на столько стадов
		MarkerMaxDistance = 400, -- метка «REVIVE» над лежащим другом видна сквозь стены до стольки стадов
		HurtFlashSeconds = 0.45, -- край экрана со стороны попадания вспыхивает
	},

	-- Оружие игроков (блок 4). Цены — у товаров оружейной (Armory). Время — в секундах, урон — здоровья.
	Weapons = {
		-- Огнестрел (пистолет, автомат, дробовик) достаётся только во время налёта; шокер — всегда (ночью)
		Order = { "Rifle", "Shotgun", "Pistol", "Taser" },
		Taser = {
			Title = "TASER",
			Interval = 0.5,
			Range = 30, -- дальность выстрела
			StunThief = 10, -- обычный вор лежит столько секунд (его можно арестовать)
			StunRobber = 5, -- грабитель — меньше (решил Claude)
			Cooldown = 30, -- перезарядка
			Color = Color3.fromHex("6FD3FF"), -- провода и искры
		},
		Pistol = {
			Title = "PISTOL",
			Slot = 2,
			Damage = 15,
			Interval = 1, -- 1 выстрел в секунду
			MagSize = 12,
			StartReserve = 24, -- запасных патронов при покупке (2 магазина)
			MaxReserve = 72, -- больше не купить
			ReloadSeconds = 1.6,
			Range = 300,
			RecoilPitch = 2.2, -- отдача: градусов вверх за выстрел
			RecoilYaw = 0.6, -- и случайно вбок
		},
		Rifle = {
			Title = "RIFLE",
			Slot = 1,
			Damage = 10,
			Interval = 0.1, -- стреляет часто (10 в секунду), пока держишь кнопку
			Automatic = true,
			MagSize = 30,
			StartReserve = 60,
			MaxReserve = 150,
			ReloadSeconds = 2.2,
			Range = 300,
			RecoilPitch = 1.5, -- сильная отдача: очередь уводит прицел вверх
			RecoilYaw = 0.9,
		},
		Shotgun = {
			Title = "SHOTGUN",
			Slot = 1,
			Pellets = 8, -- дробин за выстрел
			Damage = 12, -- урон одной дробины вблизи
			FalloffStart = 8, -- до стольки стадов урон полный
			FalloffEnd = 35, -- дальше — только FalloffMin от урона
			FalloffMin = 0.25,
			Spread = 5, -- разлёт дроби в градусах
			Interval = 0.9,
			MagSize = 6,
			StartReserve = 12,
			MaxReserve = 36,
			ReloadSeconds = 3, -- медленная перезарядка
			Range = 70,
			RecoilPitch = 5,
			RecoilYaw = 1.2,
		},
		HeadMultiplier = 1.5, -- попадание в голову
		-- Проверки сервера (клиенту не доверяем)
		FireJitter = 0.12, -- выстрел может прийти на столько секунд раньше положенного (задержка сети неровная)
		OriginSlack = 6, -- точка выстрела не дальше стольки стадов от головы стрелка
		AimDot = 0, -- направление выстрела не дальше 90° от того, куда смотрит персонаж (по полу)
		-- Бронежилет и аптечка
		Vest = { Armor = 50 },
		Medkit = { Heal = 50, UseSeconds = 2, MaxCarry = 2, Color = Color3.fromHex("3FD17A") },
		ArmorSparkColor = Color3.fromHex("8FC8FF"), -- пуля попала в бронежилет
		TracerSeconds = 0.07, -- трассер пули виден столько
		TracerWidth = 0.08,
		TracerColor = Color3.fromHex("FFE7A0"),
		ImpactSeconds = 0.35, -- искры на месте попадания
		EquipSeconds = 0.3, -- достать оружие (анимация)
	},

	Armory = { -- оружейная (блок 4): всё личное, без складчины; хватает денег — Buy $X, нет — Need $X
		PromptDistance = 6, -- товары стоят рядом, поэтому кнопку видно только вблизи
		Goods = {
			-- Kind: Weapon — оружие, Ammo — магазин патронов к Weapon, Vest, Medkit
			Taser = { Title = "Taser", Price = 100, Kind = "Weapon" },
			Pistol = { Title = "Pistol", Price = 150, Kind = "Weapon" },
			Shotgun = { Title = "Shotgun", Price = 300, Kind = "Weapon" },
			Rifle = { Title = "Rifle", Price = 350, Kind = "Weapon" },
			Vest = { Title = "Body Armor", Price = 200, Kind = "Vest" },
			Medkit = { Title = "Medkit", Price = 50, Kind = "Medkit" },
			PistolAmmo = { Title = "Pistol Ammo", Price = 20, Kind = "Ammo", Weapon = "Pistol" },
			RifleAmmo = { Title = "Rifle Ammo", Price = 20, Kind = "Ammo", Weapon = "Rifle" },
			ShotgunAmmo = { Title = "Shotgun Shells", Price = 20, Kind = "Ammo", Weapon = "Shotgun" },
		},
	},

	Raid = { -- налёт (блок 4): вооружённые грабители вместо одной волны
		FromNight = 4, -- с этой ночи
		Chance = 1 / 3, -- шанс, что одна из волн ночи — налёт
		PerPlayer = 5, -- грабителей: игроки × 5 (этап 8, решение 101)
		GrabberShare = 1 / 3, -- доля хватальщиков (остальные — стрелки), не меньше 1
		Stagger = 0.5, -- грабители входят друг за другом через столько секунд
		PoliceSeconds = 90, -- полиция приезжает через столько секунд от начала налёта
		-- Две волны налёта (этап 8, решение 101): вторая группа входит через SecondWaveSeconds после первой
		-- через другой вход (WingService.entrances); во второй волне — доля SecondWaveShare грабителей
		SecondWaveSeconds = 40,
		SecondWaveShare = 0.4,
		SurrenderSeconds = 15, -- сдавшиеся стоят с поднятыми руками, потом их забирает полиция
		Title = "Armed Raid", -- в итоге ночи «Thieves used: …»
		PoliceLightRange = 22, -- мигалки у дверей, когда приехала полиция
		TestForce = false, -- ДЛЯ ПРОВЕРКИ: true — налёт в каждую ночь (с 1-й)
	},

	Robber = { -- грабители налёта (блок 4)
		Health = 100,
		WalkSpeed = 13, -- стрелки
		RunSpeed = 15, -- хватальщики без добычи
		CarrySpeed = 8.8, -- с добычей
		StunSeconds = 5, -- шокер (Weapons.Taser.StunRobber)
		KnockoutSeconds = 2.2, -- «убитый» лежит со звёздочками, потом исчезает в облачке
		UpdateSeconds = 0.1,
		-- Стрелки: шанс попадания бота по охраннику; на каждом следующем налёте забега выше.
		-- Владелец 01.12: налёт слишком сильный — урон грабителей вдвое меньше (было 10 / 8, дубинка 20).
		Guns = {
			Pistol = { Chance = 0.4, Damage = 5, Interval = 1.1 },
			Rifle = { Chance = 0.25, Damage = 4, Interval = 0.14, Burst = 4, BurstPause = 1.3 },
		},
		ChanceGrowth = 0.05, -- +5% за каждый следующий налёт
		MaxChance = 0.65,
		RifleShare = 0.3, -- доля стрелков с автоматом на первом налёте
		RifleShareGrowth = 0.15, -- дальше больше
		ShootRange = 90, -- дальше не стреляют
		SightRange = 120, -- видят охранника (луч без стен)
		CrouchFactor = 0.55, -- присевший охранник: шанс ×
		CoverFactor = 0.5, -- охранник за укрытием (виден только верх): шанс ×
		SmokeFactor = 0.3, -- луч проходит через дым: шанс ×
		LeanFactor = 0.8, -- выглядывает из-за укрытия
		FarDistance = 45, -- дальше этого шанс ×FarFactor
		FarFactor = 0.7,
		MissSpread = 3, -- промах пролетает рядом с охранником (стадов)
		-- Укрытия: стрелок встаёт за витриной, колонной, банкеткой подальше от охраны
		CoverMinDistance = 18, -- от охранника до укрытия
		CoverMaxDistance = 60,
		CoverSearchRadius = 70, -- ищет укрытия не дальше этого от себя
		CoverGap = 1.6, -- встаёт так далеко от края укрытия
		CoverRescanSeconds = 6, -- как часто ищет новое укрытие
		PeekSeconds = 1.6, -- выглядывает и стреляет столько секунд, потом прячется
		HideSeconds = 1.2, -- столько сидит за укрытием
		-- Дымовые шашки: у каждого стрелка одна
		SmokeChance = 0.12, -- шанс в секунду кинуть, когда видит охрану
		SmokeRange = 32, -- кидает не дальше
		SmokeThrowSeconds = 0.7, -- замах и бросок
		SmokeFlightSeconds = 0.9, -- шашка летит
		SmokeRadius = 9, -- облако
		SmokeSeconds = 12, -- облако держится
		-- Дубинка (у хватальщиков; стрелки бьют, если охранник подошёл вплотную)
		BatonDamage = 10,
		BatonRange = 5,
		BatonWindup = 0.35,
		BatonSeconds = 0.8,
		BatonCooldown = 1.6,
		Colors = {
			Gunner = { Shirt = Color3.fromHex("3A4030"), Pants = Color3.fromHex("23262B"), Vest = Color3.fromHex("1E2124"), Mask = Color3.fromHex("141416") },
			Grabber = { Shirt = Color3.fromHex("5A4A3A"), Pants = Color3.fromHex("2B2F3A"), Vest = Color3.fromHex("8C7A5A"), Mask = Color3.fromHex("141416"), Stripe = Color3.fromHex("C8343A") },
			Skin = Color3.fromHex("E0AC82"),
		},
	},

	Stance = { -- присед (C) и наклоны (Q / E), блок 4
		CrouchSpeed = 8, -- присевший ходит медленнее
		CrouchDrop = 1.7, -- свой вид опускается на столько стадов
		LeanOffset = 1.5, -- свой вид сдвигается вбок на столько стадов (выглянуть из-за укрытия)
		LeanRoll = 0.21, -- и наклоняется (радианы, ~12°)
		BlendSpeed = 10, -- как быстро вид перетекает в новую стойку
		-- Этап 10, решение 123: руки с оружием у других — по взгляду вверх-вниз, на бегу ствол вниз
		AimPitchMax = 1.1, -- наклон взгляда не больше (радианы, ~63°)
		AimSendRate = 10, -- клиент шлёт наклон не чаще стольких раз в секунду
		AimSendStep = 0.06, -- и только если он изменился больше чем на столько радиан
		LowReadySpeed = 17, -- быстрее этого (бег, рывок) — «низкая готовность»: ствол вниз-вперёд
		LowReadyPitch = -0.7, -- насколько опускаются руки на бегу (радианы)
	},

	Purchase = { -- покупка одним удержанием F (решение 67): хватает денег — покупаешь сразу, нет — всё в полоску
		HoldSeconds = 1, -- сколько держать F
		PromptDistance = 10, -- с какого расстояния видно кнопку покупки
	},

	-- Окно магазина в музее (этап 4, блок 1b): днём B, кнопка SHOP или касса SHOP у Моны Лизы. Покупает по тем же
	-- правилам, что кнопки F (Purchase), но без проверки расстояния. Цены — у самих товаров (Exhibits, Halls, Traps,
	-- Cameras, Armory).
	Shop = {
		Tabs = { "Exhibits", "Halls", "Security", "Weapons", "Gear" }, -- вкладки по порядку
		RefreshSeconds = 0.25, -- как часто сервер обновляет для окна «сколько вложено / куплено»
		BuyCooldown = 0.3, -- покупка из окна не чаще раза за столько секунд (защита от спама Remote)
		PopupSeconds = 2.5, -- надпись «Bought: Golden Vase»
		PreviewSpin = 0.45, -- 3D-картинки товаров крутятся (радиан в секунду)
		-- Касса SHOP у Моны Лизы (MapBuilder): где стоит и куда смотрит (по полу центра)
		CounterPosition = Vector3.new(15, 0, 14), -- под углом у центральной ротонды
		CounterFacing = Vector3.new(8, 0, 21), -- смотрит в центр площади и к южному входу
		CounterPromptDistance = 9,
		CounterHoldSeconds = 0.25,
	},

	Players = {
		Max = 5, -- больше игроков в одной игре не бывает (решение 52)
		VoteSeconds = 15, -- сколько длится голосование за опоздавшего
		WalkSpeed = 16, -- скорость патруля (стандарт Roblox)
		JumpHeight = 7.2, -- стандарт Roblox
		FieldOfView = 70, -- свой вид (в рывке шире — Classes.Patrol.FovKick)
	},

	Spectate = { -- режим зрителя (этап 6, блок I1): пока лежишь без сил или ждёшь в комнате охраны
		MinZoom = 8, -- минимальное приближение к охраннику (стады)
		MaxZoom = 12, -- максимальное удаление (стады)
		PrevKey = Enum.KeyCode.Z, -- предыдущий охранник
		NextKey = Enum.KeyCode.X, -- следующий охранник
		BackKey = Enum.KeyCode.C, -- вернуться в свой вид (ползти / выбрать класс)
	},

	Stats = { -- таблица статистики команды (этап 6, блок I2): держать L или кнопка STATS
		Key = Enum.KeyCode.L, -- клавиша удержания (Tab занят телефоном оператора)
		RefreshSeconds = 0.5, -- обновление таблицы, пока открыта
		WindowWidth = 820,
		WindowHeight = 390,
		RowHeight = 54,
		RowGap = 6,
		ButtonGap = 6, -- отступ слева от кнопки SHOP
	},

	Results = { -- экран итога ночи и витрина MVP (этап 6, блок I3; этап 7, задание K2)
		MvpWidth = 260, -- ширина ViewportFrame
		MvpHeight = 300, -- высота ViewportFrame
		MvpSpinSpeed = 0.65, -- медленное вращение витрины (рад/сек)
		MvpFieldOfView = 34, -- угол обзора камеры витрины
		MvpCameraMargin = 1.28, -- запас камеры витрины для прыжка и поднятых рук
		MvpPedestalHeight = 1.6, -- высота пьедестала (стады)
		MvpCrownGap = 0.45, -- зазор над головой и шапкой до короны (стады)
		MvpCrownFloatAmplitude = 0.1, -- мягкое покачивание короны (стады)
		MvpCrownFloatSpeed = 2.2, -- скорость покачивания короны
		MvpCelebratePeriod = 2.0, -- длительность цикла радости MVP (сек)
		MvpJumpHeight = 0.52, -- высота подпрыгивания MVP (стады)
		MvpSadSwaySpeed = 1.6, -- скорость покачивания головы и рук на GAME OVER
	},

	Settings = { -- меню настроек (этап 6, блок J1): громкость, чувствительность, графика, обучение
		DefaultMusic = 1.0, -- 0..1 (множитель SoundGroup "Music")
		DefaultEffects = 1.0, -- 0..1 (множитель SoundGroup "Effects")
		DefaultSensitivity = 1.0, -- 0.3..2.0 (UserInputService.MouseDeltaSensitivity)
		DefaultLowGraphics = false,
		MinMusic = 0,
		MaxMusic = 1,
		MinEffects = 0,
		MaxEffects = 1,
		VolumeStep = 0.1, -- шаг 10%
		MinSensitivity = 0.3,
		MaxSensitivity = 2.0,
		SensitivityStep = 0.1,
		SaveCooldown = 2, -- сервер: не чаще раза в столько секунд (защита от спама Remote)
		ShadowSizeThreshold = 2, -- Low graphics: у деталей меньше 2 стадов выключаем CastShadow
		LowAtmosphereDensity = 0.05, -- Low graphics: снижаем плотность тумана
		Key = Enum.KeyCode.M, -- открыть/закрыть настройки
		KeyLabel = "M",
		ButtonGap = 6, -- отступ кнопки настроек в музее от SHOP / STATS
		WindowWidth = 560,
		WindowHeight = 472, -- 6 строк (включая INVITE FRIENDS, этап 9 S6)
	},

	Perf = { -- оптимизация для телефонов (этап 7, N1)
		DetailTag = "Detail", -- тег CollectionService для мелких деталей ремодели
		SmallDecorMaxSize = 2, -- мелкие украшения меньше 2 стадов: CanQuery/CanTouch/CastShadow/CanCollide = false
		DetailMaxSize = 3, -- макс. размер детали ремодели для тега Detail
		DetailCheckSeconds = 0.5, -- раз в сколько секунд клиент прячет/показывает Detail
		DetailDistance = 60, -- дальше скольки стадов прятать Detail
		DetailDistanceLow = 30, -- дальше скольки стадов прятать Detail при SettingLowGraphics = true
	},

	Lobby = { -- круг START SHIFT в комнате охраны (блок B1): встал в круг — ты в команде
		-- В команде не больше Config.Players.Max (5) игроков
		CircleRadius = 6, -- стадов от центра круга до края (считаем по HumanoidRootPart)
		CircleHeight = 12, -- выше этого над кругом не считается (прыжок из команды не выкидывает)
		CountdownSeconds = 15, -- отсчёт, пока в круге хоть один игрок
		AllInSeconds = 5, -- если в круге все игроки сервера, отсчёт сокращается до стольки
		CheckSeconds = 0.2, -- как часто сервер проверяет, кто в круге
		Color = Color3.fromHex("3BC6C1"), -- круг ждёт игроков
		FullColor = Color3.fromHex("C8343A"), -- команда полная, а ты не в ней
		IdleColor = Color3.fromHex("4A5266"), -- команда на смене, круг не работает
		PulseSeconds = 1.2, -- круг мягко мерцает
		PulseTransparency = 0.45, -- насколько прозрачным становится на мерцании
		LightRange = 14, -- свет от круга на пол
		LightBrightness = 1.5,
		LabelHeight = 7, -- табличка «Team N/5» над кругом
		LabelMaxDistance = 90,
	},

	-- Блок 6: два места одной игры. Номера мест сам находит server/PlaceFinder (этап 4, блок 0) — вписывать
	-- их не нужно. Два номера ниже — только запасной путь: берутся, если такое место есть в игре (или если
	-- Roblox не дал список мест). Можно оставить 0. Без второго места музей работает сам по себе со своим кругом.
	Places = {
		HubPlaceId = 104264244300759, -- место Hub (общее лобби): стартовое место игры «Guard The Museum»
		MuseumPlaceId = 120651563894118, -- место Museum (забег одной команды)
		LookupRetrySeconds = 30, -- Roblox не дал список мест — через столько секунд PlaceFinder спросит снова
		TicketSource = "NightGuardHub", -- метка в данных телепорта из хаба (музей принимает только такие)
		ReturnSource = "NightGuardMuseum", -- метка в данных телепорта из музея обратно в хаб
		TeleportRetries = 3, -- сколько раз пробовать ReserveServer и TeleportAsync
		RetryDelay = 2, -- секунд между попытками
	},

	Hub = { -- общее лобби (этап 9, S2): площадь перед музеем на закате, 4 фургона охраны
		Pads = 4, -- 4 фургона охраны (по 5 мест в каждом)
		CountdownSeconds = 15, -- отсчёт после первого присоединившегося к создателю; создатель может нажать START раньше
		-- Этап 11, U3 (решение 133): создатель настраивает фургон в окне VAN, остальные входят через окно JOIN.
		AloneSeconds = 60, -- создатель один: ждёт друзей столько секунд, потом фургон едет с ним
		FullSeconds = 5, -- все места заняты — отсчёт столько секунд
		Access = { "Everyone", "Friends", "OnlyMe" }, -- кто может войти: все / друзья создателя / только создатель
		DefaultSeats = 4, -- мест в окне VAN по умолчанию (1–5)
		VanWindow = { -- размеры окна VAN / JOIN (на телефоне компактнее, чтобы всё влезало и кнопки были крупнее)
			Width = 640,
			Height = 450,
			RowHeight = 48,
			RowGap = 10,
			LabelWidth = 150,
			StartHeight = 58,
			JoinLineStep = 44,
			JoinLineHeight = 36,
			TouchWidth = 576,
			TouchHeight = 410,
			TouchRowHeight = 52,
			TouchRowGap = 5,
			TouchLabelWidth = 128,
			TouchStartHeight = 56,
			TouchJoinLineStep = 42,
			TouchJoinLineHeight = 34,
		},
		Barrier = { -- светящийся барьер вокруг фургона (стенки и крыша): внутрь не зайти, касание открывает окно
			Height = 12,
			HalfWidth = 5, -- от оси фургона до боковой стенки
			Front = -7.8, -- перёд барьера (перед фургона в −Z)
			Back = 11.4, -- зад барьера, перед распахнутыми дверями (+Z)
			Color = Color3.fromHex("3BC6C1"),
			Transparency = 0.72, -- стенка со стороны площади (перед фургона, к ней ведут дорожки)
			SideTransparency = 0.88, -- остальные стенки и крыша — почти невидимые
			TouchDistance = 16, -- сервер: касание засчитывается, если игрок ближе этого к фургону
			TouchCooldown = 1.5, -- окно открывается не чаще раза в столько секунд
			ExitBehind = 2.5, -- выпрыгнувшего ставим на столько стадов за барьером (со стороны площади)
		},
		CheckSeconds = 0.2, -- как часто сервер проверяет состояние фургонов
		RemoteCooldown = 0.25, -- сервер: минимальный интервал между запросами VanConfigure / VanJoin / VanLeave / VanStart
		BlockedSeconds = 6, -- в Studio (телепорта нет) надпись висит столько, потом отсчёт сначала
		FailedSeconds = 5, -- телепорт не удался — надпись столько, потом отсчёт сначала
		LaunchTimeout = 20, -- команда не улетела за столько секунд — фургон снова открыт
		Color = Color3.fromHex("3BC6C1"), -- фургон ждёт игроков
		MineColor = Color3.fromHex("3FB56B"), -- твой фургон
		FullColor = Color3.fromHex("C8343A"), -- команда полная, а ты не в ней
		FriendsColor = Color3.fromHex("8E5BC2"), -- Friends only, а ты не в команде
		LaunchColor = Color3.fromHex("FFD23F"), -- фургон уезжает
		BlockedColor = Color3.fromHex("4A5266"), -- телепорт не удался или не работает в Studio
		PulseSeconds = 1.2,
		PulseTransparency = 0.45,
		LightRange = 16,
		LightBrightness = 1.6,
		LabelHeight = 6.5, -- табличка «2/5» и отсчёт над крышей фургона
		LabelMaxDistance = 130,
		Lighting = { -- тёплый закат на площади (S2, решение 105)
			ClockTime = 17.8,
			Brightness = 2.0,
			GeographicLatitude = 32,
			Ambient = Color3.fromRGB(145, 115, 102),
			OutdoorAmbient = Color3.fromRGB(168, 126, 106),
			ColorShiftTop = Color3.fromRGB(255, 185, 120),
			ColorShiftBottom = Color3.fromRGB(115, 95, 130),
			Atmosphere = {
				Density = 0.24,
				Offset = 0.1,
				Color = Color3.fromRGB(255, 182, 128),
				Decay = Color3.fromRGB(210, 120, 95),
				Glare = 0.65,
				Haze = 2.4,
			},
			ColorCorrection = {
				Brightness = 0.04,
				Contrast = 0.1,
				Saturation = 0.14,
				TintColor = Color3.fromRGB(255, 232, 212),
			},
			Bloom = {
				Intensity = 0.35,
				Size = 24,
				Threshold = 1.4,
			},
		},
		StreetLight = { -- уличные фонари на площади (уже горят на закате)
			Range = 32,
			Brightness = 1.6,
			Color = Color3.fromRGB(255, 212, 150),
		},
		PoliceFlash = { -- мигалки двух полицейских машин на площади
			Interval = 0.35,
			Range = 18,
			Brightness = 2.0,
			LowBrightness = 0.7,
		},
		Van = { -- фургон охраны: посадка через окно фургона (этап 11, барьер), двери и отъезд
			PromptDistance = 10,
			MaxTriggerDistance = 16, -- сервер: анти-эксплойт проверка дистанции при триггере
			DoorSeconds = 0.35,
			DoorOpenAngle = 105, -- градусов, на сколько распахнуты задние двери
			DriveDistance = 16, -- метров/стадов вперёд при отъезде (только на клиенте у пассажиров)
			DriveSeconds = 1.25,
			FadeStartSeconds = 0.8, -- экран плавно темнеет прямо перед остановкой фургона
			ClientDepartDelay = 1.55, -- сервер ждёт окончания локального отъезда и затемнения перед телепортом
			ExitRadius = 9, -- если выпрыгнувший игрок ближе этого к центру фургона, ставим у выхода
		},
		RecStepSeconds = 0.8, -- мигание REC на мониторах (если присутствуют)
		GuideColor = Color3.fromHex("FFCA51"), -- светящиеся дорожки от точки появления к фургонам
		Range = { -- тир: игрушечный пистолет у стойки, мишени выскакивают
			Seconds = 30, -- сколько длится стрельба
			Targets = 6, -- мишеней
			UpMin = 1.1, -- мишень стоит поднятой столько секунд (случайно между Min и Max)
			UpMax = 1.9,
			PopEvery = 0.55, -- как часто поднимается новая мишень
			MaxUp = 2, -- поднятых одновременно не больше
			ShotCooldown = 0.2, -- не чаще одного выстрела за столько секунд
			MaxDistance = 40, -- стрелок дальше этого от стойки — выстрел не считается
			PromptDistance = 7,
		},
		Course = { -- полоса препятствий вдоль западной стены: старт, прыжки, балка, столбики, финиш
			MaxSeconds = 120, -- дольше — забег не засчитывается (ушёл со старта и бросил)
			MinSeconds = 3, -- быстрее — не засчитывается (срезал)
		},
		WorldPromptDistance = 8, -- дистанция подсказки у сундука подарков, доски заданий и ларьков
		WorldTouchRadius = 4.5, -- подошёл к сундуку/доске — окно открывается само
		WorldTouchResetRadius = 7.5, -- отойти дальше, чтобы при следующем подходе открылось снова
		VendorWaveSpeed = 4.8, -- скорость взмаха руки продавца у ларька
		VendorWaveAngle = 18, -- угол взмаха (градусы)
		VendorWaveDistance = 95, -- дальше этого продавец не машет
		VendorWaveLowStep = 1 / 12, -- частота анимации продавца при SettingLowGraphics
		Camera = { -- этап 5, блок A: в хабе вид от третьего лица (в музее — от первого)
			MinZoom = 6, -- ближе камера к игроку не подходит
			MaxZoom = 20, -- дальше не отъезжает
		},
		Emotes = { -- эмоции в хабе (этап 7, задание K2)
			MaxMove = 0.05, -- персонаж считается стоящим, если MoveDirection меньше этого
			PanelWidth = 176,
			PanelTouchWidth = 148,
			ButtonHeight = 36,
			ButtonTouchHeight = 32,
			Gap = 6,
			List = {
				{ label = "WAVE", emote = "wave" },
				{ label = "DANCE", emote = "dance" },
				{ label = "CHEER", emote = "cheer" },
				{ label = "POINT", emote = "point" },
				{ label = "LAUGH", emote = "laugh" },
			},
		},
	},

	-- Алмазы 💎 (решение 74, этап 4, блок 1): даются за игру и сохраняются навсегда (server/ProfileStore, общий
	-- для хаба и музея). Тратятся на классы в магазине хаба (цены — Classes.<Name>.Price). Деньги забега ($) — отдельно.
	Diamonds = {
		NightAwards = { Easy = 1, Normal = 2, Hard = 3 },
		PerArrest = 0, -- баланс: за арест алмазов нет (деньги $ — Config.Money.PerArrest)
		FriendsBonus = 1, -- этап 9, S1: +1 💎 за забег, если с другом по Roblox пережили FriendsMinNights и больше ночей
		FriendsMinNights = 3, -- сколько ночей в забеге нужно пережить с другом по Roblox для бонуса
		EconVersion = 2, -- версия экономики в профиле (S1: старые балансы делятся на EconDivisor один раз)
		EconDivisor = 10, -- делитель старых балансов (округление вверх)
		Store = "PlayerProfile_v1", -- DataStore профиля: ключ — UserId, данные { diamonds, ownedClasses }
		Retries = 3, -- попыток каждого запроса к DataStore (Retry)
		RetryDelay = 1.5, -- секунд между попытками (вторая — ×2)
		ReloadSeconds = 30, -- профиль не загрузился (сбой Roblox) — пробуем снова через столько
		LoadWaitSeconds = 15, -- музей ждёт профиль прилетевшего из хаба не дольше, чтобы проверить его класс
		CloseWaitSeconds = 25, -- сервер закрывается — ждём сохранения не дольше (Roblox даёт до 30 сек)
		Color = Color3.fromHex("6FE3FF"), -- цвет алмазов в интерфейсе
	},

	-- Пиксельный стиль интерфейса (этап 5, блок A, решение 75): UI/PixelIcon, UI/PixelButton, UI/PixelWindow.
	-- Хаб сейчас, кнопки музея — в блоке D.
	PixelUI = {
		Font = "rbxasset://fonts/families/PressStart2P.json", -- пиксельный шрифт Roblox; если его нет — Enum.Font.Arcade
		Cell = 4, -- пикселей на клетку иконки кнопки слева (иконка 16 × 16 клеток = 64 пикселя)
		MinCell = 2, -- на маленьком экране клетка меньше, но не меньше этого
		ShadowTransparency = 0.6, -- тень иконки: та же иконка чёрным на 1 клетку вниз-вправо
		HoverScale = 1.1, -- мышь над кнопкой — иконка подрастает
		PressScale = 0.88, -- нажали — сжимается
		HoverRock = 6, -- и покачивается на столько градусов в каждую сторону
		RockSeconds = 0.35, -- за столько секунд из стороны в сторону
		ClickSound = "rbxassetid://9120484192", -- ВРЕМЕННЫЙ: Wall Light Switch выше тоном — клик кнопки
		ClickVolume = 0.35,
		ClickSpeed = 1.8,
		WindowCell = 4, -- пикселей на клетку каймы окна
		HudCell = 3, -- кнопки на экране музея (этап 5, блок D): SHOP, фразы, оружие — иконка 48 пикселей
		-- Кнопки на телефоне (справа внизу и «Меню») — в Config.Mobile (этап 8, блок Q).
		-- Мультяшный стиль (этап 10, решения 119 и 125–127) — и в хабе, и в музее (раньше «реалистичный» только в музее):
		--   * иконки — картинки (ImageLabel), если для иконки задан asset id ниже в Images;
		--     нет id — рисуется старая пиксельная иконка, ничего не ломается;
		--   * рамки кнопок и окон — скруглённые, с объёмом (градиент) и тёмной «подошвой» снизу;
		--   * надписи — Fredoka One с толстой тёмной обводкой вместо Press Start 2P.
		-- Картинки (решение 128) сгенерированы в Meta AI и загружены 30.11; id — в Images (иконки) и Backgrounds (фоны окон).
		-- Пустое поле — пиксельная иконка из кода (оружие, перезарядка, присед, клавиши, стрелки). Новая картинка: загрузить PNG
		-- в Roblox и вписать "rbxassetid://1234567890".
		Real = {
			Enabled = true, -- этап 10: мультяшный стиль везде (решение 125)
			Font = "rbxasset://fonts/families/FredokaOne.json", -- решение 126: Fredoka One
			StrokeColor = Color3.fromHex("161B33"), -- обводка надписей — тёмно-синяя
			StrokeDivider = 7, -- толщина обводки = размер шрифта / столько (не меньше 2)
			SoleColor = Color3.fromHex("10142A"), -- «подошва» под кнопками и окнами
			SoleTransparency = 0.1,
			ShadowTransparency = 0.55, -- мягкая тень под картинкой иконки
			ShadowOffset = 0.05, -- сдвиг тени вниз-вправо (доля размера иконки)
			Pixelated = false, -- картинки Meta AI большие и уже пиксельные: обычное сглаживание, иначе при уменьшении рябят
			Images = {
				Shop = "rbxassetid://91067767811309",
				Chat = "rbxassetid://112337336522430",
				Dash = "rbxassetid://89422113431798",
				Sensor = "rbxassetid://109241504054718",
				Phone = "rbxassetid://106867914753148",
				Pistol = "", -- pistol.png
				Rifle = "", -- rifle.png
				Shotgun = "", -- shotgun.png
				Taser = "", -- taser.png
				Medkit = "rbxassetid://112537906124853",
				Reload = "", -- reload.png
				Crouch = "", -- crouch.png
				Fire = "rbxassetid://117746902871276",
				Painting = "rbxassetid://140094308547845",
				Moon = "rbxassetid://83096012010606",
				Thief = "rbxassetid://115286621584516",
				KeyF = "", -- keyf.png
				Check = "", -- Check.png (лист 8: галочка «шаг выполнен»)
				Arrow = "", -- Arrow.png (лист 8; ArrowRight, ArrowLeft и ArrowDown — та же картинка, повёрнутая; стрелка обучения)
				-- этап 10: остальные иконки (имена — как в UI/PixelIcon и tools/nvidia/icons.json)
				Diamond = "rbxassetid://98391679761306",
				Coins = "rbxassetid://122996222724811",
				Store = "rbxassetid://135553873323800",
				Classes = "rbxassetid://137228985322260",
				Skins = "rbxassetid://121036980264265",
				HowToPlay = "rbxassetid://94688930148583",
				Gift = "rbxassetid://126226983902572",
				Group = "rbxassetid://100487479195534",
				Favorite = "rbxassetid://96273473372878",
				Quests = "rbxassetid://118710580263360",
				Medal = "rbxassetid://123239950904690",
				Trophy = "rbxassetid://131888770388690",
				Collection = "rbxassetid://92812745418937",
				Exhibit = "rbxassetid://100712148723099",
				Chest = "rbxassetid://123356853452797",
				Codes = "rbxassetid://102946825967810",
				Invite = "rbxassetid://140393202341456",
				Settings = "rbxassetid://85226371004712",
				Stats = "rbxassetid://88699126372846",
				Emotes = "rbxassetid://90178153016609",
				Flashlight = "rbxassetid://101631064943460",
				Lock = "rbxassetid://119475235233572",
				Medic = "rbxassetid://100233247158958",
				Scout = "rbxassetid://107736366438674",
				Detective = "rbxassetid://122266132868308",
				Keeper = "rbxassetid://133652267254009",
				Sun = "rbxassetid://126358781540332",
				Eye = "rbxassetid://100039668297370",
				Handcuffs = "rbxassetid://118886932603781",
				-- этап 11 (решение 138, U1): листы 7–9 Meta AI, файлы tools/nvidia/out/icons/<имя>.png. Пусто — запасная
				-- пиксельная иконка (UI/PixelIcon, FALLBACK). Номера впишет тот, кто загрузит картинки в Roblox.
				Close = "", -- Close.png (красный крестик окна)
				Tap = "", -- Tap.png (палец: обучение на телефоне)
				MouseLeft = "", -- MouseLeft.png (ЛКМ: обучение на компьютере)
				Dog = "", -- Dog.png (умение кинолога)
				Assault = "", -- Assault.png (щит: умение штурмовика)
				Skull = "", -- Skull.png (сложность: 1–3 черепа)
				Seats = "", -- Seats.png (места в фургоне)
				Globe = "", -- Globe.png (EVERYONE)
				Friends = "", -- Friends.png (FRIENDS)
				Cassette = "", -- Cassette.png (CONTINUE)
				NewGame = "", -- NewGame.png (NEW GAME)
				Play = "", -- Play.png (START)
				Van = "", -- Van.png (заголовок окна фургона)
				Clock = "", -- Clock.png (таймер на HUD)
			},
			-- Этап 11 (U1, U7): кнопки, рамки и плашки картинками, режутся на 9 частей (ImageLabel.SliceCenter: углы
			-- не растягиваются). Пусто — рамка рисуется кодом, как раньше. Size — размер картинки в пикселях.
			Buttons = {
				Green = "", -- ButtonGreen.png
				Red = "", -- ButtonRed.png
				Blue = "", -- ButtonBlue.png
				Yellow = "", -- ButtonYellow.png
				Gray = "", -- ButtonGray.png
				Size = Vector2.new(477, 317),
				Slice = Rect.new(60, 60, 417, 257),
				SliceScale = 0.12, -- углы на экране: 60 пикселей картинки × это = ~7 точек
			},
			Frames = {
				Window = "", -- Frame.png (золотая рамка окна)
				WindowSize = Vector2.new(471, 458),
				WindowSlice = Rect.new(112, 112, 359, 346),
				WindowSliceScale = 0.14,
				Money = "", -- PlateMoney.png (плашка денег)
				Timer = "", -- PlateTimer.png (плашка таймера)
				Diamonds = "", -- PlateDiamond.png (плашка алмазов)
				PlateSize = Vector2.new(477, 218),
				PlateSlice = Rect.new(60, 60, 417, 158),
				PlateSliceScale = 0.12,
			},
			-- Обучение (U5): прыгающая стрелка и клавиши. Буква клавиши пишется поверх пустой клавиши (Key — квадратная,
			-- KeyWide — для Tab и Shift): так буквы всегда верные.
			-- Стрелка обучения — Images.Arrow (Arrow.png, смотрит вправо, поворачивается кодом).
			Tutorial = {
				Key = "", -- KeyBlank.png
				KeyWide = "", -- KeyWide.png
				KeyWideSize = Vector2.new(445, 275),
			},
			-- Иконка умения класса (U6): умение из Config.Classes → имя иконки в Images.
			Abilities = {
				Dash = "Dash",
				Phone = "Phone",
				FirstAid = "Medic",
				Sensor = "Sensor",
				SprintPlus = "Scout",
				Dog = "Dog",
				Tough = "Assault",
				Mark = "Detective",
				Safe = "Keeper",
			},
			-- Окно фургона (U3): пункт → имя иконки в Images.
			Van = {
				Seats = "Seats",
				Everyone = "Globe",
				Friends = "Friends",
				OnlyMe = "Lock",
				Difficulty = "Skull",
				Continue = "Cassette",
				New = "NewGame",
				Start = "Play",
				Title = "Van",
			},
			-- Фоны окон (этап 10): картинка под содержимым окна, полупрозрачная. Пусто — без картинки.
			-- Window — для всех окон, у которых нет своей; остальные — по имени окна (PixelWindow, поле name).
			Backgrounds = {
				Window = "rbxassetid://96388042213962",
				Results = "rbxassetid://103807657167297",
				Shop = "rbxassetid://108586266012452",
				Classes = "rbxassetid://91622648886433",
				Store = "rbxassetid://73783839352819",
			},
			BackgroundTransparency = 0.55, -- насколько прозрачен фон окна (текст поверх должен читаться)
		},
	},

	-- Телефон (этап 8, блок Q, решения 102–103): раскладка «одна умная кнопка». Работает только при Theme.touchOnly(),
	-- на компьютере ничего не меняется. Размеры — в точках для опорного экрана высотой RefHeight (667 × 375,
	-- 844 × 390 почти такой же); на других экранах кнопки умножаются на масштаб от высоты (UI/Mobile.luau).
	-- Справа внизу: прыжок Roblox в углу, левее него — умная кнопка, над ней — кнопка оружия; над прыжком — маленькая R
	-- и умение класса. Слева сверху, рядом с кнопками Roblox, — «Меню». Слева внизу — джойстик Roblox.
	Mobile = {
		RefHeight = 375, -- опорная высота экрана
		UiShrink = 0.75, -- этап 10, решение 126: весь интерфейс на телефоне на 25 % меньше (кнопки — не меньше MinTouch)
		StanceSize = 44, -- присед и наклоны — маленькие кнопки рядом с умной кнопкой (решение 126)
		MinScale = 0.85, -- масштаб кнопок от высоты экрана — не меньше и не больше
		MaxScale = 1.6,
		Margin = 8, -- отступ от краёв безопасной зоны
		Gap = 10, -- между кнопками справа (и до прыжка)
		SmartSize = 104, -- умная кнопка (круг)
		WheelSize = 64, -- кнопка оружия над умной кнопкой
		ReloadSize = 52, -- маленькая R над прыжком
		AbilitySize = 64, -- умение класса или телефон оператора — над R
		MenuSize = 44, -- кнопка «Меню»: не меньше пальца
		MinTouch = 44, -- кнопки и крестики окон после всех масштабов — не меньше
		MinTextSize = 14, -- надписи TextScaled (Theme.label, Theme.button) — не меньше
		JoystickZone = Vector2.new(0.4, 0.45), -- слева внизу: доля ширины и высоты, где ничего своего не ставим
		PanelWidth = 0.7, -- плашки поверх игры (обучение, баннеры, подсказки) — не шире этой доли экрана
		WindowMargin = 8, -- окна: отступ от краёв безопасной зоны (окно и так закрывает игру)
		-- Колесо оружия: кнопки по дуге вокруг кнопки оружия, вверх-влево (градусы: 90 — вверх, 180 — влево)
		WheelRadius = 150,
		WheelStartAngle = 105,
		WheelStepAngle = 22.5,
		WheelItemSize = 56,
		MenuItemWidth = 92, -- кнопка в панели меню (подпись HOW TO PLAY влезает)
		MenuColumns = 5, -- столбиков в панели меню, не больше
		PromptIcons = { -- иконка умной кнопки по словам в тексте подсказки ProximityPrompt (ActionText)
			{ Word = "arrest", Icon = "Thief" },
			{ Word = "tackle", Icon = "Thief" },
			{ Word = "cuff", Icon = "Thief" },
			{ Word = "push", Icon = "Thief" },
			{ Word = "catch", Icon = "Thief" },
			{ Word = "check", Icon = "Eye" },
			{ Word = "revive", Icon = "Medkit" },
			{ Word = "help", Icon = "Medkit" },
			{ Word = "repair", Icon = "Settings" },
			{ Word = "fix", Icon = "Settings" },
			{ Word = "reset", Icon = "Settings" },
			{ Word = "power", Icon = "Settings" },
			{ Word = "buy", Icon = "Shop" },
			{ Word = "put in", Icon = "Shop" },
			{ Word = "need", Icon = "Shop" },
			{ Word = "shop", Icon = "Shop" },
		},
		AutoReloadDelay = 0.25, -- магазин пуст — перезарядка сама через столько секунд
		-- Автострельба (решение 103): в налёт, огнестрел в руках, луч из центра камеры попал в грабителя — выстрел сам,
		-- с обычной скорострельностью оружия. Сервер проверяет выстрел как обычно.
		AutoFire = {
			Enabled = true,
			RangeFactor = 1, -- доля дальности оружия, на которой стреляет сам
			HoldSeconds = 0.12, -- прицел ушёл с грабителя — ещё столько секунд держим курок (автомат не дёргается)
		},
	},

	-- Ежедневные подарки в хабе (этап 5, блок A, решение 76): 7 дней подряд, пропустил день — снова с 1-го.
	-- День — номер дня по UTC (время сервера), хранится в профиле игрока (ProfileStore, PlayerProfile_v1).
	DailyGift = {
		Rewards = { 1, 1, 2, 2, 3, 3, 5 }, -- баланс (этап 9, S1): алмазы 💎 за 1-й … 7-й день подряд
		DaySeconds = 86400, -- длина дня (новый день — в 00:00 UTC)
	},

	-- Промокоды (этап 9, S4, решение 107): владелец добавляет коды сюда (ключ ЗАГЛАВНЫМИ, регистр ввода не важен).
	-- Expires — дата окончания включительно по UTC ("YYYY-MM-DD", действует до 23:59:59 UTC этого дня).
	Codes = {
		LAUNCH = { Diamonds = 5, Expires = "2027-01-31" },
		TIKTOK = { Diamonds = 5, Expires = "2027-03-01" }, -- для роликов TikTok, Shorts и Reels (владелец 01.12)
	},
	CodeSettings = {
		MaxLength = 20, -- макс. длина строки от клиента
		Cooldown = 2, -- не чаще 1 раза в 2 сек на игрока
	},

	-- Приглашение друзей (этап 9, S6, решение 109): кнопка INVITE (хаб и музей), LaunchData = UserId пригласившего.
	-- Новичок зашёл впервые по приглашению → ему +2 💎 к подарку новичка, пригласившему +2 💎 (макс. 10 наград).
	Invite = {
		InviterDiamonds = 2,
		InviteeDiamonds = 2,
		MaxRewards = 10,
		MaxUserIdDigits = 15,
		Key = Enum.KeyCode.J, -- клавиша приглашения в музее
		KeyLabel = "J",
	},

	-- Покупки за Robux (этап 9, S8, решение 111): честные товары без случайных наград (игроки — дети).
	-- Номера Developer Products (созданы 01.12 через Open Cloud, цены в Creator Hub: наборы 25 / 99 / 249 R$,
	-- классы 29–249 R$); товар с ProductId = 0 не показывается.
	RobuxProducts = {
		MaxReceiptHistory = 50, -- сколько последних PurchaseId хранить в профиле (защита от повторной выдачи)
		PromptCooldown = 1.5, -- не чаще 1 раза в 1.5 сек на игрока
		DiamondOrder = { "Pack10", "Pack50", "Pack150" },
		Diamonds = {
			Pack10 = { ProductId = 3738072542, Amount = 10, Title = "STARTER PACK" },
			Pack50 = { ProductId = 3738072658, Amount = 50, Title = "GUARD PACK" },
			Pack150 = { ProductId = 3738072686, Amount = 150, Title = "VAULT PACK" },
		},
		Classes = {
			Operator = 3738072841,
			Medic = 3738072989,
			Technician = 3738073058,
			Scout = 3738073095,
			DogHandler = 3738073192,
			Assault = 3738073215,
			Detective = 3738073305,
			Keeper = 3738073489,
		},
	},

	-- Опыт, уровни и звания (этап 6, блок H1, решение 85). Хранятся в профиле (ProfileStore, PlayerProfile_v1),
	-- общие для хаба и музея. Считает и сохраняет только сервер (ProgressService).
	Progress = {
		XpNight = 50, -- баланс: опыт каждому на смене за пережитую ночь
		XpArrest = 10, -- баланс: за свой арест (вор, сдавшийся или оглушённый грабитель)
		XpTeamBuy = 5, -- баланс: за покупку для команды (крыло, зал, экспонат, камера, сетка, сигнализация) — каждому, кто вложил
		XpRevive = 20, -- баланс: за подъём друга
		-- Сколько опыта нужно, чтобы с уровня L перейти на L+1: Base * L ^ Power (уровень 2 — 25, 5 — ~380 всего,
		-- 10 — ~2300, 20 — ~13 000, 50 — ~120 000; ночь с 5 арестами — 100)
		LevelBase = 25,
		LevelPower = 1.4,
		MaxLevel = 100,
		LevelDiamonds = 0, -- баланс (этап 9, S1): алмазов 💎 за каждый новый уровень
		RankDiamonds = 3, -- баланс (этап 9, S1): алмазов 💎 за новое звание
		-- Звания по уровням: от какого уровня, цвет плашки над головой
		Ranks = {
			{ Name = "ROOKIE", Level = 1, Color = Color3.fromHex("A9B4C6") },
			{ Name = "GUARD", Level = 5, Color = Color3.fromHex("3BC6C1") },
			{ Name = "SENIOR GUARD", Level = 10, Color = Color3.fromHex("3FB56B") },
			{ Name = "SERGEANT", Level = 15, Color = Color3.fromHex("6FA8FF") },
			{ Name = "LIEUTENANT", Level = 20, Color = Color3.fromHex("B07CFF") },
			{ Name = "CAPTAIN", Level = 30, Color = Color3.fromHex("E8913A") },
			{ Name = "CHIEF", Level = 40, Color = Color3.fromHex("E0575B") },
			{ Name = "LEGEND", Level = 50, Color = Color3.fromHex("FFD34D") },
		},
		Plate = { -- плашка над головой (BillboardGui)
			Height = 2.7, -- стадов над серединой головы (выше имени Roblox)
			MaxDistance = 70,
			TextSize = 8, -- пиксельный шрифт, кратно 8
		},
		Salute = { -- салют на новом уровне
			Particles = 70,
			Colors = { Color3.fromHex("FFD34D"), Color3.fromHex("3BC6C1"), Color3.fromHex("E0575B"), Color3.fromHex("6FE3FF"), Color3.fromHex("3FB56B") },
		},
		SaveDelay = 6, -- прогресс пишется не сразу, а через столько секунд одним UpdateAsync (Roblox: ключ — не чаще раза в 6 сек)
		DayCheckSeconds = 60, -- раз в столько секунд сервер проверяет, не начался ли новый день (новые задания)
		-- Подарок новичку: новый профиль сразу получает алмазы и бесплатный забег любым некупленным классом
		NewbieDiamonds = 10,
		NewbieFreeTries = 1,
	},

	-- Престиж (этап 9, S9, решение 112): сброс уровня и опыта до 1 на уровне 30 ради звезды P1..P10,
	-- постоянного бонуса к опыту (+10% за звезду, макс +50%), +5 💎 за каждую звезду и цветной рамки на плашке.
	Prestige = {
		Level = 30, -- минимальный уровень для престижа
		Max = 10, -- шаги P1..P10
		XpBonusPerStar = 0.10, -- +10% опыта навсегда за каждую звезду
		XpBonusMax = 0.50, -- максимум +50% опыта
		DiamondsPerStar = 5, -- +5 💎 один раз за каждую звезду
		Cooldown = 2, -- сек между запросами престижа
		StepColors = { -- своя цветная рамка для каждого шага P1..P10
			Color3.fromHex("CD8A4A"), -- P1 Bronze
			Color3.fromHex("C9CED6"), -- P2 Silver
			Color3.fromHex("FFD34D"), -- P3 Gold
			Color3.fromHex("3FB56B"), -- P4 Emerald
			Color3.fromHex("3BC6C1"), -- P5 Cyan
			Color3.fromHex("4F8BFF"), -- P6 Sapphire
			Color3.fromHex("B07CFF"), -- P7 Amethyst
			Color3.fromHex("E84A5F"), -- P8 Crimson
			Color3.fromHex("FF6EC7"), -- P9 Rose
			Color3.fromHex("7DF9FF"), -- P10 Diamond
		},
	},

	-- Ежедневные задания (этап 6, блок H1): 3 в день, день — по UTC, как у подарков. Выбираются случайно из списка
	-- (одинаково на всех серверах: зерно — игрок и день), сложность — индекс в Goals, награда — тот же индекс в Rewards.
	-- Прогресс считает сервер и сразу сохраняет в профиль. %d — цель, %s — класс.
	Quests = {
		PerDay = 3,
		List = {
			{ Kind = "Arrest", Text = "ARREST %d THIEVES", TextOne = "ARREST A THIEF", Goals = { 3, 6, 10 }, Rewards = { 2, 3, 5 } },
			{ Kind = "Survive", Text = "SURVIVE %d NIGHTS", TextOne = "SURVIVE A NIGHT", Goals = { 2, 3, 5 }, Rewards = { 2, 3, 5 } },
			{ Kind = "BuyWing", Text = "HELP BUY %d WINGS", TextOne = "HELP BUY A WING", Goals = { 1, 2 }, Rewards = { 3, 5 } },
			{ Kind = "Taser", Text = "STUN %d THIEVES WITH A TASER", TextOne = "STUN A THIEF WITH A TASER", Goals = { 1, 3 }, Rewards = { 2, 4 } },
			{ Kind = "Repair", Text = "REPAIR %d CAMERAS", TextOne = "REPAIR A CAMERA", Goals = { 1, 2 }, Rewards = { 2, 4 } },
			{ Kind = "Revive", Text = "REVIVE OR WIN SOLO %d TIMES", TextOne = "REVIVE OR WIN SOLO", Goals = { 1, 2 }, Rewards = { 3, 5 } },
			{ Kind = "BuyExhibit", Text = "HELP BUY %d EXHIBITS", TextOne = "HELP BUY AN EXHIBIT", Goals = { 1, 3 }, Rewards = { 2, 4 } },
			{ Kind = "PlayClass", Text = "PLAY %d NIGHTS AS %s", TextOne = "PLAY A NIGHT AS %s", Goals = { 1, 2 }, Rewards = { 2, 4 } },
		},
	},

	-- Достижения (этап 6, блок H1). Засчитываются в профиле всегда; BadgeId — номер значка Roblox (01.12 Claude создал 5
	-- через Open Cloud; бесплатно — 5 в день, остальные 5 — со 02.12). 0 — значка пока нет, достижение видно только в игре.
	-- Stat — счётчик профиля: nights (пережитые ночи), arrests, revives, runs (забеги), raids (пережитые ночи с налётом),
	-- wingsRun (больше всего крыльев за один забег, в которые игрок вложил), kinds (сколько видов воров арестовал;
	-- Goal = 0 — все карточки воров коллекции: Collection.Thieves, с Фальшивым охранником, этап 6, блок H2).
	Badges = {
		Order = { "FirstArrest", "Nights5", "Nights10", "Nights20", "AllThieves", "RaidSurvivor", "Hero", "ShopLover", "NightOwl", "MastermindCaught" },
		FirstArrest = { Title = "FIRST ARREST", Text = "Arrest your first thief", Stat = "arrests", Goal = 1, BadgeId = 1942047824984170 },
		Nights5 = { Title = "5 NIGHTS", Text = "Survive 5 nights", Stat = "nights", Goal = 5, BadgeId = 688069409843381 },
		Nights10 = { Title = "10 NIGHTS", Text = "Survive 10 nights", Stat = "nights", Goal = 10, BadgeId = 1700719763943943 },
		Nights20 = { Title = "20 NIGHTS", Text = "Survive 20 nights", Stat = "nights", Goal = 20, BadgeId = 0 },
		AllThieves = { Title = "CAUGHT THEM ALL", Text = "Arrest every kind of thief, even the fake guard", Stat = "kinds", Goal = 0, BadgeId = 0 },
		RaidSurvivor = { Title = "RAID SURVIVOR", Text = "Survive a night with a raid", Stat = "raids", Goal = 1, BadgeId = 4401158346076633 },
		Hero = { Title = "HERO", Text = "Revive 10 teammates", Stat = "revives", Goal = 10, BadgeId = 0 },
		ShopLover = { Title = "SHOP LOVER", Text = "Help buy all 4 wings in one run", Stat = "wingsRun", Goal = 4, BadgeId = 0 },
		NightOwl = { Title = "NIGHT OWL", Text = "Play 10 runs", Stat = "runs", Goal = 10, BadgeId = 1732887775262320 },
		MastermindCaught = { Title = "MASTERMIND CAUGHT", Text = "Arrest the Mastermind boss on Boss Night", Stat = "bosses", Goal = 1, BadgeId = 0 },
		Retries = 3, -- попыток выдать значок Roblox (BadgeService, pcall с повтором)
		RetryDelay = 2,
	},

	-- Коллекция (этап 6, блок H2, решение 86): окно COLLECTION в хабе. Вор открывается, когда игрок его арестовал
	-- (вид — ThiefAttr.Kind), экспонат — когда игрок вложил деньги в его покупку (Exhibits.Slots), Мона Лиза — после
	-- первой пережитой ночи (её не покупают — её охраняют). Собрал всех — алмазы (один раз, по сохранённым данным).
	Collection = {
		Thieves = { "Pickpocket", "Breaker", "Brute", "Shadow", "Miner", "Glazier", "Cutter", "FakeGuard", "Mastermind" }, -- порядок карточек
		ThievesDiamonds = 15, -- баланс (этап 9, S1): все карточки воров (и достижение Caught Them All)
		ExhibitsDiamonds = 15, -- баланс (этап 9, S1): все экспонаты и Мона Лиза
		MonaLisa = "MonaLisa", -- ключ карточки Моны Лизы (последняя в списке экспонатов)
		MonaLisaTitle = "Mona Lisa",
		MonaLisaNights = 1, -- карточка Моны Лизы — после стольких пережитых ночей
	},

	-- Рекорды друзей (этап 6, блок H2, решение 86): в хабе и на GAME OVER — «Your friend X survived 9 nights — beat
	-- it!». Друзья — Players:GetFriendsAsync, рекорд — личный рекорд ночей из их профиля (stats.bestRun, GetAsync).
	-- Нет доступа к API или рекордов — строка скрыта.
	FriendRecords = {
		MaxFriends = 20, -- читаем профили не больше стольких друзей (лимит запросов DataStore)
		Show = 10, -- сколько лучших показывать в окне
		LoadDelay = 8, -- игрок вошёл — читаем через столько секунд (сначала грузится его профиль)
		RefreshSeconds = 600, -- перечитываем раз в столько секунд, пока игрок на сервере
		CacheSeconds = 600, -- рекорд друга помним столько секунд (общий кэш сервера)
		MinBudget = 20, -- запасы GetAsync меньше — дальше не читаем (оставляем профилям игроков)
		Spacing = 0.25, -- секунд между запросами
	},

	-- Награды за группу и «Избранное» (этап 5, блок A): группы пока нет — кнопки показывают «Coming soon!».
	Rewards = {
		GroupId = 0, -- номер группы Roblox; владелец пришлёт — награду сделаем отдельно
	},

	Leaderboard = { -- доска рекордов в хабе (блок 6, этап 9 S3): топ команд по ночам и топ игроков по арестам
		Top = 10, -- сколько строк на доске
		MinNights = 1, -- записываем рекорд, если продержались хотя бы столько ночей
		AllTimeStore = "TeamNightsAllTime_v1", -- OrderedDataStore за всё время
		WeeklyStorePrefix = "TeamNightsWeek_v1_", -- + номер недели: своё хранилище на каждую неделю
		ArrestsStore = "PlayerArrestsAllTime_v1", -- OrderedDataStore: аресты каждого игрока за всё время (S3)
		WeekOffsetSeconds = 345600, -- неделя начинается в понедельник 00:00 UTC (1.1.1970 был четверг)
		RefreshSeconds = 60, -- как часто хаб перечитывает доску
		Retries = 3, -- попыток каждого запроса к DataStore
		RetryDelay = 1.5,
	},

	GameOver = { -- конец забега в музее (блок 6): Play again / Lobby
		ChoiceSeconds = 20, -- ничего не нажал за столько — в лобби
		WaitTeamSeconds = 20, -- музей ждёт команду из хаба не дольше стольких секунд после первого игрока

	},

	Phases = { -- дни и ночи растут с каждым днём забега (решение 66)
		DayFirstSeconds = 60, -- 1-й день: туристы, покупки (этап 5, блок B, решение 77: было 30 — не успевали дойти до картины)
		DayGrowSeconds = 10, -- каждый следующий день длиннее на столько
		DayMaxSeconds = 60, -- но не длиннее
		NightFirstSeconds = 75, -- 1-я ночь: 75 сек (этап 8, решение 101)
		NightGrowSeconds = 15, -- каждая следующая ночь длиннее на столько
		NightMaxSeconds = 165,
		ResultsSeconds = 10, -- экран итога, потом новый день или лобби
		TickSeconds = 0.25, -- как часто игровой цикл проверяет состояние
		DaySkipMinElapsed = 5, -- сколько секунд дня должно пройти перед досрочным стартом ночи
		DaySkipCooldown = 0.4, -- защита от спама кнопки READY
	},

	Clock = { -- часы ночи всегда идут 00:00 -> 06:00, как бы долго ни шла ночь
		StartHour = 0, -- ночь идёт с 00:00
		EndHour = 6, -- до 06:00
	},

	Cameras = { -- 12 мест для камер (блок 2): первая бесплатная, остальные покупаются
		Price = 50, -- баланс: цена одной камеры (удержание F у таблички CAMERA SPOT, можно вскладчину)
		FreeIndices = { 1 }, -- эти камеры работают сразу и бесплатно (1 — на Мону Лизу)
		InstallSeconds = 0.6, -- купленная камера плавно выезжает на кронштейн
		PlaqueColor = Color3.fromHex("D4A93A"), -- табличка CAMERA SPOT: место свободно
		PlaqueOwnedColor = Color3.fromHex("3FB56B"), -- камера куплена
		StaticSeconds = 0.3, -- помеха при переключении
		FieldOfView = 80,
		-- Имена по номерам (номер места = порядок в MapBuilder)
		Names = {
			"Mona Lisa",
			"Center Hall",
			"South Entrance",
			"West Entrance",
			"North Entrance",
			"East Entrance",
			"Sculpture Hall",
			"Dinosaur Hall",
			"Jewelry Hall",
			"Space Hall",
			"Jewelry Vault",
			"Space Rocket",
		},
		NightSaturation = -1, -- ночью картинка чёрно-белая
		NightContrast = 0.25,
		NightExposure = 3.5, -- ночное видение: камеры видят в темноте (яркость картинки ×2^3.5)
		ConsoleHoldSeconds = 0.5, -- сколько держать F у пульта
		ConsolePromptDistance = 8,
		RepairHoldSeconds = 2, -- сколько держать F у рубильника рядом с пультом (все камеры) или у таблички CAMERA SPOT под сломанной камерой (только она); у техника — сразу
		FixPromptName = "CameraFixPrompt", -- имя кнопки ремонта на табличке (её ищет Abilities.client у техника)
		RepairPromptDistance = 10, -- с какого расстояния видно кнопку «Repair camera» на табличке CAMERA SPOT (табличка на высоте 5)
		PlaqueBrokenColor = Color3.fromHex("FF5A5A"), -- табличка под сломанной камерой: «CAM 3 / NO SIGNAL»
		-- Рубильник «перезапуск камер» справа от пульта: у него своя кнопка F, на пульте — «Watch cameras»
		-- (на одну клавишу Roblox показывает одну ближайшую кнопку)
		ResetSwitchGap = 0.6, -- от правого края пульта
		ResetSwitchSize = Vector3.new(1.4, 3.2, 1.2),
		ResetSwitchColor = Color3.fromHex("2B2F3A"),
		ResetLampOffColor = Color3.fromHex("4A1C1E"), -- все камеры работают
		ResetLampOnColor = Color3.fromHex("FF3B3B"), -- есть сломанные: лампа горит, пора перезапускать
	},

	Difficulty = { -- каждая следующая ночь сложнее (решение 50); число воров — Thief.PerPlayer*
		SpeedGrowthPerNight = 0.04, -- баланс: воры быстрее на 4% каждую ночь
		MaxSpeedMultiplier = 1.3, -- но не быстрее, чем в 1,3 раза
	},

	-- Сохранение забега (этап 11, U4, решение 135): server/RunSave, слот у создателя фургона
	RunSave = {
		Store = "RunSave_v1", -- DataStore: ключ — UserId создателя
		Version = 1,
		Retries = 3, -- попыток каждого запроса (Retry)
		RetryDelay = 1.5,
	},

	DifficultyLevels = { -- уровни сложности забега (этап 11, U2, решение 134: выбирает создатель фургона в хабе)
		Order = { "Easy", "Normal", "Hard" },
		Default = "Normal", -- музей без хаба (Studio, прямой вход) играет на Normal
		Easy = {
			Title = "EASY",
			Thieves = 1, -- воров столько же
			Speed = 0.9, -- воры на 10 % медленнее
			Reward = 0.75, -- доллары за арест, доход дня и алмазы в итоге ночи ×0,75
			CountsForRecords = false, -- не считается в bestRun, рекорды друзей и таблицу лидеров
		},
		Normal = {
			Title = "NORMAL",
			Thieves = 1,
			Speed = 1,
			Reward = 1,
			CountsForRecords = true,
		},
		Hard = {
			Title = "HARD",
			Thieves = 1.25, -- воров ×1,25 (округление вверх)
			Speed = 1.1, -- воры на 10 % быстрее
			Reward = 1.5, -- награда ×1,5
			CountsForRecords = true,
		},
	},

	-- Виды воров по порядку появления (блок 3): новый вид каждые 2 ночи, перед ночью надпись NEW THIEF
	ThiefOrder = { "Pickpocket", "Breaker", "Brute", "Shadow", "Miner", "Glazier", "Cutter" },
	ThiefTypes = {
		-- Title — имя в надписи NEW THIEF; FromNight — с какой ночи приходит (баланс);
		-- Weight — как часто попадается среди обычных воров волны; SpeedMul — скорость от обычного вора;
		-- Door = false — приходит не через дверь (подкоп, крыша), такого не ставят в «клещи» и т.п.
		Pickpocket = { -- обычный вор в маске
			Title = "PICKPOCKET",
			FromNight = 1,
			Weight = 3,
			SpeedMul = 1,
			Door = true,
			Smoke = true, -- блок R3: один раз бросает дымовую шашку, когда охранник близко
			Color = Color3.fromHex("151515"), -- весь в чёрном
		},
		Breaker = { -- Взломщик: ломает ближайшую камеру, потом крадёт как обычный
			Title = "CAMERA BREAKER",
			FromNight = 3,
			Weight = 1.2,
			SpeedMul = 1,
			Door = true,
			Color = Color3.fromHex("5A1A1A"), -- тёмно-красный костюм, чтобы отличался
			BreakSeconds = 2, -- сколько ломает камеру (встаёт на полу под кронштейном камеры)
		},
		Brute = { -- Громила: большой и медленный, не убегает, бьёт охранника спереди, бьёт витрины
			Title = "BRUTE",
			FromNight = 5,
			Weight = 1,
			SpeedMul = 0.8, -- баланс: медленнее обычного вора
			Door = true,
			NoFlee = true, -- не убегает от охраны
			NoTackle = true, -- решение 121: толкнуть только сзади (Catch.BehindArc) или когда несёт добычу; иначе отталкивает
			WalkAnim = "Stomp", -- тяжёлая походка (и когда бежит)
			RunAnim = "Stomp",
			Scale = 1.18, -- крупнее обычного вора
			Width = 1.22, -- и шире в плечах
			Skin = Color3.fromHex("D9A27A"),
			Shirt = Color3.fromHex("ECECEC"), -- белая майка
			Pants = Color3.fromHex("2F3B52"),
			PunchRange = 6, -- баланс: охранник ближе этого и спереди — получает удар
			PunchCone = 0.3, -- «спереди»: угол до ~72° от того, куда смотрит Громила
			PunchWindup = 0.4, -- замах (охранник успевает отпрыгнуть)
			PunchSeconds = 1, -- весь удар с возвратом
			PunchCooldown = 2.5, -- бьёт не чаще (поэтому вдвоём его можно взять)
			KnockSeconds = 3, -- баланс: охранник лежит столько секунд
			SmashChance = 0.4, -- баланс: как часто Громила без плана сначала разбивает витрину
			SmashSeconds = 2.2, -- сколько бьёт витрину (два удара)
		},
		Shadow = { -- Тень: весь в чёрном, шагов не слышно, в темноте почти не виден
			Title = "SHADOW",
			FromNight = 7,
			Weight = 1.5,
			SpeedMul = 1,
			Door = true,
			Silent = true,
			Vanish = true, -- блок R3: в темноте раз в 20 сек почти невидим 3 сек
			WalkAnim = "Prowl", -- крадётся на полусогнутых
			Color = Color3.fromHex("1C1C24"), -- не совсем чёрный: в луче фонарика его видно
			Hoodie = Color3.fromHex("202029"),
		},
		Miner = { -- Шахтёр: копает подкоп и вылезает из пола рядом с экспонатом
			Title = "MINER",
			FromNight = 9,
			Weight = 0.7,
			SpeedMul = 1,
			Door = false, -- приходит из-под пола
			Skin = Color3.fromHex("E8B48C"),
			Shirt = Color3.fromHex("6B7A8F"), -- рукава рубашки
			Overalls = Color3.fromHex("2E4A7D"), -- синий комбинезон
			Helmet = Color3.fromHex("F2C230"),
			DigSeconds = 60, -- баланс: сколько копает (не видно и не слышно)
			DigJitter = 8, -- ± случайно, чтобы шахтёры волны вылезали не в одну секунду
			CrackSeconds = 2.5, -- за столько секунд до появления пол трескается, гул и пыль
			EmergeSeconds = 1.8, -- вылезает из дыры
			EmergeDepth = 5.5, -- начинает вылезать с такой глубины под полом
			EmergeDistance = 6, -- дыра на таком расстоянии от экспоната
			LampRange = 18, -- фонарь на каске
			LampBrightness = 1.6,
			LampAngle = 50,
		},
		Glazier = { -- Стекольщик: режет стеклянный потолок центра и спускается на верёвке к Моне Лизе
			Title = "GLASS CUTTER",
			FromNight = 11,
			Weight = 0.5,
			SpeedMul = 1,
			Door = false, -- приходит по крыше
			NoFlee = true, -- раз уж спустился, идёт до конца
			Skin = Color3.fromHex("E8B48C"),
			Suit = Color3.fromHex("22262E"),
			Harness = Color3.fromHex("F28C28"),
			Helmet = Color3.fromHex("F2F4F7"),
			CutSeconds = 5, -- баланс: режет круг в стекле
			HoleRadius = 2, -- радиус дыры
			WaitMax = 30, -- баланс: ждёт на крыше, пока охрана отойдёт от места спуска, не дольше
			ClearRadius = 22, -- спускается, когда охраны ближе этого к месту спуска нет
			DescendSeconds = 4, -- спуск на верёвке
			ClimbSeconds = 7, -- баланс: подъём с добычей (снизу его ещё можно успеть арестовать)
			LandOffset = 2.5, -- приземляется перед экспонатом на столько дальше места вора
			SkylightMargin = 3, -- дыра не ближе этого к раме стеклянного потолка
		},
		Cutter = { -- Светорез: вырубает у щитка POWER свет и камеры во всём музее
			Title = "POWER CUTTER",
			FromNight = 13,
			Weight = 0.5,
			SpeedMul = 1,
			Door = true,
			Skin = Color3.fromHex("C98E66"),
			Coverall = Color3.fromHex("46505E"),
			Cap = Color3.fromHex("1E2A44"),
			Stripe = Color3.fromHex("F2C230"),
			WorkSeconds = 4, -- баланс: сколько возится у щитка
		},
		FakeGuard = { -- Фальшивый охранник (только в плане Fake Guard): копия игрока в форме охраны
			Title = "FAKE GUARD",
			FromNight = 4,
			Weight = 0, -- обычной волной не приходит
			SpeedMul = 1,
			Door = true,
			NoFlee = true, -- ходит спокойно, не убегает
			WalkAnim = "Patrol",
			WalkSpeed = 11, -- спокойный шаг охранника (до кражи)
			WatchRadius = 30, -- крадёт, только когда ни один охранник ближе этого его не видит
		},
		Mastermind = { -- Босс-ночь (этап 9, S11, решение 114): каждая 10-я ночь с 2 помощниками
			Title = "MASTERMIND",
			FromNight = 10,
			Weight = 0, -- обычной волной не приходит (спавнит Boss Night)
			SpeedMul = 1.1,
			EscapeSpeedMul = 1.25, -- убегает с добычей быстрее обычного вора
			Door = true,
			NoTackle = true, -- как Громила: толкнуть только сзади или с добычей, иначе сначала шокер (или решётки)
			IsBoss = true,
			Color = Color3.fromHex("1E182A"),
		},
		Phantom = { -- Mini-Boss (Night 5, 15, ...): fast, sleek spectral thief
			Title = "THE PHANTOM",
			FromNight = 5,
			Weight = 0,
			SpeedMul = 1.15,
			EscapeSpeedMul = 1.22,
			Door = true,
			NoTackle = true,
			Color = Color3.fromHex("1B1F3A"),
		},
	},

	MiniBoss = {
		Night = 5,
		EveryNights = 10,
		PlanTitle = "The Phantom",
		Banner = "MINI-BOSS: THE PHANTOM ENTERS!",
		Helpers = 1,
		HelperDelay = 2.5,
		RewardDiamonds = 1,
		RewardCash = 100,
	},

	NightTwists = {
		FromNight = 3,
		CardSeconds = 4.2,
		List = {
			ThickFog = {
				Title = "THICK FOG",
				Rule = "Heavy mist blankets the museum — use flashlights & cameras!",
				FogDensity = 0.56,
				FogHaze = 2.4,
			},
			DoubleBounty = {
				Title = "DOUBLE BOUNTY",
				Rule = "Thieves move 12% faster — every arrest pays 2x cash!",
				SpeedMul = 1.12,
				CashMul = 2,
			},
			SilentShadows = {
				Title = "SILENT SHADOWS",
				Rule = "Muffled footsteps & more Shadows — watch the cameras!",
				FootstepVolumeMul = 0.08,
				ShadowWeightMul = 2.2,
			},
			LaserOvercharge = {
				Title = "LASER OVERCHARGE",
				Rule = "Laser grids recharge 2x faster & slow thieves longer!",
				CooldownMul = 0.5,
				SlowMul = 1.5,
			},
		},
	},

	Boss = { -- босс-ночь (этап 9, S11, решение 114): каждая 10-я ночь
		EveryNights = 10, -- в 10-ю, 20-ю, 30-ю… ночь
		BannerText = "BOSS NIGHT",
		BannerDelay = 3.5, -- через столько секунд после начала ночи
		PlanTitle = "Mastermind", -- строка в итоге ночи «Thieves used: …»
		Helpers = 2, -- сколько помощников приходит вместе с боссом
		HelperDelay = 0.6, -- задержка между появлением босса и помощников
		Scale = 1.08,
		Width = 1.05,
		CameraDisableInterval = 25, -- раз в столько секунд выключает одну камеру
		CameraDisableFirstDelay = 6, -- первое выключение по пути
		CameraDisableSeconds = 10, -- на столько секунд выключается камера
		StunSeconds = 8, -- шокер оглушает босса на столько секунд
		SuitColor = Color3.fromHex("1E182A"),
		CapeColor = Color3.fromHex("15111E"),
		CapeLining = Color3.fromHex("8A1C2E"),
		AccentColor = Color3.fromHex("D4A93A"),
		RewardDiamonds = 5, -- награда всей команде за поимку босса
		RewardXp = 100, -- опыт всей команде за поимку босса
	},

	-- Планы воров (блок 3): с Waves.PlansFromNight у каждой волны маленький план. Порядок — для выбора.
	PlanOrder = { "Distraction", "Tunnel", "Blinding", "Pincer", "Decoy", "FakeGuard", "Blackout" },
	Plans = {
		-- Title — имя в итоге ночи «Thieves used: …»; FromNight — не раньше этой ночи;
		-- Needs — нужен этот вид вора (план приходит, когда вид уже открыт)
		Distraction = { Title = "Distraction", Needs = "Brute" }, -- Громила бьёт витрину, Стекольщик или тихий вор — к Моне Лизе
		Tunnel = { Title = "Tunnel", Needs = "Miner" }, -- Шахтёры вылезают из пола у разных экспонатов
		Blinding = { Title = "Blinding", Needs = "Breaker", Cameras = 2, Radius = 110 }, -- ломает до 2 камер со своей стороны
		Pincer = { Title = "Pincer", FromNight = 2 }, -- две группы через противоположные двери
		Decoy = { Title = "Decoy", FromNight = 2 }, -- шумный вор с дешёвым экспонатом, тихий — к Моне Лизе
		FakeGuard = { Title = "Fake Guard", FromNight = 4 }, -- копия игрока с его ником
		Blackout = { Title = "Blackout", Needs = "Cutter" }, -- Светорез вырубает свет, в темноте работают Тени
	},

	Blackout = { -- блэкаут (Светорез): гаснут дежурные лампы, подсветка Моны Лизы и все камеры
		RestoreHoldSeconds = 2, -- сколько держать F у щитка POWER, чтобы вернуть свет
		PromptDistance = 8,
		Flickers = 4, -- перед тем как погаснуть, лампы мигают
		FlickerSeconds = 0.12,
		StandOffset = 2.6, -- Светорез встаёт перед щитком на столько стадов
		SparkColor = Color3.fromHex("FFD866"),
		LampOkColor = Color3.fromHex("3FB56B"), -- лампочка на щитке: свет есть
		LampOutColor = Color3.fromHex("FF3B3B"), -- свет вырубили
	},

	Knockdown = { -- охранник от удара Громилы падает на спину и встаёт (анимация — Guards.client)
		FallSeconds = 0.35, -- падает
		RiseSeconds = 0.7, -- встаёт в конце
		Tilt = 1.45, -- насколько заваливается назад (радианы: 1.57 — совсем плашмя)
		CameraDrop = 2.3, -- свой вид опускается к полу на столько стадов
		CameraPitch = 0.8, -- и смотрит в потолок
		CameraRoll = 0.3, -- и чуть набок
		StarsHeight = 2.4, -- звёздочки над головой
		StarsSpin = 240, -- градусов в секунду
	},

	Waves = { -- волны (блок 3): воры приходят группами по 2–3 сразу с разных сторон
		AverageGroup = 2.5, -- сколько воров в волне в среднем (по нему считается число волн); выходит 2–3
		MaxAliveExtra = 2, -- одновременно в музее не больше «игроки + 2»
		StaggerSeconds = 1.5, -- воры одной волны входят с разницей до стольки секунд
		FirstSpawnMin = 5, -- первая волна через 5-10 сек после начала ночи (этап 8, решение 101)
		FirstSpawnMax = 10,
		LastSpawnBeforeEnd = 15, -- за столько секунд до 06:00 новые волны не начинаются
		-- Паузы между волнами: время от первой волны до (конец ночи − LastSpawnBeforeEnd) делится на все волны.
		-- В начале ночи пауза ×1.3 от средней, к утру ×0.7 — к утру волны чаще.
		GapMax = 30, -- баланс: пауза между волнами не длиннее (этап 8, решение 101)
		GapStartScale = 1.3,
		GapEndScale = 0.7,
		GapJitter = 0.25, -- случайный разброс паузы ±25%
		UpdateSeconds = 0.25, -- как часто волны проверяют планы и очередь воров
		NewThiefBannerDelay = 3.5, -- надпись NEW THIEF через столько секунд после «NIGHT N»
		PlansFromNight = 2, -- с этой ночи у каждой волны план (1-я ночь — просто волны)
		BigNightEvery = 3, -- каждая 3-я ночь большая: больше воров, в одной волне несколько планов
		BigNightExtraPerPlayer = 1, -- баланс: столько воров на игрока добавляет большая ночь
		BigWavePlans = 2, -- сколько планов сразу в большой волне
		BigWavePlansManyPlayers = 3, -- а если игроков не меньше ManyPlayers
		ManyPlayers = 3,
		FollowTimeout = 45, -- планы с сигналом (камеры сломаны, свет вырублен) пускают остальных воров не позже
		TestUnlockAll = false, -- ДЛЯ ПРОВЕРКИ: true — все виды воров и планы сразу с 1-й ночи
	},

	Smart = { -- воры следят за охраной (блок 3); сервер знает, где охранники
		EntranceGuardRadius = 45, -- охранник ближе этого к двери — через неё не входят (если есть другая)
		GuardedTargetRadius = 20, -- охранник ближе этого к экспонату — экспонат «под охраной», берут другой
		CrowdRadius = 26, -- охранники ближе этого к Моне Лизе считаются «у картины»
		CrowdShare = 0.75, -- если у картины столько охраны (доля), один вор волны шумит в стороне
		LureCooldown = 60, -- шумят не чаще раза в столько секунд
		LureSeconds = 1.8, -- столько вор пинает витрину
		ClearRadius = 30, -- ждущие воры идут к картине, когда охраны ближе этого к ней нет
		HoldInside = 19, -- ждут во входном холле: столько стадов за дверью
		HoldSpread = 6, -- разброс места ожидания вбок
		HoldTimeout = 30, -- ждут не дольше, потом идут всё равно
		CaseReach = 3, -- с какого расстояния вор пинает витрину
	},

	Heist = { -- эффекты краж на карте (HeistFx)
		CaseStandOffset = 1.6, -- вор встаёт перед витриной на столько стадов от её переда
		CrackColor = Color3.fromHex("1E222B"), -- трещины на стекле витрины
		CrackedGlassColor = Color3.fromHex("DCE8F0"), -- стекло в трещинах белеет
		CrackedGlassTransparency = 0.55,
		ShardCount = 16, -- осколков от разбитой витрины
		ShardSpeed = 16, -- как быстро разлетаются
		ShardSeconds = 5, -- летящие осколки исчезают через столько секунд (на полу остаются до утра)
		FloorShards = 7, -- осколков остаётся лежать на полу перед витриной
		DustColor = Color3.fromHex("A08A6A"), -- пыль из подкопа
		DirtColor = Color3.fromHex("6B4A2E"), -- земля вокруг дыры
		HoleColor = Color3.fromHex("140E0A"), -- сама дыра
		CutLineColor = Color3.fromHex("BFF6FF"), -- светящийся след стеклореза
		CutSegments = 24, -- из скольких кусочков круг на стекле
		RopeColor = Color3.fromHex("E8A33D"),
		RopeThickness = 0.14,
		PulleyHeight = 3.3, -- блок треноги над стеклом
	},

	Halls = { -- 4 зала по углам музея (решение 69): дороже зал — дороже экспонаты и больше туристов
		Sculptures = { Price = 250, Title = "SCULPTURE HALL" }, -- баланс: цена зала
		Dinosaurs = { Price = 400, Title = "DINOSAUR HALL" },
		Jewelry = { Price = 600, Title = "JEWELRY HALL" },
		Space = { Price = 850, Title = "SPACE HALL" },
		BoardsFallSeconds = 1.2, -- доски падают, когда зал оплачен
	},

	Wings = { -- крылья (этап 5, блок B, решение 77): коридор + входной холл стороны, вход переезжает в конец крыла
		Prices = { 100, 200, 300, 400 }, -- баланс: цена 1-го, 2-го, 3-го и 4-го купленного крыла (в любом порядке)
		Tourists = 4, -- баланс: +туристов в день за каждое открытое крыло
		Titles = { WingSouth = "SOUTH WING", WingWest = "WEST WING", WingNorth = "NORTH WING", WingEast = "EAST WING" },
		BoardsFallSeconds = 1.2, -- доски падают, когда крыло оплачено
	},

	Doors = { -- двери входов, двери центра и дверь STAFF ONLY открываются сами, когда рядом кто-то есть
		OpenRadius = 11, -- стадов от середины двери (по полу): ближе — дверь открывается
		CloseDelay = 1.2, -- закрывается через столько секунд, как рядом никого
		CheckSeconds = 0.2, -- как часто сервер проверяет, есть ли кто рядом
		SlideSeconds = 0.6, -- створки плавно отъезжают за столько секунд (анимация у клиентов)
	},

	-- Решётки оператора (блок R2, решение 116): в проёмах дверей центра и наружных дверей крыльев.
	-- Оператор опускает их из вида камер (LOCK GATE), решётка мешает всем — и ворам, и охране.
	Gates = {
		CloseSeconds = 10, -- баланс: решётка закрыта столько секунд
		Cooldown = 20, -- баланс: снова опустить ту же решётку можно через столько секунд после нажатия
		MaxClosed = 2, -- баланс: закрытыми (и закрывающимися) одновременно — не больше
		CornerRadius = 10, -- баланс: все выходы вора закрыты и охранник ближе — вор сдаётся (руки вверх)
		WaitDistance = 6, -- все выходы закрыты, охраны рядом нет — вор ждёт у решётки на таком расстоянии
		ClearHalfWidth = 5.5, -- решётка ждёт, пока в проёме никого нет: столько стадов в стороны от середины
		ClearDepth = 2.5, -- и столько вперёд-назад
		CheckSeconds = 0.2, -- как часто сервер проверяет решётки
		BarSpacing = 0.9, -- прутья решётки через столько стадов
		BarThickness = 0.3,
		DropSeconds = 0.45, -- прутья падают за столько секунд (поднимаются вдвое дольше, анимация у клиентов)
		BlinkSeconds = 0.3, -- мигалка над закрытой решёткой
	},

	Exhibits = {
		MonaLisaChance = 0.5, -- баланс: как часто вор идёт за Моной Лизой, если есть другие экспонаты
		PedestalHeight = 3.3, -- верх постамента
		HideDepth = 200, -- пока вор несёт копию экспоната, настоящий спрятан на столько стадов под картой
		GlowMinPrice = 300, -- этап 5, блок F2: экспонаты от этой цены мягко светятся (Config.Lighting.ExhibitGlow)
		-- Экспонат для каждого постамента (атрибут Slot у постамента): 2 в центре и по 4 в каждом зале,
		-- в зале — по возрастанию цены. Порядок постаментов задаёт MapBuilder.
		Slots = {
			"GoldVase", "AncientClock", -- центр (рядом с Моной Лизой)
			"Amphora", "Bust", "Statue", "Lion", -- Скульптуры
			"DinoTooth", "RaptorClaw", "DinoEgg", "TRexSkull", -- Динозавры
			"Necklace", "Crown", "Scepter", "Diamond", -- Драгоценности
			"MoonRock", "Meteorite", "AstronautHelmet", "RocketModel", -- Космос
		},
		-- баланс: цена и привлекательность (сколько туристов добавляет за день, турист = $10).
		-- Дороже зал — дороже экспонаты и больше туристов.
		Kinds = {
			GoldVase = { Title = "Golden Vase", Price = 150, Appeal = 2 },
			AncientClock = { Title = "Ancient Clock", Price = 250, Appeal = 3 },
			Amphora = { Title = "Amphora", Price = 100, Appeal = 1 },
			Bust = { Title = "Bust", Price = 150, Appeal = 2 },
			Statue = { Title = "Statue", Price = 200, Appeal = 2 },
			Lion = { Title = "Stone Lion", Price = 250, Appeal = 3 },
			DinoTooth = { Title = "Dino Tooth", Price = 150, Appeal = 2 },
			RaptorClaw = { Title = "Raptor Claw", Price = 200, Appeal = 2 },
			DinoEgg = { Title = "Dino Egg", Price = 250, Appeal = 3 },
			TRexSkull = { Title = "T-Rex Skull", Price = 350, Appeal = 4 },
			Necklace = { Title = "Necklace", Price = 200, Appeal = 2 },
			Crown = { Title = "Crown", Price = 250, Appeal = 3 },
			Scepter = { Title = "Scepter", Price = 300, Appeal = 3 },
			Diamond = { Title = "Diamond", Price = 400, Appeal = 5 },
			MoonRock = { Title = "Moon Rock", Price = 250, Appeal = 3 },
			Meteorite = { Title = "Meteorite", Price = 300, Appeal = 3 },
			AstronautHelmet = { Title = "Astronaut Helmet", Price = 400, Appeal = 4 },
			RocketModel = { Title = "Rocket Model", Price = 500, Appeal = 5 },
		},
	},

	Thief = {
		StealSeconds = 7, -- запасное значение интерфейса до репликации StealDuration
		SneakSpeed = 12, -- баланс: пока крадётся к картине
		RunSpeed = 15, -- баланс: убегает без картины (патруль 16)
		CarrySpeed = 8.8, -- баланс: бежит с картиной
		SlowMultiplier = 0.5, -- во сколько раз медленнее после лазерной сетки
		FleeRadius = 12, -- баланс: на каком расстоянии замечает охранника
		FleeSeconds = 3, -- сколько убегает, прежде чем снова пойти к картине
		FleeDistance = 20, -- насколько далеко пытается отбежать
		BlockDistance = 6, -- где встаёт загораживать: столько стадов от несущего в сторону охранника
		-- Сколько воров за ночь (решение 70, числа — этап 8, решение 101): в 1-ю ночь 4 на каждого игрока,
		-- каждую следующую +1 на игрока, но только до 7-й ночи, дальше число не растёт
		PerPlayerFirstNight = 4,
		PerPlayerGrowth = 1,
		GrowUntilNight = 7,
		-- Как воры приходят (волны, сколько одновременно) — Config.Waves
		UpdateSeconds = 0.1, -- как часто обновляется поведение воров
		PathRecomputeSeconds = 0.6, -- как часто пересчитывается путь
		PathRecomputeDistance = 4, -- или если цель сдвинулась на столько стадов
		WaypointReachDistance = 2.5,
		StealReachDistance = 3, -- на каком расстоянии от картины можно начать кражу
		EscapeReachDistance = 4, -- на каком расстоянии от выхода вор считается сбежавшим
		StandOffset = 2.5, -- насколько перед картиной встаёт вор
		ArrestSeconds = 1.5, -- «+$» над пойманным всплывает столько секунд (сколько вор стоит в наручниках — Catch.ArrestShowSeconds)
		Color = Color3.fromHex("151515"), -- маска вора
		LoudStepMultiplier = 2.5, -- приманка топает громче и слышно дальше
		-- Блок R3 (решение 117): живые воры вместо «убежал на 3 сек и вернулся»
		HideMinSeconds = 4, -- баланс: заметил охранника — прячется за укрытием столько секунд (случайно между)
		HideMaxSeconds = 8,
		CoverSearchRadius = 40, -- укрытие ищет не дальше этого
		CoverMinFromGuard = 14, -- и не ближе этого к охраннику
		CoverMinHeight = 4.2, -- укрытие выше этого: за ним вор, присев, не виден (перегородки, колонны, статуи)
		CoverGap = 1.6, -- присаживается на столько стадов от укрытия
		CornerInset = 3, -- тёмный угол: на столько стадов от стен угла комнаты
		CornerDarkDistance = 22, -- тёмный угол годится, если охранник дальше этого (или угол за стеной)
		PanicRadius = 6, -- баланс: охранник подошёл к укрытию ближе — паника, рывок прочь
		PanicSpeedMul = 1.2, -- в панике бежит быстрее
		PanicSeconds = 2,
		DetourMin = 10, -- после пряток идёт к цели другим путём: сначала к точке сбоку на таком расстоянии
		DetourMax = 35,
		DetourSeconds = 10, -- но не дольше этого
		ScareRange = 25, -- баланс: фонарик пугает вора ближе этого
		ScareAngle = 20, -- в конусе столько градусов от взгляда охранника (по HumanoidRootPart)
		ScareSeeSeconds = 0.8, -- вор в луче столько секунд подряд — вздрагивает
		StartleSeconds = 0.8, -- и замирает на столько, потом бежит к укрытию (с добычей — дальше к выходу)
		ScareCooldown = 6, -- снова пугается не раньше
		SmokeRadius = 10, -- баланс: Карманник бросает дымовую шашку, когда охранник ближе этого (раз за ночь)
		SmokeSeconds = 4, -- облако закрывает обзор столько секунд
		SmokeCloudRadius = 6, -- сквозь облако такого радиуса не видно: подкат не достаёт
		VanishSeconds = 3, -- Тень в темноте становится почти невидимой на столько секунд
		VanishCooldown = 20, -- не чаще
		VanishTransparency = 0.88, -- насколько прозрачна (у всех, кроме тех, кто смотрит камеры)
	},

	Painting = {
		CarryOffset = Vector3.new(0, 0.8, 0.3), -- где картина относительно головы вора
		SmallMaxSize = 2.35, -- этап 7 (K1): экспонат с макс. стороной до этого — маленький (несёт под мышкой)
		SmallCarryOffset = Vector3.new(1.05, -0.15, -0.15), -- относительно UpperTorso, под правой рукой
	},

	-- Админка владельца (01.12, решение 130): AdminPanel.client + AdminService. Команды выполняются, только если
	-- UserId игрока в этом списке (UserId не меняется, ник — может).
	Admin = {
		UserIds = { 5144299868 }, -- tierihenri1
		Key = Enum.KeyCode.F8, -- открыть или закрыть панель
		Money = 1000, -- кнопка «деньги»: столько долларов на смену
		Diamonds = 100, -- кнопка «алмазы»: столько алмазов (сохраняются)
		CooldownSeconds = 0.3, -- не чаще одной команды за столько секунд
	},

	-- Этап 10, решение 124: катсцены (Cutscenes.client) — камера со стороны, управление выключено, кнопка SKIP.
	Cutscenes = {
		Enabled = true,
		Fov = 60, -- поле зрения камеры в катсцене
		BarScale = 0.11, -- чёрные полосы сверху и снизу (доля высоты экрана)
		BlendBack = 0.9, -- последний кадр: камера возвращается к своему охраннику за столько секунд
		CooldownSeconds = 18, -- anti-spam cooldown between optional mid-round cutscenes
		SpawnWait = 0.35, -- новый грабитель или босс: подождать, пока модель соберётся
		RaidSeconds = 2.4, -- налёт: камера у первого грабителя, надпись RAID!
		BossSeconds = 2.8, -- босс: камера перед Mastermind
		BlackoutSeconds = 2.0,
		SkylightSeconds = 2.4,
		VictorySeconds = 3.0,
		DefeatSeconds = 3.2,
		Arrival = { -- начало смены (переделано 01.12): фургон едет вдоль фасада к южному входу (дверь на z = 110)
			Delay = 0.6, -- после переноса в музей
			DoorZ = 110,
			RoadZ = 132, -- дорога вдоль фасада (только на время сцены), по площади перед входом
			StartX = 55, -- фургон въезжает справа
			ParkX = 7, -- и тормозит здесь (сдвижная дверь чуть правее входа, нос фургона — у дорожки к двери)
			DriveSeconds = 2.6,
			BrakeSeconds = 1.1, -- последние столько секунд тормозит до нуля
			DoorSeconds = 0.45, -- сдвижная дверь отъезжает
			HopSeconds = 0.35, -- охранник выпрыгивает из фургона
			Stagger = 0.3, -- следующий выпрыгивает через столько секунд
			WalkSpeed = 8.5, -- стадов в секунду: обычный шаг, анимация ходьбы аватара под эту скорость
			WalkSeconds = 1.8, -- второй кадр: охранники выходят и идут к входу (до колонн портика — они бы закрыли)
			EnterSeconds = 2, -- третий кадр: камера идёт за ними к дверям
		},
		Night = { -- начало ночи: фасад ночью, камера в дверь и к своему охраннику
			Delay = 0.9, -- после затемнения Transitions.client
			FacadeSeconds = 1.4,
			DoorSeconds = 0.7,
		},
		Unlock = { -- куплено крыло или зал: ящик у прохода
			CrateOffset = 6, -- ящик на столько стадов от прохода (со стороны игрока)
			CrateSize = 4,
			DropHeight = 22,
			DropSeconds = 0.6,
			OpenSeconds = 1.4, -- крышка, стенки, столб света
			FlySeconds = 1.6, -- камера пролетает в новый проход
		},
	},

	-- Этап 10, решение 122: охрана не выходит на улицу (невидимые стены в наружных дверях, MapBuilder).
	-- Если охранник всё-таки оказался снаружи — сервер возвращает его в музей у ближайшего открытого входа.
	GuardWall = {
		MuseumHalfX = 143,
		MuseumHalfZ = 113,
		CheckSeconds = 0.5, -- как часто проверять
		InsideOffset = 6, -- ставим на столько стадов внутрь от двери
	},

	Catch = {
		HoldSeconds = 1, -- удержание кнопки Check ID (на охранниках и на Фальшивом охраннике — это его арест)
		CheckIdCooldown = 3, -- Check ID на настоящем охраннике: кнопка гаснет на столько секунд
		MaxDistance = 8, -- дальше кнопка Check ID пропадает, удержание сбрасывается
		ServerDistanceSlack = 3, -- запас на задержку сети при проверке на сервере
		HandcuffsOffset = Vector3.new(0.4, -0.2, 0.25), -- от левой кисти вора: между руками в позе ареста
		-- Решение 121 (этап 10): нажатие на стоящего вора — толчок (PUSH), на лежащего — сразу арест (ARREST).
		-- F, ЛКМ (с оружием в руках ЛКМ арестует лежащего рядом), на телефоне умная кнопка.
		TackleRange = 9, -- баланс: вор ближе этого (и виден) — можно толкнуть
		TackleCooldown = 1.5, -- баланс: подкат не чаще
		TackleLungeSeconds = 0.2, -- рывок-подкат своего персонажа (делает клиент)
		TackleLungeSpeed = 45, -- скорость рывка, не больше
		TackleStopShort = 2.5, -- рывок останавливается за столько стадов до вора
		TacklePoseSeconds = 0.55, -- поза подката (свой вид и у других)
		DownSeconds = 2.5, -- баланс: сбитый вор лежит столько секунд, потом вскакивает и убегает
		GetUpImmune = 1, -- вскочивший вор столько секунд увёртывается от нового подката
		MissStumble = 0.8, -- баланс: промах — охранник спотыкается на столько секунд
		StumbleSpeed = 4, -- пока спотыкается, идёт так медленно
		BounceSpeed = 28, -- Громила оттолкнул подкат: охранника отбрасывает назад с такой скоростью (клиент)
		CuffTaps = 1, -- решение 121: арест лежащего одним нажатием
		CuffWindow = 2.5, -- (если CuffTaps больше 1) за сколько секунд от первого нажатия
		CuffRange = 10, -- арест — к лежащему вору ближе этого
		BehindArc = 120, -- решение 121: Громилу и босса можно толкнуть, если охранник в этой дуге за его спиной (градусы)
		MaxTapsPerSecond = 12, -- сервер: нажатия чаще — не считаются
		CuffActionSeconds = 0.35, -- одно нажатие: поза «наручники» у себя и у других (Action = "Arrest")
		InFrontWeight = 4, -- выбор цели на клиенте: вор перед глазами важнее ближнего сбоку
		-- Блок R4 (решение 118): ощущение поимки и серия
		HitStopSeconds = 0.08, -- подкат попал: стоп-кадр у того, кто сбил (замирают анимации у себя)
		HitFovKick = 9, -- поле зрения дёргается на столько градусов
		HitFovSeconds = 0.25,
		HitShake = 0.35, -- и короткая тряска камеры
		BamSeconds = 0.8, -- надпись BAM! над сбитым вором
		ArrestShowSeconds = 3, -- вор в наручниках стоит на коленях на виду столько секунд, потом его забирает полиция
		PoliceFlashSeconds = 0.7, -- сине-красная вспышка и свисток, вор исчезает
		StampSeconds = 1.4, -- штамп ARRESTED! на экране того, кто заковал
		CoinCount = 6, -- монетки вылетают из вора
		CoinSeconds = 0.9,
		Pleas = { "PLEASE NO!", "NOT AGAIN!", "I'LL BE GOOD!", "IT WASN'T ME!" }, -- что кричит вор в наручниках
		Combo = {
			Window = 10, -- баланс: следующий арест за столько секунд — серия
			Multipliers = { 1, 1.5, 2 }, -- баланс: деньги за 1-й, 2-й, 3-й (и дальше) арест серии
			Titles = { "", "DOUBLE ARREST!", "TRIPLE ARREST!" }, -- дальше — «N ARRESTS IN A ROW!»
		},
	},

	Traps = {
		LaserGrid = { -- лазерная сетка вокруг экспоната (покупается в магазине, решение 43)
			Price = 150, -- баланс
			SlowSeconds = 5, -- замедление и подсветка вора
			RechargeSeconds = 10, -- баланс: перезарядка после срабатывания
			CheckSeconds = 0.1, -- как часто сетка проверяет воров
			TriggerRadius = 3.4, -- вор ближе этого к центру сетки — срабатывание
			FenceHalf = 2.6, -- половина стороны квадрата стоек вокруг постамента
			MainFenceWidth = 7, -- у Моны Лизы сетка перед картиной
			MainFenceDepth = 4,
			MainTriggerRadius = 4.2,
			PostHeight = 3,
			BeamHeights = { 1, 2.2 },
			BeamWidth = 0.15,
			BeamColor = Color3.fromHex("C8343A"),
			FlashSeconds = 0.25, -- при срабатывании лучи вспыхивают и гаснут на перезарядку
			FlashColor = Color3.fromHex("FFFFFF"),
			FlashWidth = 0.6,
		},
		Alarm = { -- сигнализация на Мону Лизу
			Price = 200, -- баланс
			-- Щиток ALARM на стене справа от картины (смотреть на картину), со своей кнопкой F:
			-- на самой картине кнопка лазерной сетки, а на одну клавишу Roblox показывает одну кнопку.
			-- Смещение — от низа рамы в системе картины: −X — вправо для зрителя, +Y — вверх.
			PanelOffset = Vector3.new(-5.5, 1, 0),
			PanelSize = Vector3.new(1.6, 2.2, 0.3),
			PanelColor = Color3.fromHex("3A3F4B"),
			LampOffColor = Color3.fromHex("4A1C1E"), -- сигнализация не куплена
			LampOnColor = Color3.fromHex("FF3B3B"), -- куплена
		},
		Decoy = {
			Title = "Paint-Bomb Decoy",
			Price = 180,
			TriggerRadius = 9,
			SlowSeconds = 5,
			SlowMultiplier = 0.35,
			HighlightSeconds = 8,
			Cooldown = 35,
			Position = Vector3.new(-14, 0, 14),
			PaintColor = Color3.fromRGB(255, 65, 195),
		},
	},

	Money = { -- решение 68: главный доход — туристы; за пережитую ночь денег нет
		PerArrest = 5, -- баланс: долларов за арест вора — только тому, кто арестовал
		TicketPrice = 10, -- баланс: сколько платит турист за вход, делится поровну
	},

	Tourists = {
		-- 15 туристов × $10 = ~$150 на команду в 1-й день с одной Моной Лизой (решение 68)
		BasePerDay = 15, -- баланс: туристов за день, когда в музее только Мона Лиза
		PerAppeal = 1, -- баланс: сколько туристов добавляет каждое очко привлекательности экспонатов
		MaxAlive = 16, -- одновременно в музее (в 1-й день все 15 должны успеть войти до закрытия)
		SpawnWindow = 0.8, -- приходят в первые 80% времени, пока музей открыт (день минус закрытие)
		WalkSpeed = 7,
		VisitsMin = 2, -- сколько мест посмотрит
		VisitsMax = 4,
		AdmireMin = 3, -- сколько секунд смотрит на одно место
		AdmireMax = 6,
		PhotoChance = 0.4, -- как часто фотографирует
		-- Внешний вид (этап 5, блок F1, server/TouristLooks): шанс каждой вещи у нового туриста
		Looks = {
			HatChance = 0.55, -- шляпа от солнца, кепка или панама (без шляпы — видны волосы)
			BackpackChance = 0.4,
			CameraChance = 0.4, -- фотоаппарат на шее
			GlassesChance = 0.3, -- тёмные очки
			PrintChance = 0.35, -- надпись на футболке (I ♥ ART…)
			SleevesChance = 0.35, -- длинные рукава (иначе — футболка, руки цвета кожи)
			WaistBagChance = 0.2, -- сумка на поясе
			PonytailChance = 0.35,
		},
		ReachDistance = 3,
		WalkTimeout = 45, -- самая долгая прогулка к одному месту: дольше — считаем, что дошёл (музей большой: от двери до зала ~30 сек)
		-- Уход и застревание (этап 5, блок E)
		StuckSeconds = 3, -- не сдвинулся за столько секунд — путь пересчитывается
		StuckMoveDistance = 1, -- «сдвинулся» — прошёл хотя бы столько стадов
		GiveUpSeconds = 8, -- стоит на месте столько секунд — уходящий турист тает, гуляющий смотрит, где стоит
		FadeSeconds = 1, -- за столько секунд турист плавно тает
		ExitBeyond = 6, -- цель ухода — точка на столько стадов за дверью входа (снаружи)
		DoorPassDepth = 1.5, -- прошёл дверь хотя бы на столько стадов — тает
		DoorPassLateral = 8, -- ... и не дальше этого вбок от середины двери
		ExitCrowdPenalty = 15, -- к каждому туристу, уже идущему к этой двери, прибавляется столько стадов: расходятся по разным дверям
		FadeBeforeNightSeconds = 1, -- за столько секунд до ночи все оставшиеся туристы тают
		UpdateSeconds = 0.2,
		WanderInset = 6, -- гуляет по открытым залам, не ближе этого к стенам
		LeaveBeforeNightSeconds = 10, -- за столько секунд до ночи музей закрывается: все туристы идут к выходу
		LeaveWalkSpeed = 13, -- к ближайшей двери идут быстрее, чтобы успеть до ночи
		-- этап 7 (K1): скамейки, указание на экспонаты, дети
		BenchChance = 0.25, -- шанс на остановке пойти посидеть на свободной скамейке
		BenchMaxOccupants = 2, -- максимум туристов на одной скамейке
		BenchSeatOffset = 1.35, -- сдвиг левого/правого места от центра скамейки
		BenchApproachDistance = 2.4, -- за сколько стадов перед скамейкой встаёт, прежде чем сесть
		BenchSeatHeight = 1.62, -- высота сиденья (если у модели нет детали Seat)
		SitMin = 6, -- сколько секунд сидит на скамейке
		SitMax = 10,
		PointChance = 0.35, -- шанс показать пальцем на экспонат (если не фотографирует)
		PointMin = 2, -- сколько секунд показывает пальцем
		PointMax = 3,
		ChildEvery = 5, -- каждый 5-й турист — ребёнок
		ChildScale = 0.7, -- размер модели ребёнка (ScaleTo)
		ChildSpeedMultiplier = 1.3, -- во сколько раз быстрее ходит ребёнок
		ChildOrbitChance = 0.35, -- шанс побегать вокруг взрослого
		ChildOrbitMin = 4, -- сколько секунд кружит вокруг взрослого
		ChildOrbitMax = 7,
		ChildOrbitRadius = 3.5, -- радиус круга вокруг взрослого
		ChildOrbitSearchRadius = 32, -- на каком расстоянии ищет взрослого
		ChildOrbitAngularSpeed = 2.6, -- радиан в секунду по кругу
	},

	Comms = {
		MarkSeconds = 6, -- баланс: сколько висит метка оператора
		MarkCooldown = 1,
		MarkMaxDistance = 150, -- дальше этого от камеры метку поставить нельзя
		MarkTapRadius = 60, -- в пикселях: насколько можно промахнуться мимо вора на картинке с камеры
		PhraseCooldown = 2,
		PhraseShowSeconds = 5,
		Phrases = { -- двери музея — по сторонам света (блок 2)
			"Thief at the painting!",
			"Thief at the north door!",
			"Thief at the south door!",
			"Thief at the east door!",
			"Thief at the west door!",
			"I'm coming!",
			"Help me!",
		},
	},

	Uniform = {
		Torso = Color3.fromHex("1E2A44"), -- тёмно-синяя форма
		Arms = Color3.fromHex("1E2A44"),
		Legs = Color3.fromHex("2A2F3A"),
		-- Этап 11, U6 (решение 137): цвет класса — воротник, кант погон, повязка на руке, рамка SECURITY на спине
		ClassColors = {
			Patrol = Color3.fromHex("4FC3F7"),
			Operator = Color3.fromHex("3BC6C1"),
			Medic = Color3.fromHex("E63946"),
			Technician = Color3.fromHex("FFC21A"),
			Scout = Color3.fromHex("7ED957"),
			DogHandler = Color3.fromHex("FF8C42"),
			Assault = Color3.fromHex("8D9BB2"),
			Detective = Color3.fromHex("B07CFF"),
			Keeper = Color3.fromHex("F5C542"),
		},
	},

	-- Скины за алмазы (этап 9, S7, решение 110): цвет формы, луч фонарика, значок на груди, наручники.
	-- Цены 5–30 💎, Gold и Crown — дороже; базовые (Navy, Warm, Silver) бесплатны.
	Skins = {
		Cooldown = 0.4, -- защита от спама при покупке / надевании
		CategoryOrder = { "Uniform", "Flashlight", "Badge", "Handcuffs" },
		Uniform = {
			Title = "UNIFORM",
			Default = "Navy",
			AllowUnequip = false,
			Order = { "Navy", "Black", "Red", "Green", "Gold" },
			Items = {
				Navy = {
					Title = "Navy",
					Price = 0,
					Torso = Color3.fromHex("1E2A44"),
					TorsoDark = Color3.fromHex("141C30"),
					Arms = Color3.fromHex("1E2A44"),
					Legs = Color3.fromHex("2A2F3A"),
					Trim = Color3.fromHex("F5C542"),
				},
				Black = {
					Title = "Black",
					Price = 10,
					Torso = Color3.fromHex("1C1F26"),
					TorsoDark = Color3.fromHex("101217"),
					Arms = Color3.fromHex("1C1F26"),
					Legs = Color3.fromHex("14161B"),
					Trim = Color3.fromHex("D6DCE4"),
				},
				Red = {
					Title = "Red",
					Price = 15,
					Torso = Color3.fromHex("6E1F28"),
					TorsoDark = Color3.fromHex("4A1219"),
					Arms = Color3.fromHex("6E1F28"),
					Legs = Color3.fromHex("231A1D"),
					Trim = Color3.fromHex("F5C542"),
				},
				Green = {
					Title = "Green",
					Price = 15,
					Torso = Color3.fromHex("1F4E37"),
					TorsoDark = Color3.fromHex("133324"),
					Arms = Color3.fromHex("1F4E37"),
					Legs = Color3.fromHex("1C2922"),
					Trim = Color3.fromHex("F5C542"),
				},
				Gold = {
					Title = "Gold",
					Price = 25,
					Torso = Color3.fromHex("C99A2E"),
					TorsoDark = Color3.fromHex("8C6717"),
					Arms = Color3.fromHex("C99A2E"),
					Legs = Color3.fromHex("262118"),
					Trim = Color3.fromHex("FFF0A8"),
				},
			},
		},
		Flashlight = {
			Title = "FLASHLIGHT",
			Default = "Warm",
			AllowUnequip = false,
			Order = { "Warm", "White", "Blue", "Green", "Purple" },
			Items = {
				Warm = { Title = "Warm", Price = 0, Color = Color3.fromRGB(255, 244, 214) },
				White = { Title = "White", Price = 5, Color = Color3.fromRGB(245, 250, 255) },
				Blue = { Title = "Blue", Price = 10, Color = Color3.fromRGB(115, 200, 255) },
				Green = { Title = "Green", Price = 10, Color = Color3.fromRGB(120, 255, 165) },
				Purple = { Title = "Purple", Price = 15, Color = Color3.fromRGB(195, 130, 255) },
			},
		},
		Badge = {
			Title = "BADGE",
			Default = "",
			AllowUnequip = true, -- можно снять и вернуться к стандартному значку охраны
			Order = { "Star", "Shield", "Crown" },
			Items = {
				Star = { Title = "Star", Price = 10, Color = Color3.fromHex("FFE066"), Accent = Color3.fromHex("3BC6C1") },
				Shield = { Title = "Shield", Price = 15, Color = Color3.fromHex("4FC3F7"), Accent = Color3.fromHex("F5C542") },
				Crown = { Title = "Crown", Price = 30, Color = Color3.fromHex("FFD23F"), Accent = Color3.fromHex("E63946") },
			},
		},
		Handcuffs = {
			Title = "HANDCUFFS",
			Default = "Silver",
			AllowUnequip = false,
			Order = { "Silver", "Gold", "Neon" },
			Items = {
				Silver = {
					Title = "Silver",
					Price = 0,
					Color = Color3.fromHex("C9CED6"),
					Accent = Color3.fromHex("2A2D33"),
					Material = Enum.Material.Metal,
					Reflectance = 0.25,
				},
				Gold = {
					Title = "Gold",
					Price = 25,
					Color = Color3.fromHex("F5C542"),
					Accent = Color3.fromHex("7A5B12"),
					Material = Enum.Material.Metal,
					Reflectance = 0.4,
				},
				Neon = {
					Title = "Neon",
					Price = 20,
					Color = Color3.fromHex("4AF2FF"),
					Accent = Color3.fromHex("183B4A"),
					Material = Enum.Material.Neon,
					Reflectance = 0,
				},
			},
		},
	},

	-- Звуки. ВСЕ ВРЕМЕННЫЕ: подобрал Claude из открытой библиотеки Roblox (ProSoundEffects, DistrokidOfficial),
	-- владелец и друг заменят на свои (GEMINI.md, задание 18). Номер вставляется как "rbxassetid://НОМЕР".
	-- Пустая строка "" — звука нет.
	-- Звуки: 01.12 большая часть временных заменена настоящими из библиотеки Pro Sound Effects (лицензия Roblox,
	-- можно в любой игре). «ВРЕМЕННЫЙ» — ещё стандартный звук Roblox.
	Sounds = {
		ThiefStep = "rbxasset://sounds/action_footsteps_plastic.mp3", -- ВРЕМЕННЫЙ: стандартные шаги Roblox
		Alarm = "rbxassetid://9125544264", -- ВРЕМЕННЫЙ: Elevator Alarm Bell (кража, лазерная сетка, сигнализация)
		NightMusic = "rbxassetid://131411533631277", -- ВРЕМЕННЫЙ: Sneaky Mischief (крадущаяся мультяшная музыка)
		DayMusic = "rbxassetid://79463407625396", -- ВРЕМЕННЫЙ: Easy Listening Positive Jazz (спокойный день)
		Arrest = "rbxassetid://9114763696", -- ВРЕМЕННЫЙ: Handcuff Movement 4 (наручники)
		-- Блок R: подкат и наручники (ВРЕМЕННЫЕ — стандартные звуки Roblox с другой высотой тона)
		TackleHit = "rbxassetid://9113480915", -- подкат попал: Body Fall Thud 2
		TackleHitSpeed = 1,
		TackleHitVolume = 1,
		TackleMiss = "rbxasset://sounds/action_jump_land.mp3", -- промах: охранник проехал по полу
		TackleMissSpeed = 1.35,
		TackleMissVolume = 0.6,
		Cuff = "rbxassetid://9114763696", -- одно нажатие наручников: щелчок (тот же Handcuff Movement, выше тоном)
		CuffSpeed = 1.6,
		CuffVolume = 0.7,
		PoliceWhistle = "rbxassetid://9118114334", -- полиция забирает вора: Referee Whistle Interior Gymnasium 1
		PoliceWhistleSpeed = 1,
		PoliceWhistleVolume = 0.5,
		ComboArrest = "rbxassetid://9126073001", -- DOUBLE / TRIPLE ARREST: Synth Sparkle Tone Ding
		ComboArrestVolume = 0.8,
		GateClose = "rbxassetid://9116632772", -- решётка падает: Metal Gate Slam 1
		GateCloseSpeed = 1,
		GateOpen = "rbxassetid://9116875342", -- решётка поднимается: Metal Squealing Metal Tube Gate Open Close 2
		GateOpenSpeed = 1,
		GateVolume = 1,
		MedkitUse = "rbxassetid://9113266090", -- аптечка: Bandage Peel 1
		VestOn = "rbxassetid://9113836270", -- бронежилет, липучки: Cloth Rip Zippy 4
		Screwdriver = "rbxassetid://9118855069", -- отвёртка при ремонте: Screwdriver 2
		ActionVolume = 0.5,
		Purchase = "rbxassetid://9113728042", -- ВРЕМЕННЫЙ: Cash Register 1 (вклад денег, билет туриста)
		HallOpen = "rbxassetid://9120805690", -- ВРЕМЕННЫЙ: Wood Break Door Cracks (доски падают)
		CameraBreak = "rbxassetid://9114277402", -- ВРЕМЕННЫЙ: Electric Zaps 6 (вор сломал камеру)
		CameraSwitch = "rbxassetid://9120484192", -- ВРЕМЕННЫЙ: Wall Light Switch (переключение камер, слышит только смотрящий)
		CaseBang = "rbxasset://sounds/action_jump_land.mp3", -- ВРЕМЕННЫЙ: стандартный звук Roblox — вор пинает витрину
		GlassSmash = "rbxassetid://9114615010", -- витрина разбита: Glass Smashes 7
		Punch = "rbxassetid://9117969687", -- удар Громилы: Punch Kit Beefy Hit 2
		GuardFall = "rbxasset://sounds/oof.ogg", -- ВРЕМЕННЫЙ: охранник падает (классическое «oof»)
		GuardGetUp = "rbxasset://sounds/action_get_up.mp3", -- ВРЕМЕННЫЙ: охранник встаёт
		Dig = "rbxassetid://9114084044", -- подкоп: Dirt Digging With Pick 5
		GlassCut = "", -- стеклорез режет тихо (звука нет)
		Sparks = "rbxassetid://9114277402", -- ВРЕМЕННЫЙ: Electric Zaps 6 — искры у щитка, свет гаснет
		PowerOn = "rbxassetid://9120484192", -- ВРЕМЕННЫЙ: Wall Light Switch — свет вернули
		-- блок 4: в Studio есть только несколько стандартных звуков, поэтому разные звуки — из одного с другой высотой тона
		Hurt = "rbxasset://sounds/ouch.ogg", -- ВРЕМЕННЫЙ: охранника задела пуля или дубинка
		GuardDown = "rbxasset://sounds/oof.ogg", -- ВРЕМЕННЫЙ: охранник упал без сил
		HurtVolume = 0.6,
		GuardDownVolume = 0.9,
		-- Выстрелы: ВРЕМЕННЫЕ — стандартный взрыв Roblox высоко тоном (короткий хлопок), шокер — Electric Zaps
		Shots = { -- 01.12: настоящие выстрелы (Pro Sound Effects)
			Pistol = { Id = "rbxassetid://9117399569", Volume = 0.5, Speed = 1 }, -- Pistol Single Shots 1
			Rifle = { Id = "rbxassetid://9113180776", Volume = 0.35, Speed = 1 }, -- Assault Rifle 9
			Shotgun = { Id = "rbxassetid://9112913564", Volume = 0.6, Speed = 1 }, -- 12 Gauge Shotgun 9
			Taser = { Id = "rbxassetid://9114277402", Volume = 0.6, Speed = 1.5 },
		},
		ShotRollOff = 160, -- выстрелы слышно далеко
		Click = "rbxasset://sounds/volume_slider.ogg", -- ВРЕМЕННЫЙ: щелчок — перезарядка, пустой магазин, попадание
		ReloadSpeed = 0.8,
		EmptySpeed = 1.7,
		HitSpeed = 2.3,
		ClickVolume = 0.7,
		Baton = "rbxassetid://9120728815", -- удар дубинкой: Whoosh Heavy Punches 1
		BatonSpeed = 1,
		BatonVolume = 0.9,
		Smoke = "rbxassetid://9113052976", -- шипение дымовой шашки: Air Burst Bus Brake 2
		SmokeSpeed = 1,
		SmokeVolume = 0.8,
		RobberDown = "rbxasset://sounds/oof.ogg", -- ВРЕМЕННЫЙ: грабитель упал (ниже тоном)
		RobberDownSpeed = 0.75,
		PoliceSiren = "rbxassetid://9117810961", -- приехала полиция: Police Siren Slow Vehicle Away 2
		PoliceSirenVolume = 0.7,
		PoliceSirenSeconds = 6,
		Heal = "rbxassetid://9116394545", -- аптечка подействовала: Magic Glows Soft Clusters Of Chiming Hits 1
		HealVolume = 0.6,
		HealSpeed = 1,
		StepVolume = 0.6,
		StepRollOff = 30, -- шаги слышно только рядом
		EffectRollOff = 60, -- звуки у деталей (касса, доски, камера) слышно в этом радиусе
		MusicVolume = 0.3,
		AlarmVolume = 0.8,
		AlarmSeconds = 4, -- сирена обрывается через столько секунд
		ArrestVolume = 0.8,
		PurchaseVolume = 0.6,
		TicketVolume = 0.35, -- касса у входа, когда платит турист (туристов много — тише)
		HallOpenVolume = 0.9,
		CameraBreakVolume = 0.8,
		CameraSwitchVolume = 0.4,
		CaseBangVolume = 1,
		CaseBangSpeed = 1.5, -- выше тоном: звонкий удар по стеклу
		GlassSmashVolume = 0.6,
		GlassSmashSpeed = 1,
		PunchVolume = 1,
		PunchSpeed = 1,
		GuardFallVolume = 0.8,
		GuardGetUpVolume = 0.6,
		DigVolume = 0.7,
		DigSpeed = 1,
		SparksVolume = 0.8,
		PowerOnVolume = 0.8,
		-- блок 5: классы (ВРЕМЕННЫЕ, из тех же стандартных звуков Roblox)
		Dash = "rbxassetid://9126229255", -- рывок (слышит сам игрок): Whoosh By Fast Airy Swooshing
		DashVolume = 0.5,
		DashSpeed = 1,
		Bark = "rbxassetid://187873574", -- лай собаки: Dog Bark Source (в библиотеке Pro Sound Effects лая нет)
		BarkVolume = 0.9,
		BarkSpeed = 1,
		BarkRollOff = 70,
		SensorBeep = "rbxasset://sounds/volume_slider.ogg", -- ВРЕМЕННЫЙ: писк датчика — щелчок высоко тоном, 3 раза
		SensorBeepVolume = 0.8,
		SensorBeepSpeed = 2.6,
		SensorPlace = "rbxasset://sounds/action_jump_land.mp3", -- ВРЕМЕННЫЙ: датчик поставили на пол
		SensorPlaceVolume = 0.6,
		DetectiveMark = "rbxassetid://9113678227", -- метка Детектива: Camera Shutter 1
		DetectiveMarkVolume = 0.6,
		SafeLock = "rbxassetid://9116728376", -- экспонат убран в сейф Хранителя: Metal Latches 2
		SafeLockVolume = 0.7,
		SafeOpen = "rbxassetid://9114142431", -- сейф открылся: Door Latch Open And Close 2
		SafeOpenVolume = 0.5,
		SensorPlaceSpeed = 1.8,
		-- этап 6, блок J2: переходы день ↔ ночь
		NightStart = "rbxassetid://9125544264", -- ВРЕМЕННЫЙ: Elevator Alarm Bell ниже тоном — тревожный бой при наступлении ночи
		NightStartVolume = 0.45,
		NightStartSpeed = 0.55,
		-- этап 7, L1: фонарик
		FlashlightClick = "rbxassetid://9114480271", -- щелчок фонарика: Flashlight On Off Clicks 13
		FlashlightClickVolume = 0.6,
		-- этап 7, L4: звук (новые ID пустые — подберёт Claude, решение 94)
		FootstepMarble = "", -- шаги игроков по мрамору (SoundId для Running в HumanoidRootPart)
		TenseMusic = "rbxassetid://1839336610", -- тревожная музыка (вор с экспонатом близко к выходу): Cartoon Chase (APM)
		DangerDistance = 25, -- стадов до выхода (WingService.entrances), чтобы включилась тревожная музыка
		DangerCheckSeconds = 0.5, -- как часто сервер проверяет опасность у выхода
		DangerFadeSeconds = 1.5, -- плавный переход ночная музыка ↔ тревожная музыка
		ReverbCheckSeconds = 0.25, -- как часто клиент проверяет зал для эха
		Siren = "rbxassetid://9119164820", -- сирена, когда экспонат вынесли из музея: Siren Variety 15
		SirenVolume = 0.8,
		SirenSeconds = 3,
		AlarmBeep = "rbxassetid://9113083860", -- короткий сигнал, когда вор взял экспонат: Alarm Beeps 1
		AlarmBeepVolume = 0.7,
		AlarmBeepSeconds = 1.5,
		-- этап 7, M2: события ночи (гроза; новые ID пустые — подберёт Claude, решение 94)
		Thunder = "rbxassetid://9120016037", -- гром во время грозы: Thunder Cracks Big Rumbling Blasts Booming 1
		ThunderVolume = 0.85,
		Rain = "rbxassetid://9118029218", -- шум дождя во время грозы (по кругу): Rain 2
		RainVolume = 0.35,
	},

	-- Анимации воров и туристов делаются кодом на клиенте (NpcAnimator.client.luau), в Roblox ничего не загружается.
	Actions = { -- анимации действий (этап 8, блок O, решение 96): сервер пишет Action / ActionUntil, позы — клиенты
		VestSeconds = 0.8, -- надевает бронежилет через голову и застёгивает
		BuySeconds = 0.5, -- тянется к стойке оружейной и берёт товар
		HoldSlack = 0.3, -- ремонт и арест: действие длится, пока держит F (с запасом на задержку)
		HolsterSeconds = 0.35, -- убрать оружие в кобуру или за спину
		TaserSwingSeconds = 0.3, -- взмах шокером при ударе
		ScrewdriverSpeed = 9, -- как быстро крутит отвёрткой (радиан в секунду для покачивания кисти)
		ReloadReachSeconds = 0.25, -- у других: доля перезарядки, когда рука у пояса (0..1 — от начала)
	},

	Animations = {
		BlendSpeed = 12, -- как быстро поза перетекает в новую (95% за ~0.25 сек, не быстрее 0.15 сек)
		SneakStride = 0.95, -- радиан шага на стад пути (по длине шага R15, чтобы ноги не скользили)
		RunStride = 0.82,
		StrollStride = 1.1, -- турист гуляет
		SkipStride = 0.9, -- этап 7 (K1): ребёнок идёт вприпрыжку (масштабируется по росту)
		CrouchStride = 1.45, -- охранник в приседе (Guards.client)
		CrawlStride = 1.6, -- лежащий охранник ползёт (Guards.client)
		LodDistance = 80, -- дальше этого от камеры — обновление 15 раз/сек
		LodInterval = 1 / 15, -- шаг обновления дальних NPC (сек)
		CullDistance = 160, -- дальше этого от камеры NPC не анимируем
		BreathSpeed = 2.1, -- скорость дыхания стоящих NPC и охраны
		BreathChest = 0.025, -- покачивание груди при дыхании (радианы)
		BreathArm = 0.025, -- лёгкое покачивание рук при дыхании (радианы)
		TurnLeadMax = 0.7, -- упреждающий поворот головы/торса при развороте (радианы)
		TurnLeadRateScale = 0.14, -- вклад угловой скорости корня в упреждение
		TurnLeadSpeed = 10, -- плавность набора и возврата упреждающего поворота
		WeaponBobStride = 0.7, -- шаг покачивания оружия от первого лица (рад/стад)
		WeaponSprintBobBoost = 0.85, -- во сколько раз сильнее качается оружие на бегу, чем при ходьбе
		WeaponCrouchDrop = 0.14, -- насколько опускается оружие у камеры в приседе (стады)
		StealLookSeconds = 1.0, -- кража: сначала оглядывается
		StealReachSeconds = 0.6, -- потом тянется к экспонату
		ArrestKneelSeconds = 0.35, -- блок R4: арест — встаёт на колени, руки в наручниках за спиной
		LaserTripSeconds = 0.6, -- этап 7 (K1): задел лазерную сетку — поза «споткнулся»
		KickPeriod = 0.9, -- вор пинает витрину: один пинок за столько секунд
		StompStride = 1.0, -- Громила: тяжёлые шаги (масштабируется по росту)
		ProwlStride = 1.35, -- Тень: короткие частые шаги на полусогнутых
		PunchStrikeSeconds = 0.15, -- удар Громилы после замаха (замах — ThiefTypes.Brute.PunchWindup)
		SmashPeriod = 1.1, -- Громила бьёт витрину: один удар двумя руками за столько секунд
		ClimbPeriod = 0.8, -- Шахтёр вылезает из дыры, Стекольщик лезет по верёвке: перехват рук
		CutPeriod = 1.6, -- Стекольщик ведёт стеклорез по кругу
		WorkSnipSpeed = 14, -- Светорез щёлкает кусачками
		PatrolStride = 1.1, -- Фальшивый охранник: спокойный шаг
		-- блок 4
		StunFallSeconds = 0.3, -- шокер: вор падает на спину
		StunTwitchSeconds = 1.6, -- и столько дёргается
		-- блок R
		TackleFallSeconds = 0.25, -- вора сбили подкатом: падает лицом вниз
		TackleCameraDrop = 1.6, -- свой подкат: вид опускается на столько стадов
		StumbleRoll = 0.07, -- спотыкается: вид качается из стороны в сторону (радианы)
	},

	Lighting = {
		Lobby = { -- комната охраны перед первым днём: вечер
			ClockTime = 18,
			Brightness = 1.5,
			Ambient = Color3.fromRGB(130, 125, 120),
			OutdoorAmbient = Color3.fromRGB(140, 135, 130),
			DiffuseScale = 0.55,
			SpecularScale = 0.75,
			Contrast = 0.08,
			Saturation = 0.05,
			TintColor = Color3.fromRGB(255, 246, 236),
			BloomIntensity = 0.35,
			BloomThreshold = 1.1,
			AtmosphereDensity = 0.22,
			AtmosphereColor = Color3.fromRGB(190, 180, 170),
		},
		Day = { -- день: светло, туристы
			ClockTime = 14,
			Brightness = 2,
			Ambient = Color3.fromRGB(150, 150, 150),
			OutdoorAmbient = Color3.fromRGB(170, 170, 170),
			DiffuseScale = 0.7,
			SpecularScale = 0.9,
			Contrast = 0.1,
			Saturation = 0.08,
			TintColor = Color3.fromRGB(255, 252, 246),
			BloomIntensity = 0.3,
			BloomThreshold = 1.2,
			AtmosphereDensity = 0.18,
			AtmosphereColor = Color3.fromRGB(215, 222, 235),
		},
		Night = { -- ночью темно (решение 57): дежурные лампы, подсветка Моны Лизы и фонарики
			ClockTime = 0,
			Brightness = 0,
			Ambient = Color3.fromRGB(12, 13, 20), -- баланс: насколько темно (больше — светлее)
			OutdoorAmbient = Color3.fromRGB(12, 13, 20),
			DiffuseScale = 0.25,
			SpecularScale = 0.65,
			Contrast = 0.14,
			Saturation = 0.04,
			TintColor = Color3.fromRGB(232, 240, 255),
			BloomIntensity = 0.48,
			BloomThreshold = 0.95,
			AtmosphereDensity = 0.28,
			AtmosphereColor = Color3.fromRGB(24, 30, 48),
		},
		TransitionSeconds = 1.8, -- smooth lighting, post-processing and moonlight transitions on phase change
		AtmosphereTweenSeconds = 2, -- плавное изменение тумана (Atmosphere.Density) при смене фаз (этап 7, L2)
		ShadowLimit = 5, -- Shadows = true только у главных ламп (4–6 шт.), у остальных false ради телефонов (L2)
		Flicker = { -- мигание случайных ламп ночью на клиенте (этап 7, L2)
			MinInterval = 8, -- сек между вспышками мигания
			MaxInterval = 20,
			MinLamps = 2, -- сколько случайных ламп мигают за раз
			MaxLamps = 3,
			MinPulses = 2, -- сколько раз подряд мигнёт одна лампа
			MaxPulses = 4,
			MinOffSeconds = 0.05, -- длительность одного мигания
			MaxOffSeconds = 0.3,
			MinOnSeconds = 0.05, -- пауза между миганиями внутри серии
			MaxOnSeconds = 0.14,
		},
		Moonlight = { -- холодный лунный свет из окон и стеклянного потолка ночью (этап 7, L2)
			Color = Color3.fromRGB(130, 175, 255),
			WindowGlassColor = Color3.fromRGB(85, 125, 200),
			WindowSpotBrightness = 2.4,
			WindowSpotRange = 46,
			WindowSpotAngle = 42,
			WindowTiltDegrees = 35,
			SkylightSpotBrightness = 1.6,
			SkylightSpotRange = 42,
			SkylightSpotAngle = 55,
			SkylightTiltDegrees = 14,
			DustRate = 3, -- редкие медленные пылинки в лунном свете
			DustLifetimeMin = 5,
			DustLifetimeMax = 9,
			DustSpeedMin = 0.3,
			DustSpeedMax = 0.8,
			DustSize = 0.14,
			DustTransparency = 0.65,
		},
		NightLamp = { -- тусклые синие дежурные лампы на стенах залов и в коридоре
			Range = 12,
			Brightness = 0.6,
			Color = Color3.fromRGB(120, 150, 255),
		},
		FloorLamp = { -- напольные светильники у стен центра (этап 5, блок E), горят только днём, как люстры
			Range = 16,
			Brightness = 0.9,
			Color = Color3.fromRGB(255, 214, 150),
		},
		Chandelier = { -- люстры в залах, горят только днём
			Range = 36,
			Brightness = 1.3,
			Color = Color3.fromRGB(255, 226, 170),
		},
		LobbyLamp = { -- тёплая лампа в комнате охраны (опоздавшие ждут тут и ночью)
			Range = 30,
			Brightness = 1.2,
			Color = Color3.fromRGB(255, 220, 170),
		},
		PaintingLight = { -- мягкая подсветка Моны Лизы, чтобы её было видно
			Range = 18,
			Brightness = 1.2,
			Color = Color3.fromRGB(255, 225, 170),
		},
		PortraitLightInfluence = 0.5, -- портрет Моны Лизы (SurfaceGui): 1 — как обычная деталь, 0 — светится сам (этап 8, K1)
		PictureLamp = { -- латунная лампа над рамой Моны Лизы (этап 5, блок F2): SurfaceLight вниз на холст
			Range = 9,
			Brightness = 2,
			Angle = 75,
			Color = Color3.fromRGB(255, 228, 180),
		},
		ExhibitGlow = { -- мягкий свет у дорогих экспонатов (Exhibits.GlowMinPrice), цвет — у каждого свой
			Range = 7,
			Brightness = 0.8,
			Color = Color3.fromRGB(255, 230, 180),
		},
	},

	Flashlight = { -- фонарик охранника ночью (решения 57, 91): включается и выключается клавишей V и кнопкой на телефоне
		Range = 40, -- баланс: как далеко светит свой фонарик
		Angle = 45, -- ширина луча в градусах
		Brightness = 3,
		Color = Color3.fromRGB(255, 244, 214),
		OthersRange = 30, -- фонарики других охранников (свет из головы), без теней
		OthersBrightness = 2,
		HandOffset = CFrame.new(0.5, -0.4, 0), -- свой фонарик чуть правее и ниже глаз
		ToggleCooldown = 0.25, -- не чаще 4 раз в секунду
	},

	-- Guide actions are completed by game state only. Seconds advances an optional tip without success feedback.
	Tutorial = {
		NearDistance = 8, -- «подойди к Моне Лизе» — ближе этого (охрана появляется в ~13 от картины)
		NextDelay = 1.15,
		GuideWidth = 440,
		GuideHeight = 62,
		TouchGuideHeight = 52,
		ToggleCooldown = 2, -- сервер: менять настройку не чаще раза за столько секунд
		DoneSound = "rbxasset://sounds/electronicpingshort.wav", -- ВРЕМЕННЫЙ: стандартный звук Roblox — шаг выполнен
		DoneVolume = 0.6,
		-- Этап 11, U5 (решение 136): прыгающая 2D-стрелка и мигающая клавиша вместо шевронов, 3D-стрелки и плашки.
		Arrow = {
			Size = 72, -- стрелка на компьютере, пикселей
			TouchSize = 54, -- на телефоне
			KeySize = 46, -- клавиша рядом со стрелкой
			TouchKeySize = 40,
			Height = 7, -- стрелка показывает на точку на столько стадов над целью в мире
			ThiefHeight = 4, -- над вором — ниже (над серединой тела)
			Bounce = 14, -- прыгает на столько пикселей
			BounceSeconds = 0.6, -- период прыжка
			BlinkSeconds = 0.8, -- клавиша мигает с таким периодом
			EdgeMargin = 24, -- цель за краем экрана — стрелка не ближе этого к краю
			ButtonNear = 12, -- телефон: ближе к цели — стрелка на умную кнопку
		},
		-- Кнопка шага → имена GuiObject в PlayerGui, берётся первая видимая (на телефоне SHOP — в открытом «Меню»,
		-- пока закрыто — сама кнопка «Меню»).
		Buttons = {
			Shop = { "ShopButton", "MenuShop", "MenuButton" },
			Ability = { "TouchAbility", "Ability" },
			Smart = { "SmartButton" },
		},
		Segments = {
			{
				Phase = "Day", Night = 1,
				Steps = ({
					{ Text = "Find the Mona Lisa. Lose it and the run ends.", Icon = "Painting", Target = "MonaLisa", Done = "Near", Seconds = 14 },
					{ Text = "Visitors bring money. Press B for the shop.", TouchText = "Visitors bring money. Tap Menu, then Shop.",
						Icon = "Shop", Target = "ShopCounter", Button = "Shop", Key = "B", Done = "ShopOpened", Seconds = 12 },
					{ Text = "Open Shop to buy or help fund an exhibit.", Icon = "Coins", Button = "Shop", Key = "B", Done = "Bought", Seconds = 15 },
					{ Role = "Operator", Text = "Press Tab to open your camera phone.", TouchText = "Tap PHONE to open your cameras.",
						Icon = "Phone", Button = "Ability", Key = "Tab", Done = "PhoneOpened" },
					{ Role = "Technician", Text = "Place a sensor with G.", TouchText = "Tap SENSOR to place one.",
						Icon = "Sensor", Button = "Ability", Key = "G", Done = "SensorPlaced" },
					{ Text = "Keep every exhibit tonight for one extra diamond.", Icon = "Moon", Done = "Info", Seconds = 5 },
				} :: { TutorialStep }),
			},
			{
				Phase = "Night", Night = 1,
				Steps = ({
					{ Text = "Watch the entrances. Protect the Mona Lisa!", Icon = "Thief", Done = "ThiefSeen" },
					{ Text = "Move close. Press F to push, then F to arrest.", TouchText = "Move close. Tap PUSH, then ARREST.",
						Icon = "Thief", Target = "FirstThief", Key = "F", Mouse = true, TouchButton = "Smart", Done = "Arrested" },
					{ Text = "Keep the painting inside until 6 AM.", Icon = "Moon", Done = "Info", Seconds = 5 },
				} :: { TutorialStep }),
			},
			{
				Phase = "Day", Night = 2,
				Steps = ({
					{ Text = "Hold F at a boarded wall to help open a wing.", TouchText = "Hold the action button to help open a wing.",
						Icon = "Exhibit", Target = "WingWall", Key = "F", TouchButton = "Smart", Done = "WingOpen" },
					{ Text = "Visitors arrive tomorrow. Open a hall for team tasks.", Icon = "Sun", Done = "Info", Seconds = 5 },
				} :: { TutorialStep }),
			},
			{
				Phase = "Night", Night = 2,
				Steps = ({
					{ Text = "Watch both entrances. Thieves can split up.", Icon = "Thief", Done = "Info", Seconds = 6 },
					{ Text = "If you lose sight of one, check the Mona Lisa.", Icon = "Painting", Target = "MonaLisa", Done = "Info", Seconds = 5 },
				} :: { TutorialStep }),
			},
		},
	},

	Effects = {
		PoofSeconds = 0.4, -- облачко при аресте
		PoofSize = 6,
		MarkColor = Color3.fromHex("C8343A"),
		MarkStrokeColor = Color3.fromHex("FFFFFF"),
		MarkHeight = 4, -- стрелка метки над головой вора
		MarkSize = 70, -- размер стрелки в пикселях
		SlowHighlightColor = Color3.fromHex("C8343A"),
		BannerSeconds = 3,
		Spotted = { -- «!» над вором, который заметил охранника
			Seconds = 1.5,
			Height = 2.2, -- над центром головы, ниже стрелки метки
			Size = 1.6, -- в стадах
			MaxDistance = 100,
			Color = Color3.fromHex("FFD23F"),
		},
		Reward = { -- «+$5» над пойманным вором (размеры в стадах)
			Width = 3,
			Height = 1.2,
			StartHeight = 1.5, -- над центром головы
			EndHeight = 3.5, -- всплывает сюда, пока вор не исчез
			MaxDistance = 100,
			Color = Color3.fromHex("3FB56B"),
		},
		Tap = { -- круг на месте нажатия оператора (размеры в пикселях)
			Seconds = 0.45,
			StartSize = 16,
			EndSize = 70,
			TextSeconds = 0.9, -- сколько тает надпись «MARKED!»
		},
		StealBar = { -- полоска кражи над картиной (размеры в стадах)
			Width = 4,
			Height = 0.7,
			Gap = 1, -- над верхним краем рамы
			MaxDistance = 120, -- дальше не видно (камеры ближе)
		},
		-- этап 7, L3: эффекты ареста, денег, лазера и попаданий
		LowGraphicsParticleScale = 0.5, -- при SettingLowGraphics = true частиц в 2 раза меньше
		ArrestFx = {
			StarCount = 12,
			StarSpeed = 10,
			StarLifetime = 0.55,
			StarColor = Color3.fromHex("FFD23F"),
			FlashColor = Color3.fromHex("FFF5C0"),
			FlashSize = 3.2,
			FlashSeconds = 0.25,
		},
		LaserSparks = {
			Count = 16,
			Speed = 14,
			Lifetime = 0.35,
			ColorStart = Color3.fromHex("FF6B6B"),
			ColorEnd = Color3.fromHex("FFE066"),
			FlashSize = 1.6,
			FlashSeconds = 0.16,
		},
		HitSparks = {
			BulletCount = 8,
			WallCount = 7,
			TaserCount = 10,
			BulletColorStart = Color3.fromHex("FFF7D6"),
			BulletColorEnd = Color3.fromHex("FFD23F"),
			WallColorStart = Color3.fromHex("FFE7A0"),
			WallColorEnd = Color3.fromHex("FF9A3C"),
			TaserColorEnd = Color3.fromHex("FFFFFF"),
		},
		CoinPop = {
			MinCount = 3,
			MaxCount = 5,
			Seconds = 0.55,
			SpreadX = 42,
			RiseY = 26,
			DropY = 34,
			Size = 12,
		},
	},

	Transitions = { -- красивые экранные переходы (этап 6, блок J2, клиент)
		-- Затемнение при переносе к Моне Лизе и перед телепортом в хаб
		FadeInSeconds = 0.3,
		FadeOutSeconds = 0.4,
		FadeHoldSeconds = 0.08, -- короткая пауза на чёрном экране, чтобы перенос/свет успели примениться
		TeleportTimeoutSeconds = 5, -- если телепорт не случился (Studio / сбой) — вернуть экран
		-- День → ночь: синий оттенок ColorCorrectionEffect и трясущийся заголовок NIGHT N
		NightTintColor = Color3.fromRGB(70, 120, 220),
		NightBrightness = -0.14,
		NightSaturation = -0.35,
		NightContrast = 0.14,
		NightTintInSeconds = 2.0, -- темнеет до синего за 2 сек
		NightTintOutSeconds = 1.2, -- и плавно уходит
		NightTitleSeconds = 2.4, -- уходит до NEW THIEF на 3.5 сек
		NightShakeAmplitude = 8, -- пиксели тряски заголовка
		NightShakeDecay = 1.8, -- затухание тряски (сек)
		-- Ночь → утро (ночь пережита): тёплая вспышка и YOU SURVIVED NIGHT N
		MorningTintColor = Color3.fromRGB(255, 224, 150),
		MorningBrightness = 0.32,
		MorningSaturation = 0.25,
		MorningContrast = 0.08,
		MorningFlashInSeconds = 0.25,
		MorningFlashOutSeconds = 1.6,
		MorningOverlayTransparency = 0.72,
		MorningTitleSeconds = 3.2,
		-- Кража Моны Лизы (PaintingStolen -> true): красная пульсирующая рамка по краям 1.5 сек + заголовок + «замедление» (L5)
		StolenPulseSeconds = 1.5,
		StolenPulseSpeed = 12, -- ~3 пульса за 1.5 сек
		StolenMinTransparency = 0.15,
		StolenMaxTransparency = 0.72,
		StolenBorderWidth = 0.12, -- доля ширины/высоты экрана по краям
		StolenTitleSeconds = 2.5,
		StolenShakeAmplitude = 5,
		StolenShakeDecay = 1.2,
		StolenSlowSeconds = 1.2, -- длительность «замедления» при краже Моны Лизы
		StolenSlowInFraction = 0.28, -- доля времени на быстрое сужение взгляда и спад звука
		StolenFov = 55, -- сужение с Config.Players.FieldOfView (70) до 55 и обратно
		StolenSaturation = -0.78, -- цвет бледнеет
		StolenContrast = 0.08,
		StolenBrightness = -0.05,
		StolenAudioSpeed = 0.7, -- звуки ниже (PlaybackSpeed * 0.7)
	},

	Shake = { -- тряска камеры и отметка попадания (этап 7, L5)
		PositionScale = 0.35, -- стадов сдвига при силе 1.0
		AngleScaleDeg = 1.6, -- градусов поворота при силе 1.0
		Frequency = 26, -- частота колебаний (Гц)
		LowGraphicsScale = 0.5, -- при SettingLowGraphics = true тряска в 2 раза слабее
		KnockStrength = 1.0, -- Громила сбил охранника (KnockedAt)
		KnockSeconds = 0.45,
		GlassStrength = 0.55, -- рядом разбили витрину (в упор)
		GlassSeconds = 0.32,
		GlassMaxDistance = 30, -- дальше 30 стадов витрина камеру не трясёт
		GlassDedupeRadius = 6, -- несколько осколков одной витрины не суммируются
		GlassDedupeSeconds = 0.5,
		LightningStrength = 0.4, -- молния (задание M2)
		LightningSeconds = 0.35,
		Weapons = {
			Pistol = { Strength = 0.22, Seconds = 0.14 },
			Rifle = { Strength = 0.16, Seconds = 0.11 },
			Shotgun = { Strength = 0.6, Seconds = 0.24 },
		},
		HitConfirm = {
			SpringSeconds = 0.22,
			FadeSeconds = 0.25,
			NormalStartScale = 1.45,
			NormalEndScale = 1.0,
			HeadStartScale = 1.95,
			HeadEndScale = 1.35,
			NormalBarLength = 10,
			NormalBarThickness = 2,
			HeadBarLength = 14,
			HeadBarThickness = 3,
			NormalOffset = 9,
			HeadOffset = 11,
			KoHoldSeconds = 0.65,
			KoFadeSeconds = 0.25,
		},
	},

	Events = { -- события ночи (этап 7, M2, решение 93)
		MinProgress = 0.25, -- самое раннее время события (доля длины ночи)
		MaxProgress = 0.65, -- самое позднее время события (доля длины ночи)
		BlackoutPollSeconds = 0.25, -- шаг ожидания окончания блэкаута перед запуском события
		-- Таблица событий: Enabled = false или Weight <= 0 выключает событие.
		List = {
			Storm = {
				Enabled = true,
				Weight = 1,
				Duration = 10, -- сек, пока камеры не работают
				FromNight = 3,
				FlashesMin = 3,
				FlashesMax = 4,
				FlashSeconds = 0.1,
				LightningBrightness = 0.65,
				LightningContrast = 0.15,
				LightningTint = Color3.fromRGB(220, 235, 255),
				LowGraphicsFlashScale = 0.35,
			},
			FalseAlarm = {
				Enabled = true,
				Weight = 1,
				Duration = 15, -- сек, пока фальшивый вор ходит на камерах
				FromNight = 3,
				WalkSpeed = 6, -- медленно идёт (стад/сек)
				WalkDistance = 16, -- длина маршрута в зале
				ModelName = "FalseAlarmThief", -- имя шаблона модели в ReplicatedStorage
			},
			GoldenThief = {
				Enabled = true,
				Weight = 1,
				Duration = 0, -- длится, пока золотой вор в музее
				FromNight = 3,
				SpeedMultiplier = 1.35, -- бежит в 1,35 раза быстрее
				MoneyMultiplier = 3, -- ×3 долларов за арест
				DiamondReward = 1, -- +1 💎 тому, кто арестовал (этап 9, решение 104)
				Color = Color3.fromHex("D4A93A"), -- золотой цвет (Metal)
				SparkleRate = 14, -- частота блёсток (на слабой графике ×LowGraphicsParticleScale)
			},
		},
	},

	WeeklyEvents = { -- событие недели (этап 9, S10, решение 113): по номеру недели UTC (понедельник 00:00 UTC)
		WeekSeconds = 7 * 24 * 60 * 60,
		RefreshSeconds = 60, -- как часто сервер обновляет доску и проверяет смену недели
		RunBannerDelay = 3.5, -- через столько секунд после начала 1-го дня показываем баннер события недели
		AutoBlackoutSeconds = 12, -- если южное крыло закрыто во время BLACKOUT WEEK, свет возвращается сам
		BruteWeightMultiplier = 2, -- громил вдвое больше
		BlackoutCutterFromNight = 3, -- Светорез приходит с 3-й ночи (если открыто южное крыло)
		BlackoutCutterWeightMultiplier = 2,
		BlackoutPlanWeight = 2,
		BlackoutEventChance = 0.65, -- шанс отключения света событием ночи во время BLACKOUT WEEK
		GoldenFromNight = 2, -- золотой вор каждую ночь со 2-й
		XpMultiplier = 2, -- опыт ×2 во время DOUBLE XP WEEK
		Order = { "BruteWeek", "GoldenWeek", "BlackoutWeek", "DoubleXpWeek" },
		List = {
			BruteWeek = {
				Title = "BRUTE WEEK",
				Rule = "TWICE AS MANY BRUTES",
				Color = Color3.fromHex("E0575B"),
				QuestKind = "ArrestBrute",
				QuestGoal = 25,
				QuestReward = 15,
				QuestText = "ARREST 25 BRUTES",
			},
			GoldenWeek = {
				Title = "GOLDEN WEEK",
				Rule = "GOLDEN THIEF EVERY NIGHT FROM NIGHT 2",
				Color = Color3.fromHex("FFD34D"),
				QuestKind = "ArrestGolden",
				QuestGoal = 5,
				QuestReward = 20,
				QuestText = "ARREST 5 GOLDEN THIEVES",
			},
			BlackoutWeek = {
				Title = "BLACKOUT WEEK",
				Rule = "MORE FREQUENT BLACKOUTS",
				Color = Color3.fromHex("6FA8FF"),
				QuestKind = "Survive",
				QuestGoal = 10,
				QuestReward = 20,
				QuestText = "SURVIVE 10 NIGHTS",
			},
			DoubleXpWeek = {
				Title = "DOUBLE XP WEEK",
				Rule = "2X XP FROM ALL SOURCES",
				Color = Color3.fromHex("3FB56B"),
				QuestKind = "EarnXp",
				QuestGoal = 1000,
				QuestReward = 25,
				QuestText = "EARN 1000 XP",
			},
		},
	},

	Analytics = { -- аналитика (этап 9, S12, решение 115): только сервер, в pcall
		Currency = "Diamonds",
		Funnel = {
			JoinedHub = { Step = 1, Name = "JoinedHub" },
			EnteredVan = { Step = 2, Name = "EnteredVan" },
			Night1Started = { Step = 3, Name = "Night1Started" },
			Night1Survived = { Step = 4, Name = "Night1Survived" },
			Night3Survived = { Step = 5, Name = "Night3Survived" },
			BoughtFirstClass = { Step = 6, Name = "BoughtFirstClass" },
		},
		Custom = {
			NightLost = "NightLost",
			MonaLisaStolen = "MonaLisaStolen",
			RaidSurvived = "RaidSurvived",
		},
		Sources = {
			Night = "Night",
			GoldenThief = "GoldenThief",
			BossMastermind = "BossMastermind",
			Chest = "Chest",
			GoldChest = "GoldChest",
			DailyQuest = "DailyQuest",
			WeeklyQuest = "WeeklyQuest",
			LevelUp = "LevelUp",
			Collection = "Collection",
			DailyGift = "DailyGift",
			CodePrefix = "Code:",
			RobuxPrefix = "Robux:",
			Prestige = "Prestige",
			InviteReward = "InviteReward",
			InviteBonus = "InviteBonus",
			NewbieGift = "NewbieGift",
		},
		Sinks = {
			ClassPrefix = "Class:",
			SkinPrefix = "Skin:",
		},
	},
}

return Config
