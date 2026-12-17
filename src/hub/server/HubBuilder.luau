-- Хаб (этап 9, S2–S3): площадь перед музеем на закате, 4 фургона охраны, 3 доски рекордов, награды в мире, 3 ларька с NPC, тир и полоса.
-- Строится кодом помощниками MapBuilder.newKit и моделями MapDecor (без лишних деталей — для телефонов).
--
--   Вид сверху (север вверху, −Z):
--   +--- фасад дома --- [   МУЗЕЙ: колонны, ступени, вывеска   ] --- фасад + ТИР --+
--   |  полиц. маш.  [Фургон 1] [Фургон 2]  переход  [Фургон 3] [Фургон 4]  полиц.  |
--   +---------------------- бордюр / дорога / бордюр -------------------------------+
--   | полоса      фонтан+деревья    аллея       газон+дерево   CLASS SHOP    |
--   | (ящики и    [Подарки]      аллея  [Задания]   [LIKE!]        павильон      |
--   |  бордюры)   [Доски рекордов] [появление] [Аресты]  [CLASSES] [SKINS] [STORE]  |
--   +--- фасад дома ---------------- арка / дома -------------------- фасад дома ---+

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))
local WeaponModels = require(Shared:WaitForChild("WeaponModels"))

local Server = script.Parent
local MapBuilder = require(Server:WaitForChild("MapBuilder"))
local MapDecor = require(Server:WaitForChild("MapDecor"))
local ModelLibrary = require(Server:WaitForChild("ModelLibrary"))

local hex = Color3.fromHex
local Models = MapSchema.Models
local PadAttr = GameState.PadAttr

local HubBuilder = {}

local PLAZA_X = 60 -- проходимая площадь: x от −60 до +60
local PLAZA_MAX_Z = 48 -- южная граница площади; север — фасад музея на z = −39.5
local SPAWN = Vector3.new(0, 0.5, 34)
local FOUNTAIN_POS = Vector3.new(-25, 0.04, 14)
local VAN_X = { -27, -11, 11, 27 } -- 4 фургона в ряд перед музеем (по центру проход к ступеням)
local VAN_Z = -16.5

local GOLD = hex("D4A93A")
local GOLD_BRIGHT = hex("F2C230")
local NAVY = hex("1E2A44")
local NAVY_DARK = hex("141B2E")
local MARBLE = hex("E8DCC4")
local MARBLE_WARM = hex("D8CCB4")
local STONE = hex("B9B0A0")
local STONE_DARK = hex("6E727D")
local PLAZA_PAVE = hex("C9BFA9")
local ASPHALT = hex("2D323D")
local GRASS = hex("446E44")
local STEEL = hex("5A6E8C")
local STEEL_DARK = hex("2B2F3A")
local CHROME = hex("D9DEE7")
local WOOD = hex("5A3A22")
local WOOD_DARK = hex("3A2A1E")
local RED = hex("C8343A")
local CYAN = hex("3BC6C1")
local WINDOW_WARM = hex("FFE1A8")

---------------------------------------------------------------- модели-заглушки (R4)

local function stubPart(
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	opts: { shape: Enum.PartType?, transparency: number?, wedge: boolean?, sphere: boolean?, collide: boolean? }?
): ModelLibrary.StubPart
	local o = opts or {}
	return {
		name = name,
		size = size,
		offset = offset,
		color = color,
		material = material,
		shape = o.shape,
		transparency = o.transparency,
		wedge = o.wedge,
		sphere = o.sphere,
		collide = o.collide,
	}
end

-- Подставка витрины CLASS SHOP (R4): перед — в −Z, верх TurntablePad на y = 2.4.
local function buildClassStandStub(): { ModelLibrary.StubPart }
	local list: { ModelLibrary.StubPart } = {
		stubPart("Base", Vector3.new(3, 0.24, 3), CFrame.new(0, 0.12, 0), STEEL_DARK, Enum.Material.Marble),
		stubPart("BaseStep", Vector3.new(2.76, 0.12, 2.76), CFrame.new(0, 0.3, 0), STEEL_DARK, Enum.Material.Marble),
		stubPart("BaseTrim", Vector3.new(2.64, 0.1, 2.64), CFrame.new(0, 0.41, 0), GOLD, Enum.Material.Metal),
		stubPart("Body", Vector3.new(2.26, 1.56, 2.26), CFrame.new(0, 1.24, 0), NAVY),
		stubPart("BodyBand", Vector3.new(2.38, 0.12, 2.38), CFrame.new(0, 1.88, 0), GOLD, Enum.Material.Metal),
		stubPart("Glow", Vector3.new(0.14, 2.48, 2.48), CFrame.new(0, 2.04, 0) * CFrame.Angles(0, 0, math.rad(90)), CYAN, Enum.Material.Neon, { shape = Enum.PartType.Cylinder }),
		stubPart("TopTrim", Vector3.new(2.68, 0.14, 2.68), CFrame.new(0, 2.2, 0), GOLD, Enum.Material.Metal),
		stubPart("TopPlate", Vector3.new(2.5, 0.12, 2.5), CFrame.new(0, 2.33, 0), MARBLE, Enum.Material.Marble),
		stubPart("TurntableRim", Vector3.new(0.02, 2.06, 2.06), CFrame.new(0, 2.4, 0) * CFrame.Angles(0, 0, math.rad(90)), GOLD, Enum.Material.Metal, { shape = Enum.PartType.Cylinder, collide = false }),
		stubPart("TurntablePad", Vector3.new(0.025, 1.82, 1.82), CFrame.new(0, 2.405, 0) * CFrame.Angles(0, 0, math.rad(90)), NAVY_DARK, Enum.Material.Fabric, { shape = Enum.PartType.Cylinder, collide = false }),
		stubPart("Plaque", Vector3.new(1.56, 0.56, 0.06), CFrame.new(0, 1.12, -1.16), GOLD, Enum.Material.Metal, { collide = false }),
		stubPart("PlaqueFace", Vector3.new(1.42, 0.42, 0.04), CFrame.new(0, 1.12, -1.18), NAVY_DARK, nil, { collide = false }),
	}
	for _, x in { -1.1, 1.1 } do
		for _, z in { -1.1, 1.1 } do
			table.insert(list, stubPart("CornerPost", Vector3.new(0.18, 1.58, 0.18), CFrame.new(x, 1.24, z), GOLD, Enum.Material.Metal, { collide = false }))
		end
	end
	return list
end
local CLASS_STAND_STUB: { ModelLibrary.StubPart } = buildClassStandStub()
local STAND_TOP = 2.4

-- Доска объявлений PLAZA GUIDE (R4). Перед — в −Z.
local function buildNoticeStub(): { ModelLibrary.StubPart }
	return {
		stubPart("Backboard", Vector3.new(6.1, 4.1, 0.1), CFrame.new(0, 2.1, 0.06), WOOD, Enum.Material.Wood, { collide = false }),
		stubPart("Cork", Vector3.new(5.8, 3.8, 0.1), CFrame.new(0, 2.1, -0.06), hex("B08850"), Enum.Material.Sand, { collide = false }),
		stubPart("FrameTop", Vector3.new(6.24, 0.22, 0.24), CFrame.new(0, 4.1, -0.02), WOOD, Enum.Material.Wood, { collide = false }),
		stubPart("FrameBottom", Vector3.new(6.24, 0.22, 0.24), CFrame.new(0, 0.1, -0.02), WOOD, Enum.Material.Wood, { collide = false }),
		stubPart("FrameL", Vector3.new(0.22, 3.82, 0.24), CFrame.new(-3.01, 2.1, -0.02), WOOD, Enum.Material.Wood, { collide = false }),
		stubPart("FrameR", Vector3.new(0.22, 3.82, 0.24), CFrame.new(3.01, 2.1, -0.02), WOOD, Enum.Material.Wood, { collide = false }),
		stubPart("Paper", Vector3.new(3.76, 3.26, 0.04), CFrame.new(-0.76, 2.1, -0.15), hex("FFFBF0"), nil, { collide = false }),
		stubPart("NoteHeader", Vector3.new(1.35, 0.42, 0.04), CFrame.new(2.05, 3.66, -0.145), CYAN, nil, { collide = false }),
		stubPart("NoteYellow", Vector3.new(1.16, 1.12, 0.04), CFrame.new(2.08, 2.75, -0.15) * CFrame.Angles(0, 0, math.rad(6)), hex("FFE38A"), nil, { collide = false }),
		stubPart("NotePink", Vector3.new(1.14, 1.02, 0.04), CFrame.new(2.14, 1.35, -0.15) * CFrame.Angles(0, 0, math.rad(-5)), hex("F7B7C8"), nil, { collide = false }),
	}
end
local NOTICE_STUB: { ModelLibrary.StubPart } = buildNoticeStub()

-- Кубок «лучшая смена» на постаменте. Перед — в −Z.
local function buildTrophyStub(): { ModelLibrary.StubPart }
	return {
		stubPart("PedestalBase", Vector3.new(2.7, 0.26, 2.7), CFrame.new(0, 0.13, 0), GOLD, Enum.Material.Metal),
		stubPart("Pedestal", Vector3.new(2.3, 2.68, 2.3), CFrame.new(0, 1.6, 0), NAVY),
		stubPart("PedestalTop", Vector3.new(2.7, 0.18, 2.7), CFrame.new(0, 3.05, 0), GOLD, Enum.Material.Metal),
		stubPart("PlaqueFace", Vector3.new(1.48, 0.52, 0.04), CFrame.new(0, 1.6, -1.18), NAVY_DARK, nil, { collide = false }),
		stubPart("PlinthTag", Vector3.new(0.84, 0.22, 0.04), CFrame.new(0, 3.35, -0.59), GOLD, Enum.Material.Metal, { collide = false }),
		stubPart("CaseGlass", Vector3.new(2.14, 2.66, 2.14), CFrame.new(0, 4.48, 0), hex("CFE8F5"), Enum.Material.Glass, { transparency = 0.62, collide = false }),
		stubPart("CaseCap", Vector3.new(2.26, 0.12, 2.26), CFrame.new(0, 5.87, 0), GOLD, Enum.Material.Metal, { collide = false }),
		stubPart("Stem", Vector3.new(0.9, 0.3, 0.3), CFrame.new(0, 3.9, 0) * CFrame.Angles(0, 0, math.rad(90)), GOLD, Enum.Material.Metal, { shape = Enum.PartType.Cylinder, collide = false }),
		stubPart("Cup", Vector3.new(0.9, 1.24, 1.24), CFrame.new(0, 4.85, 0) * CFrame.Angles(0, 0, math.rad(90)), GOLD, Enum.Material.Metal, { shape = Enum.PartType.Cylinder }),
		stubPart("StarTop", Vector3.new(0.28, 0.28, 0.28), CFrame.new(0, 5.55, 0) * CFrame.Angles(0, 0, math.rad(45)), GOLD_BRIGHT, Enum.Material.Neon, { collide = false }),
	}
end
local TROPHY_STUB: { ModelLibrary.StubPart } = buildTrophyStub()

---------------------------------------------------------------- помощники

type Kit = MapBuilder.RoomKit

local function labelOnPart(
	kit: Kit,
	model: Instance,
	partName: string,
	text: string,
	textColor: Color3,
	font: Enum.Font?,
	lightInfluence: number?
)
	local part = model:FindFirstChild(partName, true)
	if not (part and part:IsA("BasePart")) then
		return
	end
	local gui = kit.kit.surfaceGui(part, Enum.NormalId.Front, 70, lightInfluence or 0.5)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromScale(0.06, 0.06)
	label.Size = UDim2.fromScale(0.88, 0.88)
	label.Font = font or Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextWrapped = true
	label.TextColor3 = textColor
	label.Text = text
	label.Parent = gui
end

local function partIn(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	opts: { collide: boolean?, query: boolean?, touch: boolean?, shadow: boolean?, transparency: number?, shape: Enum.PartType? }?
): Part
	local o = opts or {}
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = if o.collide ~= nil then o.collide else true
	p.CanQuery = if o.query ~= nil then o.query else p.CanCollide
	p.CanTouch = if o.touch ~= nil then o.touch else false
	p.CastShadow = if o.shadow ~= nil then o.shadow else true
	if o.transparency then
		p.Transparency = o.transparency
	end
	if o.shape then
		p.Shape = o.shape
	end
	p.Parent = parent
	return p
end

---------------------------------------------------------------- площадь, дорога, бордюры, фонари, фонтан

