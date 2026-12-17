-- Museum-plan.svg. X runs east, Z south. Coordinates are wall centre lines.
-- Doors, gallery transforms and pedestals share the same layout.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))

local Server = script.Parent
local ModelLibrary = require(Server:WaitForChild("ModelLibrary"))
local MapDecor = require(Server:WaitForChild("MapDecor"))

local hex = Color3.fromHex

local COLORS = {
	Exterior = hex("E8DAC0"), -- тёплый яркий песчаник снаружи
	ExteriorDark = hex("C7B695"), -- цоколь и карниз снаружи
	Staff = hex("243B6B"), -- служебные помещения
	Plank = hex("A36632"),
	Marble = hex("F2E6D0"),
	MarbleDark = hex("364054"),
	WhiteMarble = hex("FBF8F1"),
	Gold = hex("F5C542"),
	Red = hex("E63946"),
	Velvet = hex("7A182B"),
	VelvetDark = hex("4E0E1C"),
	Turquoise = hex("2CE6D8"),
	Ground = Color3.fromRGB(64, 132, 68),
	Dark = Color3.fromRGB(36, 40, 50),
	Wood = Color3.fromRGB(152, 96, 52),
	DarkWood = hex("663B1E"),
	Parquet = hex("855832"),
	Canvas = Color3.fromRGB(135, 115, 72),
	Steel = Color3.fromRGB(108, 128, 160),
	Metal = hex("9AA6BC"),
	Ceiling = hex("FBF7EE"),
	Stone = hex("CFC5B2"),
	Glass = hex("C8EEFF"),
	Terracotta = hex("D4742C"),
	Leaves = hex("36B856"),
	LeavesLight = hex("5CE06E"),
	Navy = hex("243B6B"),
	ExitGreen = hex("2EE070"),
	Window = hex("2C4570"),
}

-- Отделка стены изнутри комнаты: обои, деревянные панели внизу, карниз
export type WallStyle = {
	wall: Color3,
	wallMaterial: Enum.Material,
	wainscot: Color3,
	trim: Color3,
	trimMaterial: Enum.Material,
}

local STYLES: { [string]: WallStyle } = {
	Main = { wall = hex("9E2634"), wallMaterial = Enum.Material.SmoothPlastic, wainscot = hex("593420"), trim = COLORS.Gold, trimMaterial = Enum.Material.Metal },
	Corridor = { wall = hex("26586B"), wallMaterial = Enum.Material.SmoothPlastic, wainscot = hex("593420"), trim = COLORS.Gold, trimMaterial = Enum.Material.Metal },
	Lobby = { wall = hex("F2E5C8"), wallMaterial = Enum.Material.SmoothPlastic, wainscot = hex("7D522D"), trim = COLORS.Gold, trimMaterial = Enum.Material.Metal },
	Sculptures = { wall = hex("A85E44"), wallMaterial = Enum.Material.SmoothPlastic, wainscot = hex("D8CEBA"), trim = hex("FBF8F1"), trimMaterial = Enum.Material.Marble },
	Dinosaurs = { wall = hex("9E7B52"), wallMaterial = Enum.Material.SmoothPlastic, wainscot = hex("5B4532"), trim = hex("7A5838"), trimMaterial = Enum.Material.Wood },
	Jewelry = { wall = hex("5E1629"), wallMaterial = Enum.Material.Fabric, wainscot = hex("2B1710"), trim = COLORS.Gold, trimMaterial = Enum.Material.Metal },
	Space = { wall = hex("0E193A"), wallMaterial = Enum.Material.SmoothPlastic, wainscot = hex("091026"), trim = COLORS.Turquoise, trimMaterial = Enum.Material.Neon },
	Staff = { wall = hex("4B5873"), wallMaterial = Enum.Material.SmoothPlastic, wainscot = hex("2C3445"), trim = hex("9AA6BC"), trimMaterial = Enum.Material.Metal },
	Armory = { wall = hex("3B4659"), wallMaterial = Enum.Material.Concrete, wainscot = hex("283040"), trim = hex("E63946"), trimMaterial = Enum.Material.Metal },
	Guard = { wall = hex("243B6B"), wallMaterial = Enum.Material.SmoothPlastic, wainscot = hex("663B1E"), trim = COLORS.Gold, trimMaterial = Enum.Material.Metal },
}

-- Картины-украшения на стенах (их не крадут): небо, солнце и холмы разных цветов
local PALETTES = {
	{ top = "2E6499", bottom = "FF9F5A", sun = "FFF099", hill = "3D7048", far = "274A34" }, -- яркий закат
	{ top = "5CB8FF", bottom = "D6FAFF", sun = "FFFFFF", hill = "5EC250", far = "2F8245" }, -- солнечный день
	{ top = "14294A", bottom = "326B8A", sun = "FFF8DC", hill = "1E3252", far = "101D33" }, -- лунная ночь
	{ top = "FFD859", bottom = "FF8C6B", sun = "FFFFFF", hill = "D4702A", far = "994E1E" }, -- золотая пустыня
	{ top = "3F689C", bottom = "9B689E", sun = "FF758F", hill = "2B4252", far = "1C2E3D" }, -- сиреневые сумерки
	{ top = "6BB2FF", bottom = "B8F2FF", sun = "FFF5A8", hill = "42A368", far = "266E45" }, -- лазурное озеро
}

local WALL_T = 1 -- толщина стен
local OPENING_H = 9
local ARCH_H = 11 -- высота арок между коридорами и в центр
local WAINSCOT_H = 4 -- деревянные панели снизу
local DAY_LIGHT = "DayLight" -- атрибут: этот свет горит только днём (люстры)

-- Размеры музея
local EAST, SOUTH = 140, 110
local SHELL_H = 21 -- высота наружной стены
local CENTER_H = 26 -- центр в два этажа
local CORRIDOR_H = 14
local LOBBY_H = 16
local HALL_H = 20
local STAFF_H = 12
local DOOR_HALF = 5 -- входная дверь шириной 10
local DOOR_H = 10
local BALCONY_Y = 12 -- пол балкона
local STAIR_STEPS = 20

export type Rect = { minX: number, maxX: number, minZ: number, maxZ: number }

local function rect(minX: number, maxX: number, minZ: number, maxZ: number): Rect
	return { minX = minX, maxX = maxX, minZ = minZ, maxZ = maxZ }
end

local CENTER = rect(-60, 60, -60, 60)
local SKYLIGHT = rect(-24, 24, -24, 24)
-- Крыло в координатах южного крыла (k = 0). Остальные крылья — поворот на 90°: k = 1 запад, 2 север, 3 восток.
local function depth(k: number): number
	return if k%2==0 then SOUTH else EAST
end
local function wingWidth(k: number): number
	return if k%2==0 then 14 else 10
end
local SIDE_NAMES = { [0] = "South", [1] = "West", [2] = "North", [3] = "East" }
local HALL_RECT = rect(-100.5,-3.5,62,139)
local function quadrant(k: number): (number,number)
	return if k<2 then -1 else 1, if k==0 or k==3 then 1 else -1
end
local function hallFrame(k: number): CFrame
	local sx,sz=quadrant(k)
	return CFrame.new(0,0,sz*60.5-sx*52)*CFrame.Angles(0,sx*math.pi/2,0)
end
local WING_HALLS = { [0] = "Sculptures", [1] = "Dinosaurs", [2] = "Jewelry", [3] = "Space" }
local STAFF_CORRIDOR = rect(16,32,62,109)
local ARMORY = rect(34,60,62,109)
local STAFF_DOOR = { x=15, z1=101, z2=107 }
local LOBBY = rect(-60,-16,62,109)
local GUARD_H = 14
local START_CIRCLE_CENTER = Vector3.new(-38, 0, 82)
local LOBBY_SPAWN = Vector3.new(-38, 0.5, 99)

local MapBuilder = {}

local geometryFolder: Folder -- стены, полы, потолки (по полам рисуется схема)
local decorFolder: Folder -- отделка без столкновений: обои, карнизы, картины, люстры
local propsFolder: Folder
local paletteIndex = 0

---------------------------------------------------------------- повороты крыльев

-- Поворот точки на k четвертей: юг → запад → север → восток.
local function rotXZ(k: number, x: number, z: number): (number, number)
	for _ = 1, k % 4 do
		x, z = -z, x
	end
	return x, z
end

local function rotRect(k: number, r: Rect): Rect
	local x1, z1 = rotXZ(k, r.minX, r.minZ)
	local x2, z2 = rotXZ(k, r.maxX, r.maxZ)
	return rect(math.min(x1, x2), math.max(x1, x2), math.min(z1, z2), math.max(z1, z2))
end

-- Тот же поворот в виде CFrame (вокруг вертикальной оси через центр музея).
local function turn(k: number): CFrame
	return CFrame.Angles(0, -k * math.pi / 2, 0)
end

---------------------------------------------------------------- помощники

local function newFolder(parent: Instance, name: string): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function newPart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	local mat = material or Enum.Material.SmoothPlastic
	part.Material = mat
	if mat == Enum.Material.Metal then
		part.Reflectance = 0.25
	elseif mat == Enum.Material.Glass then
		part.Reflectance = 0.2
	elseif mat == Enum.Material.Marble then
		part.Reflectance = 0.08
	end
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- Твёрдая деталь здания (в папке Geometry)
local function solidPart(name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?): Part
	return newPart(geometryFolder, name, size, cframe, color, material)
end

-- Украшение: сквозь него можно пройти, оно не мешает путям воров и туристов
local function decorPart(name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?): Part
	local part = newPart(decorFolder, name, size, cframe, color, material)
	part.CanCollide = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

-- Невидимая точка без столкновений.
local function newMarker(parent: Instance, name: string, cframe: CFrame): Part
	local part = newPart(parent, name, Vector3.new(2, 2, 2), cframe, COLORS.Turquoise)
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	return part
end

local function corner(parent: Instance, radius: UDim)
	local uiCorner = Instance.new("UICorner")
	uiCorner.CornerRadius = radius
	uiCorner.Parent = parent
end

local function guiFrame(parent: Instance, position: UDim2, size: UDim2, color: Color3, zIndex: number): Frame
	local frame = Instance.new("Frame")
	frame.Position = position
	frame.Size = size
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.ZIndex = zIndex
	frame.Parent = parent
	return frame
end

local function surfaceGui(part: BasePart, face: Enum.NormalId, pixelsPerStud: number, lightInfluence: number): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = pixelsPerStud
	gui.LightInfluence = lightInfluence
	gui.Parent = part
	return gui
end

local function textOn(part: BasePart, face: Enum.NormalId, text: string, color: Color3, lightInfluence: number): TextLabel
	local gui = surfaceGui(part, face, 40, lightInfluence)
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = color
	label.Text = text
	label.Parent = gui
	return label
end

-- Табличка на стене: тёмная доска с золотой рамкой и надписью. point — на поверхности стены, facing — от стены.
local function wallSign(point: Vector3, facing: Vector3, width: number, height: number, text: string, color: Color3?, background: Color3?): Part
	local look = CFrame.lookAt(point, point + facing)
	decorPart("SignFrame", Vector3.new(width + 0.3, height + 0.3, 0.1), look * CFrame.new(0, 0, -0.05), COLORS.Gold, Enum.Material.Metal)
	local board = decorPart("Sign", Vector3.new(width, height, 0.1), look * CFrame.new(0, 0, -0.12), background or COLORS.Navy)
	textOn(board, Enum.NormalId.Front, text, color or COLORS.Gold, 0)
	return board
end

-- Табличка с мотивом латунного компаса (повторяет компас в полу центра) для указателей крыльев и возврата в центр.
local function compassWallSign(point: Vector3, facing: Vector3, width: number, height: number, title: string, subtitle: string?, cardinal: string, accent: Color3?): Part
	local look = CFrame.lookAt(point, point + facing)
	local brass = accent or COLORS.Gold
	decorPart("SignFrame", Vector3.new(width + 0.36, height + 0.36, 0.12), look * CFrame.new(0, 0, -0.05), brass, Enum.Material.Metal).CanQuery = false
	decorPart("SignTrim", Vector3.new(width + 0.16, height + 0.16, 0.08), look * CFrame.new(0, 0, -0.09), hex("162238"), Enum.Material.Metal).CanQuery = false
	local board = decorPart("Sign", Vector3.new(width, height, 0.1), look * CFrame.new(0, 0, -0.14), COLORS.Navy)
	board.CanQuery = false
	local gui = surfaceGui(board, Enum.NormalId.Front, 45, 0)
	local root = guiFrame(gui, UDim2.new(), UDim2.fromScale(1, 1), COLORS.Navy, 1)

	-- Круглый знак компаса слева
	local badgeW = height * 0.78 / math.max(1, width)
	local badge = guiFrame(root, UDim2.fromScale(0.04, 0.11), UDim2.fromScale(badgeW, 0.78), brass, 2)
	corner(badge, UDim.new(0.5, 0))
	local inner = guiFrame(badge, UDim2.fromScale(0.1, 0.1), UDim2.fromScale(0.8, 0.8), hex("141E33"), 3)
	corner(inner, UDim.new(0.5, 0))
	local diag = guiFrame(inner, UDim2.fromScale(0.28, 0.28), UDim2.fromScale(0.44, 0.44), hex("B8892A"), 4)
	diag.Rotation = 45
	local star = guiFrame(inner, UDim2.fromScale(0.22, 0.22), UDim2.fromScale(0.56, 0.56), brass, 5)
	corner(star, UDim.new(0.15, 0))
	local roseText = Instance.new("TextLabel")
	roseText.BackgroundTransparency = 1
	roseText.Size = UDim2.fromScale(1, 1)
	roseText.TextScaled = true
	roseText.Font = Enum.Font.FredokaOne
	roseText.TextColor3 = hex("141E33")
	roseText.Text = cardinal
	roseText.ZIndex = 6
	roseText.Parent = star

	local textLeft = 0.07 + badgeW
	local titleLbl = Instance.new("TextLabel")
	titleLbl.Name = "Text"
	titleLbl.BackgroundTransparency = 1
	titleLbl.Position = UDim2.fromScale(textLeft, if subtitle then 0.06 else 0.08)
	titleLbl.Size = UDim2.fromScale(0.96 - textLeft, if subtitle then 0.56 else 0.84)
	titleLbl.TextScaled = true
	titleLbl.Font = Enum.Font.FredokaOne
	titleLbl.TextColor3 = brass
	titleLbl.Text = title
	titleLbl.Parent = root

	if subtitle then
		local subLbl = Instance.new("TextLabel")
		subLbl.Name = "Subtitle"
		subLbl.BackgroundTransparency = 1
		subLbl.Position = UDim2.fromScale(textLeft, 0.62)
		subLbl.Size = UDim2.fromScale(0.96 - textLeft, 0.3)
		subLbl.TextScaled = true
		subLbl.Font = Enum.Font.FredokaOne
		subLbl.TextColor3 = hex("EFE6D2")
		subLbl.Text = subtitle
		subLbl.Parent = root
	end
	return board
end

-- Модель из библиотеки (заглушка, пока друг не сделал свою). collide = false — украшение, сквозь него можно пройти.
local function placeModel(name: string, cframe: CFrame, stub: { ModelLibrary.StubPart }, collide: boolean?): PVInstance
	local instance = ModelLibrary.place(name, cframe, stub, propsFolder)
	if collide == false then
		ModelLibrary.forEachPart(instance, function(part)
			part.CanCollide = false
			part.CanTouch = false
		end)
	end
	return instance
end

---------------------------------------------------------------- стены с отделкой

-- Отделка одной стороны куска стены. side = -1 или 1: какая сторона (по оси, поперёк стены).
local function decorateSegment(axis: string, fixed: number, a: number, b: number, y0: number, y1: number, side: number, style: WallStyle, crownY: number)
	local length = b - a
	if length <= 0 then
		return
	end
	local mid = (a + b) / 2
	local function strip(name: string, bottom: number, top: number, thickness: number, color: Color3, material: Enum.Material)
		local h = top - bottom
		if h <= 0.01 then
			return
		end
		local offset = WALL_T / 2 + thickness / 2
		local size, position
		if axis == "X" then
			size = Vector3.new(length, h, thickness)
			position = Vector3.new(mid, bottom + h / 2, fixed + side * offset)
		else
			size = Vector3.new(thickness, h, length)
			position = Vector3.new(fixed + side * offset, bottom + h / 2, mid)
		end
		decorPart(name, size, CFrame.new(position), color, material)
	end
	strip("Wallpaper", math.max(y0, WAINSCOT_H), math.min(y1, crownY), 0.1, style.wall, style.wallMaterial)
	if y0 < WAINSCOT_H then
		strip("Wainscot", y0, math.min(y1, WAINSCOT_H), 0.25, style.wainscot, Enum.Material.Wood)
		if y1 > WAINSCOT_H then
			strip("ChairRail", WAINSCOT_H - 0.15, WAINSCOT_H + 0.15, 0.35, style.trim, style.trimMaterial)
		end
	end
	if y1 > crownY then
		strip("Crown", crownY, y1, 0.4, style.trim, style.trimMaterial)
	end
end

-- Рамка вокруг проёма: две стойки и перемычка.
local function doorFrame(axis: string, fixed: number, a: number, b: number, side: number, style: WallStyle, top: number)
	local thickness = 0.45
	local offset = WALL_T / 2 + thickness / 2
	local function piece(along: number, width: number, bottom: number, pieceTop: number)
		local h = pieceTop - bottom
		local size, position
		if axis == "X" then
			size = Vector3.new(width, h, thickness)
			position = Vector3.new(along, bottom + h / 2, fixed + side * offset)
		else
			size = Vector3.new(thickness, h, width)
			position = Vector3.new(fixed + side * offset, bottom + h / 2, along)
		end
		decorPart("DoorFrame", size, CFrame.new(position), style.trim, style.trimMaterial)
	end
	piece(a - 0.35, 0.7, 0, top)
	piece(b + 0.35, 0.7, 0, top)
	piece((a + b) / 2, (b - a) + 1.4, top, top + 0.7)
end

type Opening = { number } -- { от, до, верх проёма? }

export type WallOptions = {
	openings: { Opening }?,
	neg: WallStyle?, -- отделка со стороны меньших координат (nil — без отделки)
	pos: WallStyle?, -- со стороны больших координат
	color: Color3?, -- цвет самой стены (по умолчанию песчаник)
	decorMin: number?, -- отделку кладём только в этих пределах (внутри комнаты, без углов)
	decorMax: number?,
}

-- Стена с проёмами. axis = "X": стена тянется вдоль X на линии z = fixed.
-- axis = "Z": тянется вдоль Z на линии x = fixed. Проёмы — список {от, до, верх}, по возрастанию.
local function newWall(axis: string, fixed: number, from: number, to: number, height: number, options: WallOptions?)
	local opts: WallOptions = options or {}
	local wallColor = opts.color or COLORS.Exterior
	local material = if opts.color then Enum.Material.SmoothPlastic else Enum.Material.Concrete
	local crownY = height - 1
	local decorMin = opts.decorMin or from
	local decorMax = opts.decorMax or to
	local function segment(a: number, b: number, y0: number, y1: number)
		local length = b - a
		local h = y1 - y0
		if length <= 0 or h <= 0 then
			return
		end
		local mid = (a + b) / 2
		local size, position
		if axis == "X" then
			size = Vector3.new(length, h, WALL_T)
			position = Vector3.new(mid, y0 + h / 2, fixed)
		else
			size = Vector3.new(WALL_T, h, length)
			position = Vector3.new(fixed, y0 + h / 2, mid)
		end
		solidPart("Wall", size, CFrame.new(position), wallColor, material)
		local da, db = math.max(a, decorMin), math.min(b, decorMax)
		if opts.neg then
			decorateSegment(axis, fixed, da, db, y0, y1, -1, opts.neg, crownY)
		end
		if opts.pos then
			decorateSegment(axis, fixed, da, db, y0, y1, 1, opts.pos, crownY)
		end
	end

	local cursor = from
	local openings: { Opening } = opts.openings or {}
	for _, opening in openings do
		local top = opening[3] or OPENING_H
		segment(cursor, opening[1], 0, height)
		segment(opening[1], opening[2], top, height) -- перемычка над проёмом
		if opts.neg then
			doorFrame(axis, fixed, opening[1], opening[2], -1, opts.neg, top)
		end
		if opts.pos then
			doorFrame(axis, fixed, opening[1], opening[2], 1, opts.pos, top)
		end
		cursor = opening[2]
	end
	segment(cursor, to, 0, height)
end

---------------------------------------------------------------- проходы между комнатами

-- Проход — отрезок на границе двух соседних комнат (между их стенами). Каждая комната сама
-- находит проходы на своих стенах и оставляет в них проём.
type Doorway = { axis: string, line: number, from: number, to: number, top: number }

local doorways: { Doorway } = {}

local function addDoorway(k: number, x1: number, z1: number, x2: number, z2: number, top: number)
	local a, b = rotXZ(k, x1, z1)
	local c, d = rotXZ(k, x2, z2)
	if math.abs(b - d) < 0.01 then
		table.insert(doorways, { axis = "X", line = b, from = math.min(a, c), to = math.max(a, c), top = top })
	else
		table.insert(doorways, { axis = "Z", line = a, from = math.min(b, d), to = math.max(b, d), top = top })
	end
end

local function openingsFor(axis: string, fixed: number, from: number, to: number): { Opening }
	local list: { Opening } = {}
	for _, doorway in doorways do
		if doorway.axis == axis and math.abs(doorway.line - fixed) <= 0.75 and doorway.from >= from - 0.01 and doorway.to <= to + 0.01 then
			table.insert(list, { doorway.from, doorway.to, doorway.top })
		end
	end
	table.sort(list, function(p, q)
		return p[1] < q[1]
	end)
	return list
end

local function insideOpening(openings: { Opening }, along: number, margin: number): boolean
	for _, opening in openings do
		if along > opening[1] - margin and along < opening[2] + margin then
			return true
		end
	end
	return false
end

---------------------------------------------------------------- потолки, полы, колонны

-- Потолок на высоте y. skylight — стеклянный проём (свет днём сверху). Возвращает плиты потолка.
local function ceiling(area: Rect, y: number, skylight: Rect?, color: Color3?, glassName: string?): { Part }
	local slabs: { Part } = {}
	local function slab(x0: number, x1: number, z0: number, z1: number)
		if x1 - x0 <= 0 or z1 - z0 <= 0 then
			return
		end
		table.insert(slabs, solidPart("Ceiling", Vector3.new(x1 - x0, 1, z1 - z0), CFrame.new((x0 + x1) / 2, y + 0.5, (z0 + z1) / 2), color or COLORS.Ceiling))
	end
	if not skylight then
		slab(area.minX, area.maxX, area.minZ, area.maxZ)
		return slabs
	end
	local s = skylight
	slab(area.minX, area.maxX, area.minZ, s.minZ)
	slab(area.minX, area.maxX, s.maxZ, area.maxZ)
	slab(area.minX, s.minX, s.minZ, s.maxZ)
	slab(s.maxX, area.maxX, s.minZ, s.maxZ)
	local width, depth = s.maxX - s.minX, s.maxZ - s.minZ
	local centerX, centerZ = (s.minX + s.maxX) / 2, (s.minZ + s.maxZ) / 2
	local glass = solidPart(glassName or "HallSkylight", Vector3.new(width, 0.3, depth), CFrame.new(centerX, y + 0.85, centerZ), COLORS.Glass, Enum.Material.Glass)
	glass.Transparency = 0.6
	glass.CastShadow = false
	-- Золотая рама и переплёт
	local bar = 0.5
	decorPart("SkylightFrame", Vector3.new(width + bar, 0.4, bar), CFrame.new(centerX, y + 0.2, s.minZ), COLORS.Gold, Enum.Material.Metal)
	decorPart("SkylightFrame", Vector3.new(width + bar, 0.4, bar), CFrame.new(centerX, y + 0.2, s.maxZ), COLORS.Gold, Enum.Material.Metal)
	decorPart("SkylightFrame", Vector3.new(bar, 0.4, depth), CFrame.new(s.minX, y + 0.2, centerZ), COLORS.Gold, Enum.Material.Metal)
	decorPart("SkylightFrame", Vector3.new(bar, 0.4, depth), CFrame.new(s.maxX, y + 0.2, centerZ), COLORS.Gold, Enum.Material.Metal)
	for i = 1, 3 do
		local x = s.minX + width * i / 4
		decorPart("SkylightBar", Vector3.new(0.25, 0.3, depth), CFrame.new(x, y + 0.7, centerZ), COLORS.Gold, Enum.Material.Metal)
		local z = s.minZ + depth * i / 4
		decorPart("SkylightBar", Vector3.new(width, 0.3, 0.25), CFrame.new(centerX, y + 0.7, z), COLORS.Gold, Enum.Material.Metal)
	end
	return slabs
end

-- Шахматная плитка поверх пола (только тёмные клетки).
local function checkerTiles(area: Rect, tile: number, color: Color3)
	local countX = math.floor((area.maxX - area.minX) / tile)
	local countZ = math.floor((area.maxZ - area.minZ) / tile)
	for i = 0, countX - 1 do
		for j = 0, countZ - 1 do
			if (i + j) % 2 == 0 then
				local x = area.minX + (i + 0.5) * tile
				local z = area.minZ + (j + 0.5) * tile
				local part = decorPart("Tile", Vector3.new(tile, 0.04, tile), CFrame.new(x, 0.02, z), color, Enum.Material.Marble)
				part.CanQuery = false
			end
		end
	end
end

-- Классическая колонна: база (её рисует схема), круглый ствол, капитель.
local function column(x: number, z: number, height: number, color: Color3, material: Enum.Material)
	local base = solidPart("Column", Vector3.new(2.8, 0.8, 2.8), CFrame.new(x, 0.4, z), color, material)
	base:SetAttribute("MapObstacle", true)
	local shaftHeight = height - 1.6
	local shaft = solidPart("ColumnShaft", Vector3.new(shaftHeight, 2, 2), CFrame.new(x, 0.8 + shaftHeight / 2, z) * CFrame.Angles(0, 0, math.rad(90)), color, material)
	shaft.Shape = Enum.PartType.Cylinder
	solidPart("ColumnTop", Vector3.new(2.8, 0.8, 2.8), CFrame.new(x, height - 0.4, z), color, material)
end

---------------------------------------------------------------- картины, люстры, растения

-- Картина-украшение. wallPoint — точка на средней линии стены, facing — куда смотрит картина.
local function wallPainting(wallPoint: Vector3, facing: Vector3, width: number, height: number)
	paletteIndex = paletteIndex % #PALETTES + 1
	local palette = PALETTES[paletteIndex]
	local look = CFrame.lookAt(wallPoint, wallPoint + facing)
	decorPart("PaintingFrame", Vector3.new(width + 0.6, height + 0.6, 0.3), look * CFrame.new(0, 0, -0.8), COLORS.Gold, Enum.Material.Metal)
	local canvas = decorPart("PaintingCanvas", Vector3.new(width, height, 0.1), look * CFrame.new(0, 0, -1), COLORS.Canvas)
	local gui = surfaceGui(canvas, Enum.NormalId.Front, 30, 1)
	local root = guiFrame(gui, UDim2.new(), UDim2.fromScale(1, 1), Color3.new(1, 1, 1), 1)
	root.ClipsDescendants = true
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(hex(palette.top), hex(palette.bottom))
	gradient.Rotation = 90
	gradient.Parent = root
	local sun = guiFrame(root, UDim2.fromScale(0.62, 0.18), UDim2.fromScale(0.16, 0.16 * width / height), hex(palette.sun), 2)
	corner(sun, UDim.new(0.5, 0))
	local far = guiFrame(root, UDim2.fromScale(-0.25, 0.5), UDim2.fromScale(0.95, 0.9), hex(palette.far), 3)
	corner(far, UDim.new(0.5, 0))
	local hill = guiFrame(root, UDim2.fromScale(0.3, 0.62), UDim2.fromScale(1.05, 0.9), hex(palette.hill), 4)
	corner(hill, UDim.new(0.5, 0))
end

