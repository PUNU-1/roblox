-- Экспонаты: Мона Лиза (главная — если её вынесли, игра окончена) и дешёвые экспонаты на постаментах.
-- Днём игроки покупают экспонаты: у каждого постамента свой экспонат, держишь F — хватает денег,
-- покупаешь сразу, нет — все деньги идут в полоску (вскладчину, Purchase.luau).
-- Ночью вор выбирает цель (чаще Мону Лизу), снимает её, несёт над головой.
-- Поймали — экспонат возвращается на место. Унёс дешёвый — экспонат пропадает, его надо купить заново.
-- Вор несёт копию экспоната, а настоящий прячется под картой: настоящий всегда закреплён и никогда
-- не приваривается к вору, поэтому после ареста точно встаёт на место.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))

local Server = script.Parent
local Audio = require(Server:WaitForChild("Audio"))
local ModelLibrary = require(Server:WaitForChild("ModelLibrary"))
local Purchase = require(Server:WaitForChild("Purchase"))
local ShopService = require(Server:WaitForChild("ShopService"))
local ProgressService = require(Server:WaitForChild("ProgressService"))

local ExhibitConfig = Config.Exhibits

local ExhibitService = {}

ExhibitService.MainId = "MonaLisa" -- id Моны Лизы (у остальных — вид экспоната из Config.Exhibits.Kinds)

-- Вор начал снимать экспонат (exhibit). Сигнализация на Мону Лизу слушает его.
ExhibitService.StealStarted = Instance.new("BindableEvent")
-- Экспонат купили (exhibit): для него можно купить лазерную сетку.
ExhibitService.Added = Instance.new("BindableEvent")
-- Экспонат унесли насовсем (exhibit): его сетка пропадает.
ExhibitService.Lost = Instance.new("BindableEvent")

export type Exhibit = {
	id: string, -- вид экспоната (Config.Exhibits.Kinds) или "MonaLisa"
	title: string,
	model: PVInstance,
	home: CFrame,
	stand: Vector3, -- где встаёт вор, чтобы снять
	look: Vector3, -- куда смотрят туристы
	appeal: number, -- привлекательность для туристов
	isMain: boolean, -- Мона Лиза
	hall: string,
	carrier: Model?,
	stealer: Model?,
	carryCopy: PVInstance?, -- копия, которую несёт вор
	safeUntil: number?, -- этап 9, S5: до какого времени экспонат спрятан в сейфе Хранителя
	safeModel: Model?,
	safeToken: number?,
}

type Slot = {
	pedestal: Model,
	hall: string,
	kind: string,
	title: string,
	price: number,
	appeal: number,
	paid: number,
	exhibit: Exhibit?,
	prompt: ProximityPrompt?,
	label: TextLabel?,
	billboard: BillboardGui?,
}

local GOLD = Color3.fromHex("F5C542")
local GOLD_BRIGHT = Color3.fromHex("FFE066")
local MARBLE = Color3.fromHex("FBF8F1")
local WOOD = Color3.fromHex("9E6230")
local BONE = Color3.fromHex("F5EBD4")
local BONE_DARK = Color3.fromHex("D9C59A")
local SOCKET = Color3.fromHex("36281C")
local STAND = Color3.fromHex("243B6B")
local NAVY = Color3.fromHex("243B6B")
local RUBY = Color3.fromHex("FF2E55")
local SAPPHIRE = Color3.fromHex("2E8BFF")
local EMERALD = Color3.fromHex("2EE88A")
local AMETHYST = Color3.fromHex("B55CFF")
local VELVET = Color3.fromHex("7A182B")

local function rad(degrees: number): number
	return math.rad(degrees)
end

-- Ровный ряд зубов на челюсти черепа (вперёд — в −Z).
local function teeth(y: number, zFrom: number, zTo: number, count: number): { ModelLibrary.StubPart }
	local list: { ModelLibrary.StubPart } = {}
	for i = 0, count - 1 do
		local z = zFrom + (zTo - zFrom) * i / math.max(1, count - 1)
		for _, x in { -0.55, 0.55 } do
			table.insert(list, {
				name = "Tooth",
				size = Vector3.new(0.14, 0.3, 0.14),
				offset = CFrame.new(x, y, z) * CFrame.Angles(math.pi, 0, 0),
				color = Color3.fromHex("F7F3EA"),
				wedge = true,
			})
		end
	end
	return list
end

local function join(...: { ModelLibrary.StubPart }): { ModelLibrary.StubPart }
	local result: { ModelLibrary.StubPart } = {}
	for _, list in { ... } do
		for _, part in list do
			table.insert(result, part)
		end
	end
	return result
end

---------------------------------------------------------------- помощники для заглушек (этап 5, блок F2)

local Metal = Enum.Material.Metal
local Neon = Enum.Material.Neon
local Marble = Enum.Material.Marble
local GLASS = Color3.fromHex("DFF6FF")
local PAINT_DARK = Color3.fromHex("2B1B12")
local MARBLE_SHADE = Color3.fromHex("E8E0D0")

-- Стоячий цилиндр (у Roblox ось цилиндра — X, поэтому поворачиваем).
local function vcyl(name: string, height: number, diameter: number, position: Vector3, color: Color3, material: Enum.Material?): ModelLibrary.StubPart
	return { name = name, size = Vector3.new(height, diameter, diameter), offset = CFrame.new(position) * CFrame.Angles(0, 0, rad(90)), color = color, material = material, shape = Enum.PartType.Cylinder }
end

-- Круглая пластинка лицом вперёд (−Z): шайба, клапан, розетка.
local function disc(name: string, depth: number, diameter: number, position: Vector3, color: Color3, material: Enum.Material?): ModelLibrary.StubPart
	return { name = name, size = Vector3.new(depth, diameter, diameter), offset = CFrame.new(position) * CFrame.Angles(0, rad(90), 0), color = color, material = material, shape = Enum.PartType.Cylinder }
end

local function ball(name: string, diameter: number, position: Vector3, color: Color3, material: Enum.Material?): ModelLibrary.StubPart
	return { name = name, size = Vector3.new(diameter, diameter, diameter), offset = CFrame.new(position), color = color, material = material, shape = Enum.PartType.Ball }
end

local function box(name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?): ModelLibrary.StubPart
	return { name = name, size = size, offset = offset, color = color, material = material }
end

local function wedge(name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?): ModelLibrary.StubPart
	return { name = name, size = size, offset = offset, color = color, material = material, wedge = true }
end

-- Палочка от a до b (не строго вертикальная): ручки, дужки, трещины.
local function rod(name: string, a: Vector3, b: Vector3, thickness: number, color: Color3, material: Enum.Material?): ModelLibrary.StubPart
	return { name = name, size = Vector3.new(thickness, thickness, (b - a).Magnitude), offset = CFrame.lookAt((a + b) / 2, b), color = color, material = material }
end

-- Та же деталь с другими свойствами (прозрачность, блеск, сквозь неё можно пройти).
local function with(part: ModelLibrary.StubPart, extra: { [string]: any }): ModelLibrary.StubPart
	local result: any = table.clone(part)
	for key, value in extra do
		result[key] = value
	end
	return result
end

-- Детали по кругу на высоте y: make получает точку на круге и направление наружу.
local function around(count: number, radius: number, y: number, phase: number, make: (Vector3, Vector3) -> ModelLibrary.StubPart): { ModelLibrary.StubPart }
	local list: { ModelLibrary.StubPart } = {}
	for i = 0, count - 1 do
		local angle = phase + i * 2 * math.pi / count
		local outward = Vector3.new(math.sin(angle), 0, -math.cos(angle))
		table.insert(list, make(Vector3.new(0, y, 0) + outward * radius, outward))
	end
	return list
end

-- Деления циферблата: 12 штрихов, у 12, 3, 6 и 9 — длиннее.
local function clockTicks(center: Vector3, radius: number): { ModelLibrary.StubPart }
	local list: { ModelLibrary.StubPart } = {}
	for i = 0, 11 do
		local angle = i * math.pi / 6
		local long = i % 3 == 0
		local position = center + Vector3.new(math.sin(angle) * radius, math.cos(angle) * radius, 0)
		table.insert(list, box("Tick", Vector3.new(0.05, if long then 0.16 else 0.08, 0.03), CFrame.new(position) * CFrame.Angles(0, 0, -angle), NAVY, Metal))
	end
	return list
end

-- Стеклянный колпак-цилиндр с золотой крышкой (для мелких экспонатов).
local function glassCover(height: number, diameter: number, bottom: number): { ModelLibrary.StubPart }
	return {
		with(vcyl("Glass", height, diameter, Vector3.new(0, bottom + height / 2, 0), GLASS, Enum.Material.Glass), { transparency = 0.6, collide = false }),
		vcyl("GlassRing", 0.06, diameter + 0.06, Vector3.new(0, bottom + 0.03, 0), GOLD, Metal),
		vcyl("Cap", 0.1, diameter + 0.08, Vector3.new(0, bottom + height + 0.05, 0), GOLD, Metal),
		ball("CapKnob", 0.16, Vector3.new(0, bottom + height + 0.15, 0), GOLD_BRIGHT, Metal),
	}
end

