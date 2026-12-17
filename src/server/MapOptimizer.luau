--!strict
-- Оптимизация карты для телефонов (этап 7, N1):
--   • Подсчёт деталей по папкам: [Perf] parts: map N, decor N, exhibits N, total N.
--   • Мелкие украшения (< Config.Perf.SmallDecorMaxSize) без роли в игре:
--     CanQuery = false, CanTouch = false, CastShadow = false, CanCollide = false.
--   • Детали ремодели (винты, фаски, вентиляция и т.д.) помечаются тегом Detail (CollectionService),
--     чтобы клиент прятал их дальше Config.Perf.DetailDistance / DetailDistanceLow.
--   • Не трогает лазеры, двери, витрины, интерактивные объекты и детали с именами из правил ремодели.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))

local PerfCfg = Config.Perf

local MapOptimizer = {}

-- Папки, которые можно безопасно оптимизировать.
local TARGET_FOLDERS: { string } = {
	"Decor",
	MapSchema.Props,
	MapSchema.Pedestals,
}

-- Модели, которые целиком принадлежат геймплею или правилам ремодели (витрины, двери, лазеры, прилавки).
local PROTECTED_MODELS: { [string]: boolean } = {
	[MapSchema.Models.DisplayCase] = true,
	[MapSchema.Models.MonaLisa] = true,
	[MapSchema.Models.EntranceDoor] = true,
	[MapSchema.Models.StaffDoor] = true,
	[MapSchema.Models.LaserGrid] = true,
	[MapSchema.Models.Camera] = true,
	[MapSchema.Models.FuseBox] = true,
	[MapSchema.Models.ShopCounter] = true,
	[MapSchema.ControlConsole] = true,
	[MapSchema.ShopCounter] = true,
	ArmoryCounter = true,
	AmmoBox = true,
	ArmorStand = true,
}

-- Имена деталей из кода и правил ремодели, которые нельзя отключать или скрывать.
local PROTECTED_NAMES: { [string]: boolean } = {
	Glass = true,
	Plaque = true,
	Bulb = true,
	ChandelierCore = true,
	CeilingSpot = true,
	NightLamp = true,
	Lamp = true,
	LampGlow = true,
	Sign = true,
	SignFrame = true,
	CameraPlaque = true,
	Boards = true,
	Text = true,
	Label = true,
	Glow = true,
	Top = true,
	Screen = true,
	Plate = true,
	Paper = true,
	Face = true,
	Bars = true,
	Blocker = true,
	Canvas = true,
	Frame = true,
	Seat = true,
	Target = true,
	Range = true,
	Handle = true,
	Muzzle = true,
	Root = true,
	Orb = true,
	Core = true,
	Cranium = true,
	Rock = true,
	Exhaust = true,
	Skylight = true,
	CenterWindow = true,
	Balcony = true,
	FuseBox = true,
	StartCircle = true,
	PatrolSpawn = true,
	LobbySpawn = true,
	HubSpawn = true,
	Ground = true,
	Floor = true,
	Wall = true,
	Ceiling = true,
	Base = true,
	Post = true,
	Beam = true,
	PromptPoint = true,
}

-- Крупные визуальные части украшений, которые нельзя прятать поодиночке (абажур, канат, листва).
local KEEP_VISIBLE_NAMES: { [string]: boolean } = {
	Leaves = true,
	Frond = true,
	Canopy = true,
	Rope = true,
	Shade = true,
	PaintingCanvas = true,
	PaintingFrame = true,
	Water = true,
	Bowl = true,
	ChairSeat = true,
	ChairBack = true,
	SolarChart = true,
	ChartFrame = true,
	CompassPlate = true,
	FossilSlab = true,
	WingBeam = true,
}

-- Ключевые слова мелких деталей ремодели (винты, фаски, вентиляция, окантовки).
local DETAIL_KEYWORDS: { string } = {
	"screw",
	"bolt",
	"rivet",
	"stud",
	"bevel",
	"chamfer",
	"vent",
	"grate",
	"louver",
	"trim",
	"piping",
	"collar",
	"ring",
	"cap",
	"finial",
	"rosette",
	"keyhole",
	"keycap",
	"hinge",
	"clasp",
	"chain",
	"bead",
	"rib",
	"tuft",
	"bracket",
	"hook",
	"socket",
	"molding",
	"volute",
	"crystal",
	"candlecup",
	"drop",
	"seam",
	"knob",
	"latch",
	"pin",
	"nail",
	"gasket",
	"needle",
	"boulder",
	"ridge",
	"cuff",
	"seal",
	"hub",
	"corner",
	"foot",
	"apron",
	"pegstrip",
	"cradle",
	"nozzle",
	"jet",
	"ripple",
	"berry",
	"tooth",
	"claw",
	"vertebra",
	"spike",
}