-- Люстра: горит только днём (MapBuilder.setDayLights). drop — на сколько висит ниже потолка.
local function chandelier(x: number, z: number, ceilingY: number, drop: number?, shadows: boolean?)
	local settings = Config.Lighting.Chandelier
	local hangY = ceilingY - (drop or 3.2)
	decorPart("ChandelierChain", Vector3.new(0.2, ceilingY - hangY, 0.2), CFrame.new(x, (ceilingY + hangY) / 2, z), COLORS.Gold, Enum.Material.Metal)
	local ring = decorPart("Chandelier", Vector3.new(0.4, 4.4, 4.4), CFrame.new(x, hangY, z) * CFrame.Angles(0, 0, math.rad(90)), COLORS.Gold, Enum.Material.Metal)
	ring.Shape = Enum.PartType.Cylinder
	local core = decorPart("ChandelierCore", Vector3.new(1.2, 1.2, 1.2), CFrame.new(x, hangY - 0.5, z), COLORS.Gold, Enum.Material.Metal)
	core.Shape = Enum.PartType.Ball
	local light = Instance.new("PointLight")
	light.Range = settings.Range
	light.Brightness = settings.Brightness
	light.Color = settings.Color
	light.Shadows = shadows == true
	light:SetAttribute(DAY_LIGHT, true)
	light.Parent = core
	-- Этап 5, блок F2: изогнутые рожки к свечам, чашечки, хрустальные подвески, корона сверху
	local crown = decorPart("ChandelierCrown", Vector3.new(0.3, 2, 2), CFrame.new(x, hangY + 1.6, z) * CFrame.Angles(0, 0, math.rad(90)), COLORS.Gold, Enum.Material.Metal)
	crown.Shape = Enum.PartType.Cylinder
	local pendant = decorPart("ChandelierDrop", Vector3.new(0.5, 0.5, 0.5), CFrame.new(x, hangY - 1.3, z), hex("DFF6FF"), Enum.Material.Glass)
	pendant.Shape = Enum.PartType.Ball
	pendant.Transparency = 0.3
	for i = 1, 6 do
		local angle = i / 6 * math.pi * 2
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local base = Vector3.new(x, hangY, z)
		local armFrom, armTo = base + out * 0.5 + Vector3.new(0, -0.45, 0), base + out * 2 + Vector3.new(0, 0.1, 0)
		decorPart("ChandelierArm", Vector3.new(0.14, 0.14, (armTo - armFrom).Magnitude), CFrame.lookAt((armFrom + armTo) / 2, armTo), COLORS.Gold, Enum.Material.Metal)
		local cup = decorPart("CandleCup", Vector3.new(0.2, 0.5, 0.5), CFrame.new(base + out * 2 + Vector3.new(0, 0.18, 0)) * CFrame.Angles(0, 0, math.rad(90)), COLORS.Gold, Enum.Material.Metal)
		cup.Shape = Enum.PartType.Cylinder
		local bulb = decorPart("Bulb", Vector3.new(0.6, 0.6, 0.6), CFrame.new(x + math.cos(angle) * 2, hangY + 0.5, z + math.sin(angle) * 2), settings.Color, Enum.Material.Neon)
		bulb.Shape = Enum.PartType.Ball
		bulb:SetAttribute(DAY_LIGHT, true)
		local crystal = decorPart("Crystal", Vector3.new(0.22, 0.4, 0.22), CFrame.new(base + Vector3.new(math.cos(angle + 0.52), 0, math.sin(angle + 0.52)) * 2.1 + Vector3.new(0, -0.45, 0)) * CFrame.Angles(0, angle, math.rad(45)), hex("DFF6FF"), Enum.Material.Glass)
		crystal.Transparency = 0.3
	end
end

-- Растение в кадке (этап 5, блок F2): терракотовый горшок с ободом и золотым пояском, земля, пышная крона из шаров
-- и листья-перья, торчащие во все стороны. Твёрдый только горшок (2 × 2), как раньше.
local function plant(x: number, z: number)
	local pot = solidPart("PlantPot", Vector3.new(1.6, 2, 2), CFrame.new(x, 0.8, z) * CFrame.Angles(0, 0, math.rad(90)), COLORS.Terracotta)
	pot.Shape = Enum.PartType.Cylinder
	local rim = decorPart("PlantPotRim", Vector3.new(0.3, 2.3, 2.3), CFrame.new(x, 1.6, z) * CFrame.Angles(0, 0, math.rad(90)), COLORS.Terracotta)
	rim.Shape = Enum.PartType.Cylinder
	local band = decorPart("PlantPotBand", Vector3.new(0.16, 2.06, 2.06), CFrame.new(x, 0.75, z) * CFrame.Angles(0, 0, math.rad(90)), COLORS.Gold, Enum.Material.Metal)
	band.Shape = Enum.PartType.Cylinder
	local soil = decorPart("PlantSoil", Vector3.new(0.1, 1.9, 1.9), CFrame.new(x, 1.74, z) * CFrame.Angles(0, 0, math.rad(90)), hex("3B2A1E"), Enum.Material.Ground)
	soil.Shape = Enum.PartType.Cylinder
	local leaves = decorPart("Leaves", Vector3.new(2.8, 2.8, 2.8), CFrame.new(x, 2.8, z), COLORS.Leaves, Enum.Material.Grass)
	leaves.Shape = Enum.PartType.Ball
	local top = decorPart("Leaves", Vector3.new(1.9, 1.9, 1.9), CFrame.new(x + 0.3, 4, z - 0.2), COLORS.LeavesLight, Enum.Material.Grass)
	top.Shape = Enum.PartType.Ball
	local side = decorPart("Leaves", Vector3.new(1.6, 1.6, 1.6), CFrame.new(x - 0.8, 3.3, z + 0.6), COLORS.LeavesLight, Enum.Material.Grass)
	side.Shape = Enum.PartType.Ball
	for i = 0, 5 do
		local blade = CFrame.new(x, 2.4, z) * CFrame.Angles(0, i * math.pi / 3 + 0.3, 0) * CFrame.Angles(math.rad(35), 0, 0) * CFrame.new(0, 0, -1.6)
		decorPart("Frond", Vector3.new(0.5, 0.08, 1.8), blade, if i % 2 == 0 then COLORS.Leaves else COLORS.LeavesLight, Enum.Material.Grass)
	end
end

-- Лампа на стене: светящаяся планка + точечный свет. Ночью это почти единственный свет в залах.
local function newLamp(parent: Instance, position: Vector3, size: Vector3, settings: { Range: number, Brightness: number, Color: Color3 }): Part
	local lamp = newPart(parent, "Lamp", size, CFrame.new(position), settings.Color, Enum.Material.Neon)
	lamp.CanCollide = false
	lamp.CanQuery = false
	lamp.CastShadow = false
	local light = Instance.new("PointLight")
	light.Range = settings.Range
	light.Brightness = settings.Brightness
	light.Color = settings.Color
	light.Parent = lamp
	if settings == Config.Lighting.NightLamp then
		lamp:SetAttribute("NightLamp", true) -- дежурная лампа: гаснет в блэкаут (BlackoutService)
	end
	return lamp
end

---------------------------------------------------------------- комнаты

export type RoomSpec = {
	name: string,
	rect: Rect, -- пол внутри стен
	height: number,
	style: WallStyle,
	floorColor: Color3,
	floorMaterial: Enum.Material,
	hall: string?, -- атрибут Hall у пола: схема, туристы, открыт ли зал (nil — не часть музея)
	wander: boolean?, -- false — туристы сюда не ходят (служебные помещения)
	skylight: Rect?,
	skylightName: string?, -- имя стекла (MapSchema.Skylight — только у центра)
	ceilingColor: Color3?,
	lampSpacing: number?, -- шаг дежурных ламп по длинным стенам; 0 — без ламп
	area: string?, -- название места для надписей (атрибут Area у пола): «CENTER HALL», «SOUTH CORRIDOR»
}

type BuiltRoom = { rect: Rect, kind: string }
local builtRooms: { BuiltRoom } = {} -- для схемы на стенде MUSEUM MAP

-- Комната: пол, 4 стены с отделкой изнутри и проёмами, потолок, дежурные лампы. Возвращает пол и плиты потолка.
local function buildRoom(spec: RoomSpec, kind: string?): (Part, { Part })
	local r = spec.rect
	local h = spec.height
	local floor = solidPart(
		spec.name .. "Floor",
		Vector3.new(r.maxX - r.minX + 2, 1, r.maxZ - r.minZ + 2),
		CFrame.new((r.minX + r.maxX) / 2, -0.5, (r.minZ + r.maxZ) / 2),
		spec.floorColor,
		spec.floorMaterial
	)
	if spec.hall then
		floor:SetAttribute("Hall", spec.hall) -- по этим полам рисуется схема и гуляют туристы
	end
	if spec.wander == false then
		floor:SetAttribute("Wander", false)
	end
	if spec.area then
		floor:SetAttribute(MapSchema.AreaAttribute, spec.area) -- «GLASS ALARM — WEST CORRIDOR!» (блок 3)
	end
	table.insert(builtRooms, { rect = r, kind = kind or spec.hall or "Main" })

	local walls = {
		{ axis = "X", fixed = r.minZ - 0.5, from = r.minX - 1, to = r.maxX + 1, side = 1, dmin = r.minX, dmax = r.maxX },
		{ axis = "X", fixed = r.maxZ + 0.5, from = r.minX - 1, to = r.maxX + 1, side = -1, dmin = r.minX, dmax = r.maxX },
		{ axis = "Z", fixed = r.minX - 0.5, from = r.minZ, to = r.maxZ, side = 1, dmin = r.minZ, dmax = r.maxZ },
		{ axis = "Z", fixed = r.maxX + 0.5, from = r.minZ, to = r.maxZ, side = -1, dmin = r.minZ, dmax = r.maxZ },
	}
	local spacing = spec.lampSpacing or 24
	local longX = (r.maxX - r.minX) >= (r.maxZ - r.minZ)
	local lampY = math.min(10, h - 4)
	for index, w in walls do
		local openings = openingsFor(w.axis, w.fixed, w.from, w.to)
		newWall(w.axis, w.fixed, w.from, w.to, h, {
			openings = openings,
			neg = if w.side < 0 then spec.style else nil,
			pos = if w.side > 0 then spec.style else nil,
			decorMin = w.dmin,
			decorMax = w.dmax,
		})
		-- Дежурные лампы по длинным стенам, на второй стене со сдвигом на полшага
		if spacing > 0 and (w.axis == "X") == longX then
			local length = w.dmax - w.dmin
			local count = math.max(1, math.floor(length / spacing))
			local shift = if index % 2 == 0 and count > 1 then 0.25 else 0
			for i = 1, count do
				local along = w.dmin + length * math.clamp((i - 0.5) / count + shift / count, 0.05, 0.95)
				if not insideOpening(openings, along, 2) then
					local face = w.fixed + w.side * (WALL_T / 2 + 0.2)
					local position = if w.axis == "X" then Vector3.new(along, lampY, face) else Vector3.new(face, lampY, along)
					local size = if w.axis == "X" then Vector3.new(1.6, 0.4, 0.3) else Vector3.new(0.3, 0.4, 1.6)
					newLamp(propsFolder, position, size, Config.Lighting.NightLamp)
				end
			end
		end
	end
	local slabs = ceiling(rect(r.minX - 1, r.maxX + 1, r.minZ - 1, r.maxZ + 1), h, spec.skylight, spec.ceilingColor, spec.skylightName)
	return floor, slabs
end

-- Точка на внутренней поверхности стены комнаты r: side — "N" (−Z), "S" (+Z), "W" (−X), "E" (+X).
local function onWall(r: Rect, side: string, along: number, y: number): (Vector3, Vector3)
	if side == "N" then
		return Vector3.new(along, y, r.minZ), Vector3.new(0, 0, 1)
	elseif side == "S" then
		return Vector3.new(along, y, r.maxZ), Vector3.new(0, 0, -1)
	elseif side == "W" then
		return Vector3.new(r.minX, y, along), Vector3.new(1, 0, 0)
	end
	return Vector3.new(r.maxX, y, along), Vector3.new(-1, 0, 0)
end

-- Картина на стене комнаты (wallPainting ждёт точку на средней линии стены).
local function paintingOn(r: Rect, side: string, along: number, y: number, width: number, height: number)
	local point, facing = onWall(r, side, along, y)
	wallPainting(point - facing * (WALL_T / 2), facing, width, height)
end

---------------------------------------------------------------- модели-заглушки

-- Помощники для заглушек (этап 5, блок F2 + R1): цилиндр, ось-цилиндр, шар, клин, коробка.
local function stubCyl(name: string, height: number, diameter: number, position: Vector3, color: Color3, material: Enum.Material?, collide: boolean?): ModelLibrary.StubPart
	return { name = name, size = Vector3.new(height, diameter, diameter), offset = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90)), color = color, material = material, shape = Enum.PartType.Cylinder, collide = collide }
end

local function stubAxisCyl(name: string, length: number, diameter: number, offset: CFrame, color: Color3, material: Enum.Material?, collide: boolean?): ModelLibrary.StubPart
	return { name = name, size = Vector3.new(length, diameter, diameter), offset = offset, color = color, material = material, shape = Enum.PartType.Cylinder, collide = collide }
end

local function stubBall(name: string, diameter: number, position: Vector3, color: Color3, material: Enum.Material?): ModelLibrary.StubPart
	return { name = name, size = Vector3.new(diameter, diameter, diameter), offset = CFrame.new(position), color = color, material = material, shape = Enum.PartType.Ball, collide = false }
end

local function stubBox(name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, collide: boolean?): ModelLibrary.StubPart
	return { name = name, size = size, offset = offset, color = color, material = material, collide = collide }
end

local function stubWedge(name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, collide: boolean?): ModelLibrary.StubPart
	return { name = name, size = size, offset = offset, color = color, material = material, wedge = true, collide = collide }
end

-- Банкетка без спинки (R3): стёганое тёмно-синее сиденье с боковыми валиками, золотыми пуговицами
-- и кантом, рама с латунными уголками, точёные ножки с воротниками и H-перекладина. 6.2 × 2.2, низ по центру.
local function benchStub(): { ModelLibrary.StubPart }
	local brassDark = hex("C9922A")
	local list: { ModelLibrary.StubPart } = {
		{ name = "Seat", size = Vector3.new(5.6, 0.52, 2), offset = CFrame.new(0, 1.36, 0), color = COLORS.Navy, material = Enum.Material.Fabric },
		{ name = "SeatSeam", size = Vector3.new(5.62, 0.04, 0.05), offset = CFrame.new(0, 1.62, 0), color = hex("162646"), material = Enum.Material.Fabric, collide = false },
		{ name = "Piping", size = Vector3.new(6.1, 0.08, 2.08), offset = CFrame.new(0, 1.16, 0), color = COLORS.Gold, material = Enum.Material.Metal, collide = false },
		{ name = "Frame", size = Vector3.new(6.2, 0.2, 2.2), offset = CFrame.new(0, 1, 0), color = COLORS.Gold, material = Enum.Material.Metal },
		{ name = "FrameStep", size = Vector3.new(5.96, 0.1, 1.98), offset = CFrame.new(0, 0.87, 0), color = brassDark, material = Enum.Material.Metal, collide = false },
		{ name = "Apron", size = Vector3.new(5.4, 0.26, 0.08), offset = CFrame.new(0, 0.76, -0.96), color = COLORS.DarkWood, material = Enum.Material.Wood, collide = false },
		{ name = "Apron", size = Vector3.new(5.4, 0.26, 0.08), offset = CFrame.new(0, 0.76, 0.96), color = COLORS.DarkWood, material = Enum.Material.Wood, collide = false },
		{ name = "ApronSideL", size = Vector3.new(0.08, 0.26, 1.6), offset = CFrame.new(-2.8, 0.76, 0), color = COLORS.DarkWood, material = Enum.Material.Wood, collide = false },
		{ name = "ApronSideR", size = Vector3.new(0.08, 0.26, 1.6), offset = CFrame.new(2.8, 0.76, 0), color = COLORS.DarkWood, material = Enum.Material.Wood, collide = false },
		{ name = "Stretcher", size = Vector3.new(5.6, 0.12, 0.14), offset = CFrame.new(0, 0.35, 0), color = COLORS.Gold, material = Enum.Material.Metal, collide = false },
		{ name = "StretcherL", size = Vector3.new(0.14, 0.12, 1.6), offset = CFrame.new(-2.8, 0.35, 0), color = COLORS.Gold, material = Enum.Material.Metal, collide = false },
		{ name = "StretcherR", size = Vector3.new(0.14, 0.12, 1.6), offset = CFrame.new(2.8, 0.35, 0), color = COLORS.Gold, material = Enum.Material.Metal, collide = false },
		stubBall("StretcherHub", 0.28, Vector3.new(0, 0.35, 0), brassDark, Enum.Material.Metal),
	}
	for _, x in { -2.8, 2.8 } do
		table.insert(list, stubAxisCyl("SeatRoll", 2, 0.52, CFrame.new(x, 1.36, 0) * CFrame.Angles(0, math.rad(90), 0), COLORS.Navy, Enum.Material.Fabric, false))
		table.insert(list, stubAxisCyl("RollPiping", 2.06, 0.42, CFrame.new(x + (if x < 0 then -0.22 else 0.22), 1.36, 0) * CFrame.Angles(0, math.rad(90), 0), COLORS.Gold, Enum.Material.Metal, false))
		for _, z in { -0.8, 0.8 } do
			table.insert(list, stubCyl("Leg", 0.85, 0.28, Vector3.new(x, 0.52, z), COLORS.Gold, Enum.Material.Metal))
			table.insert(list, stubCyl("LegCollar", 0.1, 0.38, Vector3.new(x, 0.84, z), brassDark, Enum.Material.Metal, false))
			table.insert(list, stubCyl("LegRing", 0.08, 0.34, Vector3.new(x, 0.35, z), brassDark, Enum.Material.Metal, false))
			table.insert(list, stubBall("Foot", 0.36, Vector3.new(x, 0.18, z), COLORS.Gold, Enum.Material.Metal))
		end
	end
	for i = -2, 2 do
		for _, z in { -0.45, 0.45 } do
			table.insert(list, stubBall("Tuft", 0.14, Vector3.new(i * 1.1 + (if z > 0 then 0.5 else 0), 1.62, z), COLORS.Gold, Enum.Material.Metal))
		end
	end
	return list
end
local BENCH_STUB: { ModelLibrary.StubPart } = benchStub()

-- Створка входной двери (R3): стекло в золотой раме с внутренним багетом, решётка внизу, медальон
-- с ромбом, матовая полоса с окантовкой, трубчатые ручки на стойках и заклёпки. Низ по центру, край в +X.
local function buildEntranceDoorStub(): { ModelLibrary.StubPart }
	local brassDark = hex("C9922A")
	local list: { ModelLibrary.StubPart } = {
		{ name = "StileOuter", size = Vector3.new(0.45, DOOR_H, 0.4), offset = CFrame.new(-2.275, DOOR_H / 2, 0), color = COLORS.Gold, material = Enum.Material.Metal },
		{ name = "StileInner", size = Vector3.new(0.45, DOOR_H, 0.4), offset = CFrame.new(2.275, DOOR_H / 2, 0), color = COLORS.Gold, material = Enum.Material.Metal },
		{ name = "RailTop", size = Vector3.new(4.1, 0.52, 0.4), offset = CFrame.new(0, DOOR_H - 0.26, 0), color = COLORS.Gold, material = Enum.Material.Metal },
		{ name = "RailBottom", size = Vector3.new(4.1, 0.9, 0.4), offset = CFrame.new(0, 0.45, 0), color = COLORS.Gold, material = Enum.Material.Metal },
		{ name = "KickPlate", size = Vector3.new(3.9, 0.55, 0.44), offset = CFrame.new(0, 0.45, 0), color = brassDark, material = Enum.Material.Metal, collide = false },
		{ name = "RailMiddle", size = Vector3.new(4.1, 0.34, 0.4), offset = CFrame.new(0, 3.2, 0), color = COLORS.Gold, material = Enum.Material.Metal },
		{ name = "GlassLow", size = Vector3.new(4.1, 2.15, 0.12), offset = CFrame.new(0, 1.975, 0), color = COLORS.Glass, material = Enum.Material.Glass, transparency = 0.55 },
		{ name = "GlassHigh", size = Vector3.new(4.1, 6.1, 0.12), offset = CFrame.new(0, 6.4, 0), color = COLORS.Glass, material = Enum.Material.Glass, transparency = 0.55 },
		-- Внутренняя решётка в нижней секции и медальон на верхнем стекле
		{ name = "MullionV", size = Vector3.new(0.1, 2.1, 0.18), offset = CFrame.new(0, 1.98, 0), color = brassDark, material = Enum.Material.Metal, collide = false },
		{ name = "MullionH", size = Vector3.new(4.05, 0.1, 0.18), offset = CFrame.new(0, 1.98, 0), color = brassDark, material = Enum.Material.Metal, collide = false },
		{ name = "Emblem", size = Vector3.new(0.16, 1.32, 1.32), offset = CFrame.new(0, 6.4, 0) * CFrame.Angles(0, math.rad(90), 0), color = COLORS.Gold, material = Enum.Material.Metal, shape = Enum.PartType.Cylinder, collide = false },
		{ name = "EmblemCore", size = Vector3.new(0.18, 0.94, 0.94), offset = CFrame.new(0, 6.4, 0) * CFrame.Angles(0, math.rad(90), 0), color = COLORS.Navy, material = Enum.Material.Metal, shape = Enum.PartType.Cylinder, collide = false },
		{ name = "EmblemGem", size = Vector3.new(0.42, 0.42, 0.22), offset = CFrame.new(0, 6.4, 0) * CFrame.Angles(0, 0, math.rad(45)), color = COLORS.Gold, material = Enum.Material.Metal, collide = false },
		-- Матовая полоса с золотыми кантами
		{ name = "Frost", size = Vector3.new(4.1, 0.5, 0.14), offset = CFrame.new(0, 4.8, 0), color = hex("F4FAFF"), material = Enum.Material.Glass, transparency = 0.35 },
		{ name = "FrostTrimTop", size = Vector3.new(4.05, 0.06, 0.17), offset = CFrame.new(0, 5.06, 0), color = COLORS.Gold, material = Enum.Material.Metal, collide = false },
		{ name = "FrostTrimBot", size = Vector3.new(4.05, 0.06, 0.17), offset = CFrame.new(0, 4.54, 0), color = COLORS.Gold, material = Enum.Material.Metal, collide = false },
		-- Ручки с обеих сторон на накладках и стойках
		{ name = "PushPlateIn", size = Vector3.new(0.52, 2.7, 0.05), offset = CFrame.new(1.7, 4.6, -0.21), color = COLORS.Gold, material = Enum.Material.Metal, collide = false },
		{ name = "PushPlateOut", size = Vector3.new(0.52, 2.7, 0.05), offset = CFrame.new(1.7, 4.6, 0.21), color = COLORS.Gold, material = Enum.Material.Metal, collide = false },
		{ name = "HandleIn", size = Vector3.new(2.2, 0.16, 0.16), offset = CFrame.new(1.7, 4.6, -0.44) * CFrame.Angles(0, 0, math.rad(90)), color = COLORS.WhiteMarble, material = Enum.Material.Metal, shape = Enum.PartType.Cylinder, collide = false },
		{ name = "HandleOut", size = Vector3.new(2.2, 0.16, 0.16), offset = CFrame.new(1.7, 4.6, 0.44) * CFrame.Angles(0, 0, math.rad(90)), color = COLORS.WhiteMarble, material = Enum.Material.Metal, shape = Enum.PartType.Cylinder, collide = false },
	}
	for _, z in { -0.32, 0.32 } do
		for _, y in { 3.7, 5.5 } do
			table.insert(list, stubAxisCyl("HandleStand", 0.26, 0.14, CFrame.new(1.7, y, z) * CFrame.Angles(0, math.rad(90), 0), brassDark, Enum.Material.Metal, false))
		end
	end
	for _, x in { -2.275, 2.275 } do
		for _, y in { 0.45, DOOR_H - 0.26 } do
			table.insert(list, { name = "Stud", size = Vector3.new(0.24, 0.24, 0.48), offset = CFrame.new(x, y, 0), color = COLORS.WhiteMarble, material = Enum.Material.Metal, shape = Enum.PartType.Ball, collide = false })
		end
	end
	return list
end
local ENTRANCE_DOOR_STUB: { ModelLibrary.StubPart } = buildEntranceDoorStub()

-- Створка двери STAFF ONLY: серый металл, окошко, табличка, ручка. Низ по центру.
local STAFF_DOOR_STUB: { ModelLibrary.StubPart } = {
	{ name = "Panel", size = Vector3.new(5.8, OPENING_H - 0.2, 0.3), offset = CFrame.new(0, (OPENING_H - 0.2) / 2, 0), color = hex("6E7686"), material = Enum.Material.Metal },
	{ name = "Window", size = Vector3.new(1.6, 1.6, 0.34), offset = CFrame.new(0, 6.4, 0), color = COLORS.Glass, material = Enum.Material.Glass, transparency = 0.4 },
	{ name = "KickPlate", size = Vector3.new(5.4, 1.1, 0.36), offset = CFrame.new(0, 0.75, 0), color = hex("4A5060"), material = Enum.Material.DiamondPlate },
	{ name = "Stripe", size = Vector3.new(5.8, 0.4, 0.34), offset = CFrame.new(0, 4.2, 0), color = hex("F2C230") },
	{ name = "Handle", size = Vector3.new(0.9, 0.2, 0.2), offset = CFrame.new(2.1, 4.2, -0.3), color = COLORS.WhiteMarble, material = Enum.Material.Metal },
	{ name = "HandleBack", size = Vector3.new(0.9, 0.2, 0.2), offset = CFrame.new(2.1, 4.2, 0.3), color = COLORS.WhiteMarble, material = Enum.Material.Metal },
	-- Этап 5, блок F2: рамка окошка, петли, решётка вентиляции, табличка
	{ name = "WindowFrame", size = Vector3.new(1.9, 1.9, 0.32), offset = CFrame.new(0, 6.4, 0), color = hex("3A4050"), material = Enum.Material.Metal },
	{ name = "Hinge", size = Vector3.new(0.6, 0.24, 0.24), offset = CFrame.new(-2.9, 1.6, 0) * CFrame.Angles(0, 0, math.rad(90)), color = hex("3A4050"), material = Enum.Material.Metal, shape = Enum.PartType.Cylinder },
	{ name = "Hinge", size = Vector3.new(0.6, 0.24, 0.24), offset = CFrame.new(-2.9, 4.4, 0) * CFrame.Angles(0, 0, math.rad(90)), color = hex("3A4050"), material = Enum.Material.Metal, shape = Enum.PartType.Cylinder },
	{ name = "Hinge", size = Vector3.new(0.6, 0.24, 0.24), offset = CFrame.new(-2.9, 7.2, 0) * CFrame.Angles(0, 0, math.rad(90)), color = hex("3A4050"), material = Enum.Material.Metal, shape = Enum.PartType.Cylinder },
	{ name = "Vent", size = Vector3.new(2, 0.12, 0.34), offset = CFrame.new(0, 1.7, 0), color = hex("3A4050"), material = Enum.Material.Metal },
	{ name = "Vent", size = Vector3.new(2, 0.12, 0.34), offset = CFrame.new(0, 1.95, 0), color = hex("3A4050"), material = Enum.Material.Metal },
	{ name = "Vent", size = Vector3.new(2, 0.12, 0.34), offset = CFrame.new(0, 2.2, 0), color = hex("3A4050"), material = Enum.Material.Metal },
	{ name = "SignPlate", size = Vector3.new(1.6, 0.5, 0.34), offset = CFrame.new(0, 5.1, 0), color = COLORS.Red },
}