-- Заглушки экспонатов из деталей (друг может заменить моделью с тем же именем: exhibit_<вид>_01).
-- R1: детализация всех 18 экспонатов (20–60 деталей, скругления, фаски, SurfaceGui таблички, читаемость в ч/б).
local STUBS: { [string]: { ModelLibrary.StubPart } } = {
	GoldVase = join({
		{ name = "Plinth", size = Vector3.new(1.36, 0.16, 1.36), offset = CFrame.new(0, 0.08, 0), color = NAVY, material = Marble },
		{ name = "Foot", size = Vector3.new(1.1, 0.24, 1.1), offset = CFrame.new(0, 0.26, 0), color = GOLD, material = Metal, reflectance = 0.35 },
		vcyl("FootRing", 0.08, 1.25, Vector3.new(0, 0.4, 0), GOLD_BRIGHT, Metal),
		{ name = "Body", size = Vector3.new(1.55, 1.55, 1.55), offset = CFrame.new(0, 1.1, 0), color = GOLD_BRIGHT, material = Metal, shape = Enum.PartType.Ball, reflectance = 0.35 },
		{ name = "Band", size = Vector3.new(0.24, 1.62, 1.62), offset = CFrame.new(0, 1.1, 0) * CFrame.Angles(0, 0, rad(90)), color = Color3.fromHex("2CE6D8"), material = Neon, shape = Enum.PartType.Cylinder },
		vcyl("BandRimTop", 0.05, 1.6, Vector3.new(0, 1.24, 0), GOLD, Metal),
		vcyl("BandRimBot", 0.05, 1.6, Vector3.new(0, 0.96, 0), GOLD, Metal),
		vcyl("Shoulder", 0.14, 1.2, Vector3.new(0, 1.66, 0), GOLD, Metal),
		{ name = "Neck", size = Vector3.new(0.65, 0.72, 0.65), offset = CFrame.new(0, 1.98, 0), color = GOLD, material = Metal, reflectance = 0.35 },
		vcyl("NeckRing", 0.08, 0.78, Vector3.new(0, 2.04, 0), GOLD_BRIGHT, Metal),
		{ name = "Rim", size = Vector3.new(0.16, 0.98, 0.98), offset = CFrame.new(0, 2.36, 0) * CFrame.Angles(0, 0, rad(90)), color = GOLD_BRIGHT, material = Metal, shape = Enum.PartType.Cylinder, reflectance = 0.35 },
		vcyl("Lip", 0.1, 1.1, Vector3.new(0, 2.47, 0), GOLD, Metal),
		vcyl("Mouth", 0.02, 0.72, Vector3.new(0, 2.52, 0), PAINT_DARK),
		{ name = "HandleL", size = Vector3.new(0.16, 0.82, 0.2), offset = CFrame.new(-0.88, 1.44, 0) * CFrame.Angles(0, 0, rad(18)), color = GOLD, material = Metal },
		{ name = "HandleR", size = Vector3.new(0.16, 0.82, 0.2), offset = CFrame.new(0.88, 1.44, 0) * CFrame.Angles(0, 0, rad(-18)), color = GOLD, material = Metal },
		rod("HandleTopL", Vector3.new(-0.98, 1.84, 0), Vector3.new(-0.34, 2.04, 0), 0.14, GOLD_BRIGHT, Metal),
		rod("HandleTopR", Vector3.new(0.98, 1.84, 0), Vector3.new(0.34, 2.04, 0), 0.14, GOLD_BRIGHT, Metal),
		ball("CurlL", 0.24, Vector3.new(-1, 1.86, 0), GOLD_BRIGHT, Metal),
		ball("CurlR", 0.24, Vector3.new(1, 1.86, 0), GOLD_BRIGHT, Metal),
	}, around(6, 0.84, 1.1, math.pi / 6, function(p)
		return ball("Gem", 0.18, p, RUBY, Neon)
	end), around(6, 0.74, 0.72, 0, function(p, outward)
		return box("Flute", Vector3.new(0.08, 0.36, 0.08), CFrame.lookAt(p, p + outward), GOLD, Metal)
	end)),

	AncientClock = join({
		{ name = "Base", size = Vector3.new(1.66, 0.24, 1.24), offset = CFrame.new(0, 0.2, 0), color = GOLD, material = Metal },
		ball("FootFL", 0.22, Vector3.new(-0.7, 0.09, -0.5), GOLD_BRIGHT, Metal),
		ball("FootFR", 0.22, Vector3.new(0.7, 0.09, -0.5), GOLD_BRIGHT, Metal),
		ball("FootBL", 0.22, Vector3.new(-0.7, 0.09, 0.5), GOLD_BRIGHT, Metal),
		ball("FootBR", 0.22, Vector3.new(0.7, 0.09, 0.5), GOLD_BRIGHT, Metal),
		box("Plaque", Vector3.new(0.72, 0.18, 0.04), CFrame.new(0, 0.2, -0.63), GOLD_BRIGHT, Metal),
		{ name = "Body", size = Vector3.new(1.4, 2.06, 1), offset = CFrame.new(0, 1.32, 0), color = WOOD, material = Enum.Material.Wood },
		vcyl("ColumnL", 1.86, 0.16, Vector3.new(-0.62, 1.32, -0.5), GOLD_BRIGHT, Metal),
		vcyl("ColumnR", 1.86, 0.16, Vector3.new(0.62, 1.32, -0.5), GOLD_BRIGHT, Metal),
		vcyl("CapL", 0.1, 0.24, Vector3.new(-0.62, 2.24, -0.5), GOLD, Metal),
		vcyl("CapR", 0.1, 0.24, Vector3.new(0.62, 2.24, -0.5), GOLD, Metal),
		{ name = "Face", size = Vector3.new(0.12, 1.04, 1.04), offset = CFrame.new(0, 1.66, -0.52) * CFrame.Angles(0, rad(90), 0), color = MARBLE, shape = Enum.PartType.Cylinder },
		{ name = "FaceRim", size = Vector3.new(0.08, 1.18, 1.18), offset = CFrame.new(0, 1.66, -0.5) * CFrame.Angles(0, rad(90), 0), color = GOLD_BRIGHT, material = Metal, shape = Enum.PartType.Cylinder },
		{ name = "HandH", size = Vector3.new(0.08, 0.34, 0.05), offset = CFrame.new(0, 1.8, -0.6), color = NAVY, material = Metal },
		{ name = "HandM", size = Vector3.new(0.32, 0.06, 0.05), offset = CFrame.new(0.14, 1.66, -0.6), color = NAVY, material = Metal },
		{ name = "HandS", size = Vector3.new(0.28, 0.025, 0.03), offset = CFrame.new(-0.1, 1.58, -0.61) * CFrame.Angles(0, 0, rad(35)), color = RUBY, material = Metal },
		disc("Pin", 0.06, 0.1, Vector3.new(0, 1.66, -0.62), GOLD_BRIGHT, Metal),
		-- Окошко с маятником внизу
		box("PendulumRod", Vector3.new(0.05, 0.34, 0.04), CFrame.new(0, 0.88, -0.53), GOLD, Metal),
		{ name = "Pendulum", size = Vector3.new(0.35, 0.35, 0.12), offset = CFrame.new(0, 0.68, -0.52), color = GOLD_BRIGHT, material = Neon, shape = Enum.PartType.Ball },
		with(box("PendulumGlass", Vector3.new(0.8, 0.66, 0.03), CFrame.new(0, 0.68, -0.62), GLASS, Enum.Material.Glass), { transparency = 0.58, collide = false }),
		box("WindowTop", Vector3.new(0.9, 0.06, 0.06), CFrame.new(0, 1.02, -0.62), GOLD, Metal),
		box("WindowBottom", Vector3.new(0.9, 0.06, 0.06), CFrame.new(0, 0.34, -0.62), GOLD, Metal),
		box("WindowSide", Vector3.new(0.06, 0.7, 0.06), CFrame.new(-0.45, 0.68, -0.62), GOLD, Metal),
		box("WindowSide", Vector3.new(0.06, 0.7, 0.06), CFrame.new(0.45, 0.68, -0.62), GOLD, Metal),
		{ name = "Crown", size = Vector3.new(1.66, 0.22, 1.22), offset = CFrame.new(0, 2.45, 0), color = GOLD, material = Metal },
		wedge("PedimentL", Vector3.new(1.22, 0.34, 0.83), CFrame.new(-0.415, 2.72, 0) * CFrame.Angles(0, rad(90), 0), WOOD, Enum.Material.Wood),
		wedge("PedimentR", Vector3.new(1.22, 0.34, 0.83), CFrame.new(0.415, 2.72, 0) * CFrame.Angles(0, rad(-90), 0), WOOD, Enum.Material.Wood),
		vcyl("FinialBase", 0.1, 0.36, Vector3.new(0, 2.9, 0), GOLD, Metal),
		ball("Finial", 0.28, Vector3.new(0, 3.04, 0), GOLD_BRIGHT, Metal),
		ball("UrnL", 0.2, Vector3.new(-0.68, 2.66, -0.45), GOLD_BRIGHT, Metal),
		ball("UrnR", 0.2, Vector3.new(0.68, 2.66, -0.45), GOLD_BRIGHT, Metal),
	}, clockTicks(Vector3.new(0, 1.66, -0.6), 0.42)),

	Necklace = join({
		{ name = "Stand", size = Vector3.new(1.52, 0.14, 1.52), offset = CFrame.new(0, 0.07, 0), color = GOLD, material = Metal },
		{ name = "Cushion", size = Vector3.new(1.4, 0.24, 1.4), offset = CFrame.new(0, 0.26, 0), color = Color3.fromHex("4C2678"), material = Enum.Material.Fabric },
		{ name = "Trim", size = Vector3.new(1.48, 0.06, 1.48), offset = CFrame.new(0, 0.17, 0), color = GOLD_BRIGHT, material = Metal },
		wedge("BustSlope", Vector3.new(0.84, 0.34, 0.72), CFrame.new(0, 0.55, 0.04), Color3.fromHex("3B1A60"), Enum.Material.Fabric),
		{ name = "PearlL", size = Vector3.new(0.32, 0.32, 0.32), offset = CFrame.new(-0.44, 0.52, 0.02), color = GOLD_BRIGHT, material = Metal, shape = Enum.PartType.Ball },
		{ name = "PearlR", size = Vector3.new(0.32, 0.32, 0.32), offset = CFrame.new(0.44, 0.52, 0.02), color = GOLD_BRIGHT, material = Metal, shape = Enum.PartType.Ball },
		{ name = "GemL", size = Vector3.new(0.32, 0.32, 0.32), offset = CFrame.new(-0.32, 0.46, -0.3), color = SAPPHIRE, material = Neon, shape = Enum.PartType.Ball },
		{ name = "GemR", size = Vector3.new(0.32, 0.32, 0.32), offset = CFrame.new(0.32, 0.46, -0.3), color = EMERALD, material = Neon, shape = Enum.PartType.Ball },
		{ name = "Clasp", size = Vector3.new(0.3, 0.3, 0.3), offset = CFrame.new(0, 0.62, 0.4), color = GOLD_BRIGHT, material = Metal, shape = Enum.PartType.Ball },
		{ name = "Ruby", size = Vector3.new(0.46, 0.46, 0.46), offset = CFrame.new(0, 0.46, -0.44), color = RUBY, material = Neon, shape = Enum.PartType.Ball },
		disc("Setting", 0.08, 0.56, Vector3.new(0, 0.46, -0.42), GOLD, Metal),
		ball("Drop", 0.2, Vector3.new(0, 0.36, -0.66), RUBY, Neon),
		ball("DropTip", 0.12, Vector3.new(0, 0.34, -0.76), GOLD_BRIGHT, Metal),
	}, around(16, 0.46, 0.46, 0, function(p)
		local slopeY = p.Y + p.Z * 0.22
		return ball("Bead", 0.13, Vector3.new(p.X, slopeY, p.Z), Color3.fromHex("FFF7EC"))
	end), around(4, 0.78, 0.36, math.pi / 4, function(p)
		return ball("Tuft", 0.12, p, GOLD_BRIGHT, Metal)
	end)),

	Crown = join({
		{ name = "Velvet", size = Vector3.new(1.38, 0.85, 1.38), offset = CFrame.new(0, 0.52, 0), color = VELVET, material = Enum.Material.Fabric, sphere = true },
		box("Ermine", Vector3.new(1.74, 0.16, 1.74), CFrame.new(0, 0.08, 0), Color3.fromHex("FFF9F0"), Enum.Material.Fabric),
		{ name = "Band", size = Vector3.new(1.65, 0.46, 1.65), offset = CFrame.new(0, 0.28, 0), color = GOLD_BRIGHT, material = Metal, reflectance = 0.35 },
		box("BandRimTop", Vector3.new(1.7, 0.07, 1.7), CFrame.new(0, 0.53, 0), GOLD, Metal),
		box("BandRimBot", Vector3.new(1.7, 0.07, 1.7), CFrame.new(0, 0.17, 0), GOLD, Metal),
		{ name = "SpikeFL", size = Vector3.new(0.28, 0.62, 0.28), offset = CFrame.new(-0.65, 0.84, -0.65), color = GOLD, material = Metal },
		{ name = "SpikeFR", size = Vector3.new(0.28, 0.62, 0.28), offset = CFrame.new(0.65, 0.84, -0.65), color = GOLD, material = Metal },
		{ name = "SpikeBL", size = Vector3.new(0.28, 0.62, 0.28), offset = CFrame.new(-0.65, 0.84, 0.65), color = GOLD, material = Metal },
		{ name = "SpikeBR", size = Vector3.new(0.28, 0.62, 0.28), offset = CFrame.new(0.65, 0.84, 0.65), color = GOLD, material = Metal },
		-- Дужки от зубцов к державе наверху, на ней крестик
		rod("Arch", Vector3.new(-0.6, 1.12, -0.6), Vector3.new(0, 1.24, 0), 0.1, GOLD_BRIGHT, Metal),
		rod("Arch", Vector3.new(0.6, 1.12, -0.6), Vector3.new(0, 1.24, 0), 0.1, GOLD_BRIGHT, Metal),
		rod("Arch", Vector3.new(-0.6, 1.12, 0.6), Vector3.new(0, 1.24, 0), 0.1, GOLD_BRIGHT, Metal),
		rod("Arch", Vector3.new(0.6, 1.12, 0.6), Vector3.new(0, 1.24, 0), 0.1, GOLD_BRIGHT, Metal),
		{ name = "Orb", size = Vector3.new(0.34, 0.34, 0.34), offset = CFrame.new(0, 1.36, 0), color = GOLD_BRIGHT, material = Neon, shape = Enum.PartType.Ball },
		box("Cross", Vector3.new(0.07, 0.32, 0.07), CFrame.new(0, 1.64, 0), GOLD, Metal),
		box("Cross", Vector3.new(0.24, 0.07, 0.07), CFrame.new(0, 1.68, 0), GOLD, Metal),
		{ name = "Ruby", size = Vector3.new(0.42, 0.42, 0.42), offset = CFrame.new(0, 0.34, -0.86), color = RUBY, material = Neon, shape = Enum.PartType.Ball },
		{ name = "SapphireL", size = Vector3.new(0.32, 0.32, 0.32), offset = CFrame.new(-0.85, 0.34, 0), color = SAPPHIRE, material = Neon, shape = Enum.PartType.Ball },
		{ name = "EmeraldR", size = Vector3.new(0.32, 0.32, 0.32), offset = CFrame.new(0.85, 0.34, 0), color = EMERALD, material = Neon, shape = Enum.PartType.Ball },
		ball("AmethystB", 0.32, Vector3.new(0, 0.34, 0.85), AMETHYST, Neon),
	}, around(4, 0.92, 1.18, math.pi / 4, function(p)
		return ball("Pearl", 0.2, p, Color3.fromHex("FFF7EC"))
	end), around(4, 0.82, 0.74, 0, function(p)
		return box("SpikeMid", Vector3.new(0.2, 0.45, 0.2), CFrame.new(p), GOLD, Metal)
	end), around(4, 0.88, 0.08, 0, function(p, outward)
		return box("ErmineSpot", Vector3.new(0.14, 0.08, 0.04), CFrame.lookAt(p, p + outward), PAINT_DARK)
	end), around(4, 0.36, 1.24, math.pi / 4, function(p)
		return ball("ArchPearl", 0.14, p, Color3.fromHex("FFF7EC"))
	end)),

	Scepter = join({
		{ name = "Base", size = Vector3.new(0.9, 0.18, 0.9), offset = CFrame.new(0, 0.09, 0), color = VELVET, material = Enum.Material.Fabric },
		vcyl("BaseTrim", 0.08, 0.96, Vector3.new(0, 0.04, 0), GOLD, Metal),
		vcyl("Tier", 0.14, 0.54, Vector3.new(0, 0.25, 0), GOLD_BRIGHT, Metal),
		ball("Knob", 0.36, Vector3.new(0, 0.46, 0), GOLD_BRIGHT, Metal),
		ball("PommelGem", 0.16, Vector3.new(0, 0.46, -0.17), RUBY, Neon),
		{ name = "Shaft", size = Vector3.new(2.25, 0.28, 0.28), offset = CFrame.new(0, 1.28, 0) * CFrame.Angles(0, 0, rad(90)), color = GOLD_BRIGHT, material = Metal, shape = Enum.PartType.Cylinder, reflectance = 0.35 },
		vcyl("Grip", 0.08, 0.36, Vector3.new(0, 0.85, 0), GOLD, Metal),
		vcyl("Grip", 0.08, 0.36, Vector3.new(0, 1.15, 0), GOLD, Metal),
		vcyl("Grip", 0.08, 0.36, Vector3.new(0, 1.45, 0), GOLD, Metal),
		vcyl("Grip", 0.08, 0.36, Vector3.new(0, 1.75, 0), GOLD, Metal),
		{ name = "Collar", size = Vector3.new(0.22, 0.68, 0.68), offset = CFrame.new(0, 2.25, 0) * CFrame.Angles(0, 0, rad(90)), color = GOLD, material = Metal, shape = Enum.PartType.Cylinder },
		vcyl("CollarRim", 0.06, 0.74, Vector3.new(0, 2.36, 0), GOLD_BRIGHT, Metal),
		{ name = "Orb", size = Vector3.new(0.76, 0.76, 0.76), offset = CFrame.new(0, 2.68, 0), color = AMETHYST, material = Neon, shape = Enum.PartType.Ball },
		vcyl("TopRing", 0.08, 0.42, Vector3.new(0, 3.06, 0), GOLD, Metal),
		{ name = "Finial", size = Vector3.new(0.24, 0.24, 0.24), offset = CFrame.new(0, 3.16, 0), color = GOLD_BRIGHT, material = Metal, shape = Enum.PartType.Ball },
		box("Cross", Vector3.new(0.06, 0.26, 0.06), CFrame.new(0, 3.36, 0), GOLD, Metal),
		box("Cross", Vector3.new(0.18, 0.06, 0.06), CFrame.new(0, 3.39, 0), GOLD, Metal),
	}, around(4, 0.35, 2.25, math.pi / 4, function(p)
		return ball("Gem", 0.14, p, RUBY, Neon)
	end), around(4, 0.3, 0, 0, function(p)
		return rod("Prong", Vector3.new(p.X, 2.33, p.Z), Vector3.new(p.X * 1.15, 2.92, p.Z * 1.15), 0.06, GOLD, Metal)
	end)),

	Diamond = join({
		vcyl("Plate", 0.12, 1.7, Vector3.new(0, 0.06, 0), VELVET, Enum.Material.Fabric),
		vcyl("PlateTrim", 0.06, 1.76, Vector3.new(0, 0.03, 0), GOLD, Metal),
		{ name = "Stand", size = Vector3.new(0.95, 0.32, 0.95), offset = CFrame.new(0, 0.22, 0), color = GOLD, material = Metal, reflectance = 0.35 },
		{ name = "StandTop", size = Vector3.new(0.95, 0.32, 0.95), offset = CFrame.new(0, 0.22, 0) * CFrame.Angles(0, rad(45), 0), color = GOLD_BRIGHT, material = Metal, reflectance = 0.35 },
		rod("Prong", Vector3.new(-0.32, 0.38, -0.32), Vector3.new(-0.4, 0.94, -0.4), 0.07, GOLD_BRIGHT, Metal),
		rod("Prong", Vector3.new(0.32, 0.38, -0.32), Vector3.new(0.4, 0.94, -0.4), 0.07, GOLD_BRIGHT, Metal),
		rod("Prong", Vector3.new(-0.32, 0.38, 0.32), Vector3.new(-0.4, 0.94, 0.4), 0.07, GOLD_BRIGHT, Metal),
		rod("Prong", Vector3.new(0.32, 0.38, 0.32), Vector3.new(0.4, 0.94, 0.4), 0.07, GOLD_BRIGHT, Metal),
		{ name = "Core", size = Vector3.new(0.65, 0.65, 0.65), offset = CFrame.new(0, 1.24, 0) * CFrame.Angles(rad(45), 0, rad(45)), color = Color3.fromHex("8CF6FF"), material = Neon },
		{ name = "Crystal", size = Vector3.new(1.15, 1.15, 1.15), offset = CFrame.new(0, 1.24, 0) * CFrame.Angles(rad(45), 0, rad(45)), color = Color3.fromHex("6BF0FF"), material = Enum.Material.Glass, transparency = 0.28, reflectance = 0.42 },
		{ name = "Table", size = Vector3.new(0.08, 0.85, 0.85), offset = CFrame.new(0, 1.72, 0) * CFrame.Angles(0, 0, rad(90)), color = Color3.fromHex("B8FAFF"), material = Enum.Material.Glass, transparency = 0.35, shape = Enum.PartType.Cylinder, collide = false },
		-- Искорки и стеклянный колпак
		box("Sparkle", Vector3.new(0.04, 0.4, 0.04), CFrame.new(0.55, 1.78, -0.35), Color3.fromHex("FFFFFF"), Neon),
		box("Sparkle", Vector3.new(0.4, 0.04, 0.04), CFrame.new(0.55, 1.78, -0.35), Color3.fromHex("FFFFFF"), Neon),
		box("Sparkle", Vector3.new(0.03, 0.26, 0.03), CFrame.new(-0.5, 0.98, -0.45), Color3.fromHex("FFFFFF"), Neon),
		box("Sparkle", Vector3.new(0.26, 0.03, 0.03), CFrame.new(-0.5, 0.98, -0.45), Color3.fromHex("FFFFFF"), Neon),
		{ name = "Dome", size = Vector3.new(1.9, 2.4, 1.9), offset = CFrame.new(0, 1.32, 0), color = GLASS, material = Enum.Material.Glass, transparency = 0.62, sphere = true, collide = false },
		vcyl("DomeRing", 0.1, 1.95, Vector3.new(0, 0.16, 0), GOLD_BRIGHT, Metal),
		ball("DomeKnob", 0.18, Vector3.new(0, 2.55, 0), GOLD_BRIGHT, Metal),
	}, around(4, 0.44, 0.92, math.pi / 4, function(p)
		return ball("ClawTip", 0.12, p, GOLD_BRIGHT, Metal)
	end)),

	Amphora = join({
		{ name = "Plinth", size = Vector3.new(1.15, 0.14, 1.15), offset = CFrame.new(0, 0.07, 0), color = PAINT_DARK, material = Marble },
		{ name = "Foot", size = Vector3.new(0.85, 0.26, 0.85), offset = CFrame.new(0, 0.25, 0), color = Color3.fromHex("B85A2A") },
		vcyl("FootRing", 0.08, 0.96, Vector3.new(0, 0.38, 0), PAINT_DARK),
		{ name = "Body", size = Vector3.new(1.5, 1.8, 1.5), offset = CFrame.new(0, 1.24, 0), color = Color3.fromHex("E0783E"), sphere = true },
		vcyl("PaintBand", 0.5, 1.52, Vector3.new(0, 1.18, 0), PAINT_DARK),
		vcyl("Band", 0.1, 1.36, Vector3.new(0, 1.66, 0), GOLD, Metal),
		vcyl("LowerBand", 0.08, 1.32, Vector3.new(0, 0.78, 0), PAINT_DARK),
		vcyl("Neck", 0.7, 0.55, Vector3.new(0, 2.34, 0), Color3.fromHex("E0783E")),
		vcyl("NeckBand", 0.08, 0.6, Vector3.new(0, 2.24, 0), PAINT_DARK),
		vcyl("Lip", 0.14, 0.78, Vector3.new(0, 2.7, 0), Color3.fromHex("B85A2A")),
		vcyl("LipTrim", 0.05, 0.82, Vector3.new(0, 2.76, 0), GOLD, Metal),
		vcyl("Mouth", 0.02, 0.5, Vector3.new(0, 2.78, 0), PAINT_DARK),
		{ name = "HandleL", size = Vector3.new(0.14, 0.75, 0.16), offset = CFrame.new(-0.78, 1.68, 0) * CFrame.Angles(0, 0, rad(15)), color = GOLD, material = Metal },
		{ name = "HandleR", size = Vector3.new(0.14, 0.75, 0.16), offset = CFrame.new(0.78, 1.68, 0) * CFrame.Angles(0, 0, rad(-15)), color = GOLD, material = Metal },
		rod("HandleTop", Vector3.new(-0.88, 2.04, 0), Vector3.new(-0.26, 2.48, 0), 0.14, GOLD, Metal),
		rod("HandleTop", Vector3.new(0.88, 2.04, 0), Vector3.new(0.26, 2.48, 0), 0.14, GOLD, Metal),
		ball("ScrollL", 0.2, Vector3.new(-0.88, 2.04, 0), GOLD_BRIGHT, Metal),
		ball("ScrollR", 0.2, Vector3.new(0.88, 2.04, 0), GOLD_BRIGHT, Metal),
	}, around(6, 0.765, 1.18, math.pi / 6, function(p, outward)
		-- Фигурки на чёрном поясе, как на греческих вазах
		return box("Figure", Vector3.new(0.16, 0.36, 0.05), CFrame.lookAt(p, p + outward), Color3.fromHex("E0783E"))
	end)),

	Bust = join({
		{ name = "Plinth", size = Vector3.new(1.36, 0.2, 1.16), offset = CFrame.new(0, 0.1, 0), color = GOLD, material = Metal },
		{ name = "Socle", size = Vector3.new(1.2, 0.45, 1), offset = CFrame.new(0, 0.35, 0), color = MARBLE, material = Marble },
		box("SocleTop", Vector3.new(1.28, 0.08, 1.08), CFrame.new(0, 0.59, 0), GOLD, Metal),
		box("Plaque", Vector3.new(0.68, 0.2, 0.03), CFrame.new(0, 0.35, -0.515), GOLD_BRIGHT, Metal),
		{ name = "Shoulders", size = Vector3.new(1.8, 0.7, 0.8), offset = CFrame.new(0, 0.92, 0), color = MARBLE, material = Marble },
		ball("ShoulderL", 0.7, Vector3.new(-0.75, 1.0, 0), MARBLE, Marble),
		ball("ShoulderR", 0.7, Vector3.new(0.75, 1.0, 0), MARBLE, Marble),
		box("Drape", Vector3.new(1.9, 0.35, 0.86), CFrame.new(0, 1.1, 0) * CFrame.Angles(0, 0, rad(-18)), MARBLE_SHADE, Marble),
		disc("Fibula", 0.08, 0.24, Vector3.new(-0.62, 1.26, -0.44), GOLD_BRIGHT, Metal),
		vcyl("Neck", 0.45, 0.48, Vector3.new(0, 1.37, 0), MARBLE, Marble),
		{ name = "Head", size = Vector3.new(1.1, 1.2, 1.1), offset = CFrame.new(0, 1.82, 0), color = MARBLE, material = Marble, shape = Enum.PartType.Ball },
		{ name = "Hair", size = Vector3.new(1.15, 0.9, 1.15), offset = CFrame.new(0, 2.05, 0.08), color = MARBLE_SHADE, material = Marble, sphere = true },
		ball("CurlBack", 0.42, Vector3.new(0, 1.72, 0.45), MARBLE_SHADE, Marble),
		box("Nose", Vector3.new(0.14, 0.24, 0.14), CFrame.new(0, 1.78, -0.57), MARBLE, Marble),
		box("Brow", Vector3.new(0.48, 0.06, 0.06), CFrame.new(0, 1.96, -0.52), MARBLE_SHADE, Marble),
		box("Chin", Vector3.new(0.32, 0.14, 0.12), CFrame.new(0, 1.48, -0.44), MARBLE, Marble),
		box("EarL", Vector3.new(0.08, 0.24, 0.16), CFrame.new(-0.56, 1.82, 0.02), MARBLE, Marble),
		box("EarR", Vector3.new(0.08, 0.24, 0.16), CFrame.new(0.56, 1.82, 0.02), MARBLE, Marble),
		vcyl("Laurel", 0.08, 1.17, Vector3.new(0, 2.02, 0), GOLD, Metal),
		disc("LaurelJewel", 0.06, 0.18, Vector3.new(0, 2.06, -0.6), RUBY, Neon),
	}, around(10, 0.6, 2.04, 0, function(p, outward)
		return box("Leaf", Vector3.new(0.14, 0.06, 0.22), CFrame.lookAt(p, p + outward) * CFrame.Angles(rad(20), 0, 0), GOLD_BRIGHT, Metal)
	end)),

	Statue = {
		{ name = "Plinth", size = Vector3.new(1.22, 0.18, 1.22), offset = CFrame.new(0, 0.09, 0), color = GOLD, material = Metal },
		{ name = "Base", size = Vector3.new(1.04, 0.34, 1.04), offset = CFrame.new(0, 0.35, 0), color = MARBLE, material = Marble },
		box("BaseTrim", Vector3.new(1.1, 0.06, 1.1), CFrame.new(0, 0.54, 0), GOLD, Metal),
		box("BasePlate", Vector3.new(0.6, 0.18, 0.03), CFrame.new(0, 0.35, -0.53), GOLD_BRIGHT, Metal),
		box("FootL", Vector3.new(0.24, 0.12, 0.38), CFrame.new(-0.18, 0.63, -0.05), MARBLE_SHADE, Marble),
		box("FootR", Vector3.new(0.24, 0.12, 0.38), CFrame.new(0.18, 0.63, 0.02), MARBLE_SHADE, Marble),
		box("LegL", Vector3.new(0.26, 0.9, 0.32), CFrame.new(-0.17, 1.04, 0), MARBLE, Marble),
		box("LegR", Vector3.new(0.26, 0.9, 0.32), CFrame.new(0.17, 1.04, 0.05) * CFrame.Angles(rad(-5), 0, 0), MARBLE, Marble),
		box("Robe", Vector3.new(0.82, 0.55, 0.48), CFrame.new(0, 1.54, 0), MARBLE_SHADE, Marble),
		box("Belt", Vector3.new(0.84, 0.1, 0.5), CFrame.new(0, 1.82, 0), GOLD, Metal),
		box("Torso", Vector3.new(0.7, 0.72, 0.42), CFrame.new(0, 2.12, 0), MARBLE, Marble),
		box("Drape", Vector3.new(0.85, 0.2, 0.46), CFrame.new(0, 2.18, 0) * CFrame.Angles(0, 0, rad(30)), MARBLE_SHADE, Marble),
		disc("Brooch", 0.06, 0.18, Vector3.new(-0.24, 2.34, -0.24), GOLD_BRIGHT, Metal),
		box("ArmL", Vector3.new(0.2, 0.78, 0.22), CFrame.new(-0.46, 2.02, 0) * CFrame.Angles(0, 0, rad(-8)), MARBLE, Marble),
		vcyl("Scroll", 0.42, 0.12, Vector3.new(-0.5, 1.62, -0.08), Color3.fromHex("E9D9B0"), Enum.Material.Fabric),
		rod("ArmR", Vector3.new(0.42, 2.4, 0), Vector3.new(0.62, 3.02, -0.05), 0.2, MARBLE, Marble),
		vcyl("Torch", 0.36, 0.12, Vector3.new(0.63, 3.14, -0.05), GOLD, Metal),
		vcyl("TorchCup", 0.1, 0.26, Vector3.new(0.63, 3.32, -0.05), GOLD_BRIGHT, Metal),
		{ name = "Flame", size = Vector3.new(0.22, 0.32, 0.22), offset = CFrame.new(0.63, 3.48, -0.05), color = Color3.fromHex("FFB347"), material = Neon, sphere = true },
		ball("FlameTip", 0.12, Vector3.new(0.63, 3.66, -0.05), Color3.fromHex("FFE066"), Neon),
		vcyl("Neck", 0.14, 0.2, Vector3.new(0, 2.54, 0), MARBLE, Marble),
		ball("Head", 0.48, Vector3.new(0, 2.82, 0), MARBLE, Marble),
		{ name = "Hair", size = Vector3.new(0.5, 0.38, 0.5), offset = CFrame.new(0, 2.95, 0.04), color = MARBLE_SHADE, material = Marble, sphere = true },
		vcyl("CrownRing", 0.06, 0.52, Vector3.new(0, 2.98, 0), GOLD_BRIGHT, Metal),
	},

	-- Динозавры (блок 2)
	TRexSkull = join({
		{ name = "Stand", size = Vector3.new(1.48, 0.14, 1.9), offset = CFrame.new(0, 0.07, 0.15), color = STAND, material = Metal },
		box("StandTrim", Vector3.new(1.54, 0.05, 1.96), CFrame.new(0, 0.15, 0.15), GOLD, Metal),
		vcyl("MountPost", 0.55, 0.12, Vector3.new(0, 0.42, 0.55), Color3.fromHex("4A5160"), Metal),
		{ name = "Jaw", size = Vector3.new(1.56, 0.32, 2.5), offset = CFrame.new(0, 0.38, -0.45) * CFrame.Angles(rad(-6), 0, 0), color = BONE_DARK },
		wedge("JawChin", Vector3.new(1.1, 0.24, 0.55), CFrame.new(0, 0.34, -1.85) * CFrame.Angles(math.pi, 0, 0), BONE_DARK),
		{ name = "Cranium", size = Vector3.new(2, 1.28, 1.48), offset = CFrame.new(0, 1.16, 0.55), color = BONE },
		{ name = "Brow", size = Vector3.new(2.1, 0.32, 0.8), offset = CFrame.new(0, 1.9, 0.35), color = BONE },
		{ name = "HornL", size = Vector3.new(0.26, 0.36, 0.32), offset = CFrame.new(-0.75, 2.16, 0.35), color = BONE_DARK, wedge = true },
		{ name = "HornR", size = Vector3.new(0.26, 0.36, 0.32), offset = CFrame.new(0.75, 2.16, 0.35), color = BONE_DARK, wedge = true },
		{ name = "Snout", size = Vector3.new(1.4, 0.88, 1.56), offset = CFrame.new(0, 1.02, -0.9), color = BONE },
		wedge("SnoutSlope", Vector3.new(1.36, 0.34, 1.3), CFrame.new(0, 1.62, -0.82), BONE),
		{ name = "SnoutTip", size = Vector3.new(1.15, 0.7, 0.6), offset = CFrame.new(0, 0.94, -1.9), color = BONE },
		{ name = "Ridge", size = Vector3.new(0.3, 0.16, 1.8), offset = CFrame.new(0, 1.52, -1.05), color = BONE_DARK },
		{ name = "Nostrils", size = Vector3.new(0.7, 0.12, 0.25), offset = CFrame.new(0, 1.3, -1.95), color = SOCKET },
		{ name = "EyeL", size = Vector3.new(0.12, 0.5, 0.5), offset = CFrame.new(-1.01, 1.32, 0.35), color = SOCKET },
		{ name = "EyeR", size = Vector3.new(0.12, 0.5, 0.5), offset = CFrame.new(1.01, 1.32, 0.35), color = SOCKET },
		{ name = "CheekL", size = Vector3.new(0.12, 0.35, 0.8), offset = CFrame.new(-0.71, 0.98, -0.7), color = SOCKET },
		{ name = "CheekR", size = Vector3.new(0.12, 0.35, 0.8), offset = CFrame.new(0.71, 0.98, -0.7), color = SOCKET },
		{ name = "FrillL", size = Vector3.new(0.3, 0.6, 0.5), offset = CFrame.new(-0.95, 1.22, 1.15) * CFrame.Angles(0, 0, rad(12)), color = BONE_DARK },
		{ name = "FrillR", size = Vector3.new(0.3, 0.6, 0.5), offset = CFrame.new(0.95, 1.22, 1.15) * CFrame.Angles(0, 0, rad(-12)), color = BONE_DARK },
		{ name = "Neck", size = Vector3.new(0.84, 0.84, 0.6), offset = CFrame.new(0, 1.02, 1.55), color = BONE_DARK },
	}, teeth(0.5, -2.05, -0.55, 5), teeth(0.52, -1.85, -0.65, 3)),

	DinoEgg = {
		{ name = "Nest", size = Vector3.new(0.5, 1.9, 1.9), offset = CFrame.new(0, 0.25, 0) * CFrame.Angles(0, 0, rad(90)), color = Color3.fromHex("7A5A34"), material = Enum.Material.Grass, shape = Enum.PartType.Cylinder },
		{ name = "NestRim", size = Vector3.new(0.3, 2.1, 2.1), offset = CFrame.new(0, 0.5, 0) * CFrame.Angles(0, 0, rad(90)), color = Color3.fromHex("5C4326"), material = Enum.Material.Wood, shape = Enum.PartType.Cylinder },
		{ name = "Twig", size = Vector3.new(0.12, 0.12, 1.9), offset = CFrame.new(0.4, 0.62, 0) * CFrame.Angles(0, rad(20), rad(10)), color = Color3.fromHex("4A3520"), material = Enum.Material.Wood },
		{ name = "Twig", size = Vector3.new(0.12, 0.12, 1.9), offset = CFrame.new(-0.4, 0.62, 0.1) * CFrame.Angles(0, rad(-35), rad(-8)), color = Color3.fromHex("4A3520"), material = Enum.Material.Wood },
		{ name = "Twig", size = Vector3.new(1.9, 0.12, 0.12), offset = CFrame.new(0, 0.62, -0.45) * CFrame.Angles(0, rad(10), 0), color = Color3.fromHex("4A3520"), material = Enum.Material.Wood },
		{ name = "Twig", size = Vector3.new(1.7, 0.1, 0.1), offset = CFrame.new(0.1, 0.64, 0.5) * CFrame.Angles(0, rad(-15), rad(5)), color = Color3.fromHex("6B4E2E"), material = Enum.Material.Wood },
		{ name = "Twig", size = Vector3.new(0.1, 0.1, 1.6), offset = CFrame.new(-0.7, 0.66, -0.2) * CFrame.Angles(rad(6), rad(50), 0), color = Color3.fromHex("6B4E2E"), material = Enum.Material.Wood },
		ball("Pebble", 0.2, Vector3.new(0.72, 0.62, 0.45), Color3.fromHex("8E8A80"), Enum.Material.Slate),
		ball("Pebble", 0.16, Vector3.new(-0.62, 0.62, -0.58), Color3.fromHex("A39E92"), Enum.Material.Slate),
		box("ShellBit", Vector3.new(0.3, 0.06, 0.22), CFrame.new(-0.62, 0.66, 0.5) * CFrame.Angles(0, 0.5, 0.3), Color3.fromHex("D8CBA8")),
		{ name = "Egg", size = Vector3.new(1.1, 1.5, 1.1), offset = CFrame.new(0, 1.25, 0), color = Color3.fromHex("D8CBA8"), sphere = true },
		{ name = "Spot", size = Vector3.new(0.26, 0.26, 0.26), offset = CFrame.new(0.42, 1.35, -0.2), color = Color3.fromHex("8E7A52"), shape = Enum.PartType.Ball },
		{ name = "Spot", size = Vector3.new(0.22, 0.22, 0.22), offset = CFrame.new(-0.36, 1.05, -0.32), color = Color3.fromHex("8E7A52"), shape = Enum.PartType.Ball },
		{ name = "Spot", size = Vector3.new(0.2, 0.2, 0.2), offset = CFrame.new(0.05, 1.72, -0.36), color = Color3.fromHex("8E7A52"), shape = Enum.PartType.Ball },
		{ name = "Spot", size = Vector3.new(0.24, 0.24, 0.24), offset = CFrame.new(-0.32, 1.5, 0.34), color = Color3.fromHex("8E7A52"), shape = Enum.PartType.Ball },
		-- Светящаяся трещина: вот-вот вылупится
		rod("Crack", Vector3.new(0.12, 1.78, -0.42), Vector3.new(-0.08, 1.55, -0.52), 0.05, Color3.fromHex("FFB347"), Neon),
		rod("Crack", Vector3.new(-0.08, 1.55, -0.52), Vector3.new(0.12, 1.38, -0.55), 0.05, Color3.fromHex("FFB347"), Neon),
		rod("Crack", Vector3.new(0.12, 1.38, -0.55), Vector3.new(-0.02, 1.2, -0.57), 0.05, Color3.fromHex("FFB347"), Neon),
	},

	RaptorClaw = {
		{ name = "Stand", size = Vector3.new(1.2, 0.3, 0.9), offset = CFrame.new(0, 0.15, 0), color = STAND, material = Metal },
		box("StandTrim", Vector3.new(1.26, 0.06, 0.96), CFrame.new(0, 0.31, 0), GOLD, Metal),
		{ name = "Label", size = Vector3.new(0.8, 0.12, 0.05), offset = CFrame.new(0, 0.15, -0.47), color = GOLD, material = Metal },
		vcyl("Support", 1.5, 0.06, Vector3.new(0, 1.05, 0.36), STAND, Metal),
		{ name = "Root", size = Vector3.new(0.45, 0.45, 0.4), offset = CFrame.new(0, 0.5, 0.2), color = BONE_DARK },
		rod("Toe", Vector3.new(0, 0.42, 0.35), Vector3.new(0, 0.38, -0.3), 0.2, BONE),
		ball("Knuckle", 0.3, Vector3.new(0, 0.72, 0.22), BONE_DARK),
		{ name = "Claw", size = Vector3.new(0.4, 0.6, 0.36), offset = CFrame.new(0, 0.95, 0.12), color = BONE },
		{ name = "Claw", size = Vector3.new(0.34, 0.55, 0.3), offset = CFrame.new(0, 1.42, -0.02) * CFrame.Angles(rad(-20), 0, 0), color = BONE },
		{ name = "Claw", size = Vector3.new(0.28, 0.5, 0.25), offset = CFrame.new(0, 1.82, -0.28) * CFrame.Angles(rad(-42), 0, 0), color = BONE_DARK },
		{ name = "Claw", size = Vector3.new(0.22, 0.45, 0.2), offset = CFrame.new(0, 2.08, -0.62) * CFrame.Angles(rad(-68), 0, 0), color = Color3.fromHex("9C8A64") },
		{ name = "Tip", size = Vector3.new(0.15, 0.35, 0.14), offset = CFrame.new(0, 2.16, -0.95) * CFrame.Angles(rad(-95), 0, 0), color = Color3.fromHex("6B5A40") },
	},

	DinoTooth = join({
		{ name = "Stand", size = Vector3.new(1, 0.3, 1), offset = CFrame.new(0, 0.15, 0), color = STAND, material = Metal },
		box("StandTrim", Vector3.new(1.06, 0.06, 1.06), CFrame.new(0, 0.31, 0), GOLD, Metal),
		{ name = "Rod", size = Vector3.new(0.12, 0.35, 0.12), offset = CFrame.new(0, 0.47, 0), color = STAND, material = Metal },
		{ name = "Root", size = Vector3.new(0.5, 0.3, 0.36), offset = CFrame.new(0, 0.78, 0), color = Color3.fromHex("B8A47E") },
		{ name = "Tooth", size = Vector3.new(0.6, 0.5, 0.42), offset = CFrame.new(0, 1.15, 0), color = BONE },
		{ name = "Tooth", size = Vector3.new(0.48, 0.5, 0.35), offset = CFrame.new(0, 1.6, 0.04) * CFrame.Angles(rad(8), 0, 0), color = BONE },
		{ name = "Tooth", size = Vector3.new(0.34, 0.5, 0.26), offset = CFrame.new(0, 2.02, 0.1) * CFrame.Angles(rad(14), 0, 0), color = BONE },
		{ name = "Tip", size = Vector3.new(0.18, 0.32, 0.15), offset = CFrame.new(0, 2.34, 0.17) * CFrame.Angles(rad(20), 0, 0), color = Color3.fromHex("F7F3EA") },
		box("Ridge", Vector3.new(0.05, 1.2, 0.05), CFrame.new(0, 1.62, 0.25) * CFrame.Angles(rad(12), 0, 0), BONE_DARK),
	}, glassCover(2.25, 0.95, 0.34)),

	-- Космос (блок 2)
	Meteorite = {
		{ name = "Stand", size = Vector3.new(0.3, 1.4, 1.4), offset = CFrame.new(0, 0.15, 0) * CFrame.Angles(0, 0, rad(90)), color = STAND, material = Metal, shape = Enum.PartType.Cylinder },
		vcyl("StandRing", 0.06, 1.46, Vector3.new(0, 0.31, 0), GOLD, Metal),
		{ name = "Prong", size = Vector3.new(0.1, 0.8, 0.1), offset = CFrame.new(0.45, 0.6, 0) * CFrame.Angles(0, 0, rad(-15)), color = GOLD, material = Metal },
		{ name = "Prong", size = Vector3.new(0.1, 0.8, 0.1), offset = CFrame.new(-0.25, 0.6, 0.4) * CFrame.Angles(rad(15), 0, rad(10)), color = GOLD, material = Metal },
		{ name = "Prong", size = Vector3.new(0.1, 0.8, 0.1), offset = CFrame.new(-0.25, 0.6, -0.4) * CFrame.Angles(rad(-15), 0, rad(10)), color = GOLD, material = Metal },
		{ name = "Rock", size = Vector3.new(1.3, 1.3, 1.3), offset = CFrame.new(0, 1.3, 0), color = Color3.fromHex("3B3530"), material = Enum.Material.Basalt, shape = Enum.PartType.Ball },
		{ name = "Rock", size = Vector3.new(0.9, 0.9, 0.9), offset = CFrame.new(0.42, 1.6, 0.2), color = Color3.fromHex("4A403A"), material = Enum.Material.Slate, shape = Enum.PartType.Ball },
		{ name = "Rock", size = Vector3.new(0.8, 0.8, 0.8), offset = CFrame.new(-0.36, 1.1, -0.25), color = Color3.fromHex("2F2925"), material = Enum.Material.Basalt, shape = Enum.PartType.Ball },
		ball("Crater", 0.24, Vector3.new(0.12, 1.62, -0.56), Color3.fromHex("1E1A17"), Enum.Material.Basalt),
		ball("Crater", 0.2, Vector3.new(-0.62, 1.32, -0.3), Color3.fromHex("1E1A17"), Enum.Material.Basalt),
		ball("Crater", 0.18, Vector3.new(0.6, 1.05, -0.32), Color3.fromHex("1E1A17"), Enum.Material.Basalt),
		{ name = "Glow", size = Vector3.new(0.08, 0.55, 0.06), offset = CFrame.new(0.3, 1.25, -0.6) * CFrame.Angles(0, 0, rad(25)), color = Color3.fromHex("FF8A3D"), material = Neon },
		{ name = "Glow", size = Vector3.new(0.08, 0.45, 0.06), offset = CFrame.new(-0.45, 1.5, 0.45) * CFrame.Angles(0, rad(40), rad(-30)), color = Color3.fromHex("FF8A3D"), material = Neon },
		{ name = "Glow", size = Vector3.new(0.06, 0.35, 0.06), offset = CFrame.new(0.6, 1.75, 0.1) * CFrame.Angles(0, 0, rad(-40)), color = Color3.fromHex("FFC24A"), material = Neon },
		{ name = "Glow", size = Vector3.new(0.06, 0.4, 0.06), offset = CFrame.new(-0.15, 0.85, -0.5) * CFrame.Angles(rad(20), 0, rad(60)), color = Color3.fromHex("FF8A3D"), material = Neon },
	},

	AstronautHelmet = {
		{ name = "Collar", size = Vector3.new(0.35, 1.55, 1.55), offset = CFrame.new(0, 0.18, 0) * CFrame.Angles(0, 0, rad(90)), color = Color3.fromHex("A9B0BC"), material = Metal, shape = Enum.PartType.Cylinder },
		vcyl("CollarRing", 0.1, 1.62, Vector3.new(0, 0.38, 0), Color3.fromHex("2E6FD8"), Metal),
		disc("ValveRed", 0.16, 0.24, Vector3.new(-0.38, 0.22, -0.74), Color3.fromHex("E63946"), Metal),
		disc("ValveBlue", 0.16, 0.24, Vector3.new(0.38, 0.22, -0.74), Color3.fromHex("2E6FD8"), Metal),
		{ name = "Helmet", size = Vector3.new(1.6, 1.6, 1.6), offset = CFrame.new(0, 1.15, 0), color = Color3.fromHex("F2F4F7"), shape = Enum.PartType.Ball },
		{ name = "Visor", size = Vector3.new(1.15, 0.85, 0.5), offset = CFrame.new(0, 1.22, -0.6), color = GOLD, material = Metal, sphere = true, reflectance = 0.45 },
		{ name = "VisorRim", size = Vector3.new(1.3, 0.14, 0.2), offset = CFrame.new(0, 1.7, -0.58), color = Color3.fromHex("A9B0BC"), material = Metal },
		{ name = "Lamp", size = Vector3.new(0.26, 0.26, 0.26), offset = CFrame.new(0.55, 1.72, -0.42), color = Color3.fromHex("FFFFFF"), material = Neon, shape = Enum.PartType.Ball },
		ball("LampL", 0.26, Vector3.new(-0.55, 1.72, -0.42), Color3.fromHex("FFFFFF"), Neon),
		{ name = "CommL", size = Vector3.new(0.15, 0.42, 0.42), offset = CFrame.new(-0.8, 1.15, 0), color = Color3.fromHex("A9B0BC"), material = Metal, shape = Enum.PartType.Cylinder },
		{ name = "Antenna", size = Vector3.new(0.06, 0.6, 0.06), offset = CFrame.new(-0.45, 2.05, 0.25), color = Color3.fromHex("A9B0BC"), material = Metal },
		ball("AntennaTip", 0.12, Vector3.new(-0.45, 2.36, 0.25), Color3.fromHex("E63946"), Neon),
		{ name = "Patch", size = Vector3.new(0.06, 0.3, 0.45), offset = CFrame.new(0.79, 1.15, 0.12), color = Color3.fromHex("2E6FD8") },
		{ name = "PatchStripe", size = Vector3.new(0.07, 0.08, 0.45), offset = CFrame.new(0.8, 1.15, 0.12), color = Color3.fromHex("E63946") },
	},

	RocketModel = join({
		{ name = "Stand", size = Vector3.new(1.2, 0.2, 1.2), offset = CFrame.new(0, 0.1, 0), color = STAND, material = Metal },
		vcyl("StandRing", 0.06, 1.0, Vector3.new(0, 0.21, 0), GOLD, Metal),
		vcyl("Exhaust", 0.04, 0.42, Vector3.new(0, 0.23, 0), Color3.fromHex("FF8A3D"), Neon),
		{ name = "Nozzle", size = Vector3.new(0.3, 0.5, 0.5), offset = CFrame.new(0, 0.35, 0) * CFrame.Angles(0, 0, rad(90)), color = Color3.fromHex("3A3F4B"), material = Metal, shape = Enum.PartType.Cylinder },
		{ name = "Body", size = Vector3.new(1.6, 0.7, 0.7), offset = CFrame.new(0, 1.3, 0) * CFrame.Angles(0, 0, rad(90)), color = Color3.fromHex("F2F4F7"), shape = Enum.PartType.Cylinder },
		{ name = "Band", size = Vector3.new(0.18, 0.74, 0.74), offset = CFrame.new(0, 1.8, 0) * CFrame.Angles(0, 0, rad(90)), color = RUBY, shape = Enum.PartType.Cylinder },
		{ name = "Band", size = Vector3.new(0.14, 0.74, 0.74), offset = CFrame.new(0, 0.75, 0) * CFrame.Angles(0, 0, rad(90)), color = RUBY, shape = Enum.PartType.Cylinder },
		{ name = "Window", size = Vector3.new(0.08, 0.3, 0.3), offset = CFrame.new(0, 1.45, -0.36) * CFrame.Angles(0, rad(90), 0), color = Color3.fromHex("7FE7FF"), material = Neon, shape = Enum.PartType.Cylinder },
		disc("WindowRim", 0.06, 0.38, Vector3.new(0, 1.45, -0.34), GOLD, Metal),
		disc("Porthole", 0.08, 0.18, Vector3.new(0, 1.12, -0.36), Color3.fromHex("7FE7FF"), Neon),
		{ name = "Nose", size = Vector3.new(0.4, 0.56, 0.56), offset = CFrame.new(0, 2.3, 0) * CFrame.Angles(0, 0, rad(90)), color = Color3.fromHex("F2F4F7"), shape = Enum.PartType.Cylinder },
		{ name = "Nose", size = Vector3.new(0.3, 0.36, 0.36), offset = CFrame.new(0, 2.63, 0) * CFrame.Angles(0, 0, rad(90)), color = Color3.fromHex("F2F4F7"), shape = Enum.PartType.Cylinder },
		{ name = "Tip", size = Vector3.new(0.26, 0.26, 0.26), offset = CFrame.new(0, 2.86, 0), color = RUBY, shape = Enum.PartType.Ball },
		{ name = "Fin", size = Vector3.new(0.1, 0.7, 0.45), offset = CFrame.new(0, 0.85, -0.55), color = RUBY, wedge = true },
		{ name = "Fin", size = Vector3.new(0.1, 0.7, 0.45), offset = CFrame.Angles(0, rad(120), 0) * CFrame.new(0, 0.85, -0.55), color = RUBY, wedge = true },
		{ name = "Fin", size = Vector3.new(0.1, 0.7, 0.45), offset = CFrame.Angles(0, rad(240), 0) * CFrame.new(0, 0.85, -0.55), color = RUBY, wedge = true },
	}, around(3, 0.46, 0.85, math.pi / 3, function(p)
		-- Боковые ускорители между крыльями
		return vcyl("Booster", 0.9, 0.22, p, Color3.fromHex("F2F4F7"))
	end), around(3, 0.46, 1.3, math.pi / 3, function(p)
		return ball("BoosterTip", 0.22, p, RUBY)
	end)),

	MoonRock = {
		{ name = "Base", size = Vector3.new(0.3, 1.3, 1.3), offset = CFrame.new(0, 0.15, 0) * CFrame.Angles(0, 0, rad(90)), color = NAVY, shape = Enum.PartType.Cylinder },
		{ name = "Ring", size = Vector3.new(0.08, 1.36, 1.36), offset = CFrame.new(0, 0.3, 0) * CFrame.Angles(0, 0, rad(90)), color = GOLD, material = Metal, shape = Enum.PartType.Cylinder },
		vcyl("LedRing", 0.05, 1.16, Vector3.new(0, 0.34, 0), Color3.fromHex("7FE7FF"), Neon),
		{ name = "Rock", size = Vector3.new(0.8, 0.8, 0.8), offset = CFrame.new(0, 0.72, 0), color = Color3.fromHex("A7A9AC"), material = Enum.Material.Slate, shape = Enum.PartType.Ball },
		{ name = "Rock", size = Vector3.new(0.5, 0.5, 0.5), offset = CFrame.new(0.25, 0.86, 0.15), color = Color3.fromHex("8E9094"), material = Enum.Material.Slate, shape = Enum.PartType.Ball },
		ball("Rock", 0.3, Vector3.new(-0.28, 0.5, 0.18), Color3.fromHex("BDBFC2"), Enum.Material.Slate),
		box("FlagPole", Vector3.new(0.03, 0.5, 0.03), CFrame.new(0.3, 0.85, -0.22), Color3.fromHex("A9B0BC"), Metal),
		box("Flag", Vector3.new(0.2, 0.12, 0.02), CFrame.new(0.4, 1.04, -0.22), Color3.fromHex("2E6FD8")),
		{ name = "Dome", size = Vector3.new(1.15, 1.45, 1.15), offset = CFrame.new(0, 0.98, 0), color = Color3.fromHex("BFE3F2"), material = Enum.Material.Glass, transparency = 0.75, sphere = true },
		ball("DomeKnob", 0.16, Vector3.new(0, 1.74, 0), GOLD, Metal),
		{ name = "Label", size = Vector3.new(0.6, 0.14, 0.05), offset = CFrame.new(0, 0.16, -0.66), color = GOLD, material = Metal },
	},

	Lion = {
		box("Plinth", Vector3.new(1.5, 0.2, 2.9), CFrame.new(0, 0.1, -0.15), MARBLE_SHADE, Marble),
		box("PlinthTrim", Vector3.new(1.56, 0.06, 2.96), CFrame.new(0, 0.2, -0.15), GOLD, Metal),
		box("LegFL", Vector3.new(0.32, 0.62, 0.36), CFrame.new(-0.32, 0.51, -0.45), MARBLE, Marble),
		box("LegFR", Vector3.new(0.32, 0.62, 0.36), CFrame.new(0.32, 0.51, -0.45), MARBLE, Marble),
		box("LegBL", Vector3.new(0.32, 0.62, 0.36), CFrame.new(-0.32, 0.51, 0.6), MARBLE, Marble),
		box("LegBR", Vector3.new(0.32, 0.62, 0.36), CFrame.new(0.32, 0.51, 0.6), MARBLE, Marble),
		box("Paw", Vector3.new(0.36, 0.14, 0.46), CFrame.new(-0.32, 0.27, -0.52), MARBLE, Marble),
		box("Paw", Vector3.new(0.36, 0.14, 0.46), CFrame.new(0.32, 0.27, -0.52), MARBLE, Marble),
		box("Paw", Vector3.new(0.36, 0.14, 0.46), CFrame.new(-0.32, 0.27, 0.56), MARBLE, Marble),
		box("Paw", Vector3.new(0.36, 0.14, 0.46), CFrame.new(0.32, 0.27, 0.56), MARBLE, Marble),
		{ name = "Body", size = Vector3.new(1, 0.85, 1.6), offset = CFrame.new(0, 1.15, 0.1), color = MARBLE, material = Marble, sphere = true },
		{ name = "Chest", size = Vector3.new(1, 1, 0.9), offset = CFrame.new(0, 1.3, -0.5), color = MARBLE, material = Marble, sphere = true },
		{ name = "Mane", size = Vector3.new(1.45, 1.45, 0.95), offset = CFrame.new(0, 1.75, -0.85), color = MARBLE_SHADE, material = Marble, sphere = true },
		box("Face", Vector3.new(0.7, 0.7, 0.5), CFrame.new(0, 1.72, -1.15), MARBLE, Marble),
		box("Snout", Vector3.new(0.46, 0.32, 0.32), CFrame.new(0, 1.58, -1.44), MARBLE, Marble),
		box("Nose", Vector3.new(0.18, 0.1, 0.08), CFrame.new(0, 1.72, -1.6), Color3.fromHex("8C8478"), Marble),
		box("EyeL", Vector3.new(0.1, 0.06, 0.04), CFrame.new(-0.17, 1.88, -1.41), Color3.fromHex("8C8478"), Marble),
		box("EyeR", Vector3.new(0.1, 0.06, 0.04), CFrame.new(0.17, 1.88, -1.41), Color3.fromHex("8C8478"), Marble),
		ball("EarL", 0.24, Vector3.new(-0.4, 2.3, -1), MARBLE, Marble),
		ball("EarR", 0.24, Vector3.new(0.4, 2.3, -1), MARBLE, Marble),
		rod("Tail", Vector3.new(0, 1.25, 0.85), Vector3.new(0, 0.62, 1.2), 0.12, MARBLE, Marble),
		ball("TailTuft", 0.28, Vector3.new(0, 0.58, 1.22), MARBLE_SHADE, Marble),
	},
}