local function matchesDetailKeyword(name: string): boolean
	local lower = string.lower(name)
	for _, word in DETAIL_KEYWORDS do
		if string.find(lower, word, 1, true) ~= nil then
			return true
		end
	end
	return false
end

local function hasInteractiveOrVisualChild(part: BasePart): boolean
	for _, child in part:GetDescendants() do
		if
			child:IsA("ProximityPrompt")
			or child:IsA("ClickDetector")
			or child:IsA("Seat")
			or child:IsA("VehicleSeat")
			or child:IsA("Light")
			or child:IsA("SurfaceGui")
			or child:IsA("BillboardGui")
			or child:IsA("ParticleEmitter")
			or child:IsA("Beam")
			or child:IsA("Trail")
			or child:IsA("Sound")
			or child:IsA("Decal")
			or child:IsA("Texture")
		then
			return true
		end
	end
	return false
end

local function isInsideProtectedModel(inst: Instance, folderRoot: Instance): boolean
	local cur: Instance? = inst.Parent
	while cur and cur ~= folderRoot do
		if PROTECTED_MODELS[cur.Name] then
			return true
		end
		if cur:IsA("Model") and cur.PrimaryPart == inst then
			return true
		end
		cur = cur.Parent
	end
	return false
end

local function isProtectedPart(part: BasePart, folderRoot: Instance): boolean
	if PROTECTED_NAMES[part.Name] then
		return true
	end
	if part.Transparency >= 1 then
		return true
	end
	if part:GetAttribute("NightLamp") == true or part:GetAttribute("DayLight") == true then
		return true
	end
	if isInsideProtectedModel(part, folderRoot) then
		return true
	end
	if hasInteractiveOrVisualChild(part) then
		return true
	end
	return false
end

local function countBaseParts(root: Instance?): number
	if not root then
		return 0
	end
	local count = if root:IsA("BasePart") then 1 else 0
	for _, desc in root:GetDescendants() do
		if desc:IsA("BasePart") then
			count += 1
		end
	end
	return count
end

-- Оптимизирует мелкие украшения и размечает детали ремодели тегом Detail.
function MapOptimizer.apply(map: Instance)
	for _, folderName in TARGET_FOLDERS do
		local folder = map:FindFirstChild(folderName)
		if not folder then
			continue
		end
		local allowUncollidedPropTag = folderName == MapSchema.Props or folderName == MapSchema.Pedestals
		for _, desc in folder:GetDescendants() do
			if not desc:IsA("BasePart") then
				continue
			end
			if isProtectedPart(desc, folder) then
				continue
			end
			local s = desc.Size
			local maxSize = math.max(s.X, s.Y, s.Z)
			if maxSize < PerfCfg.SmallDecorMaxSize then
				desc.CanQuery = false
				desc.CanTouch = false
				desc.CastShadow = false
				desc.CanCollide = false
			end
			if maxSize <= PerfCfg.DetailMaxSize and not KEEP_VISIBLE_NAMES[desc.Name] then
				local isRemodelDetail = matchesDetailKeyword(desc.Name)
					or (allowUncollidedPropTag and maxSize < PerfCfg.SmallDecorMaxSize and not desc.CanCollide)
				if isRemodelDetail then
					CollectionService:AddTag(desc, PerfCfg.DetailTag)
				end
			end
		end
	end
end

-- Один раз пишет в Output число деталей по папкам: [Perf] parts: map N, decor N, exhibits N, total N.
function MapOptimizer.logCounts(map: Instance)
	local decorCount = countBaseParts(map:FindFirstChild("Decor"))
	local exhibitsCount = countBaseParts(map:FindFirstChild(MapSchema.Exhibits))
	local totalCount = countBaseParts(map)
	local mapCount = math.max(0, totalCount - decorCount - exhibitsCount)
	print(("[Perf] parts: map %d, decor %d, exhibits %d, total %d"):format(mapCount, decorCount, exhibitsCount, totalCount))
end

return MapOptimizer