-- Витрина-укрытие (R1): резная тумба тёмного дерева с фасками, латунной фурнитурой, точёными стойками и подсветкой.
-- Низ по центру, 4 × 2; Glass сохранён цельной деталью для HeistFx (трещины и осколки).
local function buildDisplayCaseStub(): { ModelLibrary.StubPart }
	local woodPanel = hex("4A2A16")
	local brassDark = hex("C9922A")
	local lightWarm = hex("FFE7B8")
	local list: { ModelLibrary.StubPart } = {
		stubBox("Base", Vector3.new(4, 2.4, 2), CFrame.new(0, 1.2, 0), COLORS.DarkWood, Enum.Material.Wood),
		stubBox("Plinth", Vector3.new(4.2, 0.3, 2.2), CFrame.new(0, 0.15, 0), COLORS.Gold, Enum.Material.Metal),
		stubBox("Trim", Vector3.new(4.2, 0.2, 2.2), CFrame.new(0, 2.5, 0), COLORS.Gold, Enum.Material.Metal),
		stubBox("Velvet", Vector3.new(3.6, 0.1, 1.6), CFrame.new(0, 2.65, 0), COLORS.Velvet, Enum.Material.Fabric),
		{ name = "Glass", size = Vector3.new(3.8, 1.7, 1.8), offset = CFrame.new(0, 3.45, 0), color = COLORS.Glass, material = Enum.Material.Glass, transparency = 0.65, reflectance = 0.12 },
		stubBox("Lid", Vector3.new(4, 0.15, 2), CFrame.new(0, 4.37, 0), COLORS.Gold, Enum.Material.Metal),
		-- Резные панели, молдинг по краю крышки и замок (перед −Z оставлен ровным под frontPlaque на z = -1.06)
		stubBox("VelvetPiping", Vector3.new(3.68, 0.05, 1.68), CFrame.new(0, 2.64, 0), COLORS.Gold, Enum.Material.Metal, false),
		stubBox("WaistCap", Vector3.new(3.96, 0.07, 1.96), CFrame.new(0, 2.62, 0), brassDark, Enum.Material.Metal, false),
		stubBox("Panel", Vector3.new(3.2, 1.45, 0.05), CFrame.new(0, 1.3, -1.01), woodPanel, Enum.Material.Wood, false),
		stubBox("Panel", Vector3.new(3.2, 1.45, 0.05), CFrame.new(0, 1.3, 1.01), woodPanel, Enum.Material.Wood, false),
		stubBox("PanelSide", Vector3.new(0.05, 1.45, 1.36), CFrame.new(-2.01, 1.3, 0), woodPanel, Enum.Material.Wood, false),
		stubBox("PanelSide", Vector3.new(0.05, 1.45, 1.36), CFrame.new(2.01, 1.3, 0), woodPanel, Enum.Material.Wood, false),
		stubBox("Lock", Vector3.new(0.24, 0.28, 0.06), CFrame.new(0, 2.22, -1.03), COLORS.Gold, Enum.Material.Metal, false),
		stubBox("Keyhole", Vector3.new(0.06, 0.13, 0.07), CFrame.new(0, 2.21, -1.035), COLORS.Dark, Enum.Material.Metal, false),
		-- Ступенчатая корона крышки и внутренняя подсветка с двумя софитами
		stubBox("LidCrown", Vector3.new(3.64, 0.14, 1.64), CFrame.new(0, 4.51, 0), brassDark, Enum.Material.Metal, false),
		stubWedge("LidBevelF", Vector3.new(3.64, 0.14, 0.18), CFrame.new(0, 4.51, -0.91), COLORS.Gold, Enum.Material.Metal, false),
		stubWedge("LidBevelB", Vector3.new(3.64, 0.14, 0.18), CFrame.new(0, 4.51, 0.91) * CFrame.Angles(0, math.pi, 0), COLORS.Gold, Enum.Material.Metal, false),
		stubBox("LidLight", Vector3.new(3.3, 0.05, 0.12), CFrame.new(0, 4.27, 0), lightWarm, Enum.Material.Neon, false),
	}
	for _, x in { -1.1, 1.1 } do
		table.insert(list, stubCyl("SpotCan", 0.12, 0.24, Vector3.new(x, 4.24, 0), brassDark, Enum.Material.Metal, false))
	end
	for _, x in { -1.89, 1.89 } do
		for _, z in { -0.89, 0.89 } do
			table.insert(list, stubBox("CornerFoot", Vector3.new(0.26, 0.34, 0.26), CFrame.new(x * 1.07, 0.17, z * 1.12), brassDark, Enum.Material.Metal, false))
			table.insert(list, stubCyl("Post", 1.7, 0.14, Vector3.new(x, 3.45, z), COLORS.Gold, Enum.Material.Metal, false))
			table.insert(list, stubCyl("PostRing", 0.08, 0.2, Vector3.new(x, 2.65, z), brassDark, Enum.Material.Metal, false))
			table.insert(list, stubBall("PostCap", 0.22, Vector3.new(x, 4.52, z), COLORS.Gold, Enum.Material.Metal))
		end
	end
	return list
end
local DISPLAY_CASE_STUB: { ModelLibrary.StubPart } = buildDisplayCaseStub()

-- Стойка TICKETS во входном холле: деревянный прилавок с мраморной столешницей. Перед — к посетителю (−Z).
local RECEPTION_STUB: { ModelLibrary.StubPart } = {
	{ name = "Counter", size = Vector3.new(8, 3.2, 2.4), offset = CFrame.new(0, 1.6, 0), color = COLORS.DarkWood, material = Enum.Material.Wood },
	{ name = "Top", size = Vector3.new(8.4, 0.3, 2.8), offset = CFrame.new(0, 3.35, -0.1), color = COLORS.Marble, material = Enum.Material.Marble },
	{ name = "Front", size = Vector3.new(7.6, 2, 0.1), offset = CFrame.new(0, 1.6, -1.25), color = COLORS.Velvet, material = Enum.Material.Fabric },
	{ name = "Trim", size = Vector3.new(8.1, 0.2, 2.5), offset = CFrame.new(0, 0.1, 0), color = COLORS.Gold, material = Enum.Material.Metal },
	{ name = "Register", size = Vector3.new(1.2, 0.8, 1), offset = CFrame.new(2.4, 3.9, 0.3), color = COLORS.Dark },
	{ name = "RegisterScreen", size = Vector3.new(0.9, 0.5, 0.1), offset = CFrame.new(2.4, 4.2, -0.2), color = COLORS.Turquoise, material = Enum.Material.Neon },
	{ name = "Brochures", size = Vector3.new(1.4, 0.5, 0.9), offset = CFrame.new(-2.6, 3.75, -0.4), color = hex("F2C230") },
	{ name = "Bell", size = Vector3.new(0.5, 0.5, 0.5), offset = CFrame.new(0, 3.75, -0.6), color = COLORS.Gold, material = Enum.Material.Metal, shape = Enum.PartType.Ball },
}

-- Щиток POWER (R3): стальной шкаф у стены с дверцей, петлями, вентиляцией, знаком молнии,
-- вольтметром, боковым рубильником, кабелепроводами и индикатором Lamp (для BlackoutService). Задник на z = 0.
local function buildFuseboxStub(): { ModelLibrary.StubPart }
	local steelMid = hex("6E7686")
	local steelLight = hex("8A93A6")
	local steelDark = hex("2B2F3A")
	local hazardYellow = hex("F2C230")
	local list: { ModelLibrary.StubPart } = {
		{ name = "Feet", size = Vector3.new(3.2, 0.36, 1.1), offset = CFrame.new(0, 0.18, -0.55), color = steelDark, material = Enum.Material.Metal },
		{ name = "Cabinet", size = Vector3.new(3, 4.4, 1), offset = CFrame.new(0, 2.58, -0.5), color = steelMid, material = Enum.Material.Metal },
		stubWedge("HoodBevel", Vector3.new(3.16, 0.24, 1.12), CFrame.new(0, 4.9, -0.55), steelDark, Enum.Material.Metal, false),
		{ name = "DoorGasket", size = Vector3.new(2.74, 3.54, 0.06), offset = CFrame.new(0, 2.76, -1.01), color = hex("1C1F26"), collide = false },
		{ name = "Door", size = Vector3.new(2.6, 3.4, 0.1), offset = CFrame.new(0, 2.76, -1.07), color = steelLight, material = Enum.Material.Metal, collide = false },
		{ name = "DoorHandle", size = Vector3.new(0.16, 0.65, 0.14), offset = CFrame.new(1.04, 2.76, -1.16), color = COLORS.Dark, material = Enum.Material.Metal, collide = false },
		{ name = "DoorKey", size = Vector3.new(0.08, 0.14, 0.06), offset = CFrame.new(1.04, 2.4, -1.14), color = COLORS.Gold, material = Enum.Material.Metal, collide = false },
		-- Знак высокого напряжения (ромб и молния)
		{ name = "WarningRim", size = Vector3.new(1.18, 1.18, 0.04), offset = CFrame.new(0, 3.55, -1.13) * CFrame.Angles(0, 0, math.rad(45)), color = hex("1C1F26"), collide = false },
		{ name = "Warning", size = Vector3.new(1.04, 1.04, 0.05), offset = CFrame.new(0, 3.55, -1.14) * CFrame.Angles(0, 0, math.rad(45)), color = hazardYellow, collide = false },
		{ name = "LightningTop", size = Vector3.new(0.16, 0.42, 0.06), offset = CFrame.new(0.05, 3.74, -1.16) * CFrame.Angles(0, 0, math.rad(-25)), color = hex("1C1F26"), collide = false },
		{ name = "LightningMid", size = Vector3.new(0.3, 0.12, 0.06), offset = CFrame.new(0, 3.55, -1.16), color = hex("1C1F26"), collide = false },
		{ name = "LightningBot", size = Vector3.new(0.16, 0.42, 0.06), offset = CFrame.new(-0.05, 3.36, -1.16) * CFrame.Angles(0, 0, math.rad(-25)), color = hex("1C1F26"), collide = false },
		-- Вольтметр на дверце и индикатор Lamp в защитном кольце
		stubAxisCyl("MeterBezel", 0.08, 0.68, CFrame.new(-0.62, 2.35, -1.13) * CFrame.Angles(0, math.rad(90), 0), steelDark, Enum.Material.Metal, false),
		stubAxisCyl("MeterFace", 0.09, 0.54, CFrame.new(-0.62, 2.35, -1.14) * CFrame.Angles(0, math.rad(90), 0), hex("F8FAFC"), nil, false),
		{ name = "MeterNeedle", size = Vector3.new(0.04, 0.24, 0.04), offset = CFrame.new(-0.56, 2.4, -1.19) * CFrame.Angles(0, 0, math.rad(-35)), color = COLORS.Red, collide = false },
		stubAxisCyl("LampBezel", 0.1, 0.54, CFrame.new(-0.95, 4.52, -1.03) * CFrame.Angles(0, math.rad(90), 0), steelDark, Enum.Material.Metal, false),
		{ name = "Lamp", size = Vector3.new(0.4, 0.4, 0.36), offset = CFrame.new(-0.95, 4.52, -1.08), color = hex("3FB56B"), material = Enum.Material.Neon, shape = Enum.PartType.Ball, collide = false },
		-- Боковой силовой рубильник и верхняя распредкоробка с трубами
		{ name = "SwitchBox", size = Vector3.new(0.28, 0.85, 0.6), offset = CFrame.new(1.62, 2.8, -0.5), color = steelDark, material = Enum.Material.Metal, collide = false },
		stubAxisCyl("SwitchHub", 0.36, 0.3, CFrame.new(1.76, 2.8, -0.5), steelLight, Enum.Material.Metal, false),
		{ name = "Lever", size = Vector3.new(0.18, 1.1, 0.22), offset = CFrame.new(1.88, 3.25, -0.56) * CFrame.Angles(math.rad(-20), 0, math.rad(-14)), color = COLORS.Metal, material = Enum.Material.Metal, collide = false },
		stubAxisCyl("LeverGrip", 0.24, 0.32, CFrame.new(2.02, 3.74, -0.74), COLORS.Red, Enum.Material.Rubber, false),
		{ name = "JunctionBox", size = Vector3.new(1.5, 0.75, 0.65), offset = CFrame.new(-0.6, 5.38, -0.36), color = steelDark, material = Enum.Material.Metal, collide = false },
	}
	for _, y in { 1.8, 3.7 } do
		table.insert(list, stubCyl("Hinge", 0.32, 0.16, Vector3.new(-1.32, y, -1.07), steelDark, Enum.Material.Metal, false))
	end
	for i = 0, 3 do
		table.insert(list, { name = "Vent", size = Vector3.new(1.6, 0.08, 0.06), offset = CFrame.new(0.2, 1.32 + i * 0.16, -1.13), color = steelDark, material = Enum.Material.Metal, collide = false })
	end
	for _, x in { -1.0, -0.35 } do
		table.insert(list, stubCyl("Pipe", 4.4, 0.32, Vector3.new(x, 7.8, -0.35), hex("4A5060"), Enum.Material.Metal, false))
		table.insert(list, stubCyl("PipeClamp", 0.16, 0.44, Vector3.new(x, 7.2, -0.35), steelDark, Enum.Material.Metal, false))
	end
	return list
end
local FUSEBOX_STUB: { ModelLibrary.StubPart } = buildFuseboxStub()

-- Пустая оружейная стойка у стены (R3): перфорированный щит с боковыми рейками, красный козырёк со светильником,
-- обрезиненные крючки с ограничителями (под Rifle/Shotgun), полка с ковриком и ложементами (под Pistol/Taser).
-- Задник на z = 0, верх полки ровно на y = 1.55.
local function buildWeaponRackStub(): { ModelLibrary.StubPart }
	local darkSteel = hex("2B2F3A")
	local midSteel = hex("4A5060")
	local pegSteel = hex("1B202B")
	local list: { ModelLibrary.StubPart } = {
		{ name = "Board", size = Vector3.new(8, 5, 0.3), offset = CFrame.new(0, 4, -0.15), color = darkSteel, material = Enum.Material.Metal },
		{ name = "SideRailL", size = Vector3.new(0.24, 5.2, 0.4), offset = CFrame.new(-4.08, 4, -0.2), color = midSteel, material = Enum.Material.Metal },
		{ name = "SideRailR", size = Vector3.new(0.24, 5.2, 0.4), offset = CFrame.new(4.08, 4, -0.2), color = midSteel, material = Enum.Material.Metal },
		{ name = "Frame", size = Vector3.new(8.4, 0.34, 0.56), offset = CFrame.new(0, 6.62, -0.28), color = COLORS.Red, material = Enum.Material.Metal },
		{ name = "LightHood", size = Vector3.new(7.4, 0.16, 0.42), offset = CFrame.new(0, 6.56, -0.72), color = darkSteel, material = Enum.Material.Metal, collide = false },
		{ name = "LightBar", size = Vector3.new(7.1, 0.06, 0.2), offset = CFrame.new(0, 6.46, -0.72), color = hex("FFE7B8"), material = Enum.Material.Neon, collide = false },
		{ name = "Shelf", size = Vector3.new(8, 0.26, 1.2), offset = CFrame.new(0, 1.38, -0.6), color = midSteel, material = Enum.Material.Metal },
		{ name = "ShelfMat", size = Vector3.new(7.8, 0.04, 1.08), offset = CFrame.new(0, 1.53, -0.6), color = pegSteel, material = Enum.Material.Rubber, collide = false },
		{ name = "LegL", size = Vector3.new(0.3, 1.26, 0.3), offset = CFrame.new(-3.8, 0.65, -1), color = midSteel, material = Enum.Material.Metal },
		{ name = "LegR", size = Vector3.new(0.3, 1.26, 0.3), offset = CFrame.new(3.8, 0.65, -1), color = midSteel, material = Enum.Material.Metal },
		{ name = "FootL", size = Vector3.new(0.42, 0.1, 0.42), offset = CFrame.new(-3.8, 0.05, -1), color = pegSteel, material = Enum.Material.Rubber, collide = false },
		{ name = "FootR", size = Vector3.new(0.42, 0.1, 0.42), offset = CFrame.new(3.8, 0.05, -1), color = pegSteel, material = Enum.Material.Rubber, collide = false },
	}
	for _, x in { -3.2, 3.2 } do
		table.insert(list, stubWedge("ShelfBracket", Vector3.new(0.2, 0.65, 0.65), CFrame.new(x, 0.95, -0.34), darkSteel, Enum.Material.Metal, false))
	end
	for _, y in { 2.4, 4.4, 5.8 } do
		table.insert(list, { name = "PegStrip", size = Vector3.new(7.6, 0.14, 0.04), offset = CFrame.new(0, y, -0.31), color = pegSteel, collide = false })
	end
	for _, x in { -2.7, -0.9, 0.9, 2.7 } do
		for _, y in { 5.4, 3.4 } do
			table.insert(list, { name = "HookBase", size = Vector3.new(0.28, 0.34, 0.06), offset = CFrame.new(x, y, -0.32), color = COLORS.Metal, material = Enum.Material.Metal, collide = false })
			table.insert(list, { name = "Hook", size = Vector3.new(0.14, 0.14, 0.68), offset = CFrame.new(x, y, -0.58), color = COLORS.Metal, material = Enum.Material.Metal, collide = false })
			table.insert(list, { name = "HookTip", size = Vector3.new(0.14, 0.24, 0.12), offset = CFrame.new(x, y + 0.08, -0.9), color = COLORS.Red, material = Enum.Material.Rubber, collide = false })
		end
	end
	for _, x in { -2.2, 2.4 } do
		table.insert(list, { name = "PistolCradle", size = Vector3.new(0.9, 0.1, 0.52), offset = CFrame.new(x, 1.59, -0.6), color = COLORS.Red, material = Enum.Material.Metal, collide = false })
	end
	return list
end
local WEAPON_RACK_STUB: { ModelLibrary.StubPart } = buildWeaponRackStub()

-- Касса SHOP у Моны Лизы (R1): точёные угловые пилястры, фаска мраморной столешницы, кассовый аппарат с чеком и кнопками,
-- подарочные пакеты с печатями, книги-путеводители, звонок, банка с монетами и вывеска SHOP с цоколями лампочек.
-- Низ по центру, перед — к покупателю (−Z). PromptPoint, Sign и Front сохранены для ShopService и Tutorial.
local SHOP_BULB = hex("F2C230")
local function buildShopCounterStub(): { ModelLibrary.StubPart }
	local brassDark = hex("C9922A")
	local list: { ModelLibrary.StubPart } = {
		stubBox("Kick", Vector3.new(7.2, 0.3, 2.8), CFrame.new(0, 0.15, 0), hex("1C1F26")),
		stubBox("TrimBottom", Vector3.new(7.3, 0.15, 2.9), CFrame.new(0, 0.37, 0), COLORS.Gold, Enum.Material.Metal),
		stubBox("Body", Vector3.new(7, 2.9, 2.6), CFrame.new(0, 1.9, 0), COLORS.DarkWood, Enum.Material.Wood),
		stubBox("Front", Vector3.new(6.4, 2.1, 0.08), CFrame.new(0, 1.9, -1.33), COLORS.Velvet, Enum.Material.Fabric),
		stubBox("FrontTrim", Vector3.new(6.6, 0.1, 0.1), CFrame.new(0, 2.98, -1.36), COLORS.Gold, Enum.Material.Metal, false),
		stubBox("FrontTrim", Vector3.new(6.6, 0.1, 0.1), CFrame.new(0, 0.82, -1.36), COLORS.Gold, Enum.Material.Metal, false),
		stubBox("FrontTrim", Vector3.new(0.1, 2.26, 0.1), CFrame.new(-3.25, 1.9, -1.36), COLORS.Gold, Enum.Material.Metal, false),
		stubBox("FrontTrim", Vector3.new(0.1, 2.26, 0.1), CFrame.new(3.25, 1.9, -1.36), COLORS.Gold, Enum.Material.Metal, false),
		stubBox("Top", Vector3.new(7.4, 0.25, 3), CFrame.new(0, 3.47, -0.1), COLORS.Marble, Enum.Material.Marble),
		stubBox("TopBevel", Vector3.new(7.52, 0.09, 3.12), CFrame.new(0, 3.55, -0.1), COLORS.WhiteMarble, Enum.Material.Marble, false),
		stubBox("TopTrim", Vector3.new(7.45, 0.08, 3.05), CFrame.new(0, 3.32, -0.1), COLORS.Gold, Enum.Material.Metal),
		-- Кассовый аппарат: корпус, выдвижной ящик с ручкой, клавиатура с кнопками, чек, экран в рамке
		stubBox("Register", Vector3.new(1.6, 0.5, 1.2), CFrame.new(2, 3.85, 0.3), COLORS.Dark, Enum.Material.Metal),
		stubBox("Drawer", Vector3.new(1.4, 0.22, 0.05), CFrame.new(2, 3.74, -0.32), COLORS.Gold, Enum.Material.Metal, false),
		stubAxisCyl("DrawerHandle", 0.5, 0.06, CFrame.new(2, 3.74, -0.37), COLORS.WhiteMarble, Enum.Material.Metal, false),
		stubWedge("Keypad", Vector3.new(1.4, 0.35, 0.6), CFrame.new(2, 4.27, 0.1), hex("2B2F3A"), nil, false),
		stubBox("Receipt", Vector3.new(0.32, 0.36, 0.04), CFrame.new(1.48, 4.24, 0.55) * CFrame.Angles(math.rad(-14), 0, 0), hex("F8FAFC"), Enum.Material.SmoothPlastic, false),
		stubCyl("RegisterNeck", 0.52, 0.2, Vector3.new(2, 4.35, 0.75), COLORS.Dark, Enum.Material.Metal, false),
		stubBox("ScreenBezel", Vector3.new(1.12, 0.7, 0.08), CFrame.new(2, 4.75, 0.75) * CFrame.Angles(math.rad(-12), 0, 0), COLORS.Dark, Enum.Material.Metal, false),
		stubBox("RegisterScreen", Vector3.new(1, 0.6, 0.1), CFrame.new(2, 4.75, 0.72) * CFrame.Angles(math.rad(-12), 0, 0), COLORS.Turquoise, Enum.Material.Neon, false),
		-- Подарочные пакеты с манжетами и печатями, книги, звонок и настольная табличка
		stubBox("Bag", Vector3.new(0.8, 1, 0.5), CFrame.new(-2.5, 4.1, 0.3), COLORS.Red, Enum.Material.Fabric, false),
		stubBox("BagCuff", Vector3.new(0.84, 0.14, 0.54), CFrame.new(-2.5, 4.55, 0.3), COLORS.WhiteMarble, Enum.Material.Fabric, false),
		stubBox("BagHandle", Vector3.new(0.5, 0.3, 0.06), CFrame.new(-2.5, 4.72, 0.3), COLORS.Gold, Enum.Material.Metal, false),
		stubAxisCyl("BagSeal", 0.06, 0.26, CFrame.new(-2.5, 4.12, 0.03) * CFrame.Angles(0, math.rad(90), 0), COLORS.Gold, Enum.Material.Metal, false),
		stubBox("Bag", Vector3.new(0.7, 0.8, 0.45), CFrame.new(-1.7, 4, 0.45), COLORS.Navy, Enum.Material.Fabric, false),
		stubBox("BagHandle", Vector3.new(0.45, 0.25, 0.06), CFrame.new(-1.7, 4.5, 0.45), COLORS.Gold, Enum.Material.Metal, false),
		stubBox("GuideBook", Vector3.new(0.85, 0.14, 1.05), CFrame.new(-2.45, 3.67, -0.65) * CFrame.Angles(0, math.rad(10), 0), COLORS.Navy, Enum.Material.Fabric, false),
		stubBox("GuideBook", Vector3.new(0.8, 0.12, 1), CFrame.new(-2.4, 3.8, -0.64) * CFrame.Angles(0, math.rad(-8), 0), COLORS.Velvet, Enum.Material.Fabric, false),
		stubBall("Bell", 0.45, Vector3.new(0, 3.8, -0.8), COLORS.Gold, Enum.Material.Metal),
		stubCyl("BellPin", 0.12, 0.08, Vector3.new(0, 4.06, -0.8), COLORS.WhiteMarble, Enum.Material.Metal, false),
		stubBox("BellBase", Vector3.new(0.6, 0.08, 0.6), CFrame.new(0, 3.63, -0.8), COLORS.Dark, Enum.Material.Metal, false),
		-- Банка с монетами, открытки на подставке, мини-ваза с ручками, вывеска на стойках
		{ name = "CoinJar", size = Vector3.new(0.55, 0.44, 0.44), offset = CFrame.new(-0.9, 3.87, -0.7) * CFrame.Angles(0, 0, math.pi / 2), color = hex("DFF6FF"), material = Enum.Material.Glass, transparency = 0.58, shape = Enum.PartType.Cylinder, collide = false },
		stubCyl("Coins", 0.25, 0.34, Vector3.new(-0.9, 3.72, -0.7), COLORS.Gold, Enum.Material.Metal, false),
		stubCyl("JarLid", 0.08, 0.46, Vector3.new(-0.9, 4.16, -0.7), brassDark, Enum.Material.Metal, false),
		stubWedge("CardRack", Vector3.new(0.95, 0.6, 0.45), CFrame.new(0.8, 3.9, 0.55), COLORS.DarkWood, Enum.Material.Wood, false),
		stubBox("Card", Vector3.new(0.26, 0.36, 0.03), CFrame.new(0.52, 4.02, 0.5) * CFrame.Angles(math.rad(-50), 0, 0), hex("5CB8FF"), nil, false),
		stubBox("Card", Vector3.new(0.26, 0.36, 0.03), CFrame.new(0.82, 4.02, 0.5) * CFrame.Angles(math.rad(-50), 0, 0), hex("FF9F5A"), nil, false),
		stubBox("Card", Vector3.new(0.26, 0.36, 0.03), CFrame.new(1.1, 4.02, 0.5) * CFrame.Angles(math.rad(-50), 0, 0), hex("5EC250"), nil, false),
		stubBall("MiniVase", 0.4, Vector3.new(-0.9, 3.85, 0.7), COLORS.Gold, Enum.Material.Metal),
		stubCyl("MiniVaseNeck", 0.3, 0.2, Vector3.new(-0.9, 4.15, 0.7), COLORS.Gold, Enum.Material.Metal, false),
		stubBox("ToeLight", Vector3.new(6.8, 0.06, 0.06), CFrame.new(0, 0.33, -1.47), SHOP_BULB, Enum.Material.Neon, false),
		stubCyl("Post", 3.9, 0.24, Vector3.new(-3.3, 5.55, 1.2), COLORS.Gold, Enum.Material.Metal),
		stubCyl("Post", 3.9, 0.24, Vector3.new(3.3, 5.55, 1.2), COLORS.Gold, Enum.Material.Metal),
		stubBall("PostCap", 0.36, Vector3.new(-3.3, 7.62, 1.2), COLORS.Gold, Enum.Material.Metal),
		stubBall("PostCap", 0.36, Vector3.new(3.3, 7.62, 1.2), COLORS.Gold, Enum.Material.Metal),
		stubWedge("SignBracket", Vector3.new(0.18, 0.55, 0.55), CFrame.new(-3.3, 5.5, 0.85), brassDark, Enum.Material.Metal, false),
		stubWedge("SignBracket", Vector3.new(0.18, 0.55, 0.55), CFrame.new(3.3, 5.5, 0.85), brassDark, Enum.Material.Metal, false),
		stubBox("SignFrame", Vector3.new(7.1, 2, 0.16), CFrame.new(0, 6.7, 1.27), COLORS.Gold, Enum.Material.Metal),
		stubBox("Sign", Vector3.new(6.7, 1.6, 0.2), CFrame.new(0, 6.7, 1.15), COLORS.Navy),
		{ name = "PromptPoint", size = Vector3.new(1, 1, 1), offset = CFrame.new(0, 3.9, -1.2), color = COLORS.Gold, transparency = 1, collide = false },
	}
	for _, x in { -3.45, 3.45 } do
		for _, z in { -1.25, 1.25 } do
			table.insert(list, stubCyl("CornerPilaster", 2.9, 0.24, Vector3.new(x, 1.9, z), brassDark, Enum.Material.Metal, false))
		end
	end
	for _, x in { -3.1, 3.1 } do
		for _, y in { 0.96, 2.84 } do
			table.insert(list, stubAxisCyl("FrontRosette", 0.08, 0.18, CFrame.new(x, y, -1.36) * CFrame.Angles(0, math.rad(90), 0), COLORS.Gold, Enum.Material.Metal, false))
		end
	end
	local keyColors = { hex("F8FAFC"), hex("3FB56B"), COLORS.Gold }
	for i, color in keyColors do
		table.insert(list, stubBox("Keycap", Vector3.new(0.26, 0.08, 0.16), CFrame.new(1.55 + (i - 1) * 0.42, 4.35, -0.02), color, nil, false))
	end
	for _, x in { -2.8, -1.4, 0, 1.4, 2.8 } do
		table.insert(list, stubCyl("BulbSocket", 0.14, 0.24, Vector3.new(x, 7.66, 1.2), brassDark, Enum.Material.Metal, false))
		table.insert(list, { name = "Bulb", size = Vector3.new(0.32, 0.32, 0.32), offset = CFrame.new(x, 7.82, 1.2), color = SHOP_BULB, material = Enum.Material.Neon, shape = Enum.PartType.Ball, collide = false })
	end
	return list
