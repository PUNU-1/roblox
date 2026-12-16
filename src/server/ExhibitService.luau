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

local Art = require(Shared:WaitForChild("GalleryArt"))
local Server = script.Parent
local Audio = require(Server:WaitForChild("Audio"))
local ModelLibrary = require(Server:WaitForChild("ModelLibrary"))
local Purchase = require(Server:WaitForChild("Purchase"))
local ShopService = require(Server:WaitForChild("ShopService"))
local ProgressService = require(Server:WaitForChild("ProgressService"))

local Rules = require(Shared:WaitForChild("MuseumRules"))
local Players = game:GetService("Players")
local Remotes = require(Shared:WaitForChild("Remotes"))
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
local _MARBLE = Color3.fromHex("FBF8F1")
local WOOD = Color3.fromHex("582D18")
local BONE = Color3.fromHex("F5EBD4")
local BONE_DARK = Color3.fromHex("D9C59A")
local SOCKET = Color3.fromHex("36281C")
local NAVY = Color3.fromHex("243B6B")
local RUBY = Color3.fromHex("FF2E55")
local SAPPHIRE = Color3.fromHex("2E8BFF")
local EMERALD = Color3.fromHex("2EE88A")
local AMETHYST = Color3.fromHex("B55CFF")
local VELVET = Color3.fromHex("5E1629")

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
local GLASS = Color3.fromHex("DFF6FF")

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