-- Мягкий свет дорогих экспонатов (Config.Exhibits.GlowMinPrice): на какой детали и какого цвета.
-- У модели друга такой детали может не быть — тогда свет на первой детали модели.
local GLOW: { [string]: { part: string, color: Color3 } } = {
	Scepter = { part = "Orb", color = AMETHYST },
	Diamond = { part = "Core", color = Color3.fromHex("8CF6FF") },
	TRexSkull = { part = "Cranium", color = Color3.fromHex("FFD9A0") },
	Meteorite = { part = "Rock", color = Color3.fromHex("FF8A3D") },
	AstronautHelmet = { part = "Lamp", color = Color3.fromHex("CFE8FF") },
	RocketModel = { part = "Exhaust", color = Color3.fromHex("FF9A4A") },
}

local PLAQUE_TEXT: { [string]: string } = {
	AncientClock = "1790",
	Bust = "CAESAR",
	RaptorClaw = "RAPTOR",
	DinoTooth = "T-REX",
	Meteorite = "METEOR",
	MoonRock = "APOLLO 11",
	Lion = "GUARDIAN",
}

local function applyLabels(model: PVInstance, kind: string)
	local text = PLAQUE_TEXT[kind]
	if not text then
		return
	end
	local plaque = model:FindFirstChild("Plaque", true)
	if not (plaque and plaque:IsA("BasePart")) then
		return
	end
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 160
	gui.LightInfluence = 0.6
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = text
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = SOCKET
	label.Parent = gui
	gui.Parent = plaque