end
local SHOP_COUNTER_STUB: { ModelLibrary.StubPart } = buildShopCounterStub()

-- Касса SHOP: модель у Моны Лизы, надписи и кнопка F «Open shop» (окно открывает клиент, кнопку включает днём ShopService).
local function buildShopCounter()
	local settings = Config.Shop
	local cframe = CFrame.lookAt(settings.CounterPosition, settings.CounterFacing)
	local counter = placeModel(MapSchema.Models.ShopCounter, cframe, SHOP_COUNTER_STUB)
	counter.Name = MapSchema.ShopCounter
	counter:SetAttribute("MapObstacle", true)
	local sign = counter:FindFirstChild("Sign")
	if sign and sign:IsA("BasePart") then
		local label = textOn(sign, Enum.NormalId.Front, "SHOP", COLORS.Gold, 0)
		local stroke = Instance.new("UIStroke")
		stroke.Color = COLORS.Dark
		stroke.Thickness = 3
		stroke.Parent = label
	end
	local front = counter:FindFirstChild("Front")
	if front and front:IsA("BasePart") then
		textOn(front, Enum.NormalId.Front, "HALLS • EXHIBITS\nCAMERAS • WEAPONS", COLORS.Gold, 0.3)
	end
	local regScreen = counter:FindFirstChild("RegisterScreen")
	if regScreen and regScreen:IsA("BasePart") then
		textOn(regScreen, Enum.NormalId.Front, "$ READY", COLORS.Dark, 0)
	end
	local point = counter:FindFirstChild("PromptPoint")
	local anchor = if point and point:IsA("BasePart") then point else counter:FindFirstChildWhichIsA("BasePart", true)
	if anchor then
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = MapSchema.ShopPrompt
		prompt.ActionText = "Open shop"
		prompt.ObjectText = "SHOP"
		prompt.KeyboardKeyCode = Config.Keys.Action
		prompt.HoldDuration = settings.CounterHoldSeconds
		prompt.MaxActivationDistance = settings.CounterPromptDistance
		prompt.RequiresLineOfSight = false
		prompt.Enabled = false
		prompt.Parent = anchor
	end
end

---------------------------------------------------------------- набор помощников для украшений залов (MapDecor)

local function makeKit(): MapDecor.Kit
	return {
		colors = COLORS,
		styles = STYLES,
		dayLight = DAY_LIGHT,
		hallHeight = HALL_H,
		solid = solidPart,
		decor = decorPart,
		column = column,
		plant = plant,
		chandelier = function(x: number, z: number, ceilingY: number, drop: number?)
			chandelier(x, z, ceilingY, drop, false)
		end,
		painting = wallPainting,
		textOn = textOn,
		surfaceGui = surfaceGui,
		guiFrame = guiFrame,
		corner = corner,
		lamp = function(position: Vector3, size: Vector3, settings: { Range: number, Brightness: number, Color: Color3 }): Part
			return newLamp(propsFolder, position, size, settings)
		end,
		place = placeModel,
		sign = wallSign,
		displayCase = DISPLAY_CASE_STUB,
		bench = BENCH_STUB,
	}
end

-- Помощники для комнаты другого места (хаб, блок 6): те же стены с отделкой, потолки, лампы, растения,
-- таблички, банкетки и модели, что в музее, — чтобы хаб был того же качества и ничего не дублировалось.
export type RoomKit = {
	kit: MapDecor.Kit,
	props: Folder,
	part: (parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?) -> Part,
	marker: (parent: Instance, name: string, cframe: CFrame) -> Part,
	room: (spec: RoomSpec, kind: string?) -> (Part, { Part }),
	wall: (axis: string, fixed: number, from: number, to: number, height: number, options: WallOptions?) -> (),
	checker: (area: Rect, tile: number, color: Color3) -> (),
	rect: (minX: number, maxX: number, minZ: number, maxZ: number) -> Rect,
	onWall: (r: Rect, side: string, along: number, y: number) -> (Vector3, Vector3),
	paintingOn: (r: Rect, side: string, along: number, y: number, width: number, height: number) -> (),
	wallThickness: number,
}

-- root — папка карты (Workspace.Map): в ней появятся папки Geometry, Decor и Props.
function MapBuilder.newKit(root: Folder): RoomKit
	geometryFolder = newFolder(root, MapSchema.Geometry)
	decorFolder = newFolder(root, "Decor")
	propsFolder = newFolder(root, MapSchema.Props)
	return {
		kit = makeKit(),
		props = propsFolder,
		part = newPart,
		marker = newMarker,
		room = buildRoom,
		wall = newWall,
		checker = checkerTiles,
		rect = rect,
		onWall = onWall,
		paintingOn = paintingOn,
		wallThickness = WALL_T,
	}
end

---------------------------------------------------------------- Мона Лиза

-- Портрет на холсте заглушки Моны Лизы (R1: многослойный стилизованный портрет до загрузки картинки владельцем).
local function paintPortrait(canvas: BasePart)
	-- Свет влияет наполовину: ночью портрет не тонет в темноте (K1)
	local gui = surfaceGui(canvas, Enum.NormalId.Front, 50, Config.Lighting.PortraitLightInfluence)
	local root = guiFrame(gui, UDim2.new(), UDim2.fromScale(1, 1), Color3.new(1, 1, 1), 1)
	root.ClipsDescendants = true
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(hex("6D8468"), hex("8E7B4E"))
	gradient.Rotation = 90
	gradient.Parent = root
	local function oval(x: number, y: number, w: number, h: number, color: string, z: number, radius: number?, rot: number?)
		local frame = guiFrame(root, UDim2.fromScale(x, y), UDim2.fromScale(w, h), hex(color), z)
		frame.AnchorPoint = Vector2.new(0.5, 0)
		if rot then
			frame.Rotation = rot
		end
		corner(frame, UDim.new(radius or 0.5, 0))
		return frame
	end
	-- Пейзаж сзади: далёкие горы и извилистая река
	oval(0.2, 0.34, 0.72, 0.28, "4E6152", 2, 0.4, -6)
	oval(0.82, 0.36, 0.7, 0.28, "435648", 2, 0.4, 8)
	oval(0.18, 0.47, 0.35, 0.08, "5C7E77", 3, 0.5, -10)
	oval(0.84, 0.49, 0.36, 0.07, "5C7E77", 3, 0.5, 12)
	-- Волосы и вуаль, силуэт платья и складки рукавов
	oval(0.5, 0.09, 0.46, 0.44, "241810", 4)
	oval(0.5, 0.08, 0.48, 0.16, "1A130E", 4, 0.5)
	oval(0.5, 0.44, 0.88, 0.72, "2D2419", 5, 0.35)
	oval(0.24, 0.52, 0.34, 0.48, "3E2F1E", 6, 0.45, 8)
	oval(0.76, 0.52, 0.34, 0.48, "3E2F1E", 6, 0.45, -8)
	-- Золотистый вырез платья, шея и мягкая тень на лице
	oval(0.5, 0.43, 0.34, 0.14, "B58A4A", 6, 0.45)
	oval(0.5, 0.44, 0.3, 0.14, "CFA77C", 7)
	oval(0.5, 0.16, 0.29, 0.3, "C9A076", 8) -- тень под подбородком/скулами
	oval(0.49, 0.16, 0.26, 0.28, "E2BC91", 9) -- освещённое лицо
	-- Брови, выразительные глаза с бликами и загадочная улыбка
	oval(0.43, 0.25, 0.075, 0.015, "4A3320", 10, 0.5, -6)
	oval(0.57, 0.25, 0.075, 0.015, "4A3320", 10, 0.5, 6)
	oval(0.435, 0.275, 0.042, 0.028, "241810", 10)
	oval(0.565, 0.275, 0.042, 0.028, "241810", 10)
	oval(0.43, 0.278, 0.014, 0.01, "FFF4DF", 11)
	oval(0.56, 0.278, 0.014, 0.01, "FFF4DF", 11)
	oval(0.5, 0.345, 0.055, 0.014, "B87D64", 10, 0.5)
	oval(0.5, 0.375, 0.095, 0.02, "8E4B3E", 10, 0.5) -- знаменитая улыбка
	-- Локоны по бокам лица и сложенные руки
	oval(0.34, 0.19, 0.09, 0.26, "2E1F14", 10, 0.45, 6)
	oval(0.66, 0.19, 0.09, 0.26, "2E1F14", 10, 0.45, -6)
	oval(0.47, 0.78, 0.36, 0.11, "D8B287", 10, 0.5, -5)
	oval(0.54, 0.8, 0.32, 0.09, "E2BC91", 11, 0.5, 6)
end

-- Мона Лиза (R1): резная золотая рама в три ступени с фасками, розетками, верхним гребнем, табличкой LA GIOCONDA
-- и латунной подсветкой. Frame (4.4 × 6 × 0.4) остаётся самой крупной деталью для StealBar.
-- Origin — центр нижнего края рамы, перед — в −Z. Canvas и LampGlow сохранены для портрета и SurfaceLight.
local FRAME_INNER = hex("B8892A")
local function buildMonaLisaStub(): { ModelLibrary.StubPart }
	local lightWarm = hex("FFE7B8")
	local bronzeDeep = hex("78551B")
	local goldBright = hex("FFE07D")
	local list: { ModelLibrary.StubPart } = {
		stubBox("Frame", Vector3.new(4.4, 6, 0.4), CFrame.new(0, 3, -0.2), COLORS.Gold, Enum.Material.Metal),
		-- Наружная тёмно-бронзовая тень и ступенчатый резной профиль рамы (холст и портрет без изменений)
		stubBox("FrameShadow", Vector3.new(4.78, 6.38, 0.16), CFrame.new(0, 3, -0.14), bronzeDeep, Enum.Material.Metal, false),
		stubBox("OuterStep", Vector3.new(4.62, 6.22, 0.22), CFrame.new(0, 3, -0.26), FRAME_INNER, Enum.Material.Metal, false),
		-- Тёмная подложка — ЗА холстом (K1: не перекрывает портрет)
		stubBox("Liner", Vector3.new(3.78, 5.38, 0.04), CFrame.new(0, 3, -0.42), COLORS.VelvetDark, Enum.Material.Fabric, false),
		stubBox("Canvas", Vector3.new(3.6, 5.2, 0.06), CFrame.new(0, 3, -0.47), COLORS.Canvas),
		stubBox("Molding", Vector3.new(0.42, 6.08, 0.18), CFrame.new(-2.01, 3, -0.47), COLORS.Gold, Enum.Material.Metal),
		stubBox("Molding", Vector3.new(0.42, 6.08, 0.18), CFrame.new(2.01, 3, -0.47), COLORS.Gold, Enum.Material.Metal),
		stubBox("Molding", Vector3.new(3.64, 0.42, 0.18), CFrame.new(0, 5.81, -0.47), COLORS.Gold, Enum.Material.Metal),
		stubBox("Molding", Vector3.new(3.64, 0.42, 0.18), CFrame.new(0, 0.19, -0.47), COLORS.Gold, Enum.Material.Metal),
		stubBox("FluteChannelL", Vector3.new(0.16, 5.4, 0.08), CFrame.new(-2.01, 3, -0.54), bronzeDeep, Enum.Material.Metal, false),
		stubBox("FluteChannelR", Vector3.new(0.16, 5.4, 0.08), CFrame.new(2.01, 3, -0.54), bronzeDeep, Enum.Material.Metal, false),
		stubBox("FluteChannelT", Vector3.new(3.72, 0.16, 0.08), CFrame.new(0, 5.81, -0.54), bronzeDeep, Enum.Material.Metal, false),
		stubBox("FluteChannelB", Vector3.new(3.72, 0.16, 0.08), CFrame.new(0, 0.19, -0.54), bronzeDeep, Enum.Material.Metal, false),
		stubBox("Bead", Vector3.new(0.09, 5.32, 0.12), CFrame.new(-1.84, 3, -0.53), goldBright, Enum.Material.Metal, false),
		stubBox("Bead", Vector3.new(0.09, 5.32, 0.12), CFrame.new(1.84, 3, -0.53), goldBright, Enum.Material.Metal, false),
		stubBox("Bead", Vector3.new(3.64, 0.09, 0.12), CFrame.new(0, 5.64, -0.53), goldBright, Enum.Material.Metal, false),
		stubBox("Bead", Vector3.new(3.64, 0.09, 0.12), CFrame.new(0, 0.36, -0.53), goldBright, Enum.Material.Metal, false),
		-- Стекло — не Glass, чтобы SurfaceGui портрет оставался видимым
		{ name = "Glass", size = Vector3.new(3.6, 5.2, 0.02), offset = CFrame.new(0, 3, -0.56), color = hex("E6F4FF"), material = Enum.Material.SmoothPlastic, transparency = 0.92, reflectance = 0.04, collide = false },
		-- Скульптурный ренессансный гребень сверху и латунная табличка внизу рамы
		stubBox("Crest", Vector3.new(1.75, 0.34, 0.2), CFrame.new(0, 6.18, -0.34), COLORS.Gold, Enum.Material.Metal, false),
		stubWedge("CrestWingL", Vector3.new(0.2, 0.34, 0.65), CFrame.new(-1.18, 6.18, -0.34) * CFrame.Angles(0, math.rad(90), 0), FRAME_INNER, Enum.Material.Metal, false),
		stubWedge("CrestWingR", Vector3.new(0.2, 0.34, 0.65), CFrame.new(1.18, 6.18, -0.34) * CFrame.Angles(0, math.rad(-90), 0), FRAME_INNER, Enum.Material.Metal, false),
		stubAxisCyl("CrestArch", 0.22, 0.78, CFrame.new(0, 6.32, -0.36) * CFrame.Angles(0, math.rad(90), 0), goldBright, Enum.Material.Metal, false),
		stubBall("CrestJewel", 0.26, Vector3.new(0, 6.32, -0.49), hex("C8283B"), Enum.Material.Neon),
		stubBox("NamePlate", Vector3.new(1.9, 0.3, 0.08), CFrame.new(0, 0.19, -0.6), COLORS.Navy, Enum.Material.Metal, false),
		-- Шарнирная латунная музейная подсветка над рамой
		stubBox("LampMount", Vector3.new(1.5, 0.22, 0.12), CFrame.new(0, 6.1, -0.52), FRAME_INNER, Enum.Material.Metal, false),
		stubBox("LampArm", Vector3.new(0.08, 0.08, 0.56), CFrame.lookAt(Vector3.new(-0.56, 6.26, -0.8), Vector3.new(-0.56, 6.44, -1.08)), COLORS.Gold, Enum.Material.Metal, false),
		stubBox("LampArm", Vector3.new(0.08, 0.08, 0.56), CFrame.lookAt(Vector3.new(0.56, 6.26, -0.8), Vector3.new(0.56, 6.44, -1.08)), COLORS.Gold, Enum.Material.Metal, false),
		stubBall("LampJoint", 0.16, Vector3.new(-0.56, 6.44, -1.08), FRAME_INNER, Enum.Material.Metal),
		stubBall("LampJoint", 0.16, Vector3.new(0.56, 6.44, -1.08), FRAME_INNER, Enum.Material.Metal),
		stubAxisCyl("LampHood", 2.2, 0.27, CFrame.new(0, 6.44, -1.08), COLORS.Gold, Enum.Material.Metal, false),
		stubAxisCyl("LampCap", 0.09, 0.31, CFrame.new(-1.14, 6.44, -1.08), FRAME_INNER, Enum.Material.Metal, false),
		stubAxisCyl("LampCap", 0.09, 0.31, CFrame.new(1.14, 6.44, -1.08), FRAME_INNER, Enum.Material.Metal, false),
		stubBox("LampGlow", Vector3.new(1.85, 0.06, 0.12), CFrame.new(0, 6.32, -1.06) * CFrame.Angles(math.rad(-35), 0, 0), lightWarm, Enum.Material.Neon, false),
	}
	for _, x in { -2.01, 2.01 } do
		for _, y in { 0.19, 5.81 } do
			table.insert(list, stubAxisCyl("Rosette", 0.11, 0.42, CFrame.new(x, y, -0.58) * CFrame.Angles(0, math.rad(90), 0), goldBright, Enum.Material.Metal, false))
			table.insert(list, stubBall("RosetteGem", 0.17, Vector3.new(x, y, -0.64), FRAME_INNER, Enum.Material.Metal))
		end
	end
	for _, x in { -2.03, 2.03 } do
		table.insert(list, stubBox("SideCarving", Vector3.new(0.15, 1.35, 0.12), CFrame.new(x, 3, -0.57), goldBright, Enum.Material.Metal, false))
	end
	return list
end
local MONA_LISA_STUB: { ModelLibrary.StubPart } = buildMonaLisaStub()

local function buildMonaLisaPainting(map: Folder, exhibits: Folder, markers: Folder)
	-- Origin — центр нижнего края рамы, перед смотрит на юг (+Z), на подиуме Honor Stage
	local position = Vector3.new(0, 5.1, -21.84)
	local pivot = CFrame.lookAt(position, position + Vector3.new(0, 0, 1))

	local painting = ModelLibrary.place(MapSchema.Models.MonaLisa, pivot, MONA_LISA_STUB, exhibits)
	local own = not ModelLibrary.has(MapSchema.Models.MonaLisa)
	local canvas = painting:FindFirstChild("Canvas")
	if canvas and canvas:IsA("BasePart") and own then
		paintPortrait(canvas)
	end
	local namePlate = painting:FindFirstChild("NamePlate")
	if namePlate and namePlate:IsA("BasePart") and own then
		textOn(namePlate, Enum.NormalId.Front, "LA GIOCONDA • 1503", COLORS.Gold, 0.2)
	end
	-- Латунная лампа над рамой светит вниз на холст (у модели друга — своя)
	local lampGlow = painting:FindFirstChild("LampGlow")
	if lampGlow and lampGlow:IsA("BasePart") and own then
		local settings = Config.Lighting.PictureLamp
		local lampLight = Instance.new("SurfaceLight")
		lampLight.Face = Enum.NormalId.Bottom
		lampLight.Range = settings.Range
		lampLight.Brightness = settings.Brightness
		lampLight.Angle = settings.Angle
		lampLight.Color = settings.Color
		lampLight.Parent = lampGlow
	end

	newMarker(markers, MapSchema.PaintingSpot, pivot)

	local lightSettings = Config.Lighting.PaintingLight
	local lamp = newMarker(map, MapSchema.PaintingLight, CFrame.new(0, 10.5, -17.5))
	local light = Instance.new("PointLight")
	light.Range = lightSettings.Range
	light.Brightness = lightSettings.Brightness
	light.Color = lightSettings.Color
	light.Shadows = true
	light.Parent = lamp
end

---------------------------------------------------------------- перегородки с картинами в центре

-- Перегородки (этап 8, блок N, решение 99): 8 стен выше головы по сетке, параллельно северной и южной стенам —
-- по две в каждой четверти центра, между дорожками крестом. Дорожки от дверей к Моне Лизе они не перекрывают;
-- проходы вокруг — не уже 10 стадов (воры, туристы и грабители ходят по PathfindingService).
-- За перегородкой вора не видно ни охране, ни камерам.
local PARTITION = {
	length = 12, -- не длиннее 12: грабители считают её укрытием (RobberService)
	height = 9,
	x = 34, -- центр перегородки по x (в каждой четверти ±x)
	rows = { 24, 38 }, -- ряды по z (±z): между рядами экспонатов у дорожек и предметами у стен
}

-- Перегородка (R1): ступенчатый плинтус, деревянные панели снизу с латунным пояском и табличкой GALLERY,
-- точёные золотые колонны по краям с капителями и шарами, карниз с кронштейнами и подсветка картин с обеих сторон.
-- Низ по центру, вдоль оси X; зона под картины (|x| < 3.8, y = 2.8..8.0) свободна от выступающих деталей.
local function buildPartitionStub(): { ModelLibrary.StubPart }
	local brassDark = hex("C9922A")
	local lightWarm = hex("FFE7B8")
	local halfL = PARTITION.length / 2
	local midY = 0.5 + PARTITION.height / 2
	local list: { ModelLibrary.StubPart } = {
		stubBox("Plinth", Vector3.new(PARTITION.length + 0.6, 0.5, 2), CFrame.new(0, 0.25, 0), COLORS.DarkWood, Enum.Material.Wood),
		stubBox("PlinthTrim", Vector3.new(PARTITION.length + 0.72, 0.12, 2.12), CFrame.new(0, 0.56, 0), COLORS.Gold, Enum.Material.Metal),
		stubBox("PlinthStep", Vector3.new(PARTITION.length + 0.2, 0.16, 1.56), CFrame.new(0, 0.68, 0), COLORS.DarkWood, Enum.Material.Wood, false),
		stubBox("Wall", Vector3.new(PARTITION.length, PARTITION.height, 1), CFrame.new(0, midY, 0), COLORS.Velvet, Enum.Material.Fabric),
		stubBox("Top", Vector3.new(PARTITION.length + 0.4, 0.4, 1.3), CFrame.new(0, PARTITION.height + 0.7, 0), COLORS.Gold, Enum.Material.Metal),
		stubBox("Crown", Vector3.new(PARTITION.length + 0.8, 0.22, 1.6), CFrame.new(0, PARTITION.height + 0.96, 0), brassDark, Enum.Material.Metal, false),
	}
	for _, x in { -halfL - 0.1, halfL + 0.1 } do
		table.insert(list, stubBox("Edge", Vector3.new(0.42, PARTITION.height, 1.32), CFrame.new(x, midY, 0), COLORS.Gold, Enum.Material.Metal))
		table.insert(list, stubBox("EdgeBase", Vector3.new(0.62, 0.55, 1.5), CFrame.new(x, 0.88, 0), brassDark, Enum.Material.Metal, false))
		table.insert(list, stubBox("EdgeCap", Vector3.new(0.62, 0.42, 1.5), CFrame.new(x, PARTITION.height + 0.35, 0), brassDark, Enum.Material.Metal, false))
		table.insert(list, stubCyl("FinialNeck", 0.18, 0.42, Vector3.new(x, PARTITION.height + 1.15, 0), brassDark, Enum.Material.Metal, false))
		table.insert(list, stubBall("Finial", 0.64, Vector3.new(x, PARTITION.height + 1.46, 0), COLORS.Gold, Enum.Material.Metal))
	end
	for _, x in { -4.6, 4.6 } do
		table.insert(list, stubBox("Pilaster", Vector3.new(0.32, PARTITION.height, 1.14), CFrame.new(x, midY, 0), COLORS.Gold, Enum.Material.Metal))
		table.insert(list, stubBox("PilasterBase", Vector3.new(0.46, 0.4, 1.28), CFrame.new(x, 0.86, 0), brassDark, Enum.Material.Metal, false))
		table.insert(list, stubBox("PilasterCap", Vector3.new(0.46, 0.32, 1.28), CFrame.new(x, PARTITION.height + 0.36, 0), brassDark, Enum.Material.Metal, false))
	end
	for _, side in { -1, 1 } do
		table.insert(list, stubBox("Wainscot", Vector3.new(8.6, 1.9, 0.08), CFrame.new(0, 1.65, side * 0.52), COLORS.DarkWood, Enum.Material.Wood, false))
		table.insert(list, stubBox("ChairRail", Vector3.new(8.8, 0.12, 0.12), CFrame.new(0, 2.64, side * 0.53), COLORS.Gold, Enum.Material.Metal, false))
		table.insert(list, stubBox("Placard", Vector3.new(2, 0.46, 0.06), CFrame.new(0, 1.65, side * 0.57), COLORS.Navy, Enum.Material.Metal, false))
		table.insert(list, stubAxisCyl("LampBar", 3.2, 0.22, CFrame.new(0, 8.6, side * 0.78), COLORS.Gold, Enum.Material.Metal, false))
		table.insert(list, stubBox("LampGlow", Vector3.new(3, 0.06, 0.08), CFrame.new(0, 8.48, side * 0.8), lightWarm, Enum.Material.Neon, false))
		for _, sx in { -1.1, 1.1 } do
			table.insert(list, stubBox("LampArm", Vector3.new(0.08, 0.08, 0.3), CFrame.new(sx, 8.62, side * 0.62), brassDark, Enum.Material.Metal, false))
		end
	end
	return list
end
local PARTITION_STUB: { ModelLibrary.StubPart } = buildPartitionStub()

local function buildPartitions()
	local own = not ModelLibrary.has(MapSchema.Models.Partition)
	-- Staggered gallery walls across quadrants to avoid rigid AI-like mirror symmetry while keeping wide aisles
	local spots: { Vector3 } = {
		Vector3.new(-36, 0, -22),
		Vector3.new(-28, 0, -36),
		Vector3.new(30, 0, -22),
		Vector3.new(38, 0, -36),
		Vector3.new(-38, 0, 22),
		Vector3.new(-26, 0, 36),
		Vector3.new(34, 0, 24),
		Vector3.new(36, 0, 40),
	}
	for _, position in spots do
		-- Вдоль оси X, лицом к середине центра (к дорожке запад — восток)
		local cframe = CFrame.lookAt(position, position - Vector3.new(0, 0, math.sign(position.Z)))
		local partition = placeModel(MapSchema.Models.Partition, cframe, PARTITION_STUB)
		partition.Name = "Partition"
		partition:SetAttribute("MapObstacle", true) -- на схеме оператора; грабители прячутся за ней
		if own then
			for _, child in partition:GetChildren() do
				if child.Name == "Placard" and child:IsA("BasePart") then
					local localZ = cframe:PointToObjectSpace(child.Position).Z
					local face = if localZ < 0 then Enum.NormalId.Front else Enum.NormalId.Back
					textOn(child, face, "GALLERY COLLECTION", COLORS.Gold, 0.3)
				end
			end
			-- Картина с каждой стороны на высоте глаз (у модели друга картины свои)
			for _, side in { -1, 1 } do
				local facing = cframe.LookVector * -side
				wallPainting(position + Vector3.new(0, 5.4, 0), facing, 7, 4.6)
			end
		end
	end
end

---------------------------------------------------------------- центр

-- Архитектура ротонды и светового фонаря (стеклянный потолок Skylight остаётся нетронутым).
local function buildRotunda()
	local V, CF, rot = Vector3.new, CFrame.new, CFrame.Angles
	local brass = hex("E5AF51")
	local function piece(name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material?)
		local p = decorPart(name, size, cf, color, mat)
		p.CanQuery = false
		return p
	end
	-- Рёбра купола и верхнее кольцо над стеклянным потолком (y = 27.3..35.24)
	for i = 0, 11 do
		local radial = rot(0, i * math.pi / 6, 0)
		local function point(a)
			return radial * V(0, 27.3 + 8 * math.sin(a), 22 * math.cos(a))
		end
		for j = 0, 2 do
			local a, b = point(j * 0.48), point((j + 1) * 0.48)
			piece("DomeRib", V(0.3, 0.3, (a - b).Magnitude + 0.15), CFrame.lookAt((a + b) / 2, b), brass, Enum.Material.Metal)
		end
		piece("Oculus", V(1.56, 0.27, 0.27), radial * CF(0, 35.24, 2.83), brass, Enum.Material.Metal)
	end