local function autumnTree(k, cf)
	local tree = k.place(Models.PlanterTree,cf,MapDecor.PlanterTreeStub)
	local tones = {hex("C54D20"),hex("FFB632"),hex("EB7921"),hex("FFD568")}
	local i = 0
	tree:SetAttribute("Autumn",true)
	for _,piece in tree:GetDescendants() do
		if piece:IsA("BasePart") and piece.Name=="Crown" then
			i+=1
			piece.Color=tones[i%4+1]
			piece.Size*=1.68
		end
	end
end

local function buildPlazaGround(kit: Kit)
	local k = kit.kit
	-- Основание площади (Y = -0.5..0)
	k.solid("PlazaFloor", Vector3.new(136, 1, 118), CFrame.new(0, -0.5, 0), PLAZA_PAVE, Enum.Material.Slate)

	-- Проезжая часть перед музеем (Z = -26..-6)
	local road = k.decor("Road", Vector3.new(126, 0.06, 20), CFrame.new(0, 0.01, -16), ASPHALT, Enum.Material.Slate)
	road.CanQuery = false
	road.CastShadow = false

	-- Бордюры вдоль северного и южного края дороги (с проходами к ступеням и переходам)
	for _, seg in {
		{ x = -38.5, z = -26.3, w = 43 },
		{ x = 38.5, z = -26.3, w = 43 },
		{ x = -50.5, z = -5.7, w = 19 },
		{ x = -20.5, z = -5.7, w = 29 },
		{ x = 20.5, z = -5.7, w = 29 },
		{ x = 50.5, z = -5.7, w = 19 },
	} do
		k.solid("Curb", Vector3.new(seg.w, 0.42, 0.6), CFrame.new(seg.x, 0.21, seg.z), STONE, Enum.Material.Concrete)
	end

	-- Пешеходный переход от фонтана к ступеням музея (X = 0)
	for z = -24, -8, 3.2 do
		local stripe = k.decor("Crosswalk", Vector3.new(9, 0.04, 1.4), CFrame.new(0, 0.04, z), MARBLE, Enum.Material.SmoothPlastic)
		stripe.CanQuery = false
		stripe.CastShadow = false
	end

	-- Главная дорожка от точки появления до фонтана и музея
	local mainWalk = k.decor("MainWalk", Vector3.new(12, 0.05, 50), CFrame.new(0, 0.025, 20), MARBLE_WARM, Enum.Material.Marble)
	mainWalk.CanQuery = false
	for _, x in { -6.3, 6.3 } do
		k.decor("WalkBorder", Vector3.new(0.45, 0.06, 50), CFrame.new(x, 0.03, 20), GOLD, Enum.Material.Metal).CanQuery = false
	end

	-- Площадка вокруг фонтана (X = −25, Z = 14)
	local ring = k.decor("FountainPlaza", Vector3.new(0.06, 24, 24), CFrame.new(FOUNTAIN_POS.X, 0.03, FOUNTAIN_POS.Z) * CFrame.Angles(0, 0, math.rad(90)), MARBLE, Enum.Material.Marble)
	ring.Shape = Enum.PartType.Cylinder
	ring.CanQuery = false
	local innerRing = k.decor("FountainTrim", Vector3.new(0.07, 13.5, 13.5), CFrame.new(FOUNTAIN_POS.X, 0.035, FOUNTAIN_POS.Z) * CFrame.Angles(0, 0, math.rad(90)), GOLD, Enum.Material.Metal)
	innerRing.Shape = Enum.PartType.Cylinder
	innerRing.CanQuery = false

	-- Бордюрные углы вокруг фонтанного круга
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			k.solid("FountainCurb", Vector3.new(5.5, 0.42, 0.6), CFrame.lookAt(Vector3.new(FOUNTAIN_POS.X + sx * 9.2, 0.21, FOUNTAIN_POS.Z + sz * 9.2), FOUNTAIN_POS + Vector3.new(0, 0.21, 0)), STONE, Enum.Material.Concrete)
		end
	end

	-- Фонтан в западном саду
	k.place(Models.Fountain, CFrame.new(FOUNTAIN_POS), MapDecor.FountainStub):SetAttribute("MapObstacle", true)

	-- Газоны с бордюрами, деревьями и скамейками
	for _, x in { -24, 24 } do
		for _, z in { 3 } do
			k.decor("Lawn", Vector3.new(11, 0.14, 7), CFrame.new(x, 0.07, z), GRASS, Enum.Material.Grass).CanQuery = false
			for _, dz in { -3.65, 3.65 } do
				k.solid("LawnCurb", Vector3.new(11.6, 0.36, 0.4), CFrame.new(x, 0.18, z + dz), STONE, Enum.Material.Concrete)
			end
			for _, dx in { -5.65, 5.65 } do
				k.solid("LawnCurb", Vector3.new(0.4, 0.36, 7), CFrame.new(x + dx, 0.18, z), STONE, Enum.Material.Concrete)
			end
			autumnTree(k,CFrame.new(x,.14,z))
		end
	end

	-- Деревья у крыльев музея и южных углов
	for _, spot in { { -39, 5 }, { -39, 25 }, { -34, -31 }, { 34, -31 }, { -46, 35 }, { 15, 43 } } do
		autumnTree(k,CFrame.new(spot[1],0,spot[2]))
	end

	-- Скамейки вокруг фонтана и у дорожки
	for _, spec in {
		{ x = -15.5, z = 14, look = Vector3.new(1, 0, 0) },
		{ x = -11, z = 25, look = Vector3.new(1, 0, -0.4) },
		{ x = 11, z = 25, look = Vector3.new(-1, 0, -0.4) },
	} do
		local pos = Vector3.new(spec.x, 0, spec.z)
		k.place(Models.Bench, CFrame.lookAt(pos, pos + spec.look), k.bench)
	end
end

local function buildStreetLamp(kit: Kit, x: number, z: number)
	local k = kit.kit
	local lampCfg = Config.Hub.StreetLight
	k.solid("LampBase", Vector3.new(1.1, 0.9, 1.1), CFrame.new(x, 0.45, z), STEEL_DARK, Enum.Material.Metal)
	local post = k.solid("LampPost", Vector3.new(10.5, 0.42, 0.42), CFrame.new(x, 5.7, z) * CFrame.Angles(0, 0, math.rad(90)), STEEL_DARK, Enum.Material.Metal)
	post.Shape = Enum.PartType.Cylinder
	k.decor("LampCollar", Vector3.new(0.75, 0.3, 0.75), CFrame.new(x, 10.9, z), GOLD, Enum.Material.Metal)
	local globe = k.decor("LampGlobe", Vector3.new(1.15, 1.25, 1.15), CFrame.new(x, 11.65, z), lampCfg.Color, Enum.Material.Neon)
	globe.Shape = Enum.PartType.Ball
	k.decor("LampCap", Vector3.new(1.3, 0.25, 1.3), CFrame.new(x, 12.35, z), STEEL_DARK, Enum.Material.Metal)
	local light = Instance.new("PointLight")
	light.Range = lampCfg.Range
	light.Brightness = lampCfg.Brightness
	light.Color = lampCfg.Color
	light.Shadows = true
	light.Parent = globe
end

---------------------------------------------------------------- фасад музея

local function buildMuseumFacade(kit: Kit)
	local k = kit.kit
	local wallZ = -39

	-- Основное здание музея (X: -38..38, Z: -39..-52, высота 22)
	k.solid("MuseumBody", Vector3.new(76, 22, 13), CFrame.new(0, 11, -45.5), MARBLE_WARM, Enum.Material.Marble)
	k.decor("MuseumPlinth", Vector3.new(76.8, 3.6, 13.6), CFrame.new(0, 1.8, -45.5), STONE, Enum.Material.Concrete)
	k.decor("MuseumCornice", Vector3.new(78, 1.4, 14.4), CFrame.new(0, 22.4, -45.5), GOLD, Enum.Material.Metal)
	k.decor("MuseumRoof", Vector3.new(77, 1.2, 14), CFrame.new(0, 23.6, -45.5), STEEL_DARK, Enum.Material.Slate)

	-- Широкие ступени входа (6 ступеней от Y=0 до Y=3.6, Z = -30..-38)
	for i = 1, 6 do
		local h = i * 0.6
		local z = -30 - (i - 0.5) * 1.35
		k.decor("VelvetRunner",Vector3.new(8,.06,1.36),CFrame.new(0,h+.03,z),hex("952438"),Enum.Material.Fabric).CanQuery=false
		for _,side in {-1,1} do
			k.decor("StairBraid",Vector3.new(.2,.07,1.36),CFrame.new(3.85*side,h+.04,z),GOLD,Enum.Material.Metal).CanQuery=false
		end
		k.solid("MuseumStep", Vector3.new(32, h, 1.4), CFrame.new(0, h / 2, z), MARBLE, Enum.Material.Marble)
	end
	for _, sx in { -1, 1 } do
		k.solid("StepCheek", Vector3.new(1.6, 3.8, 8.6), CFrame.new(sx * 16.8, 1.9, -34.2), STONE, Enum.Material.Marble)
		local orb = k.decor("StepLantern", Vector3.new(1.2, 1.2, 1.2), CFrame.new(sx * 16.8, 4.4, -30.5), Config.Hub.StreetLight.Color, Enum.Material.Neon)
		orb.Shape = Enum.PartType.Ball
		local l = Instance.new("PointLight")
		l.Range = 18
		l.Brightness = 1.2
		l.Color = Config.Hub.StreetLight.Color
		l.Parent = orb
	end

	-- Портик: терраса на Y = 3.6 и 6 высоких мраморных колонн
	k.solid("PorticoDeck", Vector3.new(52, 3.6, 4.4), CFrame.new(0, 1.8, -36.8), MARBLE, Enum.Material.Marble)
	for _, x in { -22, -14, -7, 7, 14, 22 } do
		k.solid("ColumnBase", Vector3.new(2.8, 0.8, 2.8), CFrame.new(x, 4.0, -35.8), STONE, Enum.Material.Marble)
		local col = k.solid("MuseumColumn", Vector3.new(16.6, 2.1, 2.1), CFrame.new(x, 12.7, -35.8) * CFrame.Angles(0, 0, math.rad(90)), MARBLE, Enum.Material.Marble)
		col.Shape = Enum.PartType.Cylinder
		k.decor("ColumnCap", Vector3.new(2.9, 0.9, 2.9), CFrame.new(x, 21.4, -35.8), GOLD, Enum.Material.Metal)
	end

	-- Фронтон (классический треугольный портик) и вывеска NIGHT GUARD: MUSEUM
	k.solid("PorticoBeam", Vector3.new(54, 4.2, 4.8), CFrame.new(0, 23.9, -37), MARBLE_WARM, Enum.Material.Marble)
	for _, side in { -1, 1 } do
		local w = Instance.new("WedgePart")
		w.Name = "Pediment"
		w.Anchored = true
		w.Size = Vector3.new(4.8, 4.8, 27)
		w.Color = MARBLE
		w.Material = Enum.Material.Marble
		w.CFrame = CFrame.new(side * 13.5, 28.4, -37) * CFrame.Angles(0, side * math.rad(90), 0)
		w.Parent = kit.props
	end
	k.sign(Vector3.new(0, 23.9, -34.55), Vector3.new(0, 0, 1), 34, 3.4, "NIGHT GUARD: MUSEUM")

	local badge = k.decor("MuseumBadge", Vector3.new(0.35, 4.6, 4.6), CFrame.new(0, 27.6, -34.6) * CFrame.Angles(0, math.rad(90), 0), GOLD, Enum.Material.Metal)
	badge.Shape = Enum.PartType.Cylinder
	local star = k.decor("MuseumStar", Vector3.new(0.4, 4.1, 4.1), CFrame.new(0, 27.6, -34.5) * CFrame.Angles(0, math.rad(90), 0), NAVY)
	star.Shape = Enum.PartType.Cylinder
	for i=1,12 do
		local cf=CFrame.new(0,27.6,-34.18)*CFrame.Angles(0,0,i*math.pi/6)
		k.decor("Hour",Vector3.new(.12,.32,.09),cf*CFrame.new(0,1.75,0),WINDOW_WARM,Enum.Material.Neon)
	end
	for _,x in {-31,-24,24,31} do
		k.decor("Mullion",Vector3.new(.18,7.6,.2),CFrame.new(x,12.2,wallZ+.43),STEEL_DARK)
		for _,y in {10.8,13.6} do
			k.decor("Transom",Vector3.new(4.2,.15,.2),CFrame.new(x,y,wallZ+.43),STEEL_DARK)
		end
	end

	-- Двери музея (декоративные) и светящиеся окна крыльев
	k.decor("MuseumDoorFrame", Vector3.new(11.4, 10.6, 0.5), CFrame.new(0, 8.9, wallZ + 0.1), GOLD, Enum.Material.Metal)
	for _, side in { -1, 1 } do
		k.decor("MuseumDoorLeaf", Vector3.new(5.1, 10, 0.35), CFrame.new(side * 2.65, 8.6, wallZ + 0.2), WOOD_DARK, Enum.Material.Wood)
		k.decor("MuseumDoorGlow", Vector3.new(3.2, 6.2, 0.1), CFrame.new(side * 2.65, 9.2, wallZ + 0.36), WINDOW_WARM, Enum.Material.Neon)
		k.decor("MuseumDoorHandle", Vector3.new(0.25, 2.4, 0.25), CFrame.new(side * 0.55, 8.2, wallZ + 0.5), GOLD_BRIGHT, Enum.Material.Metal)
	end
	for _,x in {-19.6,19.6} do
		k.decor("Banner",Vector3.new(3.9,14,.2),CFrame.new(x,13,-38.5),NAVY,Enum.Material.Fabric)
		for _,y in {6.4,19.8} do
			k.decor("BannerBraid",Vector3.new(4,.36,.25),CFrame.new(x,y,-38.45),GOLD,Enum.Material.Metal)
		end
		k.decor("Crest",Vector3.new(2.1,2.1,.28),CFrame.new(x,13,-38.38)*CFrame.Angles(0,0,math.pi/4),GOLD,Enum.Material.Metal)
	end
	for _, x in { -31, -24, 24, 31 } do
		k.decor("MuseumWinFrame", Vector3.new(4.8, 8.2, 0.3), CFrame.new(x, 12.2, wallZ + 0.1), GOLD, Enum.Material.Metal)
		k.decor("MuseumWinGlow", Vector3.new(4.1, 7.5, 0.15), CFrame.new(x, 12.2, wallZ + 0.22), WINDOW_WARM, Enum.Material.Neon)
	end