end

local function addGlow(model: PVInstance, kind: string, price: number)
	if price < ExhibitConfig.GlowMinPrice then
		return
	end
	local glow = GLOW[kind]
	local holder = glow and model:FindFirstChild(glow.part)
	if not (holder and holder:IsA("BasePart")) then
		holder = if model:IsA("BasePart") then model else model:FindFirstChildWhichIsA("BasePart", true)
	end
	if not (holder and holder:IsA("BasePart")) then
		return
	end
	local settings = Config.Lighting.ExhibitGlow
	local light = Instance.new("PointLight")
	light.Name = "ExhibitGlow"
	light.Range = settings.Range
	light.Brightness = settings.Brightness
	light.Color = if glow then glow.color else settings.Color
	light.Parent = holder
end

local exhibits: { Exhibit } = {}
local mainExhibit: Exhibit? = nil
local slots: { Slot } = {}
local exhibitsFolder: Instance? = nil
local dayActive = false
local random = Random.new()

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function newExhibit(id: string, title: string, model: PVInstance, home: CFrame, appeal: number, isMain: boolean, hall: string): Exhibit
	local front = home.Position + home.LookVector * Config.Thief.StandOffset
	local exhibit: Exhibit = {
		id = id,
		title = title,
		model = model,
		home = home,
		stand = Vector3.new(front.X, 3, front.Z),
		look = home.Position,
		appeal = appeal,
		isMain = isMain,
		hall = hall,
		carrier = nil,
		stealer = nil,
		carryCopy = nil,
		safeUntil = nil,
		safeModel = nil,
		safeToken = nil,
	}
	return exhibit