-- Заглушки экспонатов из деталей (друг может заменить моделью с тем же именем: exhibit_<вид>_01).
-- R1: детализация всех 18 экспонатов (20–60 деталей, скругления, фаски, SurfaceGui таблички, читаемость в ч/б).
local STUBS: { [string]: { ModelLibrary.StubPart } } = {
	GoldVase = Art.vase(true),
	AncientClock = join({
		{ name = "Base", size = Vector3.new(1.74, 0.22, 1.26), offset = CFrame.new(0, 0.2, 0), color = Color3.fromHex("3E1E0F"), material = Enum.Material.Wood },
		box("BaseTrim", Vector3.new(1.68, 0.08, 1.2), CFrame.new(0, 0.34, 0), GOLD, Metal),
		ball("FootFL", 0.22, Vector3.new(-0.74, 0.09, -0.52), GOLD_BRIGHT, Metal),
		ball("FootFR", 0.22, Vector3.new(0.74, 0.09, -0.52), GOLD_BRIGHT, Metal),
		ball("FootBL", 0.22, Vector3.new(-0.74, 0.09, 0.52), GOLD_BRIGHT, Metal),
		ball("FootBR", 0.22, Vector3.new(0.74, 0.09, 0.52), GOLD_BRIGHT, Metal),
		box("Plaque", Vector3.new(0.76, 0.18, 0.04), CFrame.new(0, 0.2, -0.65), GOLD_BRIGHT, Metal),
		{ name = "Body", size = Vector3.new(1.46, 2.12, 1.02), offset = CFrame.new(0, 1.42, 0), color = WOOD, material = Enum.Material.Wood },
		box("BodyPanelL", Vector3.new(0.05, 1.5, 0.66), CFrame.new(-0.74, 1.4, 0), Color3.fromHex("422010"), Enum.Material.Wood),
		box("BodyPanelR", Vector3.new(0.05, 1.5, 0.66), CFrame.new(0.74, 1.4, 0), Color3.fromHex("422010"), Enum.Material.Wood),
		vcyl("ColumnL", 1.92, 0.16, Vector3.new(-0.65, 1.4, -0.52), GOLD, Metal),
		vcyl("ColumnR", 1.92, 0.16, Vector3.new(0.65, 1.4, -0.52), GOLD, Metal),
		vcyl("CapL", 0.1, 0.24, Vector3.new(-0.65, 2.36, -0.52), GOLD_BRIGHT, Metal),
		vcyl("CapR", 0.1, 0.24, Vector3.new(0.65, 2.36, -0.52), GOLD_BRIGHT, Metal),
		vcyl("PlinthL", 0.12, 0.24, Vector3.new(-0.65, 0.44, -0.52), GOLD_BRIGHT, Metal),
		vcyl("PlinthR", 0.12, 0.24, Vector3.new(0.65, 0.44, -0.52), GOLD_BRIGHT, Metal),
		-- Crisp high-contrast ivory clock dial with dark chapter rim & angled hands
		disc("FaceRim", 0.08, 1.24, Vector3.new(0, 1.84, -0.52), GOLD_BRIGHT, Metal),
		disc("FaceRing", 0.1, 1.12, Vector3.new(0, 1.84, -0.54), Color3.fromHex("231B16"), Metal),
		disc("Face", 0.12, 1.04, Vector3.new(0, 1.84, -0.56), Color3.fromHex("FFFDF7"), Enum.Material.SmoothPlastic),
		{ name = "HandH", size = Vector3.new(0.075, 0.34, 0.04), offset = CFrame.new(-0.12, 1.93, -0.635) * CFrame.Angles(0, 0, rad(52)), color = Color3.fromHex("1A1B22"), material = Metal },
		{ name = "HandM", size = Vector3.new(0.055, 0.44, 0.04), offset = CFrame.new(0.14, 1.97, -0.64) * CFrame.Angles(0, 0, rad(-42)), color = Color3.fromHex("1A1B22"), material = Metal },
		{ name = "HandS", size = Vector3.new(0.025, 0.36, 0.025), offset = CFrame.new(0, 1.72, -0.648) * CFrame.Angles(0, 0, rad(145)), color = RUBY, material = Metal },
		disc("Pin", 0.06, 0.11, Vector3.new(0, 1.84, -0.65), GOLD_BRIGHT, Metal),
		-- Dark recessed pendulum showcase below dial
		box("WindowBack", Vector3.new(0.84, 0.72, 0.04), CFrame.new(0, 0.82, -0.52), Color3.fromHex("161318"), Enum.Material.SmoothPlastic),
		box("PendulumRod", Vector3.new(0.05, 0.42, 0.04), CFrame.new(0, 0.96, -0.55), GOLD, Metal),
		disc("Pendulum", 0.08, 0.34, Vector3.new(0, 0.7, -0.56), GOLD_BRIGHT, Metal),
		with(box("PendulumGlass", Vector3.new(0.82, 0.68, 0.025), CFrame.new(0, 0.82, -0.61), GLASS, Enum.Material.Glass), { transparency = 0.64, collide = false }),
		box("WindowTop", Vector3.new(0.92, 0.06, 0.07), CFrame.new(0, 1.18, -0.6), GOLD, Metal),
		box("WindowBottom", Vector3.new(0.92, 0.06, 0.07), CFrame.new(0, 0.46, -0.6), GOLD, Metal),
		box("WindowSide", Vector3.new(0.06, 0.76, 0.07), CFrame.new(-0.46, 0.82, -0.6), GOLD, Metal),
		box("WindowSide", Vector3.new(0.06, 0.76, 0.07), CFrame.new(0.46, 0.82, -0.6), GOLD, Metal),
		-- Broken-arch pediment cornice & brass urn finials
		{ name = "Crown", size = Vector3.new(1.74, 0.2, 1.24), offset = CFrame.new(0, 2.55, 0), color = GOLD, material = Metal },
		wedge("PedimentL", Vector3.new(1.18, 0.36, 0.76), CFrame.new(-0.48, 2.82, 0) * CFrame.Angles(0, rad(90), 0), WOOD, Enum.Material.Wood),
		wedge("PedimentR", Vector3.new(1.18, 0.36, 0.76), CFrame.new(0.48, 2.82, 0) * CFrame.Angles(0, rad(-90), 0), WOOD, Enum.Material.Wood),
		vcyl("FinialBase", 0.14, 0.34, Vector3.new(0, 2.74, 0), GOLD, Metal),
		ball("Finial", 0.3, Vector3.new(0, 2.94, 0), GOLD_BRIGHT, Metal),
		ball("FinialTip", 0.12, Vector3.new(0, 3.12, 0), GOLD_BRIGHT, Metal),
		ball("UrnL", 0.2, Vector3.new(-0.7, 2.74, -0.46), GOLD_BRIGHT, Metal),
		ball("UrnR", 0.2, Vector3.new(0.7, 2.74, -0.46), GOLD_BRIGHT, Metal),
	}, clockTicks(Vector3.new(0, 1.84, -0.625), 0.44)),

	-- Ювелирный зал: колье на бархатном бюсте-подставке, круглая филигранная корона, скипетр и гранёный бриллиант
	Necklace = join({
		vcyl("StandBase", 0.14, 1.44, Vector3.new(0, 0.07, 0), Color3.fromHex("2B1710"), Enum.Material.Wood),
		vcyl("StandRim", 0.07, 1.52, Vector3.new(0, 0.15, 0), GOLD, Metal),
		vcyl("Post", 0.36, 0.2, Vector3.new(0, 0.36, 0.08), GOLD, Metal),
		vcyl("PostCollar", 0.08, 0.34, Vector3.new(0, 0.52, 0.08), GOLD_BRIGHT, Metal),
		-- Sculpted angled velvet jewelry bust (broad tapered shoulders + slender tall neck)
		box("BustLower", Vector3.new(0.84, 0.56, 0.44), CFrame.new(0, 0.84, 0.06) * CFrame.Angles(rad(-16), 0, 0), VELVET, Enum.Material.Fabric),
		box("BustUpper", Vector3.new(1.36, 0.46, 0.42), CFrame.new(0, 1.18, -0.02) * CFrame.Angles(rad(-16), 0, 0), VELVET, Enum.Material.Fabric),
		wedge("BustShoulderL", Vector3.new(0.42, 0.56, 0.3), CFrame.new(-0.56, 0.92, 0.04) * CFrame.Angles(rad(-16), rad(-90), 0), VELVET, Enum.Material.Fabric),
		wedge("BustShoulderR", Vector3.new(0.42, 0.56, 0.3), CFrame.new(0.56, 0.92, 0.04) * CFrame.Angles(rad(-16), rad(90), 0), VELVET, Enum.Material.Fabric),
		{ name = "BustNeck", size = Vector3.new(0.72, 0.34, 0.34), offset = CFrame.new(0, 1.66, 0.1) * CFrame.Angles(rad(-12), 0, 0) * CFrame.Angles(0, 0, rad(90)), color = VELVET, material = Enum.Material.Fabric, shape = Enum.PartType.Cylinder },
		{ name = "BustCap", size = Vector3.new(0.08, 0.36, 0.36), offset = CFrame.new(0, 2.02, 0.18) * CFrame.Angles(rad(-12), 0, 0) * CFrame.Angles(0, 0, rad(90)), color = GOLD_BRIGHT, material = Metal, shape = Enum.PartType.Cylinder },
		-- Layered gold necklace drape & faceted ruby medallion resting on front velvet (-Z)
		rod("ChainL1", Vector3.new(-0.34, 1.38, -0.08), Vector3.new(-0.22, 1.12, -0.22), 0.06, GOLD_BRIGHT, Metal),
		rod("ChainL2", Vector3.new(-0.22, 1.12, -0.22), Vector3.new(0, 0.94, -0.27), 0.06, GOLD_BRIGHT, Metal),
		rod("ChainR1", Vector3.new(0.34, 1.38, -0.08), Vector3.new(0.22, 1.12, -0.22), 0.06, GOLD_BRIGHT, Metal),
		rod("ChainR2", Vector3.new(0.22, 1.12, -0.22), Vector3.new(0, 0.94, -0.27), 0.06, GOLD_BRIGHT, Metal),
		disc("PendantFrame", 0.08, 0.38, Vector3.new(0, 0.94, -0.29), GOLD_BRIGHT, Metal),
		{ name = "Ruby", size = Vector3.new(0.24, 0.3, 0.14), offset = CFrame.new(0, 0.94, -0.32) * CFrame.Angles(0, 0, rad(45)), color = RUBY, material = Neon },
		rod("DropLink", Vector3.new(0, 0.78, -0.3), Vector3.new(0, 0.68, -0.27), 0.045, GOLD_BRIGHT, Metal),
		{ name = "Drop", size = Vector3.new(0.14, 0.22, 0.12), offset = CFrame.new(0, 0.62, -0.26) * CFrame.Angles(0, 0, rad(45)), color = RUBY, material = Neon },
		ball("SapphireL", 0.14, Vector3.new(-0.22, 1.12, -0.24), SAPPHIRE, Neon),
		ball("SapphireR", 0.14, Vector3.new(0.22, 1.12, -0.24), EMERALD, Neon),
		ball("PearlL", 0.11, Vector3.new(-0.34, 1.38, -0.1), Color3.fromHex("FFF7EC")),
		ball("PearlR", 0.11, Vector3.new(0.34, 1.38, -0.1), Color3.fromHex("FFF7EC")),
	}, around(10, 0.22, 1.48, 0, function(p)
		return ball("NeckChain", 0.08, Vector3.new(p.X, 1.48 + math.max(0, -p.Z) * 0.2, p.Z + 0.08), GOLD_BRIGHT, Metal)
	end)),

	Crown = join({
		vcyl("Cushion", 0.18, 1.9, Vector3.new(0, 0.09, 0), VELVET, Enum.Material.Fabric),
		vcyl("CushionRim", 0.06, 1.96, Vector3.new(0, 0.04, 0), GOLD, Metal),
		{ name = "Velvet", size = Vector3.new(1.42, 0.92, 1.42), offset = CFrame.new(0, 0.68, 0), color = VELVET, material = Enum.Material.Fabric, sphere = true },
		vcyl("Ermine", 0.16, 1.72, Vector3.new(0, 0.26, 0), Color3.fromHex("FFF9F0"), Enum.Material.Fabric),
		-- Круглый золотой венец с бортиками и филигранными дужками
		{ name = "Band", size = Vector3.new(0.42, 1.66, 1.66), offset = CFrame.new(0, 0.54, 0) * CFrame.Angles(0, 0, rad(90)), color = GOLD_BRIGHT, material = Metal, shape = Enum.PartType.Cylinder, reflectance = 0.35 },
		vcyl("BandRimTop", 0.07, 1.72, Vector3.new(0, 0.76, 0), GOLD, Metal),
		vcyl("BandRimBot", 0.07, 1.72, Vector3.new(0, 0.34, 0), GOLD, Metal),
		{ name = "Orb", size = Vector3.new(0.32, 0.32, 0.32), offset = CFrame.new(0, 1.44, 0), color = GOLD_BRIGHT, material = Neon, shape = Enum.PartType.Ball },
		box("CrossV", Vector3.new(0.07, 0.34, 0.07), CFrame.new(0, 1.72, 0), GOLD, Metal),
		box("CrossH", Vector3.new(0.24, 0.07, 0.07), CFrame.new(0, 1.76, 0), GOLD, Metal),
	}, around(8, 0.84, 0.94, 0, function(p, outward)
		return box("Trefoil", Vector3.new(0.16, 0.34, 0.1), CFrame.lookAt(p, p + outward), GOLD_BRIGHT, Metal)
	end), around(8, 0.84, 1.14, 0, function(p)
		return ball("CrownPearl", 0.16, p, Color3.fromHex("FFF7EC"))
	end), around(4, 0.76, 0.95, 0, function(p)
		return rod("ArchLow", Vector3.new(p.X, 0.95, p.Z), Vector3.new(p.X * 0.55, 1.34, p.Z * 0.55), 0.08, GOLD_BRIGHT, Metal)
	end), around(4, 0.42, 1.34, 0, function(p)
		return rod("ArchTop", Vector3.new(p.X, 1.34, p.Z), Vector3.new(0, 1.4, 0), 0.08, GOLD, Metal)
	end), around(4, 0.86, 0.54, 0, function(p)
		local col = if math.abs(p.Z) > 0.4 then RUBY else SAPPHIRE
		return ball("CircletGem", 0.24, p, col, Neon)
	end), around(4, 0.86, 0.54, math.pi / 4, function(p)
		return ball("SideGem", 0.18, p, EMERALD, Neon)
	end)),

	Scepter = join({
		vcyl("Base", 0.16, 1.05, Vector3.new(0, 0.08, 0), VELVET, Enum.Material.Fabric),
		vcyl("BaseTrim", 0.08, 1.12, Vector3.new(0, 0.04, 0), GOLD, Metal),
		vcyl("Tier", 0.16, 0.56, Vector3.new(0, 0.24, 0), GOLD_BRIGHT, Metal),
		ball("Knob", 0.38, Vector3.new(0, 0.46, 0), GOLD_BRIGHT, Metal),
		ball("PommelGem", 0.18, Vector3.new(0, 0.46, -0.18), RUBY, Neon),
		{ name = "Shaft", size = Vector3.new(2.15, 0.26, 0.26), offset = CFrame.new(0, 1.34, 0) * CFrame.Angles(0, 0, rad(90)), color = GOLD_BRIGHT, material = Metal, shape = Enum.PartType.Cylinder, reflectance = 0.35 },
		vcyl("Grip", 0.09, 0.34, Vector3.new(0, 0.88, 0), GOLD, Metal),
		vcyl("Grip", 0.09, 0.34, Vector3.new(0, 1.24, 0), GOLD, Metal),
		vcyl("Grip", 0.09, 0.34, Vector3.new(0, 1.6, 0), GOLD, Metal),
		vcyl("Grip", 0.09, 0.34, Vector3.new(0, 1.96, 0), GOLD, Metal),
		{ name = "Collar", size = Vector3.new(0.24, 0.74, 0.74), offset = CFrame.new(0, 2.28, 0) * CFrame.Angles(0, 0, rad(90)), color = GOLD, material = Metal, shape = Enum.PartType.Cylinder },
		vcyl("CollarRim", 0.07, 0.8, Vector3.new(0, 2.4, 0), GOLD_BRIGHT, Metal),
		{ name = "Orb", size = Vector3.new(0.76, 0.76, 0.76), offset = CFrame.new(0, 2.74, 0), color = AMETHYST, material = Neon, shape = Enum.PartType.Ball },
		vcyl("TopRing", 0.08, 0.44, Vector3.new(0, 3.12, 0), GOLD, Metal),
		{ name = "Finial", size = Vector3.new(0.24, 0.24, 0.24), offset = CFrame.new(0, 3.22, 0), color = GOLD_BRIGHT, material = Metal, shape = Enum.PartType.Ball },
		box("CrossV", Vector3.new(0.06, 0.3, 0.06), CFrame.new(0, 3.44, 0), GOLD, Metal),
		box("CrossH", Vector3.new(0.2, 0.06, 0.06), CFrame.new(0, 3.47, 0), GOLD, Metal),
	}, around(6, 0.38, 2.28, 0, function(p)
		return ball("Gem", 0.14, p, RUBY, Neon)
	end), around(6, 0.34, 0, 0, function(p)
		return rod("Prong", Vector3.new(p.X, 2.38, p.Z), Vector3.new(p.X * 1.22, 2.98, p.Z * 1.22), 0.055, GOLD_BRIGHT, Metal)
	end)),

	-- Brilliant-cut faceted diamond held in 4 slender gold prongs above velvet cushion
	Diamond = join({
		vcyl("Plate", 0.14, 1.72, Vector3.new(0, 0.07, 0), VELVET, Enum.Material.Fabric),
		vcyl("PlateTrim", 0.07, 1.8, Vector3.new(0, 0.035, 0), GOLD, Metal),
		vcyl("PedestalStep", 0.16, 1.0, Vector3.new(0, 0.22, 0), GOLD, Metal),
		vcyl("StandCollar", 0.16, 0.66, Vector3.new(0, 0.38, 0), GOLD_BRIGHT, Metal),
		-- Inner refraction core + crisp octagonal table, girdle & pavilion culet
		{ name = "Core", size = Vector3.new(0.62, 0.62, 0.62), offset = CFrame.new(0, 1.16, 0) * CFrame.Angles(rad(45), 0, rad(45)), color = Color3.fromHex("9AF6FF"), material = Neon },
		vcyl("Girdle", 0.09, 1.48, Vector3.new(0, 1.24, 0), Color3.fromHex("C4FCFF"), Enum.Material.Glass),
		vcyl("Table", 0.28, 0.94, Vector3.new(0, 1.42, 0), Color3.fromHex("E4FEFF"), Enum.Material.Glass),
		vcyl("PavilionMid", 0.28, 0.88, Vector3.new(0, 1.06, 0), Color3.fromHex("7CEEFF"), Enum.Material.Glass),
		vcyl("PavilionLow", 0.28, 0.44, Vector3.new(0, 0.82, 0), Color3.fromHex("5AE5FF"), Enum.Material.Glass),
		ball("Culet", 0.24, Vector3.new(0, 0.64, 0), Color3.fromHex("9AF6FF"), Neon),
	}, around(4, 0.28, 0.42, math.pi / 4, function(p)
		return rod("Prong", Vector3.new(p.X, 0.42, p.Z), Vector3.new(p.X * 2.45, 1.3, p.Z * 2.45), 0.065, GOLD_BRIGHT, Metal)
	end), around(4, 0.7, 1.3, math.pi / 4, function(p)
		return ball("ClawTip", 0.13, p, GOLD_BRIGHT, Metal)
	end), around(8, 0.52, 1.42, 0, function(p, outward)
		return wedge("CrownFacet", Vector3.new(0.42, 0.28, 0.44), CFrame.lookAt(p, p + outward), Color3.fromHex("B2F8FF"), Enum.Material.Glass)
	end), around(8, 0.42, 0.92, math.pi / 8, function(p, outward)
		return wedge("PavilionFacet", Vector3.new(0.42, 0.58, 0.62), CFrame.lookAt(p, p + outward) * CFrame.Angles(0, 0, math.pi), Color3.fromHex("79E8FF"), Enum.Material.Glass)
	end)),

	Amphora = Art.vase(false),
	Bust = Art.bust(),
	Statue = Art.victory(),
	TRexSkull = join({
		box("Stand", Vector3.new(1.56, 0.16, 1.96), CFrame.new(0, 0.08, 0.12), Color3.fromHex("3A3229"), Enum.Material.Slate),
		box("StandTrim", Vector3.new(1.62, 0.06, 2.02), CFrame.new(0, 0.18, 0.12), GOLD, Metal),
		vcyl("MountPost", 0.68, 0.13, Vector3.new(0, 0.48, 0.65), Color3.fromHex("4A5160"), Metal),
		vcyl("FrontSupport", 0.4, 0.09, Vector3.new(0, 0.36, -0.55), GOLD, Metal),
		-- Разинутая шарнирная нижняя челюсть с заострённым подбородком
		box("Jaw", Vector3.new(1.38, 0.28, 2.38), CFrame.new(0, 0.52, -0.35) * CFrame.Angles(rad(-14), 0, 0), BONE_DARK),
		wedge("JawChin", Vector3.new(0.96, 0.24, 0.55), CFrame.new(0, 0.3, -1.7) * CFrame.Angles(rad(-14) + math.pi, 0, 0), BONE_DARK),
		-- Скульптурный череп с надбровными рогами и глубокими тёмными впадинами (глазницы + окна)
		box("Cranium", Vector3.new(1.88, 1.18, 1.38), CFrame.new(0, 1.34, 0.62) * CFrame.Angles(rad(6), 0, 0), BONE),
		box("Brow", Vector3.new(1.96, 0.28, 0.85), CFrame.new(0, 1.98, 0.46) * CFrame.Angles(rad(6), 0, 0), BONE_DARK),
		wedge("HornL", Vector3.new(0.24, 0.38, 0.42), CFrame.new(-0.76, 2.22, 0.42), BONE_DARK),
		wedge("HornR", Vector3.new(0.24, 0.38, 0.42), CFrame.new(0.76, 2.22, 0.42), BONE_DARK),
		box("Snout", Vector3.new(1.24, 0.8, 1.56), CFrame.new(0, 1.24, -0.78) * CFrame.Angles(rad(6), 0, 0), BONE),
		wedge("SnoutSlope", Vector3.new(1.18, 0.36, 1.45), CFrame.new(0, 1.74, -0.68) * CFrame.Angles(rad(6), 0, 0), BONE),
		wedge("SnoutTip", Vector3.new(0.96, 0.68, 0.62), CFrame.new(0, 1.16, -1.78) * CFrame.Angles(rad(6), 0, 0), BONE),
		box("Ridge", Vector3.new(0.28, 0.14, 1.7), CFrame.new(0, 1.66, -0.92) * CFrame.Angles(rad(6), 0, 0), BONE_DARK),
		box("Nostrils", Vector3.new(0.56, 0.14, 0.24), CFrame.new(0, 1.42, -1.8), SOCKET),
		box("EyeL", Vector3.new(0.26, 0.56, 0.54), CFrame.new(-0.88, 1.48, 0.42), SOCKET),
		box("EyeR", Vector3.new(0.26, 0.56, 0.54), CFrame.new(0.88, 1.48, 0.42), SOCKET),
		box("CheekL", Vector3.new(0.24, 0.44, 0.72), CFrame.new(-0.62, 1.22, -0.62), SOCKET),
		box("CheekR", Vector3.new(0.24, 0.44, 0.72), CFrame.new(0.62, 1.22, -0.62), SOCKET),
		box("TempleL", Vector3.new(0.22, 0.48, 0.46), CFrame.new(-0.88, 1.5, 1.04), SOCKET),
		box("TempleR", Vector3.new(0.22, 0.48, 0.46), CFrame.new(0.88, 1.5, 1.04), SOCKET),
		box("FrillL", Vector3.new(0.28, 0.62, 0.52), CFrame.new(-0.88, 1.38, 1.24) * CFrame.Angles(0, 0, rad(12)), BONE_DARK),
		box("FrillR", Vector3.new(0.28, 0.62, 0.52), CFrame.new(0.88, 1.38, 1.24) * CFrame.Angles(0, 0, rad(-12)), BONE_DARK),
		box("Neck", Vector3.new(0.82, 0.78, 0.62), CFrame.new(0, 1.22, 1.58), BONE_DARK),
	}, teeth(0.76, -1.82, -0.35, 5), teeth(0.56, -1.56, -0.45, 3)),

	DinoEgg = join({
		vcyl("Base", 0.16, 2.04, Vector3.new(0, 0.08, 0), Color3.fromHex("4E3B28"), Enum.Material.Slate),
		vcyl("Nest", 0.34, 1.94, Vector3.new(0, 0.32, 0), Color3.fromHex("6B4F2E"), Enum.Material.Ground),
		vcyl("NestInner", 0.18, 1.44, Vector3.new(0, 0.44, 0), Color3.fromHex("48341E"), Enum.Material.Ground),
		{ name = "Egg", size = Vector3.new(1.2, 1.66, 1.2), offset = CFrame.new(0, 1.18, 0) * CFrame.Angles(0, 0, rad(-4)), color = Color3.fromHex("DED0AE"), sphere = true },
		{ name = "EggCap", size = Vector3.new(0.95, 0.78, 0.95), offset = CFrame.new(-0.02, 1.54, 0), color = Color3.fromHex("E6DAC0"), sphere = true },
		ball("Spot", 0.26, Vector3.new(0.46, 1.28, -0.24), Color3.fromHex("8A7550")),
		ball("Spot", 0.22, Vector3.new(-0.38, 0.98, -0.36), Color3.fromHex("786442")),
		ball("Spot", 0.2, Vector3.new(0.08, 1.64, -0.38), Color3.fromHex("8A7550")),
		ball("Spot", 0.24, Vector3.new(-0.34, 1.42, 0.36), Color3.fromHex("786442")),
		ball("Spot", 0.18, Vector3.new(0.32, 0.92, 0.38), Color3.fromHex("9C8660")),
		rod("Crack", Vector3.new(0.14, 1.68, -0.45), Vector3.new(-0.06, 1.46, -0.55), 0.045, Color3.fromHex("5A4A32")),
		rod("Crack", Vector3.new(-0.06, 1.46, -0.55), Vector3.new(0.12, 1.28, -0.58), 0.045, Color3.fromHex("5A4A32")),
		rod("Crack", Vector3.new(0.12, 1.28, -0.58), Vector3.new(-0.02, 1.08, -0.59), 0.045, Color3.fromHex("5A4A32")),
	}, around(12, 0.88, 0.56, 0, function(p, outward)
		local cf = CFrame.lookAt(p, p + outward) * CFrame.Angles(rad(18), rad(72), 0)
		return box("Twig", Vector3.new(0.76, 0.11, 0.13), cf, Color3.fromHex("5E4226"), Enum.Material.Wood)
	end), around(4, 0.82, 0.62, math.pi / 4, function(p)
		return ball("Pebble", 0.2, p, Color3.fromHex("8E8A80"), Enum.Material.Slate)
	end)),

	-- Изогнутый серповидный коготь раптора с желобком кровостока и суставным основанием
	RaptorClaw = {
		box("Stand", Vector3.new(1.36, 0.24, 0.98), CFrame.new(0, 0.12, 0), Color3.fromHex("3C3228"), Enum.Material.Slate),
		box("StandTrim", Vector3.new(1.42, 0.06, 1.04), CFrame.new(0, 0.25, 0), GOLD, Metal),
		box("Plaque", Vector3.new(0.82, 0.14, 0.05), CFrame.new(0, 0.13, -0.5), GOLD_BRIGHT, Metal),
		vcyl("Support", 0.92, 0.07, Vector3.new(0, 0.7, 0.3), GOLD, Metal),
		ball("Knuckle", 0.42, Vector3.new(0, 0.72, 0.26), BONE_DARK),
		{ name = "RootPad", size = Vector3.new(0.36, 0.44, 0.48), offset = CFrame.new(0, 0.94, 0.24) * CFrame.Angles(rad(-8), 0, 0), color = BONE_DARK, sphere = true },
		{ name = "ClawBase", size = Vector3.new(0.28, 0.52, 0.4), offset = CFrame.new(0, 1.24, 0.14) * CFrame.Angles(rad(-22), 0, 0), color = BONE, sphere = true },
		{ name = "ClawMid", size = Vector3.new(0.22, 0.56, 0.32), offset = CFrame.new(0, 1.6, -0.08) * CFrame.Angles(rad(-46), 0, 0), color = BONE, sphere = true },
		{ name = "ClawCurve", size = Vector3.new(0.17, 0.52, 0.24), offset = CFrame.new(0, 1.84, -0.4) * CFrame.Angles(rad(-74), 0, 0), color = BONE_DARK, sphere = true },
		{ name = "ClawEdge", size = Vector3.new(0.11, 0.46, 0.16), offset = CFrame.new(0, 1.92, -0.74) * CFrame.Angles(rad(-102), 0, 0), color = Color3.fromHex("6E5D44"), sphere = true },
		wedge("ClawTip", Vector3.new(0.09, 0.4, 0.14), CFrame.new(0, 1.82, -1.04) * CFrame.Angles(rad(-124), 0, 0), Color3.fromHex("2B231A")),
		rod("BloodGroove", Vector3.new(0.11, 1.2, 0.18), Vector3.new(0.08, 1.76, -0.45), 0.04, Color3.fromHex("4A3B2C")),
		rod("BloodGroove", Vector3.new(-0.11, 1.2, 0.18), Vector3.new(-0.08, 1.76, -0.45), 0.04, Color3.fromHex("4A3B2C")),
	},

	-- Curved T-Rex fang with gnarled dark root, enamel taper, and serrated inner curve
	DinoTooth = {
		vcyl("Stand", 0.24, 1.24, Vector3.new(0, 0.12, 0), Color3.fromHex("3C3228"), Enum.Material.Slate),
		vcyl("StandTrim", 0.06, 1.3, Vector3.new(0, 0.26, 0), GOLD, Metal),
		box("Plaque", Vector3.new(0.66, 0.14, 0.05), CFrame.new(0, 0.12, -0.62), GOLD_BRIGHT, Metal),
		vcyl("MountRod", 0.44, 0.1, Vector3.new(0, 0.46, 0.04), GOLD, Metal),
		box("Clamp", Vector3.new(0.5, 0.1, 0.36), CFrame.new(0, 0.7, 0.02), GOLD_BRIGHT, Metal),
		-- Textured dark-amber root socket
		box("RootBase", Vector3.new(0.44, 0.52, 0.34), CFrame.new(0, 0.92, 0.04) * CFrame.Angles(rad(-8), 0, 0), Color3.fromHex("6B4D2E"), Enum.Material.Slate),
		box("RootRidge", Vector3.new(0.48, 0.14, 0.38), CFrame.new(0, 1.18, 0.07) * CFrame.Angles(rad(-8), 0, 0), Color3.fromHex("8A6740"), Enum.Material.Sandstone),
		-- Smoothly sweeping curved enamel dagger blade
		box("BladeLow", Vector3.new(0.36, 0.52, 0.28), CFrame.new(0, 1.44, 0.06) * CFrame.Angles(rad(-10), 0, 0), Color3.fromHex("EAE0C8")),
		box("BladeMid", Vector3.new(0.28, 0.52, 0.23), CFrame.new(0, 1.84, 0.14) * CFrame.Angles(rad(-20), 0, 0), Color3.fromHex("F3ECD9")),
		wedge("BladeUpper", Vector3.new(0.22, 0.48, 0.2), CFrame.new(0, 2.2, 0.28) * CFrame.Angles(rad(-30), 0, 0), Color3.fromHex("FAF5E8")),
		wedge("CrownTip", Vector3.new(0.14, 0.44, 0.16), CFrame.new(0, 2.52, 0.46) * CFrame.Angles(rad(-42), 0, 0), Color3.fromHex("FFFDF6")),
		rod("SerrationEdge", Vector3.new(0, 1.24, 0.21), Vector3.new(0, 2.38, 0.42), 0.045, Color3.fromHex("8C7554")),
	},

	-- High-contrast faceted iron-nickel meteorite with silver-metallic ribs & glowing thermal veins
	Meteorite = {
		vcyl("Stand", 0.24, 1.42, Vector3.new(0, 0.12, 0), Color3.fromHex("2B2F3A"), Metal),
		vcyl("StandRing", 0.06, 1.48, Vector3.new(0, 0.26, 0), GOLD, Metal),
		box("Plaque", Vector3.new(0.7, 0.14, 0.05), CFrame.new(0, 0.12, -0.72), GOLD_BRIGHT, Metal),
		rod("Prong", Vector3.new(0.46, 0.24, 0), Vector3.new(0.24, 0.88, 0), 0.08, GOLD, Metal),
		rod("Prong", Vector3.new(-0.24, 0.24, 0.42), Vector3.new(-0.14, 0.88, 0.24), 0.08, GOLD, Metal),
		rod("Prong", Vector3.new(-0.24, 0.24, -0.42), Vector3.new(-0.14, 0.88, -0.24), 0.08, GOLD, Metal),
		{ name = "Rock", size = Vector3.new(1.18, 1.06, 1.12), offset = CFrame.new(0, 1.24, 0) * CFrame.Angles(rad(18), rad(24), rad(-12)), color = Color3.fromHex("3E434E"), material = Enum.Material.Basalt },
		wedge("FacetT", Vector3.new(1.0, 0.56, 0.92), CFrame.new(0.06, 1.88, 0.04) * CFrame.Angles(0, rad(32), rad(8)), Color3.fromHex("555B68"), Enum.Material.Basalt),
		wedge("FacetL", Vector3.new(0.64, 0.72, 0.78), CFrame.new(-0.52, 1.24, -0.14) * CFrame.Angles(rad(12), rad(-75), rad(-15)), Color3.fromHex("323640"), Enum.Material.Basalt),
		wedge("FacetR", Vector3.new(0.62, 0.68, 0.74), CFrame.new(0.52, 1.18, 0.18) * CFrame.Angles(rad(-18), rad(80), rad(14)), Color3.fromHex("4B515E"), Enum.Material.Basalt),
		ball("Regmaglypt1", 0.34, Vector3.new(0.18, 1.45, -0.48), Color3.fromHex("20232B"), Enum.Material.Basalt),
		ball("Regmaglypt2", 0.3, Vector3.new(-0.46, 1.15, -0.34), Color3.fromHex("20232B"), Enum.Material.Basalt),
		ball("Regmaglypt3", 0.28, Vector3.new(0.44, 0.98, 0.32), Color3.fromHex("20232B"), Enum.Material.Basalt),
		box("NickelRib1", Vector3.new(0.12, 0.72, 0.12), CFrame.new(-0.18, 1.38, -0.5) * CFrame.Angles(rad(10), 0, rad(34)), Color3.fromHex("8A94A6"), Metal),
		box("NickelRib2", Vector3.new(0.11, 0.64, 0.11), CFrame.new(0.32, 1.26, -0.45) * CFrame.Angles(rad(-12), rad(18), rad(-28)), Color3.fromHex("8A94A6"), Metal),
		box("Vein1", Vector3.new(0.08, 0.56, 0.08), CFrame.new(0.2, 1.44, -0.53) * CFrame.Angles(0, 0, rad(32)), Color3.fromHex("FF8A3D"), Neon),
		box("Vein2", Vector3.new(0.08, 0.46, 0.08), CFrame.new(-0.32, 1.02, -0.48) * CFrame.Angles(0, 0, rad(-40)), Color3.fromHex("FFB44C"), Neon),
	},

	AstronautHelmet = {
		vcyl("Collar", 0.28, 1.46, Vector3.new(0, 0.14, 0), Color3.fromHex("2B3240"), Metal),
		vcyl("CollarRing", 0.12, 1.56, Vector3.new(0, 0.34, 0), Color3.fromHex("D6323F"), Metal),
		disc("ValveRed", 0.14, 0.22, Vector3.new(-0.36, 0.18, -0.7), Color3.fromHex("E63946"), Metal),
		disc("ValveBlue", 0.14, 0.22, Vector3.new(0.36, 0.18, -0.7), Color3.fromHex("2CE6D8"), Metal),
		{ name = "Helmet", size = Vector3.new(1.56, 1.56, 1.56), offset = CFrame.new(0, 1.15, 0), color = Color3.fromHex("F4F6FA") , shape = Enum.PartType.Ball },
		-- Высококонтрастный золотой солнцезащитный визор в тёмной утопленной рамке
		{ name = "VisorTrack", size = Vector3.new(1.3, 0.94, 0.56), offset = CFrame.new(0, 1.2, -0.54), color = Color3.fromHex("151B28"), material = Metal, sphere = true },
		{ name = "Visor", size = Vector3.new(1.16, 0.78, 0.62), offset = CFrame.new(0, 1.18, -0.59), color = Color3.fromHex("F5B82E"), material = Metal, sphere = true, reflectance = 0.58 },
		{ name = "VisorShield", size = Vector3.new(1.34, 0.24, 0.48), offset = CFrame.new(0, 1.66, -0.48) * CFrame.Angles(rad(18), 0, 0), color = Color3.fromHex("E6ECF4"), material = Enum.Material.SmoothPlastic, sphere = true },
		ball("Lamp", 0.24, Vector3.new(0.64, 1.42, -0.34), Color3.fromHex("E8F8FF"), Neon),
		ball("LampL", 0.24, Vector3.new(-0.64, 1.42, -0.34), Color3.fromHex("E8F8FF"), Neon),
		{ name = "CommL", size = Vector3.new(0.14, 0.42, 0.42), offset = CFrame.new(-0.78, 1.15, 0), color = Color3.fromHex("8A94A6"), material = Metal, shape = Enum.PartType.Cylinder },
		{ name = "CommR", size = Vector3.new(0.14, 0.42, 0.42), offset = CFrame.new(0.78, 1.15, 0), color = Color3.fromHex("8A94A6"), material = Metal, shape = Enum.PartType.Cylinder },
		box("Antenna", Vector3.new(0.05, 0.62, 0.05), CFrame.new(-0.48, 2.02, 0.24), Color3.fromHex("A9B0BC"), Metal),
		ball("AntennaTip", 0.12, Vector3.new(-0.48, 2.34, 0.24), RUBY, Neon),
	},

	RocketModel = join({
		vcyl("Stand", 0.18, 1.38, Vector3.new(0, 0.09, 0), Color3.fromHex("232A40"), Metal),
		vcyl("StandRing", 0.06, 1.24, Vector3.new(0, 0.2, 0), GOLD, Metal),
		vcyl("Exhaust", 0.05, 0.44, Vector3.new(0, 0.22, 0), Color3.fromHex("FF8A3D"), Neon),
		-- Ступень 1 с чёрно-белой шахматной полосой и 3 соплами
		vcyl("Stage1", 1.18, 0.72, Vector3.new(0, 1.0, 0), Color3.fromHex("F4F6FA")),
		vcyl("Stage1Band", 0.16, 0.74, Vector3.new(0, 0.56, 0), Color3.fromHex("1A1F2C")),
		box("RollStripe1", Vector3.new(0.24, 0.48, 0.75), CFrame.new(0, 1.16, 0), Color3.fromHex("1A1F2C")),
		box("RollStripe2", Vector3.new(0.75, 0.48, 0.24), CFrame.new(0, 1.16, 0), Color3.fromHex("1A1F2C")),
		-- Межступенчатое тёмное кольцо, Ступень 2, обтекатель и башня спасения
		vcyl("Interstage", 0.18, 0.64, Vector3.new(0, 1.66, 0), Color3.fromHex("2B3240"), Metal),
		vcyl("Stage2", 0.68, 0.56, Vector3.new(0, 2.08, 0), Color3.fromHex("F4F6FA")),
		vcyl("MissionBand", 0.12, 0.58, Vector3.new(0, 1.92, 0), RUBY),
		disc("Porthole", 0.06, 0.22, Vector3.new(0, 2.2, -0.28), Color3.fromHex("5AE5FF"), Neon),
		vcyl("Capsule", 0.34, 0.42, Vector3.new(0, 2.56, 0), Color3.fromHex("243B6B"), Metal),
		vcyl("NoseCone", 0.24, 0.26, Vector3.new(0, 2.82, 0), Color3.fromHex("F4F6FA")),
		vcyl("EscapeTower", 0.34, 0.08, Vector3.new(0, 3.08, 0), RUBY, Metal),
		ball("Tip", 0.16, Vector3.new(0, 3.26, 0), GOLD_BRIGHT, Metal),
	}, around(4, 0.46, 0.66, math.pi / 4, function(p, outward)
		return wedge("Fin", Vector3.new(0.08, 0.66, 0.42), CFrame.lookAt(p, p + outward) * CFrame.Angles(0, math.pi, 0), RUBY)
	end), around(3, 0.22, 0.34, 0, function(p)
		return vcyl("Nozzle", 0.24, 0.22, p, Color3.fromHex("3A3F4B"), Metal)
	end)),

	MoonRock = join({
		vcyl("Base", 0.24, 1.44, Vector3.new(0, 0.12, 0), Color3.fromHex("232A40"), Metal),
		vcyl("Ring", 0.07, 1.5, Vector3.new(0, 0.26, 0), GOLD, Metal),
		vcyl("LedRing", 0.05, 1.24, Vector3.new(0, 0.3, 0), Color3.fromHex("2CE6D8"), Neon),
		box("Plaque", Vector3.new(0.66, 0.14, 0.05), CFrame.new(0, 0.13, -0.72), GOLD_BRIGHT, Metal),
		-- Пористый кратерный лунный базальт на трёх лапках-зажимах
		{ name = "Rock", size = Vector3.new(1.06, 0.88, 0.98), offset = CFrame.new(0, 0.86, 0), color = Color3.fromHex("9A9FA8"), material = Enum.Material.Slate, sphere = true },
		{ name = "RockLobe", size = Vector3.new(0.72, 0.62, 0.66), offset = CFrame.new(-0.34, 0.98, 0.16), color = Color3.fromHex("7E838C"), material = Enum.Material.Slate, sphere = true },
		{ name = "RockRidge", size = Vector3.new(0.68, 0.52, 0.62), offset = CFrame.new(0.32, 0.72, -0.18), color = Color3.fromHex("B2B6BE"), material = Enum.Material.Slate, sphere = true },
		-- Кратеры с тёмной воронкой и светлым валом
		ball("Crater1", 0.26, Vector3.new(-0.08, 1.06, -0.42), Color3.fromHex("3F444E"), Enum.Material.Slate),
		ball("Crater2", 0.22, Vector3.new(0.34, 0.88, -0.36), Color3.fromHex("3F444E"), Enum.Material.Slate),
		ball("Crater3", 0.24, Vector3.new(-0.42, 0.94, -0.24), Color3.fromHex("3F444E"), Enum.Material.Slate),
		ball("Crater4", 0.2, Vector3.new(0.16, 1.24, 0.08), Color3.fromHex("3F444E"), Enum.Material.Slate),
		ball("Crater5", 0.18, Vector3.new(-0.14, 0.72, -0.44), Color3.fromHex("3F444E"), Enum.Material.Slate),
		ball("Speck1", 0.1, Vector3.new(0.12, 0.96, -0.48), Color3.fromHex("E2E6EC"), Enum.Material.Slate),
		ball("Speck2", 0.09, Vector3.new(-0.24, 1.18, -0.32), Color3.fromHex("E2E6EC"), Enum.Material.Slate),
	}, around(3, 0.42, 0.34, 0, function(p)
		return rod("ClampProng", Vector3.new(p.X, 0.3, p.Z), Vector3.new(p.X * 1.12, 0.76, p.Z * 1.12), 0.06, Color3.fromHex("A9B0BC"), Metal)
	end)),

	Lion = Art.lion(),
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

local function teamSize(): number
	local n=0
	for _,player in Players:GetPlayers() do
		if player:GetAttribute(GameState.PlayerAttr.InRound) then n+=1 end
	end
	return math.max(1,n)
end

function ExhibitService.escapeDeadline(): number
	return now()+Rules.window(teamSize())
end

local function newExhibit(id: string, title: string, model: PVInstance, home: CFrame, appeal: number, isMain: boolean, hall: string): Exhibit
	local front = home.Position + home.LookVector * (if isMain then Config.Thief.StandOffset else 5)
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
local decoy = false
function ExhibitService.armDecoy(enabled: boolean)
 decoy = enabled
end

local function setStealer(exhibit: Exhibit, thief: Model?)
	exhibit.stealer = thief
	local spec=(ExhibitConfig.Kinds :: any)[exhibit.id]
	local duration=if thief then Rules.duration(if spec then spec.Price else math.huge,teamSize()) else 0
	if thief and decoy then
  decoy = false
  duration += 5
  local glow = Instance.new("Highlight")
  glow.FillColor = Color3.fromHex("41DBE2")
  glow.Adornee = exhibit.model
  glow.Parent = exhibit.model
  game:GetService("Debris"):AddItem(glow, 5)
  Remotes.get(Remotes.Names.Banner):FireAllClients("HOLOGRAM  /  +5 SECONDS", "info")
 end
 exhibit.model:SetAttribute("StealDuration",duration)
	if exhibit.isMain then
		local endsAt = if thief then now() + duration else 0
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
		local best, bestDistance, cheapest = nil, -1, math.huge
		for _, exhibit in others do
			local distance = (exhibit.home.Position - home).Magnitude
			local price = (ExhibitConfig.Kinds :: any)[exhibit.id].Price
   if price < cheapest or (price == cheapest and distance > bestDistance) then
    cheapest = price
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
		local hall=(Config.Halls :: any)[exhibit.hall]
		local zone=if hall then hall.Title else "Atrium"
		Remotes.get(Remotes.Names.Banner):FireAllClients(("THEFT  /  %s  /  %s"):format(zone,exhibit.title),"danger")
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


function ExhibitService.saveDeposits(data: { [string]: number })

 for _, slot in slots do
  if not slot.exhibit and slot.paid > 0 then data["Exhibit/"..slot.kind] = slot.paid end
 end
end

function ExhibitService.restoreDeposits(data: { [string]: number })
 for _, slot in slots do

  local amount = data["Exhibit/"..slot.kind]
  if not slot.exhibit and typeof(amount) == "number" and amount > 0 and slot.price then
   slot.paid = math.clamp(math.floor(amount), 0, slot.price - 1)
   refreshSlot(slot)
  end
 end

end
return ExhibitService