end

-- Светлый мраморный пол центра с тонкой тёмной каймой и латунным компасом (вместо шахматки и большого красного ковра).
local function buildCenterFloorInlay()
	local brassDark = hex("C9922A")
	local brassBright = hex("F5C542")
	local darkMarble = COLORS.MarbleDark
	local lightMarble = COLORS.WhiteMarble
	local function inlay(name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material?)
		local p = decorPart(name, size, cf, color, mat)
		p.CanQuery = false
		return p
	end
	local function ringStrips(prefix: string, inset: number, bandW: number, y: number, h: number, color: Color3, mat: Enum.Material)
		local inner = 60 - inset - bandW
		local outer = 60 - inset
		local mid = (inner + outer) / 2
		inlay(prefix, Vector3.new(outer * 2, h, bandW), CFrame.new(0, y, -mid), color, mat)
		inlay(prefix, Vector3.new(outer * 2, h, bandW), CFrame.new(0, y, mid), color, mat)
		inlay(prefix, Vector3.new(bandW, h, inner * 2), CFrame.new(-mid, y, 0), color, mat)
		inlay(prefix, Vector3.new(bandW, h, inner * 2), CFrame.new(mid, y, 0), color, mat)
	end
	-- Тонкая тёмная мраморная кайма и золотой кант по периметру
	ringStrips("FloorBorder", 2.8, 0.9, 0.02, 0.04, darkMarble, Enum.Material.Marble)
	ringStrips("FloorBorderTrim", 4.1, 0.22, 0.026, 0.036, brassBright, Enum.Material.Metal)

	-- Латунный компас в сердце центральной ротонды (0, 0, 6)
	local cx, cz = 0, 6
	local function disc(name: string, y: number, diam: number, color: Color3, mat: Enum.Material)
		local p = inlay(name, Vector3.new(0.025, diam, diam), CFrame.new(cx, y, cz) * CFrame.Angles(0, 0, math.pi / 2), color, mat)
		p.Shape = Enum.PartType.Cylinder
	end
	disc("CompassRimDark", 0.016, 11.4, darkMarble, Enum.Material.Marble)
	disc("CompassRimBrass", 0.022, 10.6, brassBright, Enum.Material.Metal)
	disc("CompassField", 0.028, 9.8, lightMarble, Enum.Material.Marble)
	disc("CompassInnerBrass", 0.034, 5.2, brassDark, Enum.Material.Metal)
	disc("CompassInnerDark", 0.038, 4.7, darkMarble, Enum.Material.Marble)
	for i = 0, 3 do
		local a = i * math.pi / 2
		inlay("CompassCardinal", Vector3.new(0.68, 0.03, 9.2), CFrame.new(cx, 0.044, cz) * CFrame.Angles(0, a, 0), brassBright, Enum.Material.Metal)
		inlay("CompassSubPoint", Vector3.new(0.42, 0.028, 6.2), CFrame.new(cx, 0.04, cz) * CFrame.Angles(0, a + math.pi / 4, 0), darkMarble, Enum.Material.Marble)
	end
	for i = 0, 7 do
		local a = i * math.pi / 4
		local markPos = CFrame.new(cx, 0.046, cz) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -5.08)
		inlay("CompassDegree", Vector3.new(0.24, 0.026, 0.45), markPos, brassDark, Enum.Material.Metal)
	end
	disc("CompassCenterBoss", 0.054, 1.8, brassBright, Enum.Material.Metal)
end

-- Ступенчатый потолок вокруг Skylight и одна большая центральная люстра над залом.
local function buildSteppedCenterCeilingAndChandelier(ceilingY: number)
	local sMax = 24
	local steps = {
		{ outer = 59.5, inner = 30, y = ceilingY - 1.55, h = 0.85, trim = 30.15 },
		{ outer = 30.2, inner = 26.8, y = ceilingY - 0.9, h = 0.7, trim = 26.95 },
		{ outer = 27, inner = sMax, y = ceilingY - 0.35, h = 0.45, trim = 24.15 },
	}
	for idx, st in steps do
		local spanNS = st.outer * 2
		local bandN = st.outer - st.inner
		local midN = (st.inner + st.outer) / 2
		local spanEW = st.inner * 2
		for _, sz in { -1, 1 } do
			decorPart("CofferStep" .. idx, Vector3.new(spanNS, st.h, bandN), CFrame.new(0, st.y, sz * midN), COLORS.Ceiling).CanQuery = false
		end
		for _, sx in { -1, 1 } do
			decorPart("CofferStep" .. idx, Vector3.new(bandN, st.h, spanEW), CFrame.new(sx * midN, st.y, 0), COLORS.Ceiling).CanQuery = false
		end
		local trimY = st.y - st.h / 2 + 0.06
		local tLen = st.trim * 2
		for _, sz in { -1, 1 } do
			decorPart("CofferTrim" .. idx, Vector3.new(tLen, 0.14, 0.24), CFrame.new(0, trimY, sz * st.trim), COLORS.Gold, Enum.Material.Metal).CanQuery = false
		end
		for _, sx in { -1, 1 } do
			decorPart("CofferTrim" .. idx, Vector3.new(0.24, 0.14, tLen - 0.4), CFrame.new(sx * st.trim, trimY, 0), COLORS.Gold, Enum.Material.Metal).CanQuery = false
		end
	end

	-- Одна большая многоярусная центральная люстра (горит днём)
	local settings = Config.Lighting.Chandelier
	local hangY = 17.6
	local rodTop = ceilingY + 0.7
	local brassDark = hex("C9922A")
	decorPart("ChandelierChain", Vector3.new(0.32, rodTop - hangY + 1.2, 0.32), CFrame.new(0, (rodTop + hangY - 1.2) / 2, 0), COLORS.Gold, Enum.Material.Metal).CanQuery = false
	local crown = decorPart("ChandelierCrown", Vector3.new(0.38, 3.6, 3.6), CFrame.new(0, hangY + 3.2, 0) * CFrame.Angles(0, 0, math.rad(90)), COLORS.Gold, Enum.Material.Metal)
	crown.Shape = Enum.PartType.Cylinder
	crown.CanQuery = false

	-- Верхний ярус (6 свечей) и нижний широкий ярус (12 свечей)
	local upperRing = decorPart("ChandelierUpper", Vector3.new(0.4, 7.2, 7.2), CFrame.new(0, hangY + 1.4, 0) * CFrame.Angles(0, 0, math.rad(90)), brassDark, Enum.Material.Metal)
	upperRing.Shape = Enum.PartType.Cylinder
	upperRing.CanQuery = false
	local mainRing = decorPart("Chandelier", Vector3.new(0.55, 11.4, 11.4), CFrame.new(0, hangY, 0) * CFrame.Angles(0, 0, math.rad(90)), COLORS.Gold, Enum.Material.Metal)
	mainRing.Shape = Enum.PartType.Cylinder
	mainRing.CanQuery = false

	local core = decorPart("ChandelierCore", Vector3.new(1.8, 1.8, 1.8), CFrame.new(0, hangY - 0.7, 0), COLORS.Gold, Enum.Material.Metal)
	core.Shape = Enum.PartType.Ball
	core.CanQuery = false
	local light = Instance.new("PointLight")
	light.Range = 64
	light.Brightness = 1.6
	light.Color = settings.Color
	light.Shadows = true
	light:SetAttribute(DAY_LIGHT, true)
	light.Parent = core

	local finial = decorPart("ChandelierDrop", Vector3.new(0.95, 0.95, 0.95), CFrame.new(0, hangY - 2.0, 0), hex("DFF6FF"), Enum.Material.Glass)
	finial.Shape = Enum.PartType.Ball
	finial.Transparency = 0.3
	finial.CanQuery = false

	for i = 1, 6 do
		local angle = i * math.pi / 3
		local rx, rz = math.cos(angle) * 3.6, math.sin(angle) * 3.6
		local armFrom = Vector3.new(math.cos(angle) * 0.6, hangY + 0.9, math.sin(angle) * 0.6)
		local armTo = Vector3.new(rx, hangY + 1.45, rz)
		decorPart("ChandelierArm", Vector3.new(0.16, 0.16, (armTo - armFrom).Magnitude), CFrame.lookAt((armFrom + armTo) / 2, armTo), COLORS.Gold, Enum.Material.Metal).CanQuery = false
		local bulb = decorPart("Bulb", Vector3.new(0.65, 0.65, 0.65), CFrame.new(rx, hangY + 1.95, rz), settings.Color, Enum.Material.Neon)
		bulb.Shape = Enum.PartType.Ball
		bulb:SetAttribute(DAY_LIGHT, true)
		bulb.CanQuery = false
	end

	for i = 1, 12 do
		local angle = i * math.pi / 6
		local rx, rz = math.cos(angle) * 5.7, math.sin(angle) * 5.7
		local armFrom = Vector3.new(math.cos(angle) * 0.85, hangY - 0.6, math.sin(angle) * 0.85)
		local armTo = Vector3.new(rx, hangY + 0.15, rz)
		decorPart("ChandelierArm", Vector3.new(0.2, 0.2, (armTo - armFrom).Magnitude), CFrame.lookAt((armFrom + armTo) / 2, armTo), COLORS.Gold, Enum.Material.Metal).CanQuery = false
		local cup = decorPart("CandleCup", Vector3.new(0.22, 0.62, 0.62), CFrame.new(rx, hangY + 0.28, rz) * CFrame.Angles(0, 0, math.rad(90)), brassDark, Enum.Material.Metal)
		cup.Shape = Enum.PartType.Cylinder
		cup.CanQuery = false
		local bulb = decorPart("Bulb", Vector3.new(0.75, 0.75, 0.75), CFrame.new(rx, hangY + 0.68, rz), settings.Color, Enum.Material.Neon)
		bulb.Shape = Enum.PartType.Ball
		bulb:SetAttribute(DAY_LIGHT, true)
		bulb.CanQuery = false
		if i % 2 == 0 then
			local crystal = decorPart("Crystal", Vector3.new(0.26, 0.55, 0.26), CFrame.new(rx * 0.96, hangY - 0.55, rz * 0.96) * CFrame.Angles(0, angle, math.rad(45)), hex("DFF6FF"), Enum.Material.Glass)
			crystal.Transparency = 0.3
			crystal.CanQuery = false
		end
	end

	-- 4 угловых потолочных подсветки без теней для ровного дневного света в углах большого зала
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local disc = decorPart("CeilingSpot", Vector3.new(0.24, 3.2, 3.2), CFrame.new(sx * 38, ceilingY - 1.98, sz * 38) * CFrame.Angles(0, 0, math.rad(90)), settings.Color, Enum.Material.Neon)
			disc.Shape = Enum.PartType.Cylinder
			disc:SetAttribute(DAY_LIGHT, true)
			disc.CanQuery = false
			local rim = decorPart("CeilingSpotRim", Vector3.new(0.2, 3.8, 3.8), CFrame.new(sx * 38, ceilingY - 1.92, sz * 38) * CFrame.Angles(0, 0, math.rad(90)), COLORS.Gold, Enum.Material.Metal)
			rim.Shape = Enum.PartType.Cylinder
			rim.CanQuery = false
			local fill = Instance.new("PointLight")
			fill.Range = 46
			fill.Brightness = 0.9
			fill.Color = settings.Color
			fill.Shadows = false
			fill:SetAttribute(DAY_LIGHT, true)
			fill.Parent = disc
		end
	end
end

local function buildCenter(map: Folder, exhibits: Folder, markers: Folder)
	local main = STYLES.Main
	buildRoom({
		name = "Center",
		rect = CENTER,
		height = CENTER_H,
		style = main,
		floorColor = COLORS.WhiteMarble,
		floorMaterial = Enum.Material.Marble,
		hall = GameState.Hall.Main,
		skylight = SKYLIGHT,
		skylightName = MapSchema.Skylight, -- стекольщики режут его в блоке 3
		lampSpacing = 22,
		area = "CENTER HALL",
	}, "Center")
	buildCenterFloorInlay()

	-- North Honor Stage (Z = -23): 2-step elevated marble & walnut dais so Mona Lisa commands the hall
	local STAGE_Z = -23
	local DAIS_H = 1.1
	local step1 = solidPart("HonorDaisStep1", Vector3.new(26, 0.55, 11.5), CFrame.new(0, 0.275, -18.25), COLORS.DarkWood, Enum.Material.Wood)
	step1:SetAttribute("MapObstacle", true)
	local step2 = solidPart("HonorDaisStep2", Vector3.new(22, 0.55, 9.5), CFrame.new(0, 0.825, -19.25), COLORS.WhiteMarble, Enum.Material.Marble)
	step2:SetAttribute("MapObstacle", true)
	decorPart("HonorDaisTrim1", Vector3.new(26.2, 0.08, 11.7), CFrame.new(0, 0.54, -18.25), COLORS.Gold, Enum.Material.Metal).CanQuery = false
	decorPart("HonorDaisTrim2", Vector3.new(22.2, 0.08, 9.7), CFrame.new(0, 1.09, -19.25), COLORS.Gold, Enum.Material.Metal).CanQuery = false
	decorPart("HonorDaisCarpet", Vector3.new(6.8, 0.05, 8.6), CFrame.new(0, 1.12, -18.6), COLORS.Velvet, Enum.Material.Fabric).CanQuery = false
	decorPart("HonorDaisCarpetEdge", Vector3.new(7.2, 0.04, 8.8), CFrame.new(0, 1.11, -18.6), COLORS.Gold, Enum.Material.Metal).CanQuery = false

	local displayWall = solidPart("DisplayWall", Vector3.new(22, 12, 2), CFrame.new(0, 6 + DAIS_H, STAGE_Z), COLORS.Velvet, Enum.Material.Fabric)
	displayWall:SetAttribute("MapObstacle", true)
	decorPart("DisplayWallTop", Vector3.new(22.6, 0.6, 2.6), CFrame.new(0, 12.3 + DAIS_H, STAGE_Z), COLORS.Gold, Enum.Material.Metal)
	decorPart("DisplayWallBase", Vector3.new(22.4, 1, 2.4), CFrame.new(0, 0.5 + DAIS_H, STAGE_Z), COLORS.DarkWood, Enum.Material.Wood)
	for _, x in { -11.15, 11.15 } do
		decorPart("DisplayWallEdge", Vector3.new(0.4, 12, 2.4), CFrame.new(x, 6 + DAIS_H, STAGE_Z), COLORS.Gold, Enum.Material.Metal)
	end
	decorPart("MonaLisaBackdrop", Vector3.new(8.2, 9.2, 0.16), CFrame.new(0, 7 + DAIS_H, STAGE_Z + 1.08), COLORS.VelvetDark, Enum.Material.Fabric).CanQuery = false
	for _, sx in { -1, 1 } do
		decorPart("MonaLisaNicheTrim", Vector3.new(0.24, 9.4, 0.24), CFrame.new(sx * 4.2, 7 + DAIS_H, STAGE_Z + 1.1), COLORS.Gold, Enum.Material.Metal).CanQuery = false
		-- Floor brass uplights flanking the masterpiece
		local uplight = decorPart("HonorUplight", Vector3.new(0.7, 0.25, 0.7), CFrame.new(sx * 4.5, DAIS_H + 0.12, STAGE_Z + 5.8) * CFrame.Angles(math.rad(28), 0, 0), COLORS.Gold, Enum.Material.Metal)
		uplight.CanQuery = false
		local lens = decorPart("HonorUplightLens", Vector3.new(0.5, 0.08, 0.5), CFrame.new(sx * 4.5, DAIS_H + 0.24, STAGE_Z + 5.74) * CFrame.Angles(math.rad(28), 0, 0), hex("FFE7B8"), Enum.Material.Neon)
		lens.CanQuery = false
		local spot = Instance.new("SpotLight")
		spot.Face = Enum.NormalId.Top
		spot.Range = 18
		spot.Brightness = 1.6
		spot.Angle = 55
		spot.Color = hex("FFE5B4")
		spot.Shadows = false
		spot.Parent = lens
	end
	decorPart("MonaLisaNicheTop", Vector3.new(8.64, 0.28, 0.28), CFrame.new(0, 11.7 + DAIS_H, STAGE_Z + 1.12), COLORS.Gold, Enum.Material.Metal).CanQuery = false
	local plaque = decorPart("MonaLisaPlaque", Vector3.new(2.8, 0.8, 0.1), CFrame.lookAt(Vector3.new(0, 3.1 + DAIS_H, STAGE_Z + 1.2), Vector3.new(0, 3.1 + DAIS_H, STAGE_Z + 2)), COLORS.Gold, Enum.Material.Metal)
	textOn(plaque, Enum.NormalId.Front, "MONA LISA\nLeonardo da Vinci", hex("2A1A12"), 1)
	-- Картина на обратной стороне стены (смотрит на северный балкон)
	wallPainting(Vector3.new(0, 6.5 + DAIS_H, STAGE_Z - 0.5), Vector3.new(0, 0, -1), 10, 6)
	-- Колонны по бокам и бархатный навес над стеной: «храм» для Моны Лизы
	for _, x in { -13.2, 13.2 } do
		column(x, 0, 14, COLORS.WhiteMarble, Enum.Material.Marble)
	end
	decorPart("DisplayCanopy", Vector3.new(29.6, 1.2, 3.4), CFrame.new(0, 14.6, STAGE_Z), COLORS.VelvetDark, Enum.Material.Fabric)
	for _, y in { 14.05, 15.25 } do
		decorPart("DisplayCanopyTrim", Vector3.new(30, 0.25, 3.8), CFrame.new(0, y, STAGE_Z), COLORS.Gold, Enum.Material.Metal)
	end

	buildMonaLisaPainting(map, exhibits, markers)
	buildShopCounter()

	-- Балкон вдоль северной стены: пол на высоте 12, золотой край, колонны снизу.
	-- Всё — от границ центра: N — северная стена, W — расстояние до боковых стен.
	local N, W = CENTER.minZ, CENTER.maxX
	local width = CENTER.maxX - CENTER.minX
	local BALCONY_DEPTH = 14
	local edge = N + BALCONY_DEPTH -- передний край балкона
	solidPart(MapSchema.Balcony, Vector3.new(width, 1, BALCONY_DEPTH), CFrame.new(0, BALCONY_Y - 0.5, N + BALCONY_DEPTH / 2), COLORS.Parquet, Enum.Material.WoodPlanks)
	decorPart("BalconyUnderside", Vector3.new(width, 0.1, BALCONY_DEPTH), CFrame.new(0, BALCONY_Y - 1.05, N + BALCONY_DEPTH / 2), COLORS.Ceiling)
	decorPart("BalconyFascia", Vector3.new(width, 1.4, 0.5), CFrame.new(0, BALCONY_Y - 0.6, edge + 0.2), COLORS.Gold, Enum.Material.Metal)
	for _, x in { -42, -28, -14, 14, 28, 42 } do
		column(x, edge - 1.6, BALCONY_Y - 1, COLORS.WhiteMarble, Enum.Material.Marble)
	end
	-- Перила балкона: золотые стойки, стекло (не упасть) и поручень. По краям — выход на лестницы.
	local railHalf = W - 6 -- лестницы шириной 6 у боковых стен
	local railZ = edge - 0.4
	for x = -railHalf + 2, railHalf - 2, 4 do
		decorPart("RailPost", Vector3.new(0.3, 3.4, 0.3), CFrame.new(x, BALCONY_Y + 1.7, railZ), COLORS.Gold, Enum.Material.Metal)
	end
	local railGlass = solidPart("RailGlass", Vector3.new(railHalf * 2, 2.8, 0.15), CFrame.new(0, BALCONY_Y + 1.5, railZ), COLORS.Glass, Enum.Material.Glass)
	railGlass.Transparency = 0.7
	railGlass.CastShadow = false
	decorPart("RailTop", Vector3.new(railHalf * 2 + 0.4, 0.3, 0.45), CFrame.new(0, BALCONY_Y + 3.45, railZ), COLORS.Gold, Enum.Material.Metal)

	-- Две лестницы у западной и восточной стен: 20 ступеней с красным ковром, поручень. Верхняя — у края балкона.
	local stairStart = edge + STAIR_STEPS -- z перед нижней ступенью
	for _, sign in { -1, 1 } do
		local x = sign * (W - 3)
		for i = 1, STAIR_STEPS do
			local top = BALCONY_Y * i / STAIR_STEPS
			local z = stairStart - (i - 0.5)
			solidPart("Stair", Vector3.new(6, top, 1), CFrame.new(x, top / 2, z), COLORS.Marble, Enum.Material.Marble)
			decorPart("StairCarpet", Vector3.new(3.6, 0.06, 1), CFrame.new(x, top + 0.03, z), COLORS.Red, Enum.Material.Fabric)
		end
		local railX = sign * (W - 5.8)
		for i = 2, STAIR_STEPS, 6 do
			decorPart("StairPost", Vector3.new(0.3, 3.4, 0.3), CFrame.new(railX, BALCONY_Y * i / STAIR_STEPS + 1.7, stairStart - (i - 0.5)), COLORS.Gold, Enum.Material.Metal)
		end
		local p0 = Vector3.new(railX, BALCONY_Y / STAIR_STEPS + 3.4, stairStart - 0.5)
		local p1 = Vector3.new(railX, BALCONY_Y + 3.4, edge + 0.5)
		decorPart("StairRail", Vector3.new(0.3, 0.3, (p1 - p0).Magnitude), CFrame.lookAt((p0 + p1) / 2, p1), COLORS.Gold, Enum.Material.Metal)
	end

	-- Пульт камер на балконе у северной стены, над ним стена мониторов. Справа от пульта ~3 стада
	-- свободно: там CameraService ставит рубильник CAMERA RESET.
	local console = newPart(map, MapSchema.ControlConsole, Vector3.new(10, 3, 3), CFrame.new(0, BALCONY_Y + 1.5, N + 2), hex("2B2F3A"), Enum.Material.Metal)
	decorPart("ConsoleDesk", Vector3.new(10.4, 0.3, 3.4), CFrame.new(0, BALCONY_Y + 3.15, N + 2.1), COLORS.DarkWood, Enum.Material.Wood)
	decorPart("ConsolePanel", Vector3.new(8, 0.2, 1.4), CFrame.new(0, BALCONY_Y + 3.45, N + 1.4) * CFrame.Angles(math.rad(20), 0, 0), COLORS.Navy)
	for i = -3, 3 do
		local color = if i % 3 == 0 then COLORS.Red elseif i % 2 == 0 then hex("3FB56B") else hex("F2C230")
		local button = decorPart("ConsoleButton", Vector3.new(0.4, 0.15, 0.4), CFrame.new(i * 1.05, BALCONY_Y + 3.65, N + 1.6) * CFrame.Angles(math.rad(20), 0, 0), color, Enum.Material.Neon)
		button.Shape = Enum.PartType.Cylinder
	end
	-- Этап 5, блок F2: клавиатура, джойстик, микрофон, кружка, лампа REC над мониторами
	decorPart("Keyboard", Vector3.new(3, 0.12, 0.9), CFrame.new(0, BALCONY_Y + 3.36, N + 3.1), hex("2B2F3A"), Enum.Material.Metal)
	decorPart("Keys", Vector3.new(2.8, 0.05, 0.7), CFrame.new(0, BALCONY_Y + 3.44, N + 3.1), hex("4A5266"))
	decorPart("JoystickBase", Vector3.new(0.7, 0.15, 0.7), CFrame.new(3.4, BALCONY_Y + 3.38, N + 3), hex("15181F"), Enum.Material.Metal)
	decorPart("JoystickStick", Vector3.new(0.12, 0.6, 0.12), CFrame.new(3.4, BALCONY_Y + 3.75, N + 3) * CFrame.Angles(math.rad(-10), 0, 0), COLORS.Metal, Enum.Material.Metal)
	local knob = decorPart("JoystickKnob", Vector3.new(0.3, 0.3, 0.3), CFrame.new(3.4, BALCONY_Y + 4.08, N + 2.95), COLORS.Red)
	knob.Shape = Enum.PartType.Ball
	local micBase = decorPart("MicBase", Vector3.new(0.1, 0.5, 0.5), CFrame.new(-2.2, BALCONY_Y + 3.35, N + 2.6) * CFrame.Angles(0, 0, math.rad(90)), hex("15181F"), Enum.Material.Metal)
	micBase.Shape = Enum.PartType.Cylinder
	decorPart("MicStem", Vector3.new(0.06, 0.06, 0.9), CFrame.lookAt(Vector3.new(-2.2, BALCONY_Y + 3.7, N + 2.75), Vector3.new(-2.2, BALCONY_Y + 4.05, N + 3.1)), COLORS.Metal, Enum.Material.Metal)
	local mic = decorPart("Mic", Vector3.new(0.22, 0.22, 0.22), CFrame.new(-2.2, BALCONY_Y + 4.1, N + 3.15), hex("15181F"), Enum.Material.Metal)
	mic.Shape = Enum.PartType.Ball
	local mug = decorPart("Mug", Vector3.new(0.45, 0.36, 0.36), CFrame.new(-3.9, BALCONY_Y + 3.52, N + 3.1) * CFrame.Angles(0, 0, math.rad(90)), COLORS.WhiteMarble)
	mug.Shape = Enum.PartType.Cylinder
	decorPart("MugHandle", Vector3.new(0.08, 0.26, 0.16), CFrame.new(-3.66, BALCONY_Y + 3.52, N + 3.1), COLORS.WhiteMarble)
	local rec = decorPart("RecLamp", Vector3.new(0.3, 0.3, 0.3), CFrame.new(5.2, BALCONY_Y + 8.7, N + 0.35), COLORS.Red, Enum.Material.Neon)
	rec.Shape = Enum.PartType.Ball
	decorPart("MonitorWall", Vector3.new(11.4, 5, 0.3), CFrame.new(0, BALCONY_Y + 6.6, N + 0.15), hex("15181F"), Enum.Material.Metal)
	for row = 0, 1 do
		for col = -1, 1 do
			local screen = decorPart("Monitor", Vector3.new(3.4, 2, 0.1), CFrame.new(col * 3.6, BALCONY_Y + 5.4 + row * 2.4, N + 0.35), hex("1E5C5A"), Enum.Material.Neon)
			local label = textOn(screen, Enum.NormalId.Back, ("CAM %d"):format(row * 3 + col + 2), COLORS.Turquoise, 0)
			label.TextTransparency = 0.2
		end
	end
	local chair = {
		{ size = Vector3.new(2.2, 0.4, 2.2), offset = CFrame.new(0, 1.9, 0), color = COLORS.Dark, material = Enum.Material.Fabric },
		{ size = Vector3.new(2.2, 2.2, 0.4), offset = CFrame.new(0, 3.1, 1), color = COLORS.Dark, material = Enum.Material.Fabric },
		{ size = Vector3.new(0.4, 1.7, 0.4), offset = CFrame.new(0, 0.85, 0), color = COLORS.Metal, material = Enum.Material.Metal },
		{ size = Vector3.new(1.8, 0.2, 1.8), offset = CFrame.new(0, 0.1, 0), color = COLORS.Metal, material = Enum.Material.Metal },
	}
	placeModel(MapSchema.Models.Chair, CFrame.new(-2.5, BALCONY_Y, N + 5.8), chair, false)
	console:SetAttribute("MapObstacle", true)

	-- Канатное ограждение на подиуме перед Моной Лизой, с широким проходом посередине
	local barrier = MapDecor.barrierStub(1.8)
	placeModel(MapSchema.Models.Barrier, CFrame.new(-4.8, DAIS_H, -15.2), barrier)
	placeModel(MapSchema.Models.Barrier, CFrame.new(4.8, DAIS_H, -15.2), barrier)

	-- Асимметричная банкетка под углом слева от подиума и зона отдыха/информации в южном фойе
	local benchAt = Vector3.new(-15, 0, -9)
	placeModel(MapSchema.Models.Bench, CFrame.lookAt(benchAt, Vector3.new(-2, 0, -21)), BENCH_STUB)

	-- West Foyer Lounge & Museum Directory Kiosk (breaks sterile symmetry)
	local loungeBench = Vector3.new(-25, 0, 49)
	placeModel(MapSchema.Models.Bench, CFrame.lookAt(loungeBench, Vector3.new(-10, 0, 42)), BENCH_STUB)
	local kioskCF = CFrame.new(-18.5, 0, 48) * CFrame.Angles(0, math.rad(-22), 0)
	decorPart("KioskBase", Vector3.new(2.2, 0.35, 1.4), kioskCF * CFrame.new(0, 0.175, 0), COLORS.DarkWood, Enum.Material.Wood).CanQuery = false
	decorPart("KioskPost", Vector3.new(0.7, 3.6, 0.7), kioskCF * CFrame.new(0, 2.0, 0), COLORS.Gold, Enum.Material.Metal).CanQuery = false
	local kioskBoard = decorPart("KioskBoard", Vector3.new(3.2, 2.1, 0.18), kioskCF * CFrame.new(0, 4.1, 0) * CFrame.Angles(math.rad(-18), 0, 0), COLORS.Navy, Enum.Material.SmoothPlastic)
	kioskBoard.CanQuery = false
	textOn(kioskBoard, Enum.NormalId.Back, "MUSEUM GUIDE\nNORTH: MONA LISA\n4 WINGS • NO FLASH", COLORS.Gold, 0.1)
	-- Leaflet side table next to lounge bench
	decorPart("LeafletTable", Vector3.new(2.0, 2.0, 1.4), CFrame.new(-21.5, 1.0, 51) * CFrame.Angles(0, math.rad(12), 0), COLORS.DarkWood, Enum.Material.Wood).CanQuery = false
	for idx, col in { hex("E63946"), hex("F5C542"), hex("41E2C2") } do
		decorPart("BrochureStack", Vector3.new(0.45, 0.14, 0.6), CFrame.new(-22 + idx * 0.55, 2.08, 51) * CFrame.Angles(0, math.rad(idx * 9), 0), col).CanQuery = false
	end

	-- Lived-in Wet Floor caution sign near South-East staff doorway
	local wetCF = CFrame.new(13, 0, 51) * CFrame.Angles(0, math.rad(18), 0)
	local wetA = decorPart("WetFloorSignA", Vector3.new(1.2, 2.1, 0.08), wetCF * CFrame.new(0, 1.02, -0.35) * CFrame.Angles(math.rad(16), 0, 0), hex("F4C430"), Enum.Material.Plastic)
	wetA.CanQuery = false
	textOn(wetA, Enum.NormalId.Front, "CAUTION\nWET FLOOR", hex("1A1D24"), 0)
	decorPart("WetFloorSignB", Vector3.new(1.2, 2.1, 0.08), wetCF * CFrame.new(0, 1.02, 0.35) * CFrame.Angles(math.rad(-16), 0, 0), hex("F4C430"), Enum.Material.Plastic).CanQuery = false

	-- Gallery etiquette brass plaques flanking South entry
	for _, spec in {
		{ x = -7.6, text = "NO FLASH\nPHOTOGRAPHY" },
		{ x = 7.6, text = "HOURS\n09:00 - 00:00" },
	} do
		local eq = decorPart("EtiquettePlaque", Vector3.new(2.2, 1.1, 0.1), CFrame.lookAt(Vector3.new(spec.x, 5.4, 59.3), Vector3.new(spec.x, 5.4, 50)), COLORS.Gold, Enum.Material.Metal)
		eq.CanQuery = false
		textOn(eq, Enum.NormalId.Front, spec.text, hex("2A1A12"), 0.2)
	end

	-- Ковровые дорожки крестом от 4 дверей к центральной ротонде и вверх к подиуму Моны Лизы
	local carpets = {
		{ axis = "Z", from = 12.2, to = CENTER.maxZ },
		{ axis = "Z", from = -12.5, to = -0.2 },
		{ axis = "Z", from = CENTER.minZ, to = -24.2 },
		{ axis = "X", from = 6.2, to = CENTER.maxX },
		{ axis = "X", from = CENTER.minX, to = -6.2 },
	}
	for _, piece in carpets do
		local length = piece.to - piece.from
		local mid = (piece.from + piece.to) / 2
		local alongZ = piece.axis == "Z"
		local function strip(name: string, width: number, offset: number, height: number, y: number)
			local size = if alongZ then Vector3.new(width, height, length) else Vector3.new(length, height, width)
			local position = if alongZ then Vector3.new(offset, y, mid) else Vector3.new(mid, y, offset)
			decorPart(name, size, CFrame.new(position), if name == "Carpet" then COLORS.Red else COLORS.Gold, Enum.Material.Fabric)
		end
		strip("Carpet", 6, 0, 0.05, 0.03)
		for _, offset in { -3.1, 3.1 } do
			strip("CarpetEdge", 0.3, offset, 0.06, 0.035)
		end
	end
	buildPartitions()

	-- Картины на стенах — по той же сетке, что предметы у стен (MapDecor.centerEdges): на высоте глаз над
	-- банкетками, большие — высоко над витринами; на севере — под балконом и над ним
	local c = CENTER
	for _, s in { -1, 1 } do
		paintingOn(c, "S", s * 34, 6.5, 7, 5)
		paintingOn(c, "S", s * 42, 17, 12, 7)
		paintingOn(c, "N", s * 34, 5.5, 6, 3.5) -- под балконом
		paintingOn(c, "N", s * 26, 18.5, 8, 5) -- над балконом
		paintingOn(c, "N", s * 42, 18.5, 8, 5)
	end
	paintingOn(c, "S", 0, 18, 12, 7)
	for _, side in { "W", "E" } do
		paintingOn(c, side, 38, 6.5, 7, 5)
		paintingOn(c, side, 46, 17, 12, 7)
		paintingOn(c, side, 0, 18, 10, 6)
		-- Высокие декоративные окна на западной и восточной стенах (лунный свет ночью, этап 7 L2)
		for _, along in { -10, 10 } do
			local point, facing = onWall(c, side, along, 17.5)
			local look = CFrame.lookAt(point - facing * (WALL_T / 2), point + facing)
			decorPart("WindowFrame", Vector3.new(5.1, 8.6, 0.24), look * CFrame.new(0, 0, -0.68), COLORS.WhiteMarble, Enum.Material.Marble)
			local glass = decorPart(MapSchema.CenterWindow, Vector3.new(4.5, 8, 0.14), look * CFrame.new(0, 0, -0.72), COLORS.Window, Enum.Material.Glass)
			glass.Transparency = 0.25
			decorPart("WindowBar", Vector3.new(0.2, 8, 0.18), look * CFrame.new(0, 0, -0.76), COLORS.WhiteMarble, Enum.Material.Marble)
			decorPart("WindowBar", Vector3.new(4.5, 0.2, 0.18), look * CFrame.new(0, 1.2, -0.76), COLORS.WhiteMarble, Enum.Material.Marble)
			decorPart("WindowBar", Vector3.new(4.5, 0.2, 0.18), look * CFrame.new(0, -1.4, -0.76), COLORS.WhiteMarble, Enum.Material.Marble)
		end
	end
	-- Ступенчатый потолок и одна центральная люстра
	buildSteppedCenterCeilingAndChandelier(CENTER_H)
	buildRotunda()
	MapDecor.centerEdges(makeKit(), CENTER)