end

-- Полоска кражи у клиентов показывается только для Моны Лизы.
local function setStealer(exhibit: Exhibit, thief: Model?)
	exhibit.stealer = thief
	if exhibit.isMain then
		local endsAt = if thief then now() + Config.Thief.StealSeconds else 0
		GameState.set(GameState.Attr.StealEndsAt, endsAt)
	end
end

---------------------------------------------------------------- сейф Хранителя (этап 9, S5)

local function clearSafe(exhibit: Exhibit, playOpenSound: boolean?)
	exhibit.safeToken = (exhibit.safeToken or 0) + 1
	exhibit.safeUntil = nil
	if exhibit.safeModel then
		exhibit.safeModel:Destroy()
		exhibit.safeModel = nil
	end
	if exhibit.model.Parent then
		exhibit.model:SetAttribute(GameState.ExhibitAttr.SafeUntil, 0)
		if playOpenSound then
			local root = exhibit.model:FindFirstChildWhichIsA("BasePart", true)
			Audio.playOnce(Config.Sounds.SafeOpen, root, Config.Sounds.SafeOpenVolume)
		end
	end
end

local function buildSafeBox(exhibit: Exhibit, endsAt: number): Model
	local boxCf, boxSize = exhibit.home, Vector3.new(2.5, 2.5, 2.5)
	if exhibit.model:IsA("Model") then
		boxCf, boxSize = exhibit.model:GetBoundingBox()
	elseif exhibit.model:IsA("BasePart") then
		boxCf, boxSize = exhibit.model.CFrame, exhibit.model.Size
	end
	local w = math.max(3.0, boxSize.X + 0.9)
	local h = math.max(3.2, boxSize.Y + 0.8)
	local d = math.max(3.0, boxSize.Z + 0.9)
	local center = Vector3.new(exhibit.home.Position.X, boxCf.Position.Y + (h - boxSize.Y) * 0.25, exhibit.home.Position.Z)
	local baseCf = CFrame.new(center) * exhibit.home.Rotation

	local safe = Instance.new("Model")
	safe.Name = "KeeperSafe_" .. exhibit.id
	local function addPart(name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, transparency: number?, shape: Enum.PartType?)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = baseCf * offset
		p.Color = color
		p.Material = material or Enum.Material.Metal
		p.Transparency = transparency or 0
		if shape then
			p.Shape = shape
		end
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Parent = safe
		return p
	end

	local steel = Color3.fromHex("364152")
	local brass = Color3.fromHex("D4A93A")
	local glass = Color3.fromHex("7DD3FC")
	-- 4 угловых стойки, верхняя и нижняя рамы, полупрозрачные стенки и замок спереди
	for _, sx in { -w / 2, w / 2 } do
		for _, sz in { -d / 2, d / 2 } do
			addPart("Pillar", Vector3.new(0.28, h, 0.28), CFrame.new(sx, 0, sz), steel)
		end
	end
	addPart("TopCap", Vector3.new(w + 0.3, 0.26, d + 0.3), CFrame.new(0, h / 2, 0), steel)
	addPart("TopTrim", Vector3.new(w + 0.36, 0.1, d + 0.36), CFrame.new(0, h / 2 - 0.14, 0), brass)
	addPart("BaseTrim", Vector3.new(w + 0.34, 0.16, d + 0.34), CFrame.new(0, -h / 2 + 0.08, 0), brass)
	addPart("WallF", Vector3.new(w - 0.2, h - 0.3, 0.08), CFrame.new(0, 0, -d / 2), glass, Enum.Material.Glass, 0.58)
	addPart("WallB", Vector3.new(w - 0.2, h - 0.3, 0.08), CFrame.new(0, 0, d / 2), glass, Enum.Material.Glass, 0.58)
	addPart("WallL", Vector3.new(0.08, h - 0.3, d - 0.2), CFrame.new(-w / 2, 0, 0), glass, Enum.Material.Glass, 0.58)
	addPart("WallR", Vector3.new(0.08, h - 0.3, d - 0.2), CFrame.new(w / 2, 0, 0), glass, Enum.Material.Glass, 0.58)
	local lockPlate = addPart("LockPlate", Vector3.new(0.85, 0.85, 0.14), CFrame.new(0, 0, -d / 2 - 0.06), steel)
	addPart("LockWheel", Vector3.new(0.14, 0.58, 0.58), CFrame.new(0, 0, -d / 2 - 0.16) * CFrame.Angles(0, math.pi / 2, 0), brass, Enum.Material.Metal, 0, Enum.PartType.Cylinder)

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "SafeTag"
	billboard.Size = UDim2.fromScale(3.6, 1.1)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, h / 2 + 1.1, 0)
	billboard.MaxDistance = 80
	billboard.LightInfluence = 0
	local textLabel = Instance.new("TextLabel")
	textLabel.BackgroundTransparency = 1
	textLabel.Size = UDim2.fromScale(1, 1)
	textLabel.TextScaled = true
	textLabel.Font = Enum.Font.FredokaOne
	textLabel.TextColor3 = brass
	textLabel.TextStrokeTransparency = 0
	textLabel.Text = ("SAFE %ds"):format(math.max(1, math.ceil(endsAt - now())))
	textLabel.Parent = billboard
	billboard.Parent = lockPlate

	safe.Parent = exhibitsFolder or Workspace
	task.spawn(function()
		while safe.Parent and (exhibit.safeUntil or 0) > now() do
			local left = math.max(1, math.ceil((exhibit.safeUntil :: number) - now()))
			textLabel.Text = ("SAFE %ds"):format(left)
			task.wait(0.5)
		end
	end)
	return safe