end

---------------------------------------------------------------- фасады домов по периметру и невидимые стены

local BUILDING_COLORS = { hex("9C5E48"), hex("8B7D6B"), hex("5C6B7E"), hex("A68B6B"), hex("6E5850") }

local function buildCityBlock(kit: Kit, center: Vector3, facing: Vector3, width: number, height: number, seed: number)
	local k = kit.kit
	local depth = 12
	local look = CFrame.lookAt(center, center + facing)
	local color = BUILDING_COLORS[(seed - 1) % #BUILDING_COLORS + 1]
	k.solid("Facade", Vector3.new(width, height, depth), look * CFrame.new(0, height / 2, depth / 2), color, Enum.Material.Brick)
	k.decor("FacadeCornice", Vector3.new(width + 0.8, 1.1, depth + 0.6), look * CFrame.new(0, height + 0.4, depth / 2), STONE, Enum.Material.Concrete)
	k.decor("FacadeTrim", Vector3.new(width + 0.4, 4.5, 0.4), look * CFrame.new(0, 2.25, 0.1), STONE_DARK, Enum.Material.Concrete)
	local cols = math.max(2, math.floor(width / 6))
	local rows = math.max(2, math.floor((height - 7) / 6))
	for row = 1, rows do
		for col = 1, cols do
			local wx = (col - (cols + 1) / 2) * (width / (cols + 0.4))
			local wy = 6 + (row - 0.5) * 5.6
			if wy < height - 2 then
				local lit = ((row * 3 + col + seed) % 3) ~= 0
				k.decor("WinFrame", Vector3.new(2.5, 3.3, 0.18), look * CFrame.new(wx, wy, -0.05), STONE, Enum.Material.Concrete)
				k.decor("WinPane", Vector3.new(2.1, 2.9, 0.1), look * CFrame.new(wx, wy, -0.11), if lit then WINDOW_WARM else NAVY_DARK, if lit then Enum.Material.Neon else Enum.Material.Glass)
			end
		end
	end
end

local function buildPerimeter(kit: Kit)
	-- Западная и восточная улицы (X = ±62)
	for index, z in { -28, -4, 20, 42 } do
		buildCityBlock(kit, Vector3.new(-62, 0, z), Vector3.new(1, 0, 0), 22, 22 + (index % 3) * 4, index)
		buildCityBlock(kit, Vector3.new(62, 0, z), Vector3.new(-1, 0, 0), 22, 24 + ((index + 1) % 3) * 4, index + 2)
	end
	-- Южная сторона за точкой появления (Z = +50)
	for index, x in { -46, -22, 22, 46 } do
		buildCityBlock(kit, Vector3.new(x, 0, 50), Vector3.new(0, 0, -1), 22, 22 + (index % 2) * 5, index + 4)
	end
	-- Южная декоративная арка входа на площадь (X = 0, Z = 50)
	local k = kit.kit
	for _, sx in { -1, 1 } do
		k.solid("GatePillar", Vector3.new(3.2, 15, 3.2), CFrame.new(sx * 9, 7.5, 50), MARBLE_WARM, Enum.Material.Marble)
		k.decor("GateCap", Vector3.new(3.8, 1, 3.8), CFrame.new(sx * 9, 15.4, 50), GOLD, Enum.Material.Metal)
	end
	k.solid("GateArch", Vector3.new(22, 3.4, 3.2), CFrame.new(0, 14.5, 50), NAVY, Enum.Material.Concrete)
	k.solid("GateFence", Vector3.new(16, 1.5, .8), CFrame.new(0,.75,51), STEEL_DARK, Enum.Material.Metal)
	for x=-7,7 do
		k.decor("GateBar",Vector3.new(.12,9,.12),CFrame.new(x,6,51),STEEL_DARK,Enum.Material.Metal)
	end
	k.decor("CityLane",Vector3.new(38,.2,10),CFrame.new(0,-.1,59),ASPHALT,Enum.Material.Slate)
	k.decor("StreetWall",Vector3.new(46,18,1),CFrame.new(0,9,65),NAVY)
	for x=-20,20,4 do
		for _,y in {5,12} do
			k.decor("ArcadeWindow",Vector3.new(2.2,4,.15),CFrame.new(x,y,64.4),WINDOW_WARM,Enum.Material.Neon)
		end
	end
	k.sign(Vector3.new(0, 14.5, 48.3), Vector3.new(0, 0, -1), 16, 2.2, "MUSEUM PLAZA")

	-- Северные крылья слева и справа от музея (Z = -40)
	buildCityBlock(kit, Vector3.new(-50, 0, -40), Vector3.new(0, 0, 1), 22, 26, 7)
	buildCityBlock(kit, Vector3.new(50, 0, -40), Vector3.new(0, 0, 1), 22, 26, 8)

	-- Невидимые стены по периметру: за дома не выйти
	local wallH = 42
	for _, w in {
		{ Vector3.new(1.5, wallH, 102), CFrame.new(-PLAZA_X - 0.5, wallH / 2, 0) },
		{ Vector3.new(1.5, wallH, 102), CFrame.new(PLAZA_X + 0.5, wallH / 2, 0) },
		{ Vector3.new(124, wallH, 1.5), CFrame.new(0, wallH / 2, PLAZA_MAX_Z + 0.8) },
		{ Vector3.new(124, wallH, 1.5), CFrame.new(0, wallH / 2, -39.5) },
	} do
		partIn(kit.props, "InvisibleBoundary", w[1], w[2], STONE, nil, { transparency = 1, shadow = false, query = false })
	end
end

---------------------------------------------------------------- две полицейские машины

local function buildPoliceCar(parent: Instance, name: string, cframe: CFrame)
	local model = Instance.new("Model")
	model.Name = name
	local function add(pName: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, collide: boolean?, shape: Enum.PartType?, transparency: number?): Part
		return partIn(model, pName, size, cframe * offset, color, material, { collide = collide, shape = shape, transparency = transparency })
	end
	-- Кузов (перед в −Z)
	add("Chassis", Vector3.new(5.4, 1.4, 11.4), CFrame.new(0, 1.3, 0), hex("171C28"))
	add("Doors", Vector3.new(5.46, 1.3, 4.6), CFrame.new(0, 1.32, 0.2), hex("F4F6FA"), nil, false)
	add("Cabin", Vector3.new(5.0, 1.45, 5.4), CFrame.new(0, 2.7, 0.4), hex("F4F6FA"))
	add("Windshield", Vector3.new(4.6, 1.15, 0.2), CFrame.new(0, 2.65, -2.28) * CFrame.Angles(math.rad(-22), 0, 0), hex("7FA8CC"), Enum.Material.Glass, false, nil, 0.35)
	add("RearGlass", Vector3.new(4.6, 1.1, 0.2), CFrame.new(0, 2.65, 3.08) * CFrame.Angles(math.rad(22), 0, 0), hex("7FA8CC"), Enum.Material.Glass, false, nil, 0.35)
	add("Bumper", Vector3.new(5.6, 0.55, 0.5), CFrame.new(0, 0.85, -5.85), STEEL_DARK, Enum.Material.Metal)
	-- Фары, стоп-сигналы, колёса
	for _, sx in { -1.9, 1.9 } do
		add("Headlight", Vector3.new(0.95, 0.45, 0.12), CFrame.new(sx, 1.45, -5.72), WINDOW_WARM, Enum.Material.Neon, false)
		add("Taillight", Vector3.new(0.95, 0.42, 0.12), CFrame.new(sx, 1.45, 5.72), RED, Enum.Material.Neon, false)
		for _, sz in { -3.5, 3.5 } do
			add("Wheel", Vector3.new(0.7, 1.9, 1.9), CFrame.new(sx * 1.42, 0.95, sz), hex("15171E"), Enum.Material.Rubber, true, Enum.PartType.Cylinder)
		end
	end
	-- Мигалки на крыше (анимирует клиент HubPads.client)
	add("LightbarBase", Vector3.new(2.8, 0.16, 0.7), CFrame.new(0, 3.5, 0.2), STEEL_DARK, Enum.Material.Metal, false)
	for _, spec in { { "FlashRed", -0.85, hex("FF3030") }, { "FlashBlue", 0.85, hex("2B8CFF") } } do
		local lamp = add(spec[1], Vector3.new(1.1, 0.36, 0.64), CFrame.new(spec[2], 3.74, 0.2), spec[3], Enum.Material.Neon, false)
		local light = Instance.new("PointLight")
		light.Range = Config.Hub.PoliceFlash.Range
		light.Brightness = 0
		light.Color = spec[3]
		light.Parent = lamp
	end
	for _, side in { -1, 1 } do
		local plate = add("SideTag", Vector3.new(0.05, 0.7, 3.4), CFrame.new(side * 2.75, 1.35, 0.2) * CFrame.Angles(0, side * math.rad(90), 0), hex("F4F6FA"), nil, false)
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.Parent = plate
		local lbl = Instance.new("TextLabel")
		lbl.BackgroundTransparency = 1
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.Font = Enum.Font.FredokaOne
		lbl.TextScaled = true
		lbl.TextColor3 = NAVY_DARK
		lbl.Text = "POLICE"
		lbl.Parent = gui
	end
	model.Parent = parent
end

---------------------------------------------------------------- 4 фургона охраны (S2)

local function buildGuardVan(kit: Kit, folder: Folder, index: number, cframe: CFrame): Model
	local k = kit.kit
	local settings = Config.Hub
	local openAngle = math.rad(settings.Van.DoorOpenAngle)

	local van = Instance.new("Model")
	van.Name = MapSchema.TeamPadPrefix .. index
	van:SetAttribute(PadAttr.Index, index)
	van:SetAttribute(PadAttr.Team, "")
	van:SetAttribute(PadAttr.Access, "Everyone")
	van:SetAttribute(PadAttr.Seats, settings.DefaultSeats)
	van:SetAttribute(PadAttr.Difficulty, Config.DifficultyLevels.Default)
	van:SetAttribute(PadAttr.Mode, "New")
	van:SetAttribute(PadAttr.SaveNight, 0)
	van:SetAttribute(PadAttr.EndsAt, 0)
	van:SetAttribute(PadAttr.State, GameState.PadState.Open)
	van:SetAttribute(PadAttr.Message, "")

	local function add(pName: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, collide: boolean?, shape: Enum.PartType?, transparency: number?): Part
		return partIn(van, pName, size, cframe * offset, color, material, { collide = collide, shape = shape, transparency = transparency })
	end

	-- Светящаяся разметка парковочного места на асфальте (окрашивается клиентом по статусу команды)
	local padGlow = partIn(van, "PadGlow", Vector3.new(8.6, 0.08, 15.2), cframe * CFrame.new(0, 0.05, 0), settings.Color, Enum.Material.Neon, { collide = false, query = false, shadow = false, transparency = 0.25 })
	-- Пол и шасси (перед фургона — в −Z, задние двери — в +Z)
	add("Chassis", Vector3.new(7.0, 0.6, 13.6), CFrame.new(0, 1.0, 0), STEEL_DARK, Enum.Material.Metal)
	add("CabinFloor", Vector3.new(7.2, 0.3, 9.6), CFrame.new(0, 1.4, 2.2), hex("242936"), Enum.Material.DiamondPlate)
	-- Кабина водителя (−Z: −6.8..-2.6)
	add("Hood", Vector3.new(7.2, 2.2, 2.3), CFrame.new(0, 2.4, -5.65), NAVY)
	add("CabWall", Vector3.new(7.2, 2.8, 0.5), CFrame.new(0, 2.7, -2.7), NAVY)
	add("CabRoof", Vector3.new(7.2, 0.4, 2.4), CFrame.new(0, 6.2, -3.6), NAVY)
	add("Windshield", Vector3.new(6.6, 2.1, 0.2), CFrame.new(0, 4.65, -4.65) * CFrame.Angles(math.rad(-14), 0, 0), hex("7FA8CC"), Enum.Material.Glass, false, nil, 0.35)
	add("Grille", Vector3.new(4.2, 1.1, 0.15), CFrame.new(0, 2.3, -6.82), CHROME, Enum.Material.Metal, false)
	add("FrontBumper", Vector3.new(7.6, 0.6, 0.45), CFrame.new(0, 1.15, -6.95), STEEL_DARK, Enum.Material.Metal)
	add("RearBumper", Vector3.new(7.6, 0.5, 0.4), CFrame.new(0, 1.1, 7.1), STEEL_DARK, Enum.Material.Metal)

	-- Боковые стены салона с окнами (чтобы было видно сидящих игроков)
	for _, side in { -1, 1 } do
		add("WallLow", Vector3.new(0.36, 2.2, 9.6), CFrame.new(side * 3.5, 2.6, 2.2), NAVY)
		add("Stripe", Vector3.new(0.4, 0.36, 9.6), CFrame.new(side * 3.52, 2.8, 2.2), GOLD, Enum.Material.Metal, false)
		add("WallTop", Vector3.new(0.36, 1.1, 9.6), CFrame.new(side * 3.5, 6.05, 2.2), NAVY)
		add("Window", Vector3.new(0.14, 1.8, 8.2), CFrame.new(side * 3.5, 4.6, 2.2), hex("8CB4D8"), Enum.Material.Glass, false, nil, 0.45)
		add("RearPost", Vector3.new(0.45, 5.2, 0.45), CFrame.new(side * 3.5, 4.0, 6.8), NAVY)
		-- Номер и надпись на борту
		local sideSign = add("SideLivery", Vector3.new(0.06, 1.1, 5.6), CFrame.new(side * 3.71, 2.0, 2.2) * CFrame.Angles(0, side * math.rad(90), 0), NAVY_DARK, nil, false)
		k.textOn(sideSign, Enum.NormalId.Front, ("NIGHT GUARD • VAN %d"):format(index), GOLD, 0)
	end

	-- Крыша салона (PrimaryPart и опора таблички) + светящаяся балка на крыше
	for _,side in {-1,1} do
		for _,z in {-1,1.6,4.2} do
			add("WindowRail",Vector3.new(.18,1.9,.14),CFrame.new(side*3.56,4.6,z),GOLD,Enum.Material.Metal,false)
		end
		add("CoachLine",Vector3.new(.12,.17,9.5),CFrame.new(side*3.63,3.48,2.2),GOLD,Enum.Material.Metal,false)
		add("Marker",Vector3.new(.45,.18,.32),CFrame.new(side*3,6.5,-4.49),WINDOW_WARM,Enum.Material.Neon,false)
	end
	local roof = add("Roof", Vector3.new(7.4, 0.4, 9.8), CFrame.new(0, 6.8, 2.2), NAVY)
	van.PrimaryPart = roof
	local lightbar = add("Lightbar", Vector3.new(4.2, 0.45, 0.9), CFrame.new(0, 6.62, -3.5), settings.Color, Enum.Material.Neon, false)
	local glow = Instance.new("PointLight")
	glow.Range = settings.LightRange
	glow.Brightness = settings.LightBrightness
	glow.Color = settings.Color
	glow.Parent = lightbar
	local vanTag = add("VanPlate", Vector3.new(2.8, 0.9, 0.15), CFrame.new(0, 7.35, -3.5), NAVY_DARK, nil, false)
	k.textOn(vanTag, Enum.NormalId.Front, ("VAN %d"):format(index), GOLD, 0)

	-- Фары и колёса
	for _, sx in { -2.4, 2.4 } do
		add("Headlight", Vector3.new(1.1, 0.55, 0.15), CFrame.new(sx, 2.35, -6.82), WINDOW_WARM, Enum.Material.Neon, false)
		add("Taillight", Vector3.new(0.7, 0.6, 0.15), CFrame.new(sx * 1.32, 2.3, 7.04), RED, Enum.Material.Neon, false)
		for _, sz in { -4.4, 4.2 } do
			add("Wheel", Vector3.new(0.85, 2.4, 2.4), CFrame.new(sx * 1.48, 1.2, sz), hex("15171E"), Enum.Material.Rubber, true, Enum.PartType.Cylinder)
		end
	end

	-- 5 мест (Seat) вдоль левой и правой скамьи внутри салона (CanTouch = false: садятся только через окно фургона, этап 11)
	local seatsFolder = Instance.new("Folder")
	seatsFolder.Name = "Seats"
	seatsFolder.Parent = van
	local seatSpecs = {
		{ pos = Vector3.new(-2.1, 2.0, -0.4), yaw = -math.pi / 2 },
		{ pos = Vector3.new(-2.1, 2.0, 2.4), yaw = -math.pi / 2 },
		{ pos = Vector3.new(-2.1, 2.0, 5.2), yaw = -math.pi / 2 },
		{ pos = Vector3.new(2.1, 2.0, 0.6), yaw = math.pi / 2 },
		{ pos = Vector3.new(2.1, 2.0, 3.8), yaw = math.pi / 2 },
	}
	for seatIndex, spec in seatSpecs do
		local seat = Instance.new("Seat")
		seat.Name = "Seat" .. seatIndex
		seat.Anchored = true
		seat.CanCollide = false
		seat.CanTouch = false
		seat.CanQuery = false
		seat.Size = Vector3.new(2.0, 0.45, 2.0)
		seat.Color = STEEL_DARK
		seat.Material = Enum.Material.Fabric
		seat.CFrame = cframe * CFrame.new(spec.pos) * CFrame.Angles(0, spec.yaw, 0)
		seat.Parent = seatsFolder
	end

	-- Задние распашные двери (DoorLeft / DoorRight) — по умолчанию открыты наружу
	for _, spec in {
		{ name = "DoorLeft", hingeX = -3.45, offset = 1.7, angle = -openAngle },
		{ name = "DoorRight", hingeX = 3.45, offset = -1.7, angle = openAngle },
	} do
		local hinge = cframe * CFrame.new(spec.hingeX, 4.0, 7.0)
		local doorCF = hinge * CFrame.Angles(0, spec.angle, 0) * CFrame.new(spec.offset, 0, 0)
		partIn(van, spec.name, Vector3.new(3.35, 4.9, 0.25), doorCF, NAVY, Enum.Material.Metal, { collide = false })
	end

	-- Этап 11, U3 (решение 133): светящийся барьер вокруг фургона — 4 стенки и крыша, внутрь не зайти.
	-- Касание барьера открывает окно VAN / JOIN (PadService). Стенка со стороны площади (перед фургона, к дорожкам)
	-- виднее остальных: к ней подходят игроки.
	local barrier = settings.Barrier
	local barrierFolder = Instance.new("Folder")
	barrierFolder.Name = "Barrier"
	barrierFolder.Parent = van
	local length = barrier.Back - barrier.Front
	local midZ = (barrier.Back + barrier.Front) / 2
	local width = barrier.HalfWidth * 2
	for _, spec in {
		{ "BarrierBack", Vector3.new(width, barrier.Height, 0.4), CFrame.new(0, barrier.Height / 2, barrier.Back), barrier.SideTransparency },
		{ "BarrierFront", Vector3.new(width, barrier.Height, 0.4), CFrame.new(0, barrier.Height / 2, barrier.Front), barrier.Transparency },
		{ "BarrierLeft", Vector3.new(0.4, barrier.Height, length), CFrame.new(-barrier.HalfWidth, barrier.Height / 2, midZ), barrier.SideTransparency },
		{ "BarrierRight", Vector3.new(0.4, barrier.Height, length), CFrame.new(barrier.HalfWidth, barrier.Height / 2, midZ), barrier.SideTransparency },
		{ "BarrierRoof", Vector3.new(width, 0.4, length), CFrame.new(0, barrier.Height, midZ), barrier.SideTransparency },
	} do
		local wall = partIn(barrierFolder, spec[1] :: string, spec[2] :: Vector3, cframe * (spec[3] :: CFrame), barrier.Color, Enum.Material.ForceField, {
			collide = true,
			query = false,
			shadow = false,
			transparency = spec[4] :: number,
		})
		wall.CanTouch = true
	end

	-- Точка выхода за барьером со стороны площади (выпрыгнул с сиденья или LEAVE)
	local exitPoint = partIn(van, "ExitPoint", Vector3.new(1, 1, 1), cframe * CFrame.new(0, 2.5, barrier.Front - barrier.ExitBehind), GOLD, nil, { collide = false, query = false, shadow = false, transparency = 1 })
	exitPoint.CanTouch = false

	-- Ссылка на PadGlow нужна клиенту (уже внутри van под именем PadGlow)
	padGlow:SetAttribute("BaseTransparency", padGlow.Transparency)
	van.Parent = folder
	return van
end

local function buildVans(kit: Kit, map: Folder): { Model }
	local folder = Instance.new("Folder")
	folder.Name = MapSchema.TeamPads
	folder.Parent = map
	local vans: { Model } = {}
	for index = 1, Config.Hub.Pads do
		local x = VAN_X[index] or ((index - 2.5) * 16)
		local pos = Vector3.new(x, 0, VAN_Z)
		-- Перед фургона смотрит на юг (+Z), задние открытые двери — к бордюру музея
		local cf = CFrame.lookAt(pos, pos + Vector3.new(0, 0, 1))
		table.insert(vans, buildGuardVan(kit, folder, index, cf))
	end
	return vans
end

---------------------------------------------------------------- светящиеся дорожки к фургонам (S2)

local function buildGuideStrip(kit: Kit, a: Vector3, b: Vector3, chevrons: boolean)
	local k = kit.kit
	local color = Config.Hub.GuideColor
	local flat = b - a
	local length = flat.Magnitude
	if length < 0.5 then
		return
	end
	local dir = flat.Unit
	local strip = k.decor("GuideStrip", Vector3.new(0.55, 0.05, length), CFrame.lookAt((a + b) / 2, b), color, Enum.Material.Neon)
	strip.CanQuery = false
	strip.CastShadow = false
	strip.Transparency = 0.2
	if not chevrons then
		return
	end
	for d = 2.5, length - 1.5, 4 do
		local point = a + dir * d
		for _, side in { -1, 1 } do
			local arm = k.decor("GuideChevron", Vector3.new(0.28, 0.05, 1.1), CFrame.lookAt(point, point + dir) * CFrame.new(side * 0.4, 0, 0.25) * CFrame.Angles(0, -side * math.rad(40), 0), color, Enum.Material.Neon)
			arm.CanQuery = false
			arm.CastShadow = false
			arm.Transparency = 0.32
		end
	end
end

local function buildGuides(kit: Kit)
	local y = 0.06
	buildGuideStrip(kit, Vector3.new(0,y+.035,27.6),Vector3.new(0,y+.035,-1.5),true)
	buildGuideStrip(kit, Vector3.new(VAN_X[1], y, -1.5), Vector3.new(VAN_X[4], y, -1.5), false)
	for _, vx in VAN_X do
		buildGuideStrip(kit, Vector3.new(vx, y, -1.5), Vector3.new(vx, y, -8.8), true)
	end
end

---------------------------------------------------------------- доски рекордов, памятка, награды в мире, ларьки, CLASS SHOP

local function buildHallOfFame(kit: Kit, map: Folder)
	local k = kit.kit
	local colors = k.colors
	local width, height = 10.5, 7.8
	local y = 6.8
	for _, spec in {
		{ x = -38, z = 44, name = MapSchema.LeaderboardAllTime, header = "HALL OF FAME", glow = GOLD_BRIGHT },
		{ x = -25, z = 44, name = MapSchema.LeaderboardWeekly, header = "WEEKLY RECORDS", glow = CYAN },
		{ x = -12, z = 44, name = MapSchema.LeaderboardArrests, header = "TOP GUARDS", glow = GOLD_BRIGHT },
	} do
		local center = Vector3.new(spec.x, y, spec.z)
		local look = CFrame.lookAt(center, center + Vector3.new(0, 0, -1))
		k.decor("BoardFrame", Vector3.new(width + 0.8, height + 0.8, 0.3), look * CFrame.new(0, 0, 0.05), colors.Gold, Enum.Material.Metal)
		k.decor("BoardBack", Vector3.new(width + 0.8, height + 0.8, 0.2), look * CFrame.new(0, 0, 0.3), NAVY_DARK)
		-- Светящиеся неоновые полосы по краю большой доски, чтобы доски выделялись у точки появления
		for _, sy in { -1, 1 } do
			k.decor("BoardNeonH", Vector3.new(width + 0.9, 0.16, 0.18), look * CFrame.new(0, sy * (height / 2 + 0.36), -0.05), spec.glow, Enum.Material.Neon).CastShadow = false
		end
		for _, sx in { -1, 1 } do
			k.decor("BoardNeonV", Vector3.new(0.16, height + 0.8, 0.18), look * CFrame.new(sx * (width / 2 + 0.36), 0, -0.05), spec.glow, Enum.Material.Neon).CastShadow = false
		end
		local board = kit.part(map, spec.name, Vector3.new(width, height, 0.2), look * CFrame.new(0, 0, -0.15), NAVY_DARK)
		board.CanCollide = false
		board.CastShadow = false
		local light = Instance.new("PointLight")
		light.Range = 16
		light.Brightness = 0.85
		light.Color = spec.glow
		light.Parent = board
		for _, dx in { -width / 2 + 1.1, width / 2 - 1.1 } do
			k.solid("BoardLeg", Vector3.new(0.5, y, 0.5), look * CFrame.new(dx, -y / 2, 0.55), STEEL_DARK, Enum.Material.Metal)
		end
		k.decor("BoardFoot", Vector3.new(width - 1, 0.3, 1.6), look * CFrame.new(0, -y + 0.15, 0.55), STEEL_DARK, Enum.Material.Metal)
		k.sign((look * CFrame.new(0, height / 2 + 1.25, -0.1)).Position, look.LookVector, 9.6, 1.35, spec.header)
	end
	local trophy = k.place(Models.Trophy, CFrame.lookAt(Vector3.new(-5, 0, 43), Vector3.new(0, 0, SPAWN.Z)), TROPHY_STUB)
	labelOnPart(kit, trophy, "PlaqueFace", "BEST SHIFT\nTROPHY", GOLD, Enum.Font.FredokaOne, 0.3)
	labelOnPart(kit, trophy, "PlinthTag", "#1 GUARD TEAM", NAVY_DARK, Enum.Font.GothamBold, 0.5)
end

local function buildNoticeBoard(kit: Kit)
	local k = kit.kit
	local pos = Vector3.new(5, 0.4, 45)
	local look = CFrame.lookAt(pos + Vector3.new(0, 2.0, 0), Vector3.new(0, 2.4, SPAWN.Z))
	local base = CFrame.lookAt(pos, Vector3.new(0, pos.Y, SPAWN.Z))
	-- На стойках рядом со спавном (лицом к появляющимся игрокам)
	for _, dx in { -2.4, 2.4 } do
		k.solid("NoticePost", Vector3.new(0.35, 3.6, 0.35), base * CFrame.new(dx, 1.4, 0), WOOD_DARK, Enum.Material.Wood)
	end
	local notice = k.place(Models.NoticeBoard, look, NOTICE_STUB, false)
	local paper = notice:FindFirstChild("Paper", true)
	if paper and paper:IsA("BasePart") then
		local gui = k.surfaceGui(paper, Enum.NormalId.Front, 60, 1)
		local lines = {
			"PLAZA GUIDE",
			"1. Choose PLAY or visit the green ROOMS circle.",
			"2. Visit the east pavilion to try all 15 outfits.",
			"3. Jump to exit a van. First guard leads: START NOW or LEAVE.",
			"4. Collect daily gifts in the fountain garden.",
		}
		for index, value in lines do
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.Position = UDim2.fromScale(0.06, if index == 1 then 0.04 else 0.08 + index * 0.17)
			label.Size = UDim2.fromScale(0.88, if index == 1 then 0.2 else 0.16)
			label.Font = if index == 1 then Enum.Font.FredokaOne else Enum.Font.GothamBold
			label.TextScaled = true
			label.TextWrapped = true
			label.TextXAlignment = if index == 1 then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left
			label.TextColor3 = if index == 1 then hex("8C2A2A") else NAVY
			label.Text = value
			label.Parent = gui
		end
	end
	labelOnPart(kit, notice, "NoteHeader", "SHIFT BOARD", NAVY_DARK, Enum.Font.FredokaOne, 0.8)
	labelOnPart(kit, notice, "NoteYellow", "CHECK\nCAMERAS!", NAVY, Enum.Font.GothamBold, 0.9)
	labelOnPart(kit, notice, "NotePink", "TEAM UP\nIN VANS!", hex("8C2A2A"), Enum.Font.GothamBold, 0.9)
end

local function makeWorldPrompt(parent: Instance, name: string, action: string, object: string): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = name
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.KeyboardKeyCode = Config.Keys.Action
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = Config.Hub.WorldPromptDistance
	prompt.RequiresLineOfSight = false
	prompt.Parent = parent
	return prompt
end

local function buildPromenade(kit: Kit)
	local k = kit.kit
	local V, CF = Vector3.new, CFrame.new
	local function detail(name, size, frame, color, material)
		local part = k.decor(name,size,frame,color,material)
		part.CanQuery = false
		return part
	end
	local function disc(x,z,y,d,color,material)
		local p = detail("Medallion",V(.055,d,d),CF(x,y,z)*CFrame.Angles(0,0,math.pi/2),color,material)
		p.Shape = Enum.PartType.Cylinder
	end
	for i,color in {GOLD,CYAN,NAVY,CYAN,hex("156973")} do
		disc(0,SPAWN.Z,.07+i*.024,({12,11.5,11,9.7,9.42})[i],color,if color==CYAN then Enum.Material.Neon else Enum.Material.Marble)
	end
	for i=0,7 do
		local cf = CF(0,.23,SPAWN.Z)*CFrame.Angles(0,i*math.pi/4,0)*CF(0,0,3.15)
		detail("Compass",V(.63,.04,1.4),cf*CFrame.Angles(0,math.pi/4,0),GOLD_BRIGHT,Enum.Material.Metal)
	end
	for _,side in {-1,1} do
		for z=1,26,5 do
			detail("Inlay",V(.85,.05,.85),CF(side*4.5,.076,z)*CFrame.Angles(0,math.pi/4,0),GOLD,Enum.Material.Metal)
		end
		for _,z in {7,19} do
			local x=side*8.5
			detail("HedgeRim",V(2.5,.55,6),CF(x,.27,z),MARBLE,Enum.Material.Marble)
			detail("Hedge",V(2.3,.79,5.8),CF(x,.72,z),hex("365841"),Enum.Material.Grass)
			for j=-2,2 do
				detail("Blossom",V(.94,.65,1.1),CF(x+(j%2-.5)*.68,1.13,z+j),j%2==0 and hex("F18586") or hex("FFCF75"),Enum.Material.SmoothPlastic).Shape=Enum.PartType.Ball
			end
		end
	end
	for i,x in VAN_X do
		local tile=detail("BayNumber",V(3.2,.06,3.2),CF(x,.125,-3.7),NAVY,Enum.Material.Slate)
		k.textOn(tile,Enum.NormalId.Top,tostring(i),GOLD_BRIGHT,1)
		for _,s in {-1,1} do
			detail("BayStripe",V(.16,.05,17),CF(x+s*5,.08,VAN_Z),MARBLE,Enum.Material.SmoothPlastic)
		end
	end
	k.sign(V(0,7,-24),V(0,0,1),10,1.8,"DEPARTURES",GOLD_BRIGHT,NAVY)
	for _,x in {-4.85,4.85} do
		detail("SignPost",V(.23,7,.23),CF(x,3.5,-24),GOLD,Enum.Material.Metal)
	end
	-- A west-facing vanity beside the class pavilion. Keep the east aisle open.
	local base = CF(32,0,14)*CFrame.Angles(0,math.pi/2,0)
	local function vanity(name,x,y,z,w,h,d,color,material)
		return detail(name,V(w,h,d),base*CF(x,y,z),color,material)
	end
	vanity("MirrorFrame",0,4.5,0,8,9,.52,GOLD,Enum.Material.Metal)
	vanity("MirrorGlass",0,4.5,-.3,7.45,8.5,.16,hex("78BACA"),Enum.Material.Glass)
	for _,s in {-1,1} do
		for j=1,6 do
			vanity("Pearl",s*3.56,j*1.33,-.48,.36,.36,.36,hex("FFE5A9"),Enum.Material.Neon).Shape=Enum.PartType.Ball
		end
		vanity("Wing",s*4.45,4.55,0,1,9.1,1,NAVY,Enum.Material.Marble)
		vanity("Capital",s*4.45,9,0,1.4,.5,1.4,GOLD,Enum.Material.Metal)
	end
	k.solid("MirrorBacking",V(.42,8,7.8),CF(32,4,14),NAVY,Enum.Material.Wood)
	disc(28,14,.07,6.9,GOLD,Enum.Material.Metal)
	disc(28,14,.1,6.45,hex("852B43"),Enum.Material.Fabric)
	k.sign(V(31.8,10,14),V(-1,0,0),10.5,1.85,"FITTING ROOM",MARBLE,NAVY)
	local anchor=vanity("FittingPoint",0,3,-.55,.25,.25,.25,CYAN,Enum.Material.Neon)
	makeWorldPrompt(anchor,"OutfitMirror","Try outfits","Fitting room").MaxActivationDistance=9
	for i=0,19 do
		detail("Scallop",V(1.3,.78,2),CF(42.9,10.03,-2+i*2)*CFrame.Angles(0,0,.31),i%2==0 and GOLD or NAVY,Enum.Material.Fabric)
	end
end

local function buildWorldRewards(kit: Kit, map: Folder)
	local k = kit.kit
	local world = Instance.new("Folder")
	world.Name = MapSchema.HubWorld
	world.Parent = map

	-- 1. Сундук ежедневного подарка (подошёл -> открылось окно GIFTS)
	local chestModel = Instance.new("Model")
	chestModel.Name = MapSchema.GiftChest
	local chestCF = CFrame.lookAt(Vector3.new(-31, 0, 27), Vector3.new(-31, 0, 37))
	local chestPad = partIn(chestModel, "Pad", Vector3.new(5.4, 0.08, 5.4), chestCF * CFrame.new(0, 0.04, 0), CYAN, Enum.Material.Neon, { collide = false, query = false, shadow = false, transparency = 0.28 })
	partIn(chestModel, "Pedestal", Vector3.new(3.0, 0.7, 2.5), chestCF * CFrame.new(0, 0.35, 0), NAVY)
	partIn(chestModel, "PedestalTrim", Vector3.new(3.2, 0.14, 2.7), chestCF * CFrame.new(0, 0.72, 0), GOLD, Enum.Material.Metal, { collide = false })
	partIn(chestModel, "ChestBody", Vector3.new(2.4, 1.15, 1.7), chestCF * CFrame.new(0, 1.35, 0), WOOD, Enum.Material.Wood)
	partIn(chestModel, "ChestLid", Vector3.new(2.46, 0.6, 1.76), chestCF * CFrame.new(0, 2.22, 0), WOOD_DARK, Enum.Material.Wood)
	partIn(chestModel, "ChestSeam", Vector3.new(2.48, 0.12, 1.78), chestCF * CFrame.new(0, 1.9, 0), CYAN, Enum.Material.Neon, { collide = false, shadow = false })
	for _, sx in { -0.8, 0.8 } do
		partIn(chestModel, "ChestBand", Vector3.new(0.22, 1.78, 1.8), chestCF * CFrame.new(sx, 1.66, 0), GOLD_BRIGHT, Enum.Material.Metal, { collide = false })
	end
	partIn(chestModel, "ChestLock", Vector3.new(0.45, 0.55, 0.16), chestCF * CFrame.new(0, 1.82, -0.92), GOLD_BRIGHT, Enum.Material.Neon, { collide = false })
	local chestLight = Instance.new("PointLight")
	chestLight.Range = 12
	chestLight.Brightness = 0.9
	chestLight.Color = CYAN
	chestLight.Parent = chestPad
	makeWorldPrompt(chestPad, "GiftPrompt", "Open gifts", "Daily Gift Chest")
	chestModel.PrimaryPart = chestPad
	chestModel.Parent = world
	k.sign((chestCF * CFrame.new(0, 3.6, 0)).Position, chestCF.LookVector, 4.6, 1.15, "DAILY GIFTS", GOLD_BRIGHT, NAVY_DARK)

	-- 2. Доска ежедневных заданий (подошёл -> открылось окно QUESTS)
	local questModel = Instance.new("Model")
	questModel.Name = MapSchema.QuestBoard
	local questCF = CFrame.lookAt(Vector3.new(-20, 0, 27), Vector3.new(-20, 0, 37))
	local questPad = partIn(questModel, "Pad", Vector3.new(5.4, 0.08, 5.4), questCF * CFrame.new(0, 0.04, 0), GOLD_BRIGHT, Enum.Material.Neon, { collide = false, query = false, shadow = false, transparency = 0.28 })
	for _, sx in { -1.9, 1.9 } do
		partIn(questModel, "QuestPost", Vector3.new(0.32, 3.4, 0.32), questCF * CFrame.new(sx, 1.7, 0.4), WOOD_DARK, Enum.Material.Wood)
	end
	partIn(questModel, "QuestFrame", Vector3.new(4.5, 3.0, 0.26), questCF * CFrame.new(0, 2.5, 0.4), GOLD, Enum.Material.Metal)
	partIn(questModel, "QuestCork", Vector3.new(4.1, 2.6, 0.16), questCF * CFrame.new(0, 2.5, 0.26), NAVY_DARK)
	for _, card in {
		{ x = -1.2, y = 2.65, rot = 4, color = hex("FFFBF0"), title = "QUEST 1\nARREST\n+1-3 💎" },
		{ x = 0, y = 2.55, rot = -3, color = hex("FFE38A"), title = "QUEST 2\nSURVIVE\n+1-3 💎" },
		{ x = 1.2, y = 2.65, rot = 5, color = hex("CFE8F5"), title = "QUEST 3\nTEAM\n+1-3 💎" },
	} do
		local slip = partIn(questModel, "QuestSlip", Vector3.new(1.05, 1.5, 0.06), questCF * CFrame.new(card.x, card.y, 0.14) * CFrame.Angles(0, 0, math.rad(card.rot)), card.color, nil, { collide = false, shadow = false })
		k.textOn(slip, Enum.NormalId.Front, card.title, NAVY_DARK, 0.2)
	end
	local questLight = Instance.new("PointLight")
	questLight.Range = 12
	questLight.Brightness = 0.9
	questLight.Color = GOLD_BRIGHT
	questLight.Parent = questPad
	makeWorldPrompt(questPad, "QuestPrompt", "Open quests", "Daily Quests")
	questModel.PrimaryPart = questPad
	questModel.Parent = world
	k.sign((questCF * CFrame.new(0, 4.7, 0.35)).Position, questCF.LookVector, 4.8, 1.15, "DAILY QUESTS", GOLD_BRIGHT, NAVY_DARK)

	-- 2b. Доска события недели на площади (этап 9, S10: слева у фонтана, лицом к дорожке и спавну)
	local eventModel = Instance.new("Model")
	eventModel.Name = MapSchema.WeeklyEventBoard
	local eventCF = CFrame.lookAt(Vector3.new(-42, 0, 15), Vector3.new(0, 0, 26))
	local eventPad = partIn(eventModel, "Pad", Vector3.new(6.4, 0.08, 6.4), eventCF * CFrame.new(0, 0.04, -1.6), CYAN, Enum.Material.Neon, { collide = false, query = false, shadow = false, transparency = 0.28 })
	for _, sx in { -3.1, 3.1 } do
		partIn(eventModel, "EventPost", Vector3.new(0.42, 6.2, 0.42), eventCF * CFrame.new(sx, 3.1, 0.8), STEEL_DARK, Enum.Material.Metal)
	end
	partIn(eventModel, "EventFrame", Vector3.new(7.4, 4.6, 0.3), eventCF * CFrame.new(0, 3.6, 0.8), GOLD, Enum.Material.Metal)
	local eventFace = partIn(eventModel, "BoardFace", Vector3.new(6.8, 4.0, 0.16), eventCF * CFrame.new(0, 3.6, 0.62), NAVY_DARK, nil, { collide = false, shadow = false })
	for _, sy in { -1, 1 } do
		partIn(eventModel, "EventNeonH", Vector3.new(7.5, 0.14, 0.16), eventCF * CFrame.new(0, 3.6 + sy * 2.28, 0.58), CYAN, Enum.Material.Neon, { collide = false, shadow = false })
	end
	for _, sx in { -1, 1 } do
		partIn(eventModel, "EventNeonV", Vector3.new(0.14, 4.6, 0.16), eventCF * CFrame.new(sx * 3.68, 3.6, 0.58), CYAN, Enum.Material.Neon, { collide = false, shadow = false })
	end
	local eventLight = Instance.new("PointLight")
	eventLight.Range = 16
	eventLight.Brightness = 0.9
	eventLight.Color = CYAN
	eventLight.Parent = eventFace
	makeWorldPrompt(eventPad, "WeeklyPrompt", "View weekly event", "Weekly Event")
	eventModel.PrimaryPart = eventPad
	eventModel.Parent = world
	k.sign((eventCF * CFrame.new(0, 6.7, 0.75)).Position, eventCF.LookVector, 7.2, 1.25, "WEEKLY EVENT", GOLD_BRIGHT, NAVY_DARK)

	-- 3. Стойка LIKE THE GAME! (строго без награды — правила Roblox)
	local likeModel = Instance.new("Model")
	likeModel.Name = MapSchema.LikeStand
	local likeCF = CFrame.new(23, 0, 42)
	partIn(likeModel, "LikeBase", Vector3.new(3.6, 0.5, 2.2), likeCF * CFrame.new(0, 0.25, 0), NAVY)
	partIn(likeModel, "LikePost", Vector3.new(0.45, 2.6, 0.45), likeCF * CFrame.new(0, 1.8, 0.2), GOLD, Enum.Material.Metal)
	partIn(likeModel, "LikeFrame", Vector3.new(5.2, 3.2, 0.28), likeCF * CFrame.new(0, 3.5, 0), GOLD, Enum.Material.Metal)
	local likeFace = partIn(likeModel, "LikeFace", Vector3.new(4.8, 2.8, 0.14), likeCF * CFrame.new(0, 3.5, -0.14), NAVY_DARK, nil, { collide = false, shadow = false })
	local likeGui = k.surfaceGui(likeFace, Enum.NormalId.Front, 50, 0)
	local likeRoot = Instance.new("Frame")
	likeRoot.Size = UDim2.fromScale(1, 1)
	likeRoot.BackgroundTransparency = 1
	likeRoot.Parent = likeGui
	for _, line in {
		{ text = "LIKE THE GAME!", y = 0.08, h = 0.26, color = GOLD_BRIGHT, font = Enum.Font.FredokaOne },
		{ text = "Enjoying Night Guard?\nLeave a Thumbs Up & Favorite\nto support new updates!", y = 0.36, h = 0.42, color = MARBLE, font = Enum.Font.GothamBold },
		{ text = "THANK YOU FOR PLAYING!", y = 0.8, h = 0.14, color = hex("3FB56B"), font = Enum.Font.FredokaOne },
	} do
		local lbl = Instance.new("TextLabel")
		lbl.BackgroundTransparency = 1
		lbl.Position = UDim2.fromScale(0.05, line.y)
		lbl.Size = UDim2.fromScale(0.9, line.h)
		lbl.Font = line.font
		lbl.TextScaled = true
		lbl.TextWrapped = true
		lbl.TextColor3 = line.color
		lbl.Text = line.text
		lbl.Parent = likeRoot
	end
	likeModel.Parent = world
end

type StallSpec = {
	kind: string,
	title: string,
	sub: string,
	soon: boolean,
	accent: Color3,
	shirt: Color3,
	skin: Color3,
	x: number,
}

-- Продавец у ларька (R15 через ModelLibrary.createRig, запасная фигурка — если офлайн в Studio).
local function buildVendorNpc(parent: Instance, spec: StallSpec, cframe: CFrame): Model
	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = spec.skin
	desc.TorsoColor = spec.shirt
	desc.LeftArmColor = spec.shirt
	desc.RightArmColor = spec.shirt
	desc.LeftLegColor = NAVY_DARK
	desc.RightLegColor = NAVY_DARK
	desc.BodyTypeScale = 0.72
	desc.ProportionScale = 0.76
	desc.HeadScale = 0.92
	local rig = ModelLibrary.createRig(desc)
	desc:Destroy()

	if rig then
		rig.Name = "VendorNpc"
		ModelLibrary.styleHumanBody(rig, {
			skin = spec.skin,
			torsoMaterial = Enum.Material.Fabric,
			legMaterial = Enum.Material.Fabric,
			shortSleeves = false,
			faceStyle = "vendor",
			hairColor = Color3.fromHex("2B1C11"),
		})
		local humanoid = rig:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			local animator = humanoid:FindFirstChildOfClass("Animator")
			if animator then
				animator:Destroy()
			end
		end
		for _, item in rig:GetDescendants() do
			if item:IsA("BasePart") then
				item.CanCollide = false
				item.CanTouch = false
				item.CanQuery = false
				if item.Name == "HumanoidRootPart" then
					item.Anchored = true
				end
			end
		end
		local box,extent=rig:GetBoundingBox()
		local lift=rig:GetPivot().Position.Y-box.Position.Y+extent.Y/2
		rig:PivotTo(cframe*CFrame.new(0,lift,0))
		-- Vendor cap with visor brim, hair, shop apron and brass name badge
		local head = rig:FindFirstChild("Head")
		if head and head:IsA("BasePart") then
			ModelLibrary.attachTo(rig, "Head", "vendor_headgear", {
				{ name = "HairBack", size = Vector3.new(head.Size.X * 1.04, head.Size.Y * 0.56, head.Size.Z * 0.44), offset = CFrame.new(0, head.Size.Y * 0.04, head.Size.Z * 0.34), color = Color3.fromHex("2B1C11"), material = Enum.Material.Fabric },
				{ name = "CapCrown", size = Vector3.new(head.Size.X * 1.08, head.Size.Y * 0.58, head.Size.Z * 1.08), offset = CFrame.new(0, head.Size.Y * 0.32, 0), color = spec.accent, material = Enum.Material.Fabric, sphere = true },
				{ name = "CapVisor", size = Vector3.new(head.Size.X * 0.84, 0.09, head.Size.Z * 0.55), offset = CFrame.new(0, head.Size.Y * 0.16, -head.Size.Z * 0.7), color = spec.accent:Lerp(Color3.new(0, 0, 0), 0.22), material = Enum.Material.Fabric },
				{ name = "CapLogo", size = Vector3.new(0.28, 0.16, 0.04), offset = CFrame.new(0, head.Size.Y * 0.38, -head.Size.Z * 0.54), color = GOLD, material = Enum.Material.Metal },
			}, CFrame.identity)
		end
		local torso = rig:FindFirstChild("UpperTorso")
		if torso and torso:IsA("BasePart") then
			local t = torso.Size
			ModelLibrary.attachTo(rig, "UpperTorso", "vendor_apron", {
				{ name = "Apron", size = Vector3.new(t.X * 0.78, t.Y * 0.86, 0.06), offset = CFrame.new(0, -t.Y * 0.06, -t.Z * 0.52), color = NAVY_DARK, material = Enum.Material.Fabric },
				{ name = "ApronTrim", size = Vector3.new(t.X * 0.78, 0.08, 0.07), offset = CFrame.new(0, t.Y * 0.34, -t.Z * 0.525), color = spec.accent, material = Enum.Material.Fabric },
				{ name = "NameBadge", size = Vector3.new(0.36, 0.18, 0.04), offset = CFrame.new(t.X * 0.2, t.Y * 0.22, -t.Z * 0.56), color = GOLD, material = Enum.Material.Metal },
			}, CFrame.identity)
		end
		rig.Parent = parent
		return rig
	end

	-- Запасная фигурка (если Roblox API недоступен)
	local model = Instance.new("Model")
	model.Name = "VendorNpc"
	local root = partIn(model, "HumanoidRootPart", Vector3.new(1.8, 2, 1), cframe * CFrame.new(0, 3, 0), spec.shirt, nil, { collide = false, query = false, transparency = 1 })
	local torso = partIn(model, "UpperTorso", Vector3.new(1.8, 1.8, 0.9), cframe * CFrame.new(0, 3.1, 0), spec.shirt, nil, { collide = false, query = false })
	torso.Anchored = false
	local wTorso = Instance.new("WeldConstraint")
	wTorso.Part0 = root
	wTorso.Part1 = torso
	wTorso.Parent = torso
	local head = partIn(model, "Head", Vector3.new(1.15, 1.15, 1.15), cframe * CFrame.new(0, 4.65, 0), spec.skin, nil, { collide = false, query = false })
	head.Anchored = false
	local wHead = Instance.new("WeldConstraint")
	wHead.Part0 = torso
	wHead.Part1 = head
	wHead.Parent = head
	local cap = partIn(model, "VendorCap", Vector3.new(1.25, 0.32, 1.3), cframe * CFrame.new(0, 5.3, -0.05), spec.accent, nil, { collide = false, query = false })
	cap.Anchored = false
	local wCap = Instance.new("WeldConstraint")
	wCap.Part0 = head
	wCap.Part1 = cap
	wCap.Parent = cap
	local rArm = partIn(model, "RightUpperArm", Vector3.new(0.7, 1.7, 0.7), cframe * CFrame.new(1.3, 3.1, 0), spec.shirt, nil, { collide = false, query = false })
	rArm.Anchored = false
	local shoulder = Instance.new("Motor6D")
	shoulder.Name = "RightShoulder"
	shoulder.Part0 = torso
	shoulder.Part1 = rArm
	shoulder.C0 = CFrame.new(1.25, 0.65, 0)
	shoulder.C1 = CFrame.new(0, 0.65, 0)
	shoulder.Parent = rArm
	local lArm = partIn(model, "LeftUpperArm", Vector3.new(0.7, 1.7, 0.7), cframe * CFrame.new(-1.3, 3.1, 0), spec.shirt, nil, { collide = false, query = false })
	lArm.Anchored = false
	local wLArm = Instance.new("WeldConstraint")
	wLArm.Part0 = torso
	wLArm.Part1 = lArm
	wLArm.Parent = lArm
	for _, lx in { -0.48, 0.48 } do
		local leg = partIn(model, "Leg", Vector3.new(0.78, 2.0, 0.85), cframe * CFrame.new(lx, 1.0, 0), NAVY_DARK, nil, { collide = false, query = false })
		leg.Anchored = false
		local wLeg = Instance.new("WeldConstraint")
		wLeg.Part0 = root
		wLeg.Part1 = leg
		wLeg.Parent = leg
	end
	model.PrimaryPart = root
	model.Parent = parent
	return model
end

local function buildDispatch(kit: Kit, map: Folder)
	local k=kit.kit
	local V,CF=Vector3.new,CFrame.new
	for i,color in {GOLD,NAVY,CYAN,hex("09665E")} do
		local d=({11.8,11.45,10.7,10.4})[i]
		local plate=k.decor("DispatchInlay",V(.035,d,d),CF(0,.08+.023*i,14)*CFrame.Angles(0,0,math.pi/2),color,if color==CYAN then Enum.Material.Neon else Enum.Material.Marble)
		plate.Shape=Enum.PartType.Cylinder
	end
	local hub=k.decor("RoomPoint",V(8,.03,3),CF(0,.213,14),hex("09665E"))
	k.textOn(hub,Enum.NormalId.Top,"ROOMS",MARBLE,1)
	makeWorldPrompt(hub,"BrowseRooms","Create / join","Guard vans").MaxActivationDistance=8
	for _,z in {4,23,26} do
		for _,side in {-1,1} do
			k.decor("Direction",V(1.8,.06,.45),CF(.76*side,.12,z)*CFrame.Angles(0,-side*.48,0),CYAN,Enum.Material.Neon)
		end
	end
	local point=CFrame.lookAt(V(18,0,14),V(6,0,20))
	local guide=buildVendorNpc(map,{kind="Guide",title="Guide",sub="",soon=false,accent=GOLD,shirt=NAVY,skin=hex("C78B65"),x=18},point)
	guide.Name="ShiftGuide"
	local post=k.decor("GuidePoint",V(.2,.2,.2),point*CF(0,3,-.6),GOLD)
	makeWorldPrompt(post,"MeetGuide","Start tour","Shift captain").MaxActivationDistance=8
	k.sign(V(18,7.4,14),point.LookVector,7,1.45,"HOW TO PLAY",GOLD_BRIGHT,NAVY)
	for i,x in {-30,-25,-20} do
		local h=if i==1 then 1.05 elseif i==2 then 1.45 else .75
		local base=kit.part(map,"Podium"..i,V(4,h,3.6),CF(x,h/2,39),NAVY)
		k.textOn(base,Enum.NormalId.Front,({"#2","#1","#3"})[i],GOLD_BRIGHT,0)
		k.decor("PodiumRim",V(4.1,.12,3.7),CF(x,h,39),GOLD,Enum.Material.Metal)
	end
end

local function buildVendorStalls(kit: Kit, map: Folder)
	local k = kit.kit
	local stallsFolder = Instance.new("Folder")
	stallsFolder.Name = MapSchema.Stalls
	stallsFolder.Parent = map

	local storeHasProducts = GameState.hasActiveRobuxProducts()
	local specs: { StallSpec } = {
		{ kind = "Classes", title = "CLASSES", sub = "PICK & UNLOCK", soon = false, accent = GOLD_BRIGHT, shirt = hex("243B6B"), skin = Color3.fromRGB(235, 195, 160), x = 18 },
		{ kind = "Skins", title = "SKINS", sub = "UNIFORMS & GEAR", soon = false, accent = CYAN, shirt = hex("264B5E"), skin = Color3.fromRGB(210, 165, 130), x = 28 },
		{ kind = "Store", title = "STORE", sub = if storeHasProducts then "ROBUX STORE" else "SOON", soon = not storeHasProducts, accent = hex("3FB56B"), shirt = hex("264F3B"), skin = Color3.fromRGB(245, 208, 178), x = 41 },
	}

	for _, spec in specs do
		local stall = Instance.new("Model")
		stall.Name = MapSchema.StallPrefix .. spec.kind
		stall:SetAttribute("StallKind", spec.kind)
		local cf = CFrame.lookAt(Vector3.new(spec.x, 0, if spec.kind == "Store" then 43 else 26), Vector3.new(spec.x, 0, if spec.kind == "Store" then 0 else 34))

		partIn(stall, "StallDeck", Vector3.new(7.4, 0.25, 4.6), cf * CFrame.new(0, 0.125, 0.4), STONE_DARK, Enum.Material.Concrete)
		local counter = partIn(stall, "Counter", Vector3.new(7.0, 3.0, 1.5), cf * CFrame.new(0, 1.6, -1.1), WOOD, Enum.Material.Wood)
		partIn(stall, "CounterTop", Vector3.new(7.3, 0.22, 1.8), cf * CFrame.new(0, 3.2, -1.1), GOLD, Enum.Material.Metal)
		for _, sx in { -3.2, 3.2 } do
			partIn(stall, "StallPost", Vector3.new(0.36, 7.6, 0.36), cf * CFrame.new(sx, 3.9, -1.2), STEEL_DARK, Enum.Material.Metal)
			partIn(stall, "StallPostBack", Vector3.new(0.36, 7.6, 0.36), cf * CFrame.new(sx, 3.9, 2.2), STEEL_DARK, Enum.Material.Metal)
		end
		partIn(stall, "Awning", Vector3.new(7.8, 0.45, 4.4), cf * CFrame.new(0, 7.8, 0.45), spec.accent, Enum.Material.Metal)
		partIn(stall, "AwningTrim", Vector3.new(7.9, 0.22, 0.3), cf * CFrame.new(0, 7.55, -1.7), NAVY_DARK, Enum.Material.Neon, { collide = false, shadow = false })
		local plaque = partIn(stall, "FrontPlaque", Vector3.new(5.6, 1.5, 0.1), cf * CFrame.new(0, 1.7, -1.9), NAVY_DARK, nil, { collide = false, shadow = false })
		k.textOn(plaque, Enum.NormalId.Front, if spec.soon then "COMING SOON" else spec.sub, spec.accent, 0)

		if spec.soon then
			local badge = partIn(stall, "SoonBadge", Vector3.new(2.8, 0.9, 0.16), cf * CFrame.new(0, 6.9, -1.75), spec.accent, Enum.Material.Neon, { collide = false, shadow = false })
			k.textOn(badge, Enum.NormalId.Front, "SOON", NAVY_DARK, 0)
		end

		local light = Instance.new("PointLight")
		light.Range = 14
		light.Brightness = 0.9
		light.Color = WINDOW_WARM
		light.Parent = counter

		local actionLabel = if spec.kind == "Skins" then "Open skins" elseif spec.kind == "Store" then "Open store" else "Open classes"
		makeWorldPrompt(counter, "StallPrompt", actionLabel, spec.title)
		buildVendorNpc(stall, spec, cf * CFrame.new(0, 0.25, 0.8))

		stall.Parent = stallsFolder
		k.sign((cf * CFrame.new(0, 8.9, -1.55)).Position, cf.LookVector, 6.8, 1.55, spec.title, GOLD_BRIGHT, NAVY_DARK)
	end
end

-- Павильон CLASS SHOP на восточной стороне площади (лицом на −X, к фонтану).
local function buildClassShop(kit: Kit, map: Folder)
	local k = kit.kit
	local colors = k.colors
	local minZ, maxZ = -3, 37
	local centerZ = (minZ + maxZ) / 2
	local length = maxZ - minZ
	local frontX, backX = 44, 56
	local depth = backX - frontX
	local centerX = (frontX + backX) / 2

	local folder = Instance.new("Folder")
	folder.Name = MapSchema.ClassShop
	folder.Parent = map

	local dais = kit.part(folder, "Dais", Vector3.new(depth, 0.4, length), CFrame.new(centerX, 0.2, centerZ), NAVY, Enum.Material.Fabric)
	dais:SetAttribute("MapObstacle", true)
	k.decor("DaisEdge", Vector3.new(0.3, 0.42, length), CFrame.new(frontX + 0.15, 0.21, centerZ), colors.Gold, Enum.Material.Metal)
	k.decor("ShopBackFrame", Vector3.new(0.16, 10.2, length + 0.6), CFrame.new(backX - 0.1, 5.4, centerZ), colors.Gold, Enum.Material.Metal)
	k.decor("ShopBack", Vector3.new(0.2, 9.6, length), CFrame.new(backX - 0.24, 5.4, centerZ), NAVY_DARK)
	k.decor("ShopCanopy", Vector3.new(depth + 1.5, 0.5, length + 0.8), CFrame.new(centerX - 0.5, 10.6, centerZ), NAVY, Enum.Material.Metal)
	k.sign(Vector3.new(frontX - 0.4, 12.2, centerZ), Vector3.new(-1, 0, 0), 15, 2.4, "CLASS SHOP")

	local outfits = require(Shared:WaitForChild("GuardOutfits"))
	local order = outfits.order
	local step = length / #order
	for index, role in order do
		local playable = GameState.classInfo(role)
		local info = playable or {Title=outfits.names[role] or role,Color=CYAN}
		local z = minZ + (index - 0.5) * step
		local x = frontX + 4.2
		local standCFrame = CFrame.lookAt(Vector3.new(x, 0.4, z), Vector3.new(x - 1, 0.4, z))
		local stand = k.place(Models.ClassStand, standCFrame, CLASS_STAND_STUB)
		stand.Name = MapSchema.ClassStandPrefix .. role
		stand.Parent = folder
		stand:SetAttribute("Class", role)
		labelOnPart(kit, stand, "PlaqueFace", string.upper(tostring(info.Title)), GOLD, Enum.Font.FredokaOne, 0.25)
		local glow = stand:FindFirstChild("Glow", true)
		if glow and glow:IsA("BasePart") then
			glow.Color = info.Color
		end
		local top = kit.part(stand, "Top", Vector3.new(1.6, 0.2, 1.6), standCFrame * CFrame.new(0, STAND_TOP + 0.1, 0), colors.Gold)
		top.Transparency = 1
		top.CanCollide = false
		top.CanQuery = false
		top.CanTouch = false
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = if playable then "ShopPrompt" else "PreviewOutfit"
		prompt:SetAttribute("OutfitIndex",index)
		prompt.ActionText = if playable then "Open shop" else "Try outfit"
		prompt.ObjectText = tostring(info.Title)
		prompt.KeyboardKeyCode = Config.Keys.Action
		prompt.HoldDuration = 0.25
		prompt.MaxActivationDistance = 6
		prompt.RequiresLineOfSight = false
		prompt.Parent = top

		local labelPoint = Vector3.new(x, 6.94, z)
		local look = CFrame.lookAt(labelPoint, labelPoint + Vector3.new(-1, 0, 0))
		k.decor("ShopLabelFrame", Vector3.new(2.56, 1.9, 0.08), look * CFrame.new(0, 0, 0.04), colors.Gold, Enum.Material.Metal)
		local label = kit.part(stand, "Label", Vector3.new(2.43, 1.7, 0.1), look * CFrame.new(0, 0, -0.03), NAVY)
		label.CanCollide = false
		label.CanQuery = false
		label.CanTouch = false
		label.CastShadow = false
	end
end

---------------------------------------------------------------- тир и полоса препятствий (HubGames, перенесено на площадь в S3)

-- Тир — в северо-восточном углу у полицейской машины (PoliceCar2 на (44, -17.5))
local RANGE = { counterX = 43.5, minZ = -38, maxZ = -27.5, targetX = 56.5, wallX = 59.0 }

local function buildRange(kit: Kit, folder: Folder)
	local k = kit.kit
	local colors = k.colors
	local midZ = (RANGE.minZ + RANGE.maxZ) / 2
	local length = RANGE.maxZ - RANGE.minZ - 1.2
	k.solid("RangeCounter", Vector3.new(1.6, 3, length), CFrame.new(RANGE.counterX, 1.5, midZ), WOOD, Enum.Material.Wood)
	k.decor("RangeCounterTop", Vector3.new(1.9, 0.2, length + 0.3), CFrame.new(RANGE.counterX, 3.1, midZ), GOLD, Enum.Material.Metal)
	k.decor("RangeMat", Vector3.new(RANGE.wallX - RANGE.counterX - 1, 0.04, RANGE.maxZ - RANGE.minZ), CFrame.new((RANGE.counterX + 1 + RANGE.wallX) / 2, 0.03, midZ), hex("23262E"), Enum.Material.Rubber)
	k.solid("RangeBackdrop", Vector3.new(0.4, 10, RANGE.maxZ - RANGE.minZ + 1), CFrame.new(RANGE.wallX, 5, midZ), STEEL_DARK, Enum.Material.Metal)
	local gunAt = CFrame.new(RANGE.counterX, 3.35, midZ) * CFrame.Angles(0, -math.pi / 2, 0) * CFrame.Angles(0, 0, math.pi / 2)
	local gun = WeaponModels.build("Pistol")
	WeaponModels.anchor(gun, gunAt)
	gun.model.Name = "ToyPistol"
	gun.model.Parent = folder
	local holder = kit.part(folder, MapSchema.RangeGun, Vector3.new(1, 1, 1), CFrame.new(RANGE.counterX - 0.5, 3.6, midZ), GOLD)
	holder.Transparency = 1
	holder.CanCollide = false
	holder.CanQuery = false
	local heights = { 2, 3.2, 2.4, 3.6, 2.8, 2 }
	local count = Config.Hub.Range.Targets
	for index = 1, count do
		local z = RANGE.minZ + 1.1 + (index - 0.5) * (RANGE.maxZ - RANGE.minZ - 2.2) / count
		local h = heights[(index - 1) % #heights + 1]
		k.solid("TargetPost", Vector3.new(0.3, h, 0.3), CFrame.new(RANGE.targetX + 0.6, h / 2, z), STEEL, Enum.Material.Metal)
		local hinge = CFrame.lookAt(Vector3.new(RANGE.targetX, h, z), Vector3.new(RANGE.targetX - 1, h, z))
		local target = Instance.new("Model")
		target.Name = MapSchema.RangeTargetPrefix .. index
		local rings = { { 2.0, colors.Red, "Face" }, { 1.45, Color3.new(1, 1, 1), "Ring" }, { 0.9, colors.Red, "Ring" }, { 0.45, GOLD_BRIGHT, "Ring" } }
		for ringIndex, ring in rings do
			local part = kit.part(target, ring[3], Vector3.new(0.2 + ringIndex * 0.02, ring[1], ring[1]), hinge * CFrame.new(0, 1.1, -ringIndex * 0.02) * CFrame.Angles(0, math.pi / 2, 0), ring[2])
			part.Shape = Enum.PartType.Cylinder
			part.CanCollide = false
			part.CanQuery = ring[3] == "Face"
			part.CastShadow = false
		end
		target.WorldPivot = hinge
		target:SetAttribute("Index", index)
		target.Parent = folder
	end
	k.sign(Vector3.new(RANGE.wallX - 0.25, 11.2, midZ), Vector3.new(-1, 0, 0), 11, 1.7, "SHOOTING RANGE")
	local board = kit.part(folder, MapSchema.RangeBoard, Vector3.new(0.2, 3.2, 9.6), CFrame.new(RANGE.wallX - 0.35, 8.2, midZ), NAVY_DARK)
	board.CanCollide = false
	board.CanQuery = false
	local label = k.textOn(board, Enum.NormalId.Left, "SHOOTING RANGE\nPress F at the toy pistol • 30 sec", colors.Gold, 0)
	label.Name = "Text"
end

-- Полоса препятствий: по ящикам и бордюрам вдоль западной стены домов (X ≈ -53.5)
local COURSE_X = -53.5

local function buildCrate(kit: Kit, size: Vector3, pos: Vector3)
	local k = kit.kit
	k.solid("CourseCrate", size, CFrame.new(pos), WOOD, Enum.Material.Wood)
	k.decor("CourseCrateTrim", Vector3.new(size.X + 0.12, 0.18, size.Z + 0.12), CFrame.new(pos + Vector3.new(0, size.Y / 2 - 0.1, 0)), WOOD_DARK, Enum.Material.Wood)
	k.decor("CourseCrateBand", Vector3.new(size.X + 0.14, 0.14, size.Z + 0.14), CFrame.new(pos), STEEL_DARK, Enum.Material.Metal)
end

local function buildCourse(kit: Kit, folder: Folder)
	local k = kit.kit
	local colors = k.colors
	k.decor("CourseFloor", Vector3.new(8.2, 0.04, 48), CFrame.new(COURSE_X, 0.03, 19), hex("2B303A"), Enum.Material.Slate)
	local start = kit.part(folder, MapSchema.CourseStart, Vector3.new(6, 0.4, 4), CFrame.new(COURSE_X, 0.2, 41), hex("3FB56B"), Enum.Material.Neon)
	start.CanTouch = true
	k.textOn(start, Enum.NormalId.Top, "START", colors.Navy, 0)

	-- Прыжки по деревянным ящикам разной высоты вдоль стены домов
	for _, spec in {
		{ z = 34.5, w = 3.4, h = 1.6, d = 3.4 },
		{ z = 29.8, w = 3.2, h = 2.6, d = 3.2 },
		{ z = 25.0, w = 3.2, h = 3.5, d = 3.2 },
		{ z = 20.2, w = 3.4, h = 2.4, d = 3.4 },
	} do
		buildCrate(kit, Vector3.new(spec.w, spec.h, spec.d), Vector3.new(COURSE_X, spec.h / 2, spec.z))
	end

	-- Бетонный бордюр-балка на опорах
	k.solid("CourseCurbBeam", Vector3.new(1.15, 0.65, 10.5), CFrame.new(COURSE_X, 2.35, 12.2), STONE, Enum.Material.Concrete)
	k.decor("CourseCurbEdge", Vector3.new(1.22, 0.12, 10.55), CFrame.new(COURSE_X, 2.7, 12.2), GOLD, Enum.Material.Metal)
	for _, z in { 9.0, 15.4 } do
		k.solid("CourseCurbLeg", Vector3.new(0.5, 2.0, 0.5), CFrame.new(COURSE_X, 1.0, z), STONE_DARK, Enum.Material.Concrete)
	end

	-- Бордюрные тумбы и ящики перед финишем
	for _, spec in { { z = 4.5, h = 2.2 }, { z = 1.5, h = 3.0 }, { z = -1.2, h = 2.0 } } do
		k.solid("CourseCurbBlock", Vector3.new(2.8, spec.h, 1.8), CFrame.new(COURSE_X, spec.h / 2, spec.z), STONE, Enum.Material.Concrete)
		k.decor("CourseCurbCap", Vector3.new(2.9, 0.16, 1.9), CFrame.new(COURSE_X, spec.h + 0.05, spec.z), GOLD_BRIGHT, Enum.Material.Metal)
	end

	k.solid("CourseFinishBase", Vector3.new(6, 2, 4), CFrame.new(COURSE_X, 1, -4.0), NAVY, Enum.Material.Metal)
	local finish = kit.part(folder, MapSchema.CourseFinish, Vector3.new(6, 0.2, 4), CFrame.new(COURSE_X, 2.1, -4.0), GOLD_BRIGHT, Enum.Material.Neon)
	finish.CanTouch = true
	k.textOn(finish, Enum.NormalId.Top, "FINISH", colors.Navy, 0)
	local board = kit.part(folder, MapSchema.CourseBoard, Vector3.new(0.2, 4, 10), CFrame.new(-59.2, 8.6, 19), NAVY_DARK)
	board.CanCollide = false
	board.CanQuery = false
	k.sign(Vector3.new(-59.3, 12, 19), Vector3.new(1, 0, 0), 14, 1.8, "OBSTACLE COURSE")
	local label = k.textOn(board, Enum.NormalId.Right, "OBSTACLE COURSE\nStep on START, run to FINISH", colors.Gold, 0)
	label.Name = "Text"
end

---------------------------------------------------------------- сборка

-- Строит площадь хаба (или возвращает уже готовую карту) и отдаёт Workspace.Map и фургоны.
function HubBuilder.build(): (Instance, { Model })
	local existing = Workspace:FindFirstChild(MapSchema.Root)
	if existing then
		local vans: { Model } = {}
		local folder = existing:FindFirstChild(MapSchema.TeamPads)
		for index = 1, Config.Hub.Pads do
			local van = folder and folder:FindFirstChild(MapSchema.TeamPadPrefix .. index)
			if van and van:IsA("Model") then
				table.insert(vans, van)
			end
		end
		return existing, vans
	end

	local map = Instance.new("Folder")
	map.Name = MapSchema.Root
	map.Parent = Workspace
	local kit = MapBuilder.newKit(map)

	-- Пустая папка MonitorScreens, чтобы MonitorWall.client не ждал бесконечно
	local screens = Instance.new("Folder")
	screens.Name = MapSchema.MonitorScreens
	screens.Parent = map

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = MapSchema.HubSpawn
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Size = Vector3.new(6, 1, 6)
	spawn.CFrame = CFrame.new(SPAWN)
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.CanQuery = false
	spawn.CanTouch = false
	spawn.Parent = map

	buildPlazaGround(kit)
	buildMuseumFacade(kit)
	buildPerimeter(kit)

	for _, spot in {
		{ -15, -5.2 },
		{ 15, -5.2 },
		{ -36, -5.2 },
		{ 36, -5.2 },
		{ -15, 25 },
		{ 11, 34 },
		{ -35, 25 },
		{ 35, 25 },
		{ -21, -28 },
		{ 21, -28 },
	} do
		buildStreetLamp(kit, spot[1], spot[2])
	end

	local policeFolder = Instance.new("Folder")
	policeFolder.Name = MapSchema.PoliceCars
	policeFolder.Parent = map
	buildPoliceCar(policeFolder, "PoliceCar1", CFrame.lookAt(Vector3.new(-44, 0.04, -17.5), Vector3.new(-44, 0.04, -17.5) + Vector3.new(0.45, 0, 0.9)))
	buildPoliceCar(policeFolder, "PoliceCar2", CFrame.lookAt(Vector3.new(44, 0.04, -17.5), Vector3.new(44, 0.04, -17.5) + Vector3.new(-0.45, 0, 0.9)))

	buildHallOfFame(kit, map)
	buildNoticeBoard(kit)
	buildWorldRewards(kit, map)
	buildVendorStalls(kit, map)
	buildClassShop(kit, map)
	buildGuides(kit)
	buildPromenade(kit)
	buildDispatch(kit,map)

	local games = Instance.new("Folder")
	games.Name = MapSchema.HubGames
	games.Parent = map
	buildRange(kit, games)
	buildCourse(kit, games)

	local vans = buildVans(kit, map)
	return map, vans
end

return HubBuilder