end

---------------------------------------------------------------- крылья: входной холл и коридор

local function buildWing(k: number, doorsFolder: Folder)
	local T = turn(k)
	local side = SIDE_NAMES[k]
	local main = GameState.Wings[side] -- пол крыла: закрытое крыло не гуляют туристы, его камеры не работают
	local function at(x: number, y: number, z: number): Vector3
		return T * Vector3.new(x, y, z)
	end
	local function dir(x: number, z: number): Vector3
		return T:VectorToWorldSpace(Vector3.new(x, 0, z))
	end

	local reach,halfWidth=depth(k),wingWidth(k)
	local split=reach-25
	local lobby=rotRect(k,rect(-halfWidth,halfWidth,split+1,reach-1))
	local corridor=rotRect(k,rect(-halfWidth,halfWidth,62,split-1))
	buildRoom({name=side.."Lobby",rect=lobby,height=LOBBY_H,style=STYLES.Lobby,floorColor=COLORS.Marble,floorMaterial=Enum.Material.Marble,hall=main,lampSpacing=24,area=string.upper(side).." ENTRANCE"},"Lobby")
	buildRoom({name=side.."Corridor",rect=corridor,height=CORRIDOR_H,style=STYLES.Corridor,floorColor=COLORS.Marble,floorMaterial=Enum.Material.Marble,hall=main,lampSpacing=24,area=string.upper(side).." WALK"},"Corridor")
	if k==0 or k==2 then
		placeModel(MapSchema.Models.Reception,T*CFrame.new(11.5,0,91)*CFrame.Angles(0,math.pi/2,0),RECEPTION_STUB)
	end
	local length=reach-62
	local frame=T*CFrame.new(0,.035,62+length/2)
	decorPart("Runner",Vector3.new(6,.055,length),frame,COLORS.Red,Enum.Material.Fabric).CanQuery=false
	for _,s in {-1,1} do
		decorPart("Braid",Vector3.new(.16,.06,length),frame*CFrame.new(3*s,.01,0),COLORS.Gold,Enum.Material.Metal).CanQuery=false
		local spot=at(s*(halfWidth-2.3),0,reach-5)
		if k~=0 or s<0 then plant(spot.X,spot.Z) end
	end
	local WING_SIGN_INFO: { [number]: { title: string, sub: string, card: string, entrySub: string } } = {
		[0] = { title = "SOUTH WING", sub = "ENTRANCE • STAFF", card = "S", entrySub = "MAIN GALLERY • MONA LISA" },
		[1] = { title = "WEST WING", sub = "< SCULPTURES  |  DINOSAURS >", card = "W", entrySub = "< DINOSAURS  |  MONA LISA  |  SCULPTURES >" },
		[2] = { title = "NORTH WING", sub = "LOUNGE • ARCHIVE", card = "N", entrySub = "MAIN GALLERY • MONA LISA" },
		[3] = { title = "EAST WING", sub = "< JEWELRY  |  SPACE >", card = "E", entrySub = "< SPACE  |  MONA LISA  |  JEWELRY >" },
	}
	local info = WING_SIGN_INFO[k]
	compassWallSign(at(0, 12.6, 60), dir(0, -1), 10.5, 2.0, info.title, info.sub, info.card)
	compassWallSign(at(0, 12.4, split + 1), dir(0, 1), 11.2, 1.9, "CENTER HALL", info.entrySub, "C")

	-- Transom wayfinding signs above the West/East corridor-to-hall doorways
	if k == 1 then
		compassWallSign(at(halfWidth - 0.16, 10.8, 76), dir(-1, 0), 9.4, 1.8, "SCULPTURES HALL", "CLASSICAL STATUARY • VASES", "S")
		compassWallSign(at(-halfWidth + 0.16, 10.8, 76), dir(1, 0), 9.4, 1.8, "DINOSAURS HALL", "FOSSILS • PREHISTORIC GIANTS", "D")
	elseif k == 3 then
		compassWallSign(at(halfWidth - 0.16, 10.8, 76), dir(-1, 0), 9.4, 1.8, "JEWELRY HALL", "ROYAL GEMS • VAULT", "J")
		compassWallSign(at(-halfWidth + 0.16, 10.8, 76), dir(1, 0), 9.4, 1.8, "SPACE HALL", "ROCKETS • COSMOS", "R")
	end

	-- Wall pilasters, brass wall sconces (pure Neon decor, 0 extra lights) and ceiling coffers
	local SCONCE_GLOW = hex("FFF0C2")
	local PILASTER_COLOR = hex("D8CEBA")
	local beamZs = if k % 2 == 0 then { 69, 77, 94, 103 } else { 66, 87, 100, 110, 126, 134 }
	for _, z in beamZs do
		local isLobby = z > split
		local h = if isLobby then LOBBY_H else CORRIDOR_H
		local beam = decorPart("WingBeam", Vector3.new(halfWidth * 2 - 0.4, 0.55, 0.8), T * CFrame.new(0, h - 0.28, z), COLORS.DarkWood, Enum.Material.Wood)
		beam.CanQuery = false
		local trim = decorPart("WingBeamTrim", Vector3.new(halfWidth * 2 - 0.5, 0.12, 0.9), T * CFrame.new(0, h - 0.58, z), COLORS.Gold, Enum.Material.Metal)
		trim.CanQuery = false
		for _, s in { -1, 1 } do
			local clearMap = not (isLobby and s < 0 and math.abs(z - (reach - 18)) < 8)
			local clearStaff = not (k == 0 and s > 0 and z > 98)
			local clearNorthRooms = not (k == 2 and z >= 83 and z <= 97)
			local clearGalleryLink = not (k % 2 == 1 and z >= 68 and z <= 84)
			if clearMap and clearStaff and clearNorthRooms and clearGalleryLink then
				local wx = s * (halfWidth - 0.16)
				local pil = decorPart("WingPilaster", Vector3.new(0.32, h - 0.6, 0.9), T * CFrame.new(wx, (h - 0.6) / 2, z), PILASTER_COLOR, Enum.Material.Marble)
				pil.CanQuery = false
				local cap = decorPart("WingCapital", Vector3.new(0.46, 0.36, 1.1), T * CFrame.new(wx, h - 0.72, z), COLORS.Gold, Enum.Material.Metal)
				cap.CanQuery = false
				local plate = decorPart("SconcePlate", Vector3.new(0.14, 0.82, 0.46), T * CFrame.new(s * (halfWidth - 0.36), 8.2, z), COLORS.Gold, Enum.Material.Metal)
				plate.CanQuery = false
				local bulb = decorPart("SconceGlow", Vector3.new(0.24, 0.54, 0.34), T * CFrame.new(s * (halfWidth - 0.52), 8.45, z), SCONCE_GLOW, Enum.Material.Neon)
				bulb.CanQuery = false
			end
		end
	end
	if k == 2 then
		-- Mirror reception symmetry on North Lobby with framed wall panels (non-blocking)
		local pPanel = decorPart("LobbyPanelFrame", Vector3.new(0.16, 4.4, 7.6), T * CFrame.new(-halfWidth + 0.12, 7.4, 91), COLORS.Gold, Enum.Material.Metal)
		pPanel.CanQuery = false
		local pInner = decorPart("LobbyPanelInner", Vector3.new(0.2, 3.8, 7.0), T * CFrame.new(-halfWidth + 0.16, 7.4, 91), COLORS.Red, Enum.Material.Fabric)
		pInner.CanQuery = false
	end
	-- Дверь входа: две стеклянные створки, разъезжаются в стену, когда рядом кто-то есть (DoorService)
	local door = Instance.new("Model")
	door.Name = side .. "Door"
	door:SetAttribute(GameState.DoorAttr.Open, false)
	local base = T * CFrame.new(0, 0, reach)
	for _, s in { -1, 1 } do
		local leafPivot = base * CFrame.new(s * DOOR_HALF / 2, 0, 0) * (if s > 0 then CFrame.Angles(0, math.pi, 0) else CFrame.identity)
		local leaf = ModelLibrary.place(MapSchema.Models.EntranceDoor, leafPivot, ENTRANCE_DOOR_STUB, door)
		leaf.Name = if s < 0 then "LeafLeft" else "LeafRight"
		leaf:SetAttribute(GameState.DoorAttr.SlideX, -DOOR_HALF)
		ModelLibrary.forEachPart(leaf, function(part)
			part.CanCollide = false -- дверь всегда успевает открыться; так она не мешает путям воров
			part.CanQuery = false
			part.CanTouch = false
		end)
	end
	door.WorldPivot = base
	door.Parent = doorsFolder

	-- Дверь в стене центра (этап 5, блок B): вход музея, пока крыло закрыто; купили крыло — открыта всегда (DoorService)
	local centerDoor = Instance.new("Model")
	centerDoor.Name = side .. "CenterDoor"
	centerDoor:SetAttribute(GameState.DoorAttr.Open, false)
	centerDoor:SetAttribute(GameState.DoorAttr.Wing, main)
	local centerBase = T * CFrame.new(0, 0, CENTER.maxZ + 1)
	for _, s in { -1, 1 } do
		local leafPivot = centerBase * CFrame.new(s * DOOR_HALF / 2, 0, 0) * (if s > 0 then CFrame.Angles(0, math.pi, 0) else CFrame.identity)
		local leaf = ModelLibrary.place(MapSchema.Models.EntranceDoor, leafPivot, ENTRANCE_DOOR_STUB, centerDoor)
		leaf.Name = if s < 0 then "LeafLeft" else "LeafRight"
		leaf:SetAttribute(GameState.DoorAttr.SlideX, -DOOR_HALF)
		ModelLibrary.forEachPart(leaf, function(part)
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
		end)
	end
	centerDoor.WorldPivot = centerBase
	centerDoor.Parent = doorsFolder
end

-- Заколоченная стена крыла (этап 5, блок B): щит во всё сечение коридора, доски и табличка с ценой (текст пишет
-- WingService). Смотрит из вестибюля в сторону атриума.
local function buildWingWall(folder: Folder, k: number)
	local T = turn(k)
	local side = SIDE_NAMES[k]
	local wall = Instance.new("Model")
	wall.Name = "WingDoor_" .. side
	wall:SetAttribute("Wing", GameState.Wings[side])
	local width=if k%2==0 then wingWidth(k)*2 else 12
	local cframe=T*CFrame.new(0,0,if k%2==0 then 99 else depth(k)-25)
	newPart(wall, MapSchema.HallDoorPanel, Vector3.new(width, CORRIDOR_H, 0.6), cframe * CFrame.new(0, CORRIDOR_H / 2, 0), COLORS.Plank, Enum.Material.WoodPlanks)
	for index, angle in { 0.3, -0.3, 0.12, -0.12 } do
		local plank = newPart(wall, "Plank", Vector3.new(width + 1, 0.9, 0.3), cframe * CFrame.new(0, 1.8 + index * 2.3, -0.45) * CFrame.Angles(0, 0, angle), COLORS.Plank, Enum.Material.Wood)
		plank.CanCollide = false
	end
	local sign = newPart(wall, MapSchema.HallDoorSign, Vector3.new(8, 3.2, 0.2), cframe * CFrame.new(0, 8.8, -0.75), COLORS.Dark)
	sign.CanCollide = false
	local gui = surfaceGui(sign, Enum.NormalId.Front, 40, 0)
	gui.Name = "SignGui"
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = COLORS.Gold
	label.Text = string.upper(side) .. " WING"
	label.Parent = gui
	wall.PrimaryPart = wall:FindFirstChild(MapSchema.HallDoorPanel) :: BasePart
	wall.Parent = folder
end

local function addWingDoorways(k: number)
	local reach=depth(k)
	addDoorway(k,-5,reach,5,reach,DOOR_H)
	addDoorway(k,-6,reach-25,6,reach-25,ARCH_H)
	addDoorway(k,-5,61,5,61,DOOR_H)
	local x,z=quadrant(k)
	addDoorway(0,x*61,z*12,x*61,z*26,OPENING_H)
	addDoorway(0,x*71,z*11,x*81,z*11,OPENING_H)
end

---------------------------------------------------------------- залы за деньги

-- Заколоченная дверь: доски + щит, который не пускает, и табличка с ценой (текст пишет HallService).
-- Проём в двух стенах (коридор и зал), поэтому табличка на 1.15 стада впереди середины проёма.
local function buildHallDoor(folder: Folder, hall: string, center: Vector3, facing: Vector3)
	local door = Instance.new("Model")
	door.Name = "HallDoor_" .. hall
	door:SetAttribute("Hall", hall)
	local cframe = CFrame.lookAt(center, center + facing)
	local panel = newPart(door, MapSchema.HallDoorPanel, Vector3.new(14, OPENING_H, 0.6), cframe * CFrame.new(0, OPENING_H / 2, 0), COLORS.Plank, Enum.Material.WoodPlanks)
	panel.Transparency = 0.2
	for index, angle in { 0.35, -0.35, 0 } do
		local plank = newPart(door, "Plank", Vector3.new(14.4, 0.8, 0.3), cframe * CFrame.new(0, 2 + index * 2.2, -0.45) * CFrame.Angles(0, 0, angle), COLORS.Plank, Enum.Material.Wood)
		plank.CanCollide = false
	end
	local sign = newPart(door, MapSchema.HallDoorSign, Vector3.new(6, 2.4, 0.2), cframe * CFrame.new(0, OPENING_H + 2, -1.15), COLORS.Dark)
	sign.CanCollide = false
	local gui = Instance.new("SurfaceGui")
	gui.Name = "SignGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = COLORS.Gold
	label.Text = hall
	label.Parent = gui
	gui.Parent = sign
	door.PrimaryPart = panel
	door.Parent = folder
end

-- Вид залов: стены, пол, потолок. Украшения — MapDecor.
local HALL_LOOK: { [string]: { floor: Color3, material: Enum.Material, ceiling: Color3?, skylight: Rect? } } = {
	Sculptures = { floor = COLORS.WhiteMarble, material = Enum.Material.Marble, skylight = rect(-70, -34, 62, 92) },
	Dinosaurs = { floor = hex("C8B289"), material = Enum.Material.Sandstone, ceiling = hex("4F4030") },
	Jewelry = { floor = hex("341C24"), material = Enum.Material.Marble, ceiling = hex("26111B") },
	Space = { floor = hex("131D38"), material = Enum.Material.SmoothPlastic, ceiling = hex("070B1A") },
}

local function buildHall(k: number, hallDoors: Folder, kit: MapDecor.Kit)
	local hall = WING_HALLS[k]
	local look = HALL_LOOK[hall]
	local sx,sz=quadrant(k)
	local T=hallFrame(k)
	local function bounds(r: Rect): Rect
		local a,b=T*Vector3.new(r.minX,0,r.minZ),T*Vector3.new(r.maxX,0,r.maxZ)
		return rect(math.round(math.min(a.X,b.X)),math.round(math.max(a.X,b.X)),math.round(math.min(a.Z,b.Z)),math.round(math.max(a.Z,b.Z)))
	end
	local _, slabs = buildRoom({
		name = hall,
		rect = bounds(HALL_RECT),
		height = HALL_H,
		style = STYLES[hall],
		floorColor = look.floor,
		floorMaterial = look.material,
		hall = hall,
		skylight = if look.skylight then bounds(look.skylight) else nil,
		ceilingColor = look.ceiling,
		lampSpacing = 28,
		area = (Config.Halls :: any)[hall].Title,
	}, hall)
	buildHallDoor(hallDoors,hall,Vector3.new(sx*61,0,sz*19),Vector3.new(-sx,0,0))
	local panel=solidPart("GalleryLink",Vector3.new(10,OPENING_H,.6),CFrame.new(sx*76,OPENING_H/2,sz*11),COLORS.Navy,Enum.Material.Wood)
	panel:SetAttribute("FirstHall",if sx<0 then "Dinosaurs" else "Jewelry")
	panel:SetAttribute("SecondHall",if sx<0 then "Sculptures" else "Space")
	wallSign(Vector3.new(sx*59.9,13.8,sz*19),Vector3.new(-sx,0,0),13,1.5,string.upper((Config.Halls :: any)[hall].Title),COLORS.Gold)
	local accent=({Sculptures=hex("BA7049"),Dinosaurs=hex("B88B4A"),Jewelry=hex("6B1B30"),Space=hex("23508A")})[hall]
	-- A low freestanding exhibition wall divides the entry from the collection.
	local partition=CFrame.new(sx*102,0,sz*33)
	solidPart("GalleryPartition",Vector3.new(16,6,.8),partition*CFrame.new(0,3,0),accent,Enum.Material.Marble):SetAttribute("MapObstacle",true)
	decorPart("GildedCap",Vector3.new(16.4,.25,1),partition*CFrame.new(0,6.1,0),COLORS.Gold,Enum.Material.Metal)
	for _,face in {-1,1} do
		local point=Vector3.new(sx*102,3.4,sz*33+.4*face)
		wallSign(point,Vector3.new(0,0,face),12,1.75,string.upper((Config.Halls :: any)[hall].Title),COLORS.Gold)
	end
	for _,offset in {-1,1} do
		local x=sx*61
		local z=sz*19+offset*7.45
		decorPart("GalleryJamb",Vector3.new(2.6,10,.85),CFrame.new(x,5,z),accent,Enum.Material.Marble).CanQuery=false
		decorPart("GalleryCapital",Vector3.new(2.8,.5,1),CFrame.new(x,9.65,z),COLORS.Gold,Enum.Material.Metal).CanQuery=false
	end
	decorPart("GalleryThreshold",Vector3.new(11,.05,13.8),CFrame.new(sx*65,.045,sz*19),accent,Enum.Material.Fabric).CanQuery=false
	MapDecor.hall(kit, hall, T, HALL_RECT, slabs)
end

---------------------------------------------------------------- постаменты