end

function ExhibitService.isSafed(exhibit: Exhibit): boolean
	return exhibit.safeUntil ~= nil and (exhibit.safeUntil :: number) > now()
end

function ExhibitService.canSafe(exhibit: Exhibit): (boolean, string?)
	if table.find(exhibits, exhibit) == nil then
		return false, nil
	end
	if exhibit.isMain then
		return false, "Can't hide Mona Lisa"
	end
	if not GameState.isHallOpen(exhibit.hall) or exhibit.carrier ~= nil then
		return false, nil
	end
	if ExhibitService.isSafed(exhibit) then
		return false, "Already in a safe"
	end
	return true, nil
end

function ExhibitService.findNear(position: Vector3, maxDistance: number): (Exhibit?, string?)
	local best: Exhibit? = nil
	local bestDist = maxDistance
	local reason: string? = nil
	for _, exhibit in exhibits do
		local dist = math.min((position - exhibit.home.Position).Magnitude, (position - exhibit.stand).Magnitude)
		if dist <= maxDistance then
			local ok, why = ExhibitService.canSafe(exhibit)
			if ok and dist <= bestDist then
				best = exhibit
				bestDist = dist
			elseif not ok and why and not best then
				reason = why
			end
		end
	end
	return best, if best then nil else reason
end

function ExhibitService.putInSafe(exhibit: Exhibit, duration: number): boolean
	if not ExhibitService.canSafe(exhibit) or duration <= 0 then
		return false
	end
	if exhibit.stealer then
		setStealer(exhibit, nil)
	end
	clearSafe(exhibit, false)
	local endsAt = now() + duration
	local token = (exhibit.safeToken or 0) + 1
	exhibit.safeToken = token
	exhibit.safeUntil = endsAt
	exhibit.model:SetAttribute(GameState.ExhibitAttr.SafeUntil, endsAt)
	local model = buildSafeBox(exhibit, endsAt)
	exhibit.safeModel = model
	local root = exhibit.model:FindFirstChildWhichIsA("BasePart", true)
	Audio.playOnce(Config.Sounds.SafeLock, root, Config.Sounds.SafeLockVolume)
	task.delay(duration, function()
		if exhibit.safeToken == token then
			clearSafe(exhibit, true)
		end
	end)
	return true
end

function ExhibitService.clearSafes()
	for _, exhibit in exhibits do
		clearSafe(exhibit, false)
	end
end

---------------------------------------------------------------- для воров

-- Экспонат на месте, не в сейфе, и его никто не снимает (или снимает этот же вор).
function ExhibitService.isFree(exhibit: Exhibit, thief: Model?): boolean
	return exhibit.carrier == nil and not ExhibitService.isSafed(exhibit)
		and (exhibit.stealer == nil or exhibit.stealer == thief or not (exhibit.stealer :: Model).Parent)
		and table.find(exhibits, exhibit) ~= nil
end

-- Сколько по полу от точки до ближайшего охранника (охраны нет — бесконечно далеко).
local function guardDistance(position: Vector3, guards: { Vector3 }): number
	local best = math.huge
	for _, guard in guards do
		local offset = guard - position
		best = math.min(best, Vector3.new(offset.X, 0, offset.Z).Magnitude)
	end
	return best
end