-- Постамент под каждый зал (R1): модель одна — prop_pedestal_01, детализация под тему зала.
-- Верх у всех ровно 3.3 (ExhibitConfig.PedestalHeight); перед −Z совместим с PLAQUE_SPOT.
local function buildPedestalStubs(): { [string]: { ModelLibrary.StubPart } }
	local brassDark = hex("C9922A")
	local goldBright = hex("FFE066")
	local royalVelvet = hex("5E1629")
	local spaceDark = hex("2B2F3A")
	local spaceMetal = hex("3A4250")
	local bone = hex("F5EBD4")
	local boneDark = hex("D9C59A")

	local main: { ModelLibrary.StubPart } = {
		stubBox("Base", Vector3.new(2.8, 0.28, 2.8), CFrame.new(0, 0.14, 0), COLORS.Gold, Enum.Material.Metal),
		stubBox("BaseStep", Vector3.new(2.58, 0.14, 2.58), CFrame.new(0, 0.35, 0), brassDark, Enum.Material.Metal),
		stubBox("Shaft", Vector3.new(2.4, 2.48, 2.4), CFrame.new(0, 1.66, 0), COLORS.Marble, Enum.Material.Marble),
		stubBox("CapMolding", Vector3.new(2.64, 0.16, 2.64), CFrame.new(0, 2.98, 0), brassDark, Enum.Material.Metal),
		stubBox("Cap", Vector3.new(2.84, 0.18, 2.84), CFrame.new(0, 3.15, 0), COLORS.Gold, Enum.Material.Metal),
		stubBox("TopPad", Vector3.new(2.3, 0.06, 2.3), CFrame.new(0, 3.27, 0), COLORS.Velvet, Enum.Material.Fabric),
		stubBox("PanelSideL", Vector3.new(0.05, 1.8, 1.6), CFrame.new(-1.21, 1.66, 0), COLORS.Navy, Enum.Material.Marble, false),
		stubBox("PanelSideR", Vector3.new(0.05, 1.8, 1.6), CFrame.new(1.21, 1.66, 0), COLORS.Navy, Enum.Material.Marble, false),
		stubBox("PanelBack", Vector3.new(1.6, 1.8, 0.05), CFrame.new(0, 1.66, 1.21), COLORS.Navy, Enum.Material.Marble, false),
	}
	for _, x in { -1.16, 1.16 } do
		for _, z in { -1.16, 1.16 } do
			table.insert(main, stubCyl("CornerPillar", 2.48, 0.22, Vector3.new(x, 1.66, z), COLORS.Gold, Enum.Material.Metal, false))
			table.insert(main, stubBall("CornerFinial", 0.22, Vector3.new(x * 1.12, 3.3, z * 1.12), goldBright, Enum.Material.Metal))
		end
	end
	for _, dir in {
		CFrame.new(0, 0.35, -1.35),
		CFrame.new(0, 0.35, 1.35) * CFrame.Angles(0, math.pi, 0),
	} do
		table.insert(main, stubWedge("BaseBevel", Vector3.new(2.58, 0.14, 0.14), dir, COLORS.Gold, Enum.Material.Metal, false))
	end

	local sculptures: { ModelLibrary.StubPart } = {
		stubBox("Base", Vector3.new(2.9, 0.42, 2.9), CFrame.new(0, 0.21, 0), COLORS.Stone, Enum.Material.Marble),
		stubCyl("BaseTorus", 0.16, 2.7, Vector3.new(0, 0.5, 0), COLORS.WhiteMarble, Enum.Material.Marble),
		stubBox("Shaft", Vector3.new(2.2, 2.26, 2.2), CFrame.new(0, 1.71, 0), COLORS.WhiteMarble, Enum.Material.Marble),
		stubBox("Necking", Vector3.new(2.5, 0.16, 2.5), CFrame.new(0, 2.92, 0), COLORS.Stone, Enum.Material.Marble),
		stubBox("Abacus", Vector3.new(2.9, 0.3, 2.9), CFrame.new(0, 3.15, 0), COLORS.WhiteMarble, Enum.Material.Marble),
		stubBox("TopTrim", Vector3.new(2.56, 0.06, 2.56), CFrame.new(0, 3.27, 0), COLORS.Stone, Enum.Material.Marble, false),
	}
	for _, x in { -1.04, 1.04 } do
		for _, z in { -1.04, 1.04 } do
			table.insert(sculptures, stubCyl("FlutedCol", 2.26, 0.36, Vector3.new(x, 1.71, z), COLORS.WhiteMarble, Enum.Material.Marble, false))
			table.insert(sculptures, stubCyl("ColRingB", 0.1, 0.44, Vector3.new(x, 0.63, z), COLORS.Stone, Enum.Material.Marble, false))
			table.insert(sculptures, stubCyl("ColRingT", 0.1, 0.44, Vector3.new(x, 2.79, z), COLORS.Stone, Enum.Material.Marble, false))
		end
	end
	for _, x in { -1.24, 1.24 } do
		table.insert(sculptures, stubWedge("Volute", Vector3.new(0.28, 0.22, 0.26), CFrame.new(x, 2.92, -1.24), COLORS.Stone, Enum.Material.Marble, false))
	end

	local dinosaurs: { ModelLibrary.StubPart } = {
		stubBox("RockBase", Vector3.new(3, 0.44, 2.8), CFrame.new(0, 0.22, 0), hex("7C6F56"), Enum.Material.Slate),
		stubBox("Body", Vector3.new(2.8, 2.46, 2.6), CFrame.new(0, 1.67, 0), hex("C9A46A"), Enum.Material.Sandstone),
		stubBox("SlateTop", Vector3.new(3.1, 0.4, 2.9), CFrame.new(0, 3.1, 0), hex("8A7A5A"), Enum.Material.Slate),
		stubBox("PlaqueBoard", Vector3.new(1.46, 0.56, 0.08), CFrame.new(0, 2.1, -1.33), COLORS.DarkWood, Enum.Material.Wood),
		stubBox("BoulderR", Vector3.new(1.1, 0.7, 0.9), CFrame.new(1.3, 0.35, -1.3) * CFrame.Angles(0, 0.5, 0), hex("8E8A80"), Enum.Material.Slate, false),
		stubBox("BoulderL", Vector3.new(0.7, 0.5, 0.6), CFrame.new(-1.4, 0.25, -1.2) * CFrame.Angles(0, -0.4, 0), hex("A39E92"), Enum.Material.Slate, false),
		stubWedge("RockRidge", Vector3.new(0.7, 0.55, 0.65), CFrame.new(1.25, 0.72, 1.15) * CFrame.Angles(0, math.rad(-140), 0), hex("9C8D70"), Enum.Material.Sandstone, false),
		stubWedge("RockRidgeL", Vector3.new(0.65, 0.5, 0.6), CFrame.new(-1.35, 0.7, 1.1) * CFrame.Angles(0, math.rad(130), 0), hex("B0925D"), Enum.Material.Sandstone, false),
	}
	for _, x in { -0.66, 0.66 } do
		for _, y in { 1.88, 2.32 } do
			table.insert(dinosaurs, stubBall("Rivet", 0.09, Vector3.new(x, y, -1.37), COLORS.Gold, Enum.Material.Metal))
		end
	end
	for _, side in { -1, 1 } do
		for i = -1, 1 do
			table.insert(dinosaurs, stubBox("FossilRib", Vector3.new(0.08, 0.14, 0.75), CFrame.new(side * 1.42, 1.5 + i * 0.35, 0) * CFrame.Angles(math.rad(16 * i), 0, 0), if i == 0 then bone else boneDark, Enum.Material.SmoothPlastic, false))
		end
	end

	local jewelry: { ModelLibrary.StubPart } = {
		stubBox("Base", Vector3.new(2.8, 0.24, 2.8), CFrame.new(0, 0.12, 0), COLORS.Gold, Enum.Material.Metal),
		stubBox("BaseStep", Vector3.new(2.56, 0.14, 2.56), CFrame.new(0, 0.31, 0), brassDark, Enum.Material.Metal),
		stubBox("Shaft", Vector3.new(2.3, 2.6, 2.3), CFrame.new(0, 1.68, 0), COLORS.DarkWood, Enum.Material.Wood),
		stubBox("Crown", Vector3.new(2.8, 0.24, 2.8), CFrame.new(0, 3.1, 0), COLORS.Gold, Enum.Material.Metal),
		stubBox("VelvetPad", Vector3.new(2.1, 0.08, 2.1), CFrame.new(0, 3.26, 0), royalVelvet, Enum.Material.Fabric),
		stubBox("PanelL", Vector3.new(0.05, 1.8, 1.5), CFrame.new(-1.16, 1.68, 0), royalVelvet, Enum.Material.Fabric, false),
		stubBox("PanelR", Vector3.new(0.05, 1.8, 1.5), CFrame.new(1.16, 1.68, 0), royalVelvet, Enum.Material.Fabric, false),
		stubBox("PanelB", Vector3.new(1.5, 1.8, 0.05), CFrame.new(0, 1.68, 1.16), royalVelvet, Enum.Material.Fabric, false),
	}
	for _, x in { -1.14, 1.14 } do
		for _, z in { -1.14, 1.14 } do
			table.insert(jewelry, stubCyl("GoldBead", 2.6, 0.18, Vector3.new(x, 1.68, z), COLORS.Gold, Enum.Material.Metal, false))
			table.insert(jewelry, stubBall("PawFoot", 0.28, Vector3.new(x * 1.18, 0.14, z * 1.18), goldBright, Enum.Material.Metal))
			table.insert(jewelry, stubBall("Tassel", 0.16, Vector3.new(x * 0.9, 3.28, z * 0.9), goldBright, Enum.Material.Metal))
		end
	end
	table.insert(jewelry, stubBox("GemDiamond", Vector3.new(0.06, 0.24, 0.24), CFrame.new(-1.19, 1.68, 0) * CFrame.Angles(math.rad(45), 0, 0), COLORS.Gold, Enum.Material.Metal, false))
	table.insert(jewelry, stubBox("GemDiamond", Vector3.new(0.06, 0.24, 0.24), CFrame.new(1.19, 1.68, 0) * CFrame.Angles(math.rad(45), 0, 0), COLORS.Gold, Enum.Material.Metal, false))

	local space: { ModelLibrary.StubPart } = {
		stubBox("Base", Vector3.new(2.8, 0.28, 2.8), CFrame.new(0, 0.14, 0), spaceDark, Enum.Material.Metal),
		stubBox("Core", Vector3.new(2, 2.6, 2), CFrame.new(0, 1.58, 0), COLORS.Navy),
		stubBox("GlowRingB", Vector3.new(2.28, 0.12, 2.28), CFrame.new(0, 0.44, 0), COLORS.Turquoise, Enum.Material.Neon),
		stubBox("GlowRingT", Vector3.new(2.28, 0.12, 2.28), CFrame.new(0, 2.78, 0), COLORS.Turquoise, Enum.Material.Neon),
		stubBox("Collar", Vector3.new(2.58, 0.18, 2.58), CFrame.new(0, 2.97, 0), COLORS.Metal, Enum.Material.Metal),
		stubBox("Cap", Vector3.new(2.8, 0.22, 2.8), CFrame.new(0, 3.17, 0), spaceMetal, Enum.Material.Metal),
		stubBox("PadRim", Vector3.new(2.3, 0.04, 2.3), CFrame.new(0, 3.27, 0), COLORS.Turquoise, Enum.Material.Neon, false),
		stubBox("TopPad", Vector3.new(2.14, 0.04, 2.14), CFrame.new(0, 3.28, 0), spaceDark, Enum.Material.Glass),
	}
	for _, x in { -1.02, 1.02 } do
		table.insert(space, stubBox("Conduit", Vector3.new(0.08, 2.1, 0.18), CFrame.new(x, 1.61, 0), COLORS.Metal, Enum.Material.Metal, false))
		table.insert(space, stubBox("ConduitGlow", Vector3.new(0.1, 1.7, 0.06), CFrame.new(x, 1.61, 0), COLORS.Turquoise, Enum.Material.Neon, false))
	end
	for _, fin in {
		CFrame.new(0, 0.46, -1.25),
		CFrame.new(0, 0.46, 1.25) * CFrame.Angles(0, math.pi, 0),
		CFrame.new(-1.25, 0.46, 0) * CFrame.Angles(0, math.pi / 2, 0),
		CFrame.new(1.25, 0.46, 0) * CFrame.Angles(0, -math.pi / 2, 0),
	} do
		table.insert(space, stubWedge("Stabilizer", Vector3.new(0.24, 0.36, 0.36), fin, spaceMetal, Enum.Material.Metal, false))
	end

	return {
		Main = main,
		Sculptures = sculptures,
		Dinosaurs = dinosaurs,
		Jewelry = jewelry,
		Space = space,
	}
end
local PEDESTAL_STUBS: { [string]: { ModelLibrary.StubPart } } = buildPedestalStubs()

-- Где стоят постаменты залов (в координатах зала Скульптур): x, z и куда смотрит экспонат.
-- Абсолютные смещения от центра, отражаются по осям для каждого зала.
-- Порядок = порядок экспонатов в Config.Exhibits.Slots (в зале — по возрастанию цены).
local HALL_PEDESTALS={{79,55},{123,54},{72,84},{123,90}}

-- Табличка с названием экспоната на передней стороне постамента (этап 5, блок F2): латунная рамка и тёмная доска.
-- Видна и днём, и ночью; цена днём — по-прежнему над постаментом. y и depth — у каждого вида постамента свои.
local PLAQUE_SPOT: { [string]: { y: number, depth: number } } = {
	Main = { y = 2, depth = 1.2 },
	Sculptures = { y = 1.75, depth = 1.1 },
	Dinosaurs = { y = 2.1, depth = 1.36 }, -- поверх деревянной дощечки глыбы
	Jewelry = { y = 1.9, depth = 1.15 },
	Space = { y = 1.65, depth = 1 },
}

local function pedestalPlaque(pedestal: PVInstance, base: CFrame, stub: string, title: string)
	local spot = PLAQUE_SPOT[stub]
	if not spot then
		return
	end
	local function plate(name: string, size: Vector3, z: number, color: Color3, material: Enum.Material): Part
		local part = newPart(pedestal, name, size, base * CFrame.new(0, spot.y, -(spot.depth + z)), color, material)
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CastShadow = false
		return part
	end
	plate("PlaqueFrame", Vector3.new(1.5, 0.5, 0.04), 0.02, COLORS.Gold, Enum.Material.Metal)
	local board = plate("Plaque", Vector3.new(1.36, 0.38, 0.03), 0.05, COLORS.Navy, Enum.Material.SmoothPlastic)
	textOn(board, Enum.NormalId.Front, string.upper(title), COLORS.Gold, 0.4)
end

-- Постаменты: 2 в центре рядом с Моной Лизой и по 4 в каждом зале. Атрибуты Hall и Slot — для покупки экспонатов.
local function buildPedestals(folder: Folder)
	local spots: { { hall: string, cframe: CFrame, stub: string } } = {}
	-- Два постамента центра — первая пара в рядах вдоль южной дорожки, лицом к ней (этап 8, блок N)
	for _, x in { -11, 11 } do
		local position = Vector3.new(x, 0, 22)
		table.insert(spots, { hall = GameState.Hall.Main, cframe = CFrame.lookAt(position, Vector3.new(0, 0, 22)), stub = "Main" })
	end
	for k = 0, 3 do
		local hall = WING_HALLS[k]
		local sx,sz=quadrant(k)
		for _,spot in HALL_PEDESTALS do
			local position=Vector3.new(sx*spot[1],0,sz*spot[2])
			local cframe=CFrame.lookAt(position,Vector3.new(sx*100.5,0,position.Z))
			table.insert(spots, { hall = hall, cframe = cframe, stub = hall })
		end
	end
	local ownPedestal = not ModelLibrary.has(MapSchema.Models.Pedestal)
	for index, spot in spots do
		local pedestal = ModelLibrary.place(MapSchema.Models.Pedestal, spot.cframe, PEDESTAL_STUBS[spot.stub], folder)
		pedestal.Name = "Pedestal" .. index
		local kind = Config.Exhibits.Slots[index]
		local info = kind and (Config.Exhibits.Kinds :: any)[kind]
		if ownPedestal and info then
			pedestalPlaque(pedestal, spot.cframe, spot.stub, info.Title)
		end
		pedestal:SetAttribute("Hall", spot.hall)
		pedestal:SetAttribute("Slot", index)
	end
end

---------------------------------------------------------------- служебный угол

local function buildStaffArea(doorsFolder: Folder)
	local main = GameState.Wings.South -- служебный угол открывается вместе с южным крылом
	buildRoom({ name = "StaffCorridor", rect = STAFF_CORRIDOR, height = STAFF_H, style = STYLES.Staff, floorColor = hex("5A6070"), floorMaterial = Enum.Material.Concrete, hall = main, wander = false, lampSpacing = 18, area = "STAFF CORRIDOR" }, "Staff")
	buildRoom({ name = "Armory", rect = ARMORY, height = STAFF_H, style = STYLES.Armory, floorColor = hex("4A505C"), floorMaterial = Enum.Material.DiamondPlate, hall = main, wander = false, lampSpacing = 14, area = "ARMORY" }, "Staff")
	-- Жёлто-чёрная полоса по полу у входа и табличка на стороне коридора
	decorPart("HazardStripe", Vector3.new(2, 0.05, 6), CFrame.new(17.2, 0.03, 104), hex("F2C230"))
	wallSign(Vector3.new(14, 10.6, 104), Vector3.new(-1, 0, 0), 5, 1.4, "STAFF ONLY", hex("FFFFFF"), COLORS.Red)

	-- Дверь STAFF ONLY: одна створка, уезжает в стену
	local door = Instance.new("Model")
	door.Name = "StaffDoor"
	door:SetAttribute(GameState.DoorAttr.Open, false)
	local center = Vector3.new(STAFF_DOOR.x, 0, (STAFF_DOOR.z1 + STAFF_DOOR.z2) / 2)
	local base = CFrame.lookAt(center, center + Vector3.new(-1, 0, 0))
	local leaf = ModelLibrary.place(MapSchema.Models.StaffDoor, base, STAFF_DOOR_STUB, door)
	leaf.Name = "Leaf"
	leaf:SetAttribute(GameState.DoorAttr.SlideX, -5.5)
	ModelLibrary.forEachPart(leaf, function(part)
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
	end)
	door.WorldPivot = base
	door.Parent = doorsFolder

	-- Щиток POWER у северной стены коридора (для вора, который выключает свет, блок 3)
	local fuse = placeModel(MapSchema.Models.FuseBox, CFrame.lookAt(Vector3.new(25, 0, 62), Vector3.new(25, 0, 63)), FUSEBOX_STUB)
	fuse.Name = MapSchema.FuseBox
	fuse:SetAttribute("Hall", main) -- Светорез приходит, только когда южное крыло открыто (BlackoutService)
	wallSign(Vector3.new(25, 8.4, 62), Vector3.new(0, 0, 1), 3.6, 1, "⚡ POWER", hex("1E2A44"), hex("F2C230"))
	wallSign(Vector3.new(32, 8, 104), Vector3.new(-1, 0, 0), 4, 1, "ARMORY", hex("FFFFFF"), COLORS.Red)
	for _, z in { 65, 108 } do
		local pipe = decorPart("Pipe", Vector3.new(16, 0.6, 0.6), CFrame.new(24, 10.8, z), hex("6E7686"), Enum.Material.Metal)
		pipe.Shape = Enum.PartType.Cylinder
	end

	-- Оружейная: стойка у восточной стены (товары ставит ArmoryService, блок 4), шкафчики, мишень
	local rack = placeModel(MapSchema.Models.WeaponRack, CFrame.lookAt(Vector3.new(ARMORY.maxX, 0, 85), Vector3.new(ARMORY.maxX - 1, 0, 85)), WEAPON_RACK_STUB)
	rack.Name = MapSchema.ArmoryRack
	wallSign(Vector3.new(ARMORY.maxX, 9.2, 85), Vector3.new(-1, 0, 0), 6, 1.4, "ARMORY", hex("FFFFFF"), COLORS.Red)
	-- Прилавок с оружием, стол с патронами и манекен в бронежилете ставит ArmoryService (блок 4) от этой стойки
	local locker = {
		{ size = Vector3.new(3, 7, 2), offset = CFrame.new(0, 3.5, 0), color = COLORS.Steel, material = Enum.Material.Metal },
		{ size = Vector3.new(0.1, 6.6, 0.1), offset = CFrame.new(0, 3.5, -1.02), color = hex("2B2F3A") },
	}
	for _, x in { 38, 42, 46, 50 } do
		placeModel(MapSchema.Models.Locker, CFrame.lookAt(Vector3.new(x, 0, ARMORY.maxZ - 1.1), Vector3.new(x, 0, ARMORY.maxZ - 2)), locker)
	end
	local target = decorPart("TargetBoard", Vector3.new(4, 4, 0.1), CFrame.lookAt(Vector3.new(47, 6, ARMORY.minZ + 0.6), Vector3.new(47, 6, ARMORY.minZ + 2)), hex("F2EEE6"))
	local gui = surfaceGui(target, Enum.NormalId.Front, 30, 1)
	for index, ring in { { 1, "C8343A" }, { 0.7, "F2EEE6" }, { 0.45, "C8343A" }, { 0.2, "1E2A44" } } do
		local frame = guiFrame(gui, UDim2.fromScale((1 - ring[1]) / 2, (1 - ring[1]) / 2), UDim2.fromScale(ring[1], ring[1]), hex(ring[2]), index)
		corner(frame, UDim.new(0.5, 0))
	end
	-- Janitor cart tucked cleanly against Staff Corridor wall
	decorPart("JanitorCartBase", Vector3.new(2.0, 0.35, 3.2), CFrame.new(20.6, 0.4, 96), hex("3A4558"), Enum.Material.Plastic).CanQuery = false
	decorPart("JanitorBucket", Vector3.new(1.2, 1.3, 1.2), CFrame.new(20.6, 1.2, 95.3), hex("F2C230"), Enum.Material.Plastic).CanQuery = false
	decorPart("JanitorMopStick", Vector3.new(0.12, 3.8, 0.12), CFrame.new(20.5, 2.2, 96.9) * CFrame.Angles(math.rad(-10), 0, 0), COLORS.Wood, Enum.Material.Wood).CanQuery = false
	decorPart("JanitorTowel", Vector3.new(0.7, 0.18, 0.9), CFrame.new(20.6, 0.65, 96.8), hex("E6EEF8"), Enum.Material.Fabric).CanQuery = false
end

---------------------------------------------------------------- снаружи: стены, фасады, площадь

-- Окно-обманка на фасаде (внутри музея окон нет).
local function fakeWindow(T: CFrame, x: number, z: number)
	local frame = T * CFrame.new(x, 11, z)
	decorPart("WindowFrame", Vector3.new(3.4, 6.4, 0.3), frame, COLORS.WhiteMarble, Enum.Material.Marble)
	decorPart("WindowGlass", Vector3.new(2.8, 5.8, 0.32), frame, COLORS.Window, Enum.Material.Glass)
	decorPart("WindowBar", Vector3.new(0.2, 5.8, 0.36), frame, COLORS.WhiteMarble, Enum.Material.Marble)
	decorPart("WindowBar", Vector3.new(2.8, 0.2, 0.36), frame * CFrame.new(0, 0.6, 0), COLORS.WhiteMarble, Enum.Material.Marble)
	decorPart("WindowSill", Vector3.new(3.8, 0.4, 0.8), frame * CFrame.new(0, -3.3, 0.3), COLORS.WhiteMarble, Enum.Material.Marble)
end

local function buildShellAndFacades()
	for k=0,3 do
		local T=turn(k)
		local reach,span=depth(k),depth(k+1)
		local axis=if k%2==0 then "X" else "Z"
		local fixed=(if k==0 or k==3 then 1 else -1)*(reach+.5)
		newWall(axis,fixed,-span-1,span+1,SHELL_H,{openings=openingsFor(axis,fixed,-span-1,span+1)})
		local side = SIDE_NAMES[k]
		-- Цоколь, карниз и пилястры по фасаду
		for _, s in { -1, 1 } do -- у двери цоколь прерывается
			local from, to = DOOR_HALF + 1.6, span + 1.5
			decorPart("Plinth", Vector3.new(to - from, 1.6, 0.8), T * CFrame.new(s * (from + to) / 2, 0.8, reach + 1.3), COLORS.ExteriorDark, Enum.Material.Concrete)
		end
		decorPart("Cornice", Vector3.new(2 * span + 4, 1.2, 1.6), T * CFrame.new(0, SHELL_H + 0.1, reach + 1.2), COLORS.ExteriorDark, Enum.Material.Concrete)
		decorPart("CorniceTop", Vector3.new(2 * span + 4.4, 0.4, 2), T * CFrame.new(0, SHELL_H + 0.9, reach + 1.2), COLORS.WhiteMarble, Enum.Material.Marble)
		for _, x in { -102, -91, -65, -39, 39, 65, 91, 102 } do
			decorPart("Pilaster", Vector3.new(1.8, SHELL_H - 1.6, 0.6), T * CFrame.new(x, SHELL_H / 2 + 0.8, reach + 1.2), COLORS.Exterior, Enum.Material.Concrete)
		end
		for _, x in { -104, -78, -52, -26, 26, 52, 78, 104 } do
			fakeWindow(T, x, reach + 1.15)
		end
		-- Порог в проёме двери и ступени перед ней
		solidPart("Threshold", Vector3.new(DOOR_HALF * 2, 1, 2), T * CFrame.new(0, -0.5, reach + 1), COLORS.Stone, Enum.Material.Slate)
		solidPart("Step", Vector3.new(18, 0.4, 5), T * CFrame.new(0, 0.2 - 0.25, reach + 4.5), COLORS.Stone, Enum.Material.Slate)
		-- Обрамление двери и фонари по бокам
		for _, s in { -1, 1 } do
			decorPart("DoorPilaster", Vector3.new(1.4, DOOR_H + 1, 0.8), T * CFrame.new(s * (DOOR_HALF + 0.9), (DOOR_H + 1) / 2, reach + 1.4), COLORS.WhiteMarble, Enum.Material.Marble)
			local lampPos = T * Vector3.new(s * 8.5, 8.5, reach + 1.6)
			decorPart("LanternArm", Vector3.new(0.3, 0.3, 1.2), T * CFrame.new(s * 8.5, 8.2, reach + 1.3), COLORS.Dark, Enum.Material.Metal)
			newLamp(propsFolder, lampPos, Vector3.new(0.9, 1.3, 0.9), { Range = 14, Brightness = 1, Color = Config.Lighting.LobbyLamp.Color })
		end
		decorPart("DoorLintel", Vector3.new(DOOR_HALF * 2 + 3.2, 1, 1), T * CFrame.new(0, DOOR_H + 0.5, reach + 1.4), COLORS.WhiteMarble, Enum.Material.Marble)
		if k ~= 0 then
			-- Простой фасад: навес над дверью и табличка
			decorPart("Canopy", Vector3.new(16, 0.8, 5), T * CFrame.new(0, DOOR_H + 2, reach + 3.4), COLORS.WhiteMarble, Enum.Material.Marble)
			decorPart("CanopyTrim", Vector3.new(16.4, 0.3, 5.4), T * CFrame.new(0, DOOR_H + 1.5, reach + 3.4), COLORS.Gold, Enum.Material.Metal)
			for _, s in { -1, 1 } do
				decorPart("CanopyBracket", Vector3.new(0.4, 2.2, 3.6), T * CFrame.new(s * 7, DOOR_H + 0.6, reach + 2.8), COLORS.Dark, Enum.Material.Metal)
			end
			local board = decorPart("EntranceSign", Vector3.new(12, 1.8, 0.2), T * CFrame.lookAt(Vector3.new(0, DOOR_H + 4.2, reach + 1.2), Vector3.new(0, DOOR_H + 4.2, reach + 3)), COLORS.Navy)
			textOn(board, Enum.NormalId.Front, side:upper() .. " ENTRANCE", COLORS.Gold, 0)
		end
	end

	-- Юг: портик с 4 колоннами, фронтон и вывеска NIGHT MUSEUM
	for _, x in { -13, -7, 7, 13 } do
		column(x, SOUTH + 7.5, 12, COLORS.WhiteMarble, Enum.Material.Marble)
	end
	local beam = solidPart("Portico", Vector3.new(32, 1.5, 7.5), CFrame.new(0, 12.75, SOUTH + 5.25), hex("EDE6D6"), Enum.Material.Marble)
	textOn(beam, Enum.NormalId.Back, "NIGHT MUSEUM", COLORS.Gold, 0)
	local left = Instance.new("WedgePart")
	left.Name = "Pediment"
	left.Anchored = true
	left.Size = Vector3.new(7.5, 4, 16)
	left.CFrame = CFrame.new(-8, 15.5, SOUTH + 5.25) * CFrame.Angles(0, math.rad(90), 0)
	left.Color = hex("EDE6D6")
	left.Material = Enum.Material.Marble
	left.Parent = geometryFolder
	local right = left:Clone()
	right.CFrame = CFrame.new(8, 15.5, SOUTH + 5.25) * CFrame.Angles(0, math.rad(-90), 0)
	right.Parent = geometryFolder
	-- Площадь перед портиком и дорожка к домику охраны, фонари
	solidPart("Plaza", Vector3.new(64, 0.2, 30), CFrame.new(0, 0.05, SOUTH + 16), COLORS.Stone, Enum.Material.Slate)
	for _, spot in { { -26, SOUTH + 16 }, { 26, SOUTH + 16 }, { -6, SOUTH + 40 }, { 6, SOUTH + 55 } } do
		solidPart("LampPost", Vector3.new(0.5, 8, 0.5), CFrame.new(spot[1], 4, spot[2]), COLORS.Dark, Enum.Material.Metal)
		newLamp(geometryFolder, Vector3.new(spot[1], 8.4, spot[2]), Vector3.new(1, 1, 1), Config.Lighting.LobbyLamp)
	end
end

---------------------------------------------------------------- точки входа и камер