-- Цель вора (блок 3: воры следят за охраной). guards — где стоят охранники.
--  mode = "Main"      — только Мона Лиза (если её уже снимают или несут — экспонат подальше от охраны);
--  mode = "Cheap"     — дешёвый экспонат подальше от Моны Лизы (приманка уводит туда охрану);
--  mode = "Expensive" — самый дорогой экспонат, НЕ Мона Лиза (босс Mastermind, этап 9 S11);
--  mode = nil         — чаще Мона Лиза, если рядом с ней нет охраны, иначе экспонат, рядом с которым охраны нет.
-- avoid — экспонаты, которые уже выбрали другие воры (шахтёры вылезают у разных экспонатов).
function ExhibitService.pickTarget(thief: Model?, mode: string?, guards: { Vector3 }?, avoid: { Exhibit }?): Exhibit?
	local guardList = guards or {}
	local others: { Exhibit } = {}
	local main: Exhibit? = nil
	for _, exhibit in exhibits do
		if ExhibitService.isFree(exhibit, thief) and GameState.isHallOpen(exhibit.hall) and not (avoid and table.find(avoid, exhibit)) then
			if exhibit.isMain then
				main = exhibit
			else
				table.insert(others, exhibit)
			end
		end
	end
	local radius = Config.Smart.GuardedTargetRadius
	local function farthestFromGuards(list: { Exhibit }): Exhibit?
		local best, bestDistance = nil, -1
		for _, exhibit in list do
			local distance = guardDistance(exhibit.stand, guardList) + random:NextNumber() -- случайно при равенстве
			if distance > bestDistance then
				best, bestDistance = exhibit, distance
			end
		end
		return best
	end

	if mode == "Main" then
		return main or farthestFromGuards(others)
	end
	if mode == "Cheap" then
		local home = if mainExhibit then mainExhibit.home.Position else Vector3.zero
		local best, bestDistance = nil, -1
		for _, exhibit in others do
			local distance = (exhibit.home.Position - home).Magnitude
			if distance > bestDistance then
				best, bestDistance = exhibit, distance
			end
		end
		return best
	end
	if mode == "Expensive" then
		local best, bestPrice, bestDistance = nil, -1, -1
		for _, exhibit in others do
			local info = (ExhibitConfig.Kinds :: any)[exhibit.id]
			local price = if info and typeof(info.Price) == "number" then info.Price else 0
			local distance = guardDistance(exhibit.stand, guardList)
			if price > bestPrice or (price == bestPrice and distance > bestDistance) then
				best, bestPrice, bestDistance = exhibit, price, distance
			end
		end
		return best
	end

	local mainSafe = main ~= nil and guardDistance(main.stand, guardList) >= radius
	if main and mainSafe and (#others == 0 or random:NextNumber() < ExhibitConfig.MonaLisaChance) then
		return main
	end
	local safe: { Exhibit } = {}
	for _, exhibit in others do
		if guardDistance(exhibit.stand, guardList) >= radius then
			table.insert(safe, exhibit)
		end
	end
	if #safe > 0 then
		return safe[random:NextInteger(1, #safe)]
	end
	if main and mainSafe then
		return main
	end
	-- Всё под охраной: берут то, что дальше всего от охранников
	local all = table.clone(others)
	if main then
		table.insert(all, main)
	end
	return farthestFromGuards(all)
end

-- Мона Лиза (её экспонат).
function ExhibitService.main(): Exhibit?
	return mainExhibit
end

function ExhibitService.getCarried(thief: Model): Exhibit?
	for _, exhibit in exhibits do
		if exhibit.carrier == thief then
			return exhibit
		end
	end
	return nil
end

-- Вор, который снимает или несёт Мону Лизу (остальные воры его загораживают).
function ExhibitService.mainBusyBy(): Model?
	local main = mainExhibit
	if not main then
		return nil
	end
	return main.carrier or main.stealer
end

function ExhibitService.tryStartSteal(exhibit: Exhibit, thief: Model): boolean
	if not ExhibitService.isFree(exhibit, thief) then
		return false
	end
	if exhibit.stealer ~= thief then
		setStealer(exhibit, thief)
		ExhibitService.StealStarted:Fire(exhibit)
	end
	return true
end

function ExhibitService.cancelSteal(thief: Model)
	for _, exhibit in exhibits do
		if exhibit.stealer == thief then
			setStealer(exhibit, nil)
		end
	end
end

local function destroyCopy(exhibit: Exhibit)
	local copy = exhibit.carryCopy
	if copy then
		copy:Destroy()
		exhibit.carryCopy = nil
	end
end

-- Вор снял экспонат: над его головой появляется копия, настоящий прячется под картой.
function ExhibitService.take(exhibit: Exhibit, thief: Model): boolean
	local head = thief:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) or exhibit.carrier then
		return false
	end
	setStealer(exhibit, nil)
	exhibit.carrier = thief
	destroyCopy(exhibit)
	local copy = exhibit.model:Clone()
	for _, descendant in copy:GetDescendants() do
		-- Кнопки покупки и таблички с ценой у копии не нужны
		if descendant:IsA("ProximityPrompt") or descendant:IsA("BillboardGui") then
			descendant:Destroy()
		end
	end
	copy.Name = exhibit.model.Name .. "_Carried"
	local size = if copy:IsA("Model")
		then copy:GetExtentsSize()
		elseif copy:IsA("BasePart") then copy.Size
		else Vector3.new(3, 3, 3)
	local isSmall = not exhibit.isMain and math.max(size.X, size.Y, size.Z) <= Config.Painting.SmallMaxSize
	local torso = if isSmall then thief:FindFirstChild("UpperTorso") else nil
	if isSmall and torso and torso:IsA("BasePart") then
		local smallOffset = Config.Painting.SmallCarryOffset
		ModelLibrary.weldTo(copy, torso, torso.CFrame * CFrame.new(smallOffset.X, smallOffset.Y - size.Y * 0.35, smallOffset.Z))
		thief:SetAttribute(GameState.ThiefAttr.CarrySmall, true)
	else
		local offset = Config.Painting.CarryOffset
		ModelLibrary.weldTo(copy, head, head.CFrame * CFrame.new(offset.X, offset.Y, offset.Z))
		thief:SetAttribute(GameState.ThiefAttr.CarrySmall, false)
	end
	copy.Parent = thief -- пропадёт вместе с вором
	exhibit.carryCopy = copy
	exhibit.model:PivotTo(exhibit.home - Vector3.new(0, ExhibitConfig.HideDepth, 0))
	if exhibit.isMain then
		GameState.set(GameState.Attr.PaintingStolen, true)
	end
	return true
end

-- Экспонат возвращается на место (вора поймали, или ночь кончилась).
function ExhibitService.returnHome(exhibit: Exhibit)
	clearSafe(exhibit, false)
	setStealer(exhibit, nil)
	if exhibit.carrier then
		exhibit.carrier:SetAttribute(GameState.ThiefAttr.CarrySmall, nil)
	end
	exhibit.carrier = nil
	destroyCopy(exhibit)
	exhibit.model:PivotTo(exhibit.home)
	if exhibit.isMain then
		GameState.set(GameState.Attr.PaintingStolen, false)
	end
end

function ExhibitService.returnAll()
	for _, exhibit in exhibits do
		ExhibitService.returnHome(exhibit)
	end
end

local refreshSlot: (Slot) -> ()

-- Вор унёс дешёвый экспонат: его больше нет, постамент снова пустой (можно купить заново).
function ExhibitService.lose(exhibit: Exhibit)
	clearSafe(exhibit, false)
	local index = table.find(exhibits, exhibit)
	if index then
		table.remove(exhibits, index)
	end
	destroyCopy(exhibit)
	exhibit.model:Destroy()
	ExhibitService.Lost:Fire(exhibit)
	for _, slot in slots do
		if slot.exhibit == exhibit then
			slot.exhibit = nil
			slot.paid = 0
			refreshSlot(slot)
		end
	end
end

-- Все экспонаты, что сейчас есть в музее (Мона Лиза и купленные).
function ExhibitService.list(): { Exhibit }
	return table.clone(exhibits)
end

---------------------------------------------------------------- для туристов

function ExhibitService.attractions(): { { stand: Vector3, look: Vector3 } }
	local list = {}
	for _, exhibit in exhibits do
		if exhibit.carrier == nil and GameState.isHallOpen(exhibit.hall) then
			-- Туристы встают чуть дальше, чем вор
			local direction = exhibit.stand - Vector3.new(exhibit.look.X, exhibit.stand.Y, exhibit.look.Z)
			local away = if direction.Magnitude > 0.1 then direction.Unit else Vector3.new(0, 0, 1)
			table.insert(list, { stand = exhibit.stand + away * 3, look = exhibit.look })
		end
	end
	return list
end

-- Привлекательность купленных экспонатов (Мона Лиза — в базе числа туристов).
function ExhibitService.totalAppeal(): number
	local total = 0
	for _, exhibit in exhibits do
		if not exhibit.isMain and GameState.isHallOpen(exhibit.hall) then
			total += exhibit.appeal
		end
	end
	return total
end

---------------------------------------------------------------- покупка на постаментах

-- Верх постамента, экспонат смотрит туда же, куда постамент (вор встаёт перед ним).
local function slotTop(slot: Slot): CFrame
	local pivot = slot.pedestal:GetPivot()
	return pivot.Rotation + pivot.Position + Vector3.new(0, ExhibitConfig.PedestalHeight, 0)
end

refreshSlot = function(slot: Slot)
	local open = GameState.isHallOpen(slot.hall)
	local empty = slot.exhibit == nil
	if slot.prompt then
		slot.prompt.Enabled = dayActive and open and empty
		slot.prompt.ObjectText = Purchase.progressText(slot.title, slot.paid, slot.price)
		Purchase.setProgress(slot.prompt, slot.paid, slot.price)
	end
	if slot.label then
		slot.label.Text = if slot.paid > 0
			then ("%s\n$%d / $%d"):format(slot.title, slot.paid, slot.price)
			else ("%s\n$%d"):format(slot.title, slot.price)
	end
	if slot.billboard then
		slot.billboard.Enabled = dayActive and open and empty
	end
end

local function modelName(kind: string): string
	return "exhibit_" .. string.lower(kind) .. "_01"
end

local function placeExhibit(slot: Slot)
	local folder = exhibitsFolder or Workspace
	local stub = STUBS[slot.kind] or STUBS.GoldVase
	local model = ModelLibrary.place(modelName(slot.kind), slotTop(slot), stub, folder)
	applyLabels(model, slot.kind)
	addGlow(model, slot.kind, slot.price)
	local exhibit = newExhibit(slot.kind, slot.title, model, slotTop(slot), slot.appeal, false, slot.hall)
	slot.exhibit = exhibit
	table.insert(exhibits, exhibit)
	refreshSlot(slot)
	ExhibitService.Added:Fire(exhibit)
end

-- Удержание F у постамента (или покупка из окна магазина — fromShop, без проверки расстояния): остаток цены,
-- если хватает денег, иначе всё, что есть (Purchase.take). Возвращает, сколько взяли.
local function contribute(slot: Slot, player: Player, base: BasePart, fromShop: boolean?): number
	if not dayActive or slot.exhibit or not GameState.isHallOpen(slot.hall) then
		return 0
	end
	local amount = Purchase.take(player, base, slot.paid, slot.price, fromShop)
	if amount <= 0 then
		return 0
	end
	slot.paid += amount
	if slot.paid >= slot.price then
		ProgressService.teamBought(Purchase.backers(base), "Exhibit", slot.kind) -- карточка коллекции (этап 6, блок H2)
		placeExhibit(slot)
	else
		refreshSlot(slot)
	end
	return amount
end

local function slotBase(slot: Slot): BasePart?
	return slot.pedestal.PrimaryPart or slot.pedestal:FindFirstChildWhichIsA("BasePart", true)
end

local function setupSlot(slot: Slot)
	local base = slotBase(slot)
	if not base then
		return
	end
	local prompt = Purchase.newPrompt(base, "BuyPrompt", slot.price)
	prompt.Triggered:Connect(function(player)
		contribute(slot, player, base)
	end)
	slot.prompt = prompt

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "PriceTag"
	billboard.Size = UDim2.fromScale(4, 1.4)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, ExhibitConfig.PedestalHeight + 1.6, 0)
	billboard.MaxDistance = 40
	billboard.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = GOLD
	label.TextStrokeTransparency = 0
	label.Parent = billboard
	billboard.Parent = base
	slot.billboard = billboard
	slot.label = label
	refreshSlot(slot)
end

---------------------------------------------------------------- окно магазина (этап 4, блок 1b)

-- 3D-картинка экспоната для окна магазина (модель друга или заглушка). Мона Лиза — копия картины.
function ExhibitService.preview(kind: string): PVInstance
	local main = mainExhibit
	if kind == ExhibitService.MainId and main then
		local copy = main.model:Clone()
		copy:PivotTo(CFrame.identity)
		return copy
	end
	local built = ModelLibrary.build(modelName(kind), STUBS[kind] or STUBS.GoldVase)
	applyLabels(built, kind)
	return built
end

-- Все экспонаты музея для окна магазина: Мона Лиза, потом постаменты по порядку.
function ExhibitService.catalog(): { { id: string, title: string, hall: string } }
	local list = { { id = ExhibitService.MainId, title = "Mona Lisa", hall = GameState.Hall.Main } }
	for _, slot in slots do
		table.insert(list, { id = slot.kind, title = slot.title, hall = slot.hall })
	end
	return list
end

-- 3D-картинка зала для окна магазина: постамент зала с самым дорогим его экспонатом.
function ExhibitService.hallPreview(hall: string): PVInstance?
	local best: Slot? = nil
	for _, slot in slots do
		if slot.hall == hall and (best == nil or slot.price > best.price) then
			best = slot
		end
	end
	if not best then
		return nil
	end
	local container = Instance.new("Model")
	container.Name = "HallPreview"
	local pedestal = best.pedestal:Clone()
	pedestal:PivotTo(CFrame.identity)
	pedestal.Parent = container
	local exhibit = ExhibitService.preview(best.kind)
	exhibit:PivotTo(CFrame.new(0, ExhibitConfig.PedestalHeight, 0))
	exhibit.Parent = container
	return container
end

local function hallTitle(hall: string): string
	local settings = (Config.Halls :: any)[hall]
	return if typeof(settings) == "table" then tostring(settings.Title) else "CENTER HALL"
end

local function registerInShop(slot: Slot, order: number)
	ShopService.register({
		category = "Exhibits",
		id = slot.kind,
		title = slot.title,
		info = ("+%d tourist%s a day • %s"):format(slot.appeal, if slot.appeal == 1 then "" else "s", hallTitle(slot.hall)),
		order = order,
		price = slot.price,
		hall = slot.hall,
		preview = ExhibitService.preview(slot.kind),
		state = function(): ShopService.State
			return { paid = slot.paid, owned = slot.exhibit ~= nil }
		end,
		buy = function(player: Player): (string, string)
			local base = slotBase(slot)
			if slot.exhibit then
				return ShopService.fail(slot.title .. " is already in the museum")
			elseif not GameState.isHallOpen(slot.hall) then
				return ShopService.fail(("Open the %s first — Halls tab"):format(hallTitle(slot.hall)))
			elseif not base then
				return ShopService.fail("This pedestal is missing")
			end
			local amount = contribute(slot, player, base, true)
			return ShopService.sharedResult(slot.title, amount, slot.paid, slot.price)
		end,
	})
end

-- Днём можно покупать экспонаты.
function ExhibitService.setDayActive(active: boolean)
	dayActive = active
	for _, slot in slots do
		refreshSlot(slot)
	end
end

-- Новый забег: купленные экспонаты убираем, деньги в постаментах обнуляются.
-- Сохранение забега (этап 11, U4): какие экспонаты стоят на постаментах (украденные — нет: их покупают заново).
function ExhibitService.snapshot(): { string }
	local list = {}
	for _, slot in slots do
		if slot.exhibit then
			table.insert(list, slot.kind)
		end
	end
	return list
end

-- CONTINUE: поставить сохранённые экспонаты без денег (залы уже открыты).
function ExhibitService.restore(kinds: { string })
	for _, slot in slots do
		if not slot.exhibit and table.find(kinds, slot.kind) then
			slot.paid = slot.price
			placeExhibit(slot)
		end
	end
end

function ExhibitService.reset()
	ExhibitService.clearSafes()
	for _, slot in slots do
		local exhibit = slot.exhibit
		if exhibit then
			local index = table.find(exhibits, exhibit)
			if index then
				table.remove(exhibits, index)
			end
			destroyCopy(exhibit)
			exhibit.model:Destroy()
			slot.exhibit = nil
		end
		slot.paid = 0
		refreshSlot(slot)
	end
	if mainExhibit then
		ExhibitService.returnHome(mainExhibit)
	end
end

function ExhibitService.init(map: Instance)
	exhibitsFolder = map:FindFirstChild(MapSchema.Exhibits)
	local spot = map:FindFirstChild(MapSchema.PaintingSpot, true)
	local painting = exhibitsFolder and exhibitsFolder:FindFirstChild(MapSchema.Models.MonaLisa)
	if painting and painting:IsA("PVInstance") then
		local home = if spot and spot:IsA("BasePart") then spot.CFrame else painting:GetPivot()
		mainExhibit = newExhibit(ExhibitService.MainId, "Mona Lisa", painting, home, 0, true, GameState.Hall.Main)
		table.insert(exhibits, mainExhibit :: Exhibit)
	else
		warn("[ExhibitService] На карте нет Моны Лизы")
	end
	GameState.set(GameState.Attr.PaintingStolen, false)
	GameState.set(GameState.Attr.StealEndsAt, 0)

	-- Зал открыли посреди дня — его постаменты сразу можно покупать, не дожидаясь следующего дня
	GameState.folder().AttributeChanged:Connect(function(attr)
		if string.sub(attr, 1, #"HallOpen_") == "HallOpen_" then
			for _, slot in slots do
				refreshSlot(slot)
			end
		end
	end)

	local pedestals = map:FindFirstChild(MapSchema.Pedestals)
	if pedestals then
		for _, pedestal in pedestals:GetChildren() do
			local slotIndex = pedestal:GetAttribute("Slot")
			local hall = pedestal:GetAttribute("Hall")
			local kind = typeof(slotIndex) == "number" and ExhibitConfig.Slots[slotIndex] or nil
			local info = kind and (ExhibitConfig.Kinds :: any)[kind]
			if pedestal:IsA("Model") and typeof(hall) == "string" and kind and info then
				local slot: Slot = {
					pedestal = pedestal,
					hall = hall,
					kind = kind,
					title = info.Title,
					price = info.Price,
					appeal = info.Appeal,
					paid = 0,
					exhibit = nil,
					prompt = nil,
					label = nil,
					billboard = nil,
				}
				table.insert(slots, slot)
				setupSlot(slot)
			end
		end
	end
	table.sort(slots, function(a, b)
		return (tonumber(a.pedestal:GetAttribute("Slot")) or 0) < (tonumber(b.pedestal:GetAttribute("Slot")) or 0)
	end)
	for order, slot in slots do
		registerInShop(slot, order)
	end
end

return ExhibitService