local function buildEntrances(entrances: Folder)
	-- Точки снаружи у каждой двери: тут появляются воры и туристы, сюда убегают воры. Туристы уходят за дверь
	-- (атрибуты DoorPoint / DoorOutward) и тают, как только её прошли.
	-- Какие из них сейчас входы — решает WingService.entrances() (у двери центра или в конце крыла).
	-- В каждой наружной двери — невидимая стена только для охраны (этап 10, решение 122): охрана не выходит на улицу.
	-- Группа GuardWall (ModelLibrary) не сталкивается с ворами, туристами и лучами; пути ворам она не портит (PassThrough).
	local walls = newFolder(entrances.Parent :: Instance, MapSchema.GuardWalls)
	for k = 0, 3 do
		local T = turn(k)
		local wall = Instance.new("Part")
		wall.Name = SIDE_NAMES[k] .. "GuardWall"
		wall.Size = Vector3.new(DOOR_HALF * 2 + 1, DOOR_H + 1, WALL_T)
		wall.CFrame = T * CFrame.new(0, (DOOR_H + 1) / 2, depth(k) + WALL_T / 2)
		wall.Anchored = true
		wall.Transparency = 1
		wall.CanTouch = false
		wall.CastShadow = false
		wall.CollisionGroup = ModelLibrary.Groups.GuardWall
		local modifier = Instance.new("PathfindingModifier")
		modifier.PassThrough = true
		modifier.Parent = wall
		wall.Parent = walls
	end
	for k = 0, 3 do
		local T = turn(k)
		local position = T * Vector3.new(0, 3, depth(k) + 11)
		local inside = T * Vector3.new(0, 3, depth(k) - 5)
		local side = SIDE_NAMES[k]
		local wing = GameState.Wings[side]
		local marker = newMarker(entrances, side, CFrame.lookAt(position, inside))
		marker:SetAttribute("Hall", wing) -- наружная дверь — вход, когда крыло куплено
		marker:SetAttribute("Side", side)
		-- Где дверь и куда «наружу» (этап 5, блок E): турист пропадает, как только прошёл дверь
		local outward = T:VectorToWorldSpace(Vector3.new(0, 0, 1))
		marker:SetAttribute(GameState.EntranceAttr.DoorPoint, T * Vector3.new(0, 0, depth(k)))
		marker:SetAttribute(GameState.EntranceAttr.DoorOutward, outward)
		-- Дверь центра (этап 5, блок B): вход, пока крыло этой стороны закрыто. Точка — в тамбуре за дверью.
		local inner = newMarker(entrances, side .. "Center", CFrame.lookAt(T * Vector3.new(0,3,95), T * Vector3.new(0, 3, CENTER.maxZ - 6)))
		inner:SetAttribute("Hall", GameState.Hall.Main)
		inner:SetAttribute(GameState.EntranceAttr.UntilWing, wing)
		inner:SetAttribute("Side", side)
		inner:SetAttribute(GameState.EntranceAttr.HoldInside, 6) -- воры ждут в тамбуре, а не в центре
		inner:SetAttribute(GameState.EntranceAttr.HoldSpread, 3)
		inner:SetAttribute(GameState.EntranceAttr.DoorPoint, T * Vector3.new(0, 0, CENTER.maxZ + 1))
		inner:SetAttribute(GameState.EntranceAttr.DoorOutward, outward)
	end
end

-- Места для камер (блок 2): 2 в центре, по 1 во входных холлах, по 1–2 в залах. Номер = порядок в списке.
-- wall — точка на поверхности стены на высоте камеры, normal — от стены в комнату, target — куда смотрит.
type CameraSpot = { hall: string, wall: Vector3, normal: Vector3, target: Vector3 }

local function cameraSpots(): { CameraSpot }
	local spots: { CameraSpot } = {
		{ hall = GameState.Hall.Main, wall = Vector3.new(-14, 17, CENTER.maxZ), normal = Vector3.new(0, 0, -1), target = Vector3.new(0, 5.5, 2) }, -- 1 Mona Lisa
		{ hall = GameState.Hall.Main, wall = Vector3.new(CENTER.maxX, 19, 30), normal = Vector3.new(-1, 0, 0), target = Vector3.new(-16, 2, -20) }, -- 2 Center Hall
	}
	local function rotated(k: number, hall: string, wall: Vector3, normal: Vector3, target: Vector3): CameraSpot
		local T = if hall==WING_HALLS[k] then hallFrame(k) else turn(k)
		return { hall = hall, wall = T * wall, normal = T:VectorToWorldSpace(normal), target = T * target }
	end
	for k = 0, 3 do -- 3..6: входные холлы (работают, когда крыло куплено)
		table.insert(spots, rotated(k, GameState.Wings[SIDE_NAMES[k]], Vector3.new(-8, 13, depth(k)-24), Vector3.new(0, 0, 1), Vector3.new(6, 2, depth(k)-3)))
	end
	for k = 0, 3 do -- 7..10: залы
		table.insert(spots, rotated(k, WING_HALLS[k], Vector3.new(HALL_RECT.minX, 16.5, HALL_RECT.maxZ - 6), Vector3.new(1, 0, 0), Vector3.new(-30, 2, HALL_RECT.minZ + 10)))
	end
	for _, k in { 2, 3 } do -- 11, 12: вторые камеры дорогих залов (Драгоценности, Космос)
		table.insert(spots, rotated(k, WING_HALLS[k], Vector3.new(HALL_RECT.maxX, 16.5, HALL_RECT.maxZ - 6), Vector3.new(-1, 0, 0), Vector3.new(-80, 2, HALL_RECT.minZ + 10)))
	end
	return spots
end

-- Место для камеры: пластина на стене и кронштейн (видны сразу) и табличка CAMERA SPOT под ними —
-- на ней кнопка покупки (CameraService). Купленная камера встаёт на конец кронштейна.
local function buildCameraSpot(spotsFolder: Folder, index: number, spot: CameraSpot)
	local model = Instance.new("Model")
	model.Name = "CameraSpot" .. index
	model:SetAttribute(GameState.CameraAttr.Index, index)
	local wallFrame = CFrame.lookAt(spot.wall, spot.wall + spot.normal)
	local function piece(name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?): Part
		local part = newPart(model, name, size, cframe, color, material)
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		return part
	end
	piece("MountPlate", Vector3.new(1.4, 1.4, 0.2), wallFrame * CFrame.new(0, 0, -0.1), hex("3A3F4B"), Enum.Material.Metal)
	piece("MountArm", Vector3.new(0.3, 0.3, 1.6), wallFrame * CFrame.new(0, 0, -0.95), hex("3A3F4B"), Enum.Material.Metal)
	for _, offset in { Vector3.new(0, 0.8, 0), Vector3.new(0, -0.8, 0) } do
		piece("MountRing", Vector3.new(1.8, 0.12, 0.08), wallFrame * CFrame.new(offset) * CFrame.new(0, 0, -0.05), COLORS.Turquoise, Enum.Material.Neon)
	end
	-- Табличка на высоте глаз под кронштейном
	local plaqueFrame = CFrame.lookAt(Vector3.new(spot.wall.X, 5, spot.wall.Z), Vector3.new(spot.wall.X, 5, spot.wall.Z) + spot.normal)
	piece("PlaqueFrame", Vector3.new(2.9, 1.6, 0.08), plaqueFrame * CFrame.new(0, 0, -0.04), COLORS.Gold, Enum.Material.Metal)
	local plaque = piece(MapSchema.CameraPlaque, Vector3.new(2.6, 1.3, 0.1), plaqueFrame * CFrame.new(0, 0, -0.12), COLORS.Navy)
	textOn(plaque, Enum.NormalId.Front, ("CAMERA SPOT\nCAM %d"):format(index), COLORS.Gold, 0)
	model.Parent = spotsFolder
end

local function buildCameraPoints(cameraPoints: Folder, spotsFolder: Folder)
	local attr = GameState.CameraAttr
	for index, spot in cameraSpots() do
		buildCameraSpot(spotsFolder, index, spot)
		local head = spot.wall + spot.normal * 1.8 -- камера на конце кронштейна
		local cframe = CFrame.lookAt(head, spot.target)
		-- Точка обзора чуть впереди объектива, чтобы корпус не закрывал вид
		local point = newMarker(cameraPoints, "Camera" .. index, cframe * CFrame.new(0, 0, -3.5))
		point:SetAttribute(attr.Index, index)
		point:SetAttribute(attr.Hall, spot.hall)
		point:SetAttribute(attr.Broken, false)
		local floorPoint = spot.wall + spot.normal * 3
		point:SetAttribute(attr.StandPoint, Vector3.new(floorPoint.X, 3, floorPoint.Z))
	end
end

---------------------------------------------------------------- решётки оператора (блок R2)

local GATE_METAL = hex("2B2F36")
local GATE_LAMP_OFF = hex("4A1414")

-- Решётка в проёме двери: прутья (опускают и поднимают клиенты — Gates.client, пока открыта — не видны),
-- невидимый щит Blocker, который сервер делает твёрдым (GateService), и две лампы-мигалки над проёмом со
-- стороны музея. Прутья — внутри толщины стены, поэтому поднятые прячутся в ней.
local function buildGate(folder: Folder, name: string, base: CFrame, side: string, kind: string, camera: number)
	local attr = GameState.GateAttr
	local settings = Config.Gates
	local gate = Instance.new("Model")
	gate.Name = name
	gate:SetAttribute(attr.Side, side)
	gate:SetAttribute(attr.Kind, kind)
	gate:SetAttribute(attr.Camera, camera)
	gate:SetAttribute(attr.Closed, false)
	gate:SetAttribute(attr.Pending, false)
	local width = DOOR_HALF * 2
	local bars = Instance.new("Model")
	bars.Name = "Bars"
	local count = math.floor((width - 0.5) / settings.BarSpacing)
	for i = 0, count do
		local x = -width / 2 + 0.25 + (width - 0.5) * i / count
		newPart(bars, "Bar", Vector3.new(settings.BarThickness, DOOR_H - 0.1, settings.BarThickness), base * CFrame.new(x, DOOR_H / 2, 0), GATE_METAL, Enum.Material.Metal)
		-- острый наконечник снизу
		newPart(bars, "Tip", Vector3.new(settings.BarThickness * 0.7, 0.35, settings.BarThickness * 0.7), base * CFrame.new(x, 0.12, 0) * CFrame.Angles(0, math.pi / 4, 0), GATE_METAL, Enum.Material.Metal)
	end
	for _, y in { 1.4, DOOR_H / 2, DOOR_H - 0.7 } do
		newPart(bars, "Cross", Vector3.new(width - 0.2, 0.28, 0.22), base * CFrame.new(0, y, 0), GATE_METAL, Enum.Material.Metal)
	end
	for _, part in bars:GetChildren() do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			part.Transparency = 1
		end
	end
	bars.Parent = gate
	local blocker = newPart(gate, "Blocker", Vector3.new(width, DOOR_H, 1), base * CFrame.new(0, DOOR_H / 2, 0), GATE_METAL)
	blocker.Transparency = 1
	blocker.CanCollide = false
	blocker.CanQuery = false -- сквозь решётку видно: подкат и выстрелы она не останавливает
	blocker.CanTouch = false
	for _, x in { -1, 1 } do
		local lamp = newPart(gate, "Lamp", Vector3.new(0.6, 0.6, 0.35), base * CFrame.new(x * (DOOR_HALF + 0.7), DOOR_H + 0.7, -0.68), GATE_LAMP_OFF, Enum.Material.Neon)
		lamp.CanCollide = false
		lamp.CanQuery = false
		lamp.CanTouch = false
		local light = Instance.new("PointLight")
		light.Color = hex("FF3030")
		light.Range = 12
		light.Brightness = 2
		light.Enabled = false
		light.Parent = lamp
	end
	gate.WorldPivot = base
	gate.Parent = folder
end

-- 8 решёток: в двери центра и в наружной двери каждого крыла. Камера: у наружной — камера входного холла
-- этой стороны (работает, когда крыло куплено — тогда эта дверь и выход), у двери центра — ближайшая из двух
-- камер центра.
local function buildGates(folder: Folder)
	local spots = cameraSpots()
	for k = 0, 3 do
		local T = turn(k)
		local side = SIDE_NAMES[k]
		local centerBase = T * CFrame.new(0, 0, CENTER.maxZ + 0.5)
		local best, bestDistance = 1, math.huge
		for index, spot in spots do
			if spot.hall == GameState.Hall.Main then
				local distance = (spot.wall - centerBase.Position).Magnitude
				if distance < bestDistance then
					best, bestDistance = index, distance
				end
			end
		end
		buildGate(folder, side .. "CenterGate", centerBase, side, "Center", best)
		local lobbyCamera = 1
		for index, spot in spots do
			if spot.hall == GameState.Wings[side] then
				lobbyCamera = index
				break
			end
		end
		buildGate(folder, side .. "OuterGate", T * CFrame.new(0, 0, depth(k) - 0.5), side, "Outer", lobbyCamera)
	end
end

---------------------------------------------------------------- лобби: пост охраны

-- Лобби (блок B1): пост охраны 44×47, закрытая — в музей команду переносит игра.
-- Посередине светящийся круг START SHIFT (кто в нём — в команде, LobbyService), игроки появляются
-- у южной стены лицом к кругу. Шкафчики у северной стены, над ними подсказка.
-- Пост изолирован от маршрутов посетителей, выход через старт смены.
local function buildLobby(map: Folder, markers: Folder)
	local r = LOBBY
	local half = WALL_T / 2
	buildRoom({ name = "Lobby", rect = r, height = GUARD_H, style = STYLES.Guard, floorColor = COLORS.Wood, floorMaterial = Enum.Material.WoodPlanks, lampSpacing = 0 }, "Lobby")

	-- Игроки появляются у южной стены и смотрят на север, прямо на круг
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = MapSchema.LobbySpawn
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0 -- без защитного поля
	spawn.Size = Vector3.new(6, 1, 6)
	spawn.CFrame = CFrame.new(LOBBY_SPAWN)
	spawn.Transparency = 1
	spawn.CanCollide = false
	for _,side in {-1,1} do
		decorPart("LobbyTrim",Vector3.new(.25,.06,36),CFrame.new(-38+side*9,.034,86),COLORS.Gold,Enum.Material.Metal).CanQuery=false
		for _,z in {73,86,99} do
			local frame=CFrame.new(-38+side*21.8,6,z)
			decorPart("LobbyPennant",Vector3.new(.12,7,4),frame,COLORS.Navy,Enum.Material.Fabric).CanQuery=false
			decorPart("LobbyCrest",Vector3.new(.2,1.8,1.8),frame*CFrame.Angles(math.pi/4,0,0),COLORS.Gold,Enum.Material.Metal).CanQuery=false
		end
	end
	decorPart("LobbyRunner",Vector3.new(7,.055,16),CFrame.new(-38,.03,94),hex("8C2342"),Enum.Material.Fabric).CanQuery=false
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Parent = markers

	-- Круг START SHIFT: светящийся диск на полу с золотым ободком. Цвет и табличку над ним
	-- показывает клиент (LobbyCircle.client), кто в команде — решает сервер (LobbyService).
	local settings = Config.Lobby
	local diameter = settings.CircleRadius * 2
	local rim = decorPart("StartCircleRim", Vector3.new(0.1, diameter + 1.2, diameter + 1.2), CFrame.new(START_CIRCLE_CENTER + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, 0, math.rad(90)), COLORS.Gold, Enum.Material.Metal)
	rim.Shape = Enum.PartType.Cylinder
	rim.CanQuery = false
	local circle = newPart(map, MapSchema.StartCircle, Vector3.new(0.12, diameter, diameter), CFrame.new(START_CIRCLE_CENTER + Vector3.new(0, 0.08, 0)) * CFrame.Angles(0, 0, math.rad(90)), settings.Color, Enum.Material.Neon)
	circle.Shape = Enum.PartType.Cylinder
	circle.CanCollide = false
	circle.CanTouch = false
	circle.CanQuery = false
	circle.CastShadow = false
	circle.Transparency = 0.1
	local glow = Instance.new("PointLight")
	glow.Range = settings.LightRange
	glow.Brightness = settings.LightBrightness
	glow.Color = settings.Color
	glow.Parent = circle

	-- Шкафчики вдоль северной стены и подсказка над ними
	local locker = {
		{ size = Vector3.new(3, 7, 2), offset = CFrame.new(0, 3.5, 0), color = COLORS.Steel },
	}
	for x = -54, -22, 4 do
		local position = Vector3.new(x, 0, r.minZ + 1.5)
		placeModel(MapSchema.Models.Locker, CFrame.lookAt(position, position + Vector3.new(0, 0, 1)), locker)
	end
	local sign = solidPart("LobbySign", Vector3.new(30, 2.5, 0.2), CFrame.new(-38, 9.5, r.minZ + half + 0.1), COLORS.Navy)
	sign.CanCollide = false
	textOn(sign, Enum.NormalId.Back, "STAND IN THE CIRCLE TO START YOUR SHIFT", COLORS.Gold, 0)

	-- Банкетки у западной и восточной стен, растения в углах
	for _, x in { r.minX + 2.5, r.maxX - 2.5 } do
		placeModel(MapSchema.Models.Bench, CFrame.new(x, 0, (r.minZ + r.maxZ) / 2) * CFrame.Angles(0, math.rad(90), 0), BENCH_STUB)
	end
	for _, spot in { { r.minX + 2, r.minZ + 4 }, { r.maxX - 2, r.minZ + 4 }, { r.minX + 2, r.maxZ - 2 }, { r.maxX - 2, r.maxZ - 2 } } do
		plant(spot[1], spot[2])
	end

	-- Тёплый свет: опоздавшие ждут тут и ночью
	local alongX = Vector3.new(1.6, 0.4, 0.3)
	local alongZ = Vector3.new(0.3, 0.4, 1.6)
	for _, z in { r.minZ + 10, r.maxZ - 10 } do
		newLamp(propsFolder, Vector3.new(r.minX + half + 0.2, 10, z), alongZ, Config.Lighting.LobbyLamp)
		newLamp(propsFolder, Vector3.new(r.maxX - half - 0.2, 10, z), alongZ, Config.Lighting.LobbyLamp)
	end
	newLamp(propsFolder, Vector3.new(-38, 10, r.maxZ - half - 0.2), alongX, Config.Lighting.LobbyLamp)

	-- Lived-in Guard Room details: coffee station & shift roster corkboard
	decorPart("CoffeeTable", Vector3.new(2.2, 2.6, 4.4), CFrame.new(-56.5, 1.3, 74), COLORS.DarkWood, Enum.Material.Wood).CanQuery = false
	decorPart("CoffeeMaker", Vector3.new(1.0, 1.3, 1.1), CFrame.new(-56.6, 3.25, 73.2), hex("1E222B"), Enum.Material.Metal).CanQuery = false
	local coffeeLed = decorPart("CoffeeLed", Vector3.new(0.1, 0.12, 0.12), CFrame.new(-56.08, 3.45, 73.2), COLORS.Red, Enum.Material.Neon)
	coffeeLed.CanQuery = false
	local cupStack = decorPart("CoffeeCups", Vector3.new(0.5, 0.7, 0.5), CFrame.new(-56.5, 2.95, 74.8), COLORS.WhiteMarble)
	cupStack.Shape = Enum.PartType.Cylinder
	cupStack.CanQuery = false

	decorPart("CorkFrame", Vector3.new(0.18, 3.4, 5.2), CFrame.new(-16.8, 5.8, 78), COLORS.DarkWood, Enum.Material.Wood).CanQuery = false
	local cork = decorPart("CorkBoard", Vector3.new(0.12, 3.0, 4.8), CFrame.new(-16.88, 5.8, 78), hex("B88B58"), Enum.Material.Fabric)
	cork.CanQuery = false
	textOn(cork, Enum.NormalId.Left, "NIGHT SHIFT NOTES\nCHECK CAMERAS & LOCKS", hex("2E2012"), 0.2)
	for idx, note in { { y = 5.0, z = 76.6, c = "FFF199" }, { y = 6.2, z = 79.2, c = "9AE6FF" }, { y = 5.1, z = 79.5, c = "FFB5B5" } } do
		decorPart("StickyNote" .. idx, Vector3.new(0.06, 0.75, 0.75), CFrame.new(-16.95, note.y, note.z) * CFrame.Angles(math.rad((idx - 2) * 8), 0, 0), hex(note.c)).CanQuery = false
	end
end

---------------------------------------------------------------- стенд MUSEUM MAP во входных холлах

local PLAN_COLORS: { [string]: string } = {
	Center = "D4A93A",
	Lobby = "E6D9BE",
	Corridor = "6C8CA0",
	Staff = "4A5266",
	Sculptures = "F2EEE6",
	Dinosaurs = "D9B98A",
	Jewelry = "8E5BC2",
	Space = "3BC6C1",
}

local PLAN_LABELS: { [string]: string } = {
	Center = "MONA LISA",
	Sculptures = "SCULPTURES",
	Dinosaurs = "DINOSAURS",
	Jewelry = "JEWELRY",
	Space = "SPACE",
}

-- Схема музея (север вверху) с точкой «YOU ARE HERE» у этой двери.
local function museumMapBoard(cframe: CFrame, here: Vector3)
	decorPart("MapBoardFrame", Vector3.new(8.4, 5.4, 0.15), cframe * CFrame.new(0, 0, -0.08), COLORS.Gold, Enum.Material.Metal)
	local board = decorPart("MapBoard", Vector3.new(8, 5, 0.1), cframe * CFrame.new(0, 0, -0.18), COLORS.Navy)
	local gui = surfaceGui(board, Enum.NormalId.Front, 50, 0)
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromScale(0.64, 0.06)
	title.Size = UDim2.fromScale(0.33, 0.16)
	title.TextScaled = true
	title.Font = Enum.Font.FredokaOne
	title.TextColor3 = COLORS.Gold
	title.Text = "MUSEUM MAP"
	title.Parent = gui
	local plan = guiFrame(gui, UDim2.fromScale(0.03, 0.05), UDim2.fromScale(0.56, 0.9), hex("141B2E"), 1)
	local size = 2 * EAST
	local function toPlan(x: number, z: number): (number, number)
		return (x + EAST) / size, (z + SOUTH) / (2*SOUTH)
	end
	for _, room in builtRooms do
		local color = PLAN_COLORS[room.kind]
		local r = room.rect
		if color and math.abs(r.minX) <= EAST and math.abs(r.maxZ) <= SOUTH then
			local u0, v0 = toPlan(r.minX, r.minZ)
			local u1, v1 = toPlan(r.maxX, r.maxZ)
			local frame = guiFrame(plan, UDim2.fromScale(u0, v0), UDim2.fromScale(u1 - u0, v1 - v0), hex(color), 2)
			local label = PLAN_LABELS[room.kind]
			if label then
				local text = Instance.new("TextLabel")
				text.BackgroundTransparency = 1
				text.Size = UDim2.fromScale(1, 1)
				text.TextScaled = true
				text.Font = Enum.Font.FredokaOne
				text.TextColor3 = hex("141B2E")
				text.Text = label
				text.ZIndex = 3
				text.Parent = frame
			end
		end
	end
	local u, v = toPlan(here.X, here.Z)
	local dot = guiFrame(plan, UDim2.fromScale(u, v), UDim2.fromScale(0.08, 0.08), COLORS.Red, 5) -- схема почти квадратная
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	corner(dot, UDim.new(0.5, 0))
	local legendDot = guiFrame(gui, UDim2.fromScale(0.66, 0.42), UDim2.fromScale(0.05, 0.08), COLORS.Red, 2)
	corner(legendDot, UDim.new(0.5, 0))
	local legend = Instance.new("TextLabel")
	legend.BackgroundTransparency = 1
	legend.Position = UDim2.fromScale(0.73, 0.38)
	legend.Size = UDim2.fromScale(0.25, 0.16)
	legend.TextScaled = true
	legend.Font = Enum.Font.FredokaOne
	legend.TextColor3 = hex("FFFFFF")
	legend.Text = "YOU ARE HERE"
	legend.Parent = gui
	local hint = Instance.new("TextLabel")
	hint.BackgroundTransparency = 1
	hint.Position = UDim2.fromScale(0.64, 0.62)
	hint.Size = UDim2.fromScale(0.34, 0.3)
	hint.TextScaled = true
	hint.Font = Enum.Font.FredokaOne
	hint.TextColor3 = COLORS.Gold
	hint.Text = "Follow the red carpet to the Mona Lisa"
	hint.Parent = gui
end

---------------------------------------------------------------- для игрового цикла

local function warnAboutDefaultPlace()
	for _, name in { "Baseplate", "SpawnLocation" } do
		if Workspace:FindFirstChild(name) then
			warn(
				("[MapBuilder] В Workspace есть стандартный %s. Удалите его в Studio: он мешает карте."):format(name)
			)
		end
	end
end

-- Люстры горят только днём. Ночью в залах темно (решение 57).
function MapBuilder.setDayLights(map: Instance, on: boolean)
	for _, descendant in map:GetDescendants() do
		if descendant:GetAttribute(DAY_LIGHT) == true then
			if descendant:IsA("Light") then
				descendant.Enabled = on
			elseif descendant:IsA("BasePart") then
				descendant.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
			end
		end
	end
end

-- Строит карту (или возвращает уже готовую) и отдаёт Workspace.Map.
function MapBuilder.build(): Instance
	local existing = Workspace:FindFirstChild(MapSchema.Root)
	if existing then
		return existing
	end

	warnAboutDefaultPlace()

	local map = newFolder(Workspace, MapSchema.Root)
	geometryFolder = newFolder(map, MapSchema.Geometry)
	decorFolder = newFolder(map, "Decor")
	propsFolder = newFolder(map, MapSchema.Props)
	local exhibits = newFolder(map, MapSchema.Exhibits)
	local markers = newFolder(map, MapSchema.Markers)
	local entrances = newFolder(map, MapSchema.Entrances)
	local cameraPoints = newFolder(map, MapSchema.CameraPoints)
	local cameraSpotsFolder = newFolder(map, MapSchema.CameraSpots)
	local hallDoors = newFolder(map, MapSchema.HallDoors)
	local wingDoors = newFolder(map, MapSchema.WingDoors)
	local pedestals = newFolder(map, MapSchema.Pedestals)
	local doorsFolder = newFolder(map, MapSchema.Doors)
	local kit = makeKit()

	solidPart("Ground", Vector3.new(900, 1, 900), CFrame.new(0, -0.55, 0), COLORS.Ground, Enum.Material.Grass)

	table.clear(doorways)
	table.clear(builtRooms)
	-- Сначала все проходы: комнаты находят их на своих стенах
	for k = 0, 3 do
		addWingDoorways(k)
	end
	addDoorway(0, STAFF_DOOR.x, STAFF_DOOR.z1, STAFF_DOOR.x, STAFF_DOOR.z2, OPENING_H) -- C1 → служебный коридор
	addDoorway(0, ARMORY.minX - 1, STAFF_DOOR.z1, ARMORY.minX - 1, STAFF_DOOR.z2, OPENING_H) -- коридор → оружейная

	for _,sx in {-1,1} do
		addDoorway(0,sx*15,-95,sx*15,-85,OPENING_H)
		local room=rect(if sx<0 then -60 else 16,if sx<0 then -16 else 60,-109,-62)
		local name=if sx<0 then "LOUNGE" else "ARCHIVE"
		buildRoom({name=name,rect=room,height=LOBBY_H,style=STYLES.Lobby,floorColor=COLORS.Parquet,floorMaterial=Enum.Material.WoodPlanks,hall=GameState.Wings.North,area=name,lampSpacing=24},"Lobby")
		wallSign(Vector3.new(sx*14,11,-90),Vector3.new(-sx,0,0),9,1.4,name)
		for _,z in {-101,-75} do
			plant(sx*55,z)
			placeModel(if sx<0 then MapSchema.Models.Bench else MapSchema.Models.DisplayCase,CFrame.new(sx*39,0,z),if sx<0 then BENCH_STUB else DISPLAY_CASE_STUB)
		end
	end
	buildCenter(map, exhibits, markers)
	for k = 0, 3 do
		buildWing(k, doorsFolder)
		buildWingWall(wingDoors, k)
		buildHall(k, hallDoors, kit)
	end
	buildPedestals(pedestals)
	buildStaffArea(doorsFolder)
	buildShellAndFacades()
	buildEntrances(entrances)
	buildCameraPoints(cameraPoints, cameraSpotsFolder)
	buildGates(newFolder(map, MapSchema.Gates))
	buildLobby(map, markers)
	-- Стенды MUSEUM MAP — когда все комнаты уже построены
	for k = 0, 3 do
		local T = turn(k)
		local point=T*Vector3.new(-wingWidth(k)+.25,6,depth(k)-18)
		museumMapBoard(CFrame.lookAt(point,point+T:VectorToWorldSpace(Vector3.xAxis)),point)
	end

	-- Охрана появляется в центре ротонды лицом на север — прямо к подиуму Моны Лизы
	newMarker(markers, MapSchema.PatrolSpawn, CFrame.lookAt(Vector3.new(0, 3, 16), Vector3.new(0, 3, -21)))

	MapBuilder.setDayLights(map, false)
	return map
end

return MapBuilder
