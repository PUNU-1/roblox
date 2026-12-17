--!strict
-- Модели классов (блок 5), общие для сервера и клиента:
--  • собака кинолога (prop_dog_01): сервер ставит модель, клиенты двигают её детали (DogAnimator);
--  • датчик движения техника (prop_sensor_01): сервер ставит, клиенты мигают лампочкой (Abilities.client);
--  • картинки карточек классов в лобби (ClassCards): кроссовок патруля, телефон и камера оператора.
-- Модель друга из ReplicatedStorage/Models с тем же именем сама заменяет модель Claude (WeaponModels.fromSpecs).
-- Точка привязки — низ по центру, «перед» смотрит в −Z, верх — +Y.
--
-- Кости собаки: имя детали начинается с названия кости и «_» (Body_Torso, Head_Nose, LegFL_Paw…).
-- Детали без такого начала двигаются вместе с туловищем. Точки вращения костей — DogBones;
-- в модели друга их можно задать Attachment с именами Bone_Head, Bone_Jaw, Bone_LegFL и т.д.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WeaponModels = require(script.Parent:WaitForChild("WeaponModels"))

type Spec = WeaponModels.Spec
export type Built = WeaponModels.Built

local ClassModels = {}

ClassModels.Names = {
	Dog = "prop_dog_01",
	Sensor = "prop_sensor_01",
	IconPatrol = "icon_class_patrol_01",
	IconOperator = "icon_class_operator_01",
	IconMedic = "icon_class_medic_01",
	IconScout = "icon_class_scout_01",
	IconDetective = "icon_class_detective_01",
	IconKeeper = "icon_class_keeper_01",
}

local function hex(value: string): Color3
	return Color3.fromHex(value)
end

local M = Enum.Material
local CYL = Enum.PartType.Cylinder
local BALL = Enum.PartType.Ball
local ALONG_Z = CFrame.Angles(0, math.pi / 2, 0) -- ось цилиндра (X) вдоль −Z
local ALONG_Y = CFrame.Angles(0, 0, math.pi / 2) -- ось цилиндра вертикально

local function at(x: number, y: number, z: number): CFrame
	return CFrame.new(x, y, z)
end

---------------------------------------------------------------- собака

local D = {
	Tan = hex("DF9446"), -- тёплая рыжая шерсть овчарки
	TanLight = hex("F3C382"),
	Cream = hex("FDECD0"), -- светлое брюхо, лапы, горло
	Saddle = hex("3A261B"), -- тёмная «попона» и маска овчарки
	Mask = hex("281A13"), -- тёмная маска морды и ушей
	Nose = hex("161214"),
	White = hex("FFFFFF"),
	Pupil = hex("161822"),
	Pink = hex("F78DA1"),
	Collar = hex("D63846"),
	Gold = hex("F5C542"),
	Vest = hex("164087"), -- шлейка K-9 в цвет формы кинолога (DogHandler)
	VestDark = hex("10274F"),
	Yellow = hex("FFB832"),
}
ClassModels.DogColors = D

-- Лапа целиком (одна кость): бедро, голень, ступня и подушечки пальцев. side: −1 — левая (−X), 1 — правая; front — передняя.
local function leg(bone: string, side: number, front: boolean): { Spec }
	local x = side * (if front then 0.38 else 0.42)
	if front then
		local z = -0.9
		return {
			{ name = bone .. "_Upper", size = Vector3.new(0.42, 0.84, 0.48), offset = at(x, 1.12, z), color = D.Tan, sphere = true },
			{ name = bone .. "_Lower", size = Vector3.new(0.32, 0.72, 0.34), offset = at(x, 0.5, z - 0.03), color = D.TanLight, sphere = true },
			{ name = bone .. "_Paw", size = Vector3.new(0.38, 0.24, 0.48), offset = at(x, 0.12, z - 0.11), color = D.Cream, sphere = true },
			{ name = bone .. "_Toes", size = Vector3.new(0.32, 0.16, 0.22), offset = at(x, 0.08, z - 0.28), color = D.TanLight, sphere = true },
		}
	end
	local z = 0.94
	return {
		{ name = bone .. "_Thigh", size = Vector3.new(0.5, 0.96, 0.76), offset = at(x, 1.22, z), color = D.Tan, sphere = true },
		{ name = bone .. "_Lower", size = Vector3.new(0.32, 0.78, 0.36), offset = at(x, 0.52, z + 0.14) * CFrame.Angles(0.2, 0, 0), color = D.TanLight, sphere = true },
		{ name = bone .. "_Paw", size = Vector3.new(0.38, 0.24, 0.48), offset = at(x, 0.12, z + 0.05), color = D.Cream, sphere = true },
		{ name = bone .. "_Toes", size = Vector3.new(0.32, 0.16, 0.22), offset = at(x, 0.08, z - 0.13), color = D.TanLight, sphere = true },
	}
end

-- Ухо овчарки: широкое, стоячее, заострённое (две половины-клина сходятся высокой гранью по центру уха).
local function ear(side: number): { Spec }
	local s = if side < 0 then "L" else "R"
	local cx, cy, cz = side * 0.33, 3.08, -1.56
	local tilt = CFrame.Angles(0.14, side * 0.14, -side * 0.22)
	local baseCF = at(cx, cy, cz) * tilt
	return {
		{ name = "Head_EarBase" .. s, size = Vector3.new(0.28, 0.24, 0.26), offset = at(side * 0.29, 2.84, -1.54), color = D.Mask, sphere = true },
		{ name = "Head_EarOuter" .. s, size = Vector3.new(0.16, 0.66, 0.22), offset = baseCF * at(-0.11, 0, 0.01) * CFrame.Angles(0, math.pi / 2, 0), color = D.Mask, wedge = true },
		{ name = "Head_Ear" .. s, size = Vector3.new(0.16, 0.66, 0.22), offset = baseCF * at(0.11, 0, 0.01) * CFrame.Angles(0, -math.pi / 2, 0), color = D.Mask, wedge = true },
		{ name = "Head_EarRimL" .. s, size = Vector3.new(0.12, 0.62, 0.2), offset = baseCF * at(-0.1, 0, -0.02) * CFrame.Angles(0, math.pi / 2, 0), color = D.Tan, wedge = true },
		{ name = "Head_EarRimR" .. s, size = Vector3.new(0.12, 0.62, 0.2), offset = baseCF * at(0.1, 0, -0.02) * CFrame.Angles(0, -math.pi / 2, 0), color = D.Tan, wedge = true },
		{ name = "Head_EarInL" .. s, size = Vector3.new(0.06, 0.44, 0.14), offset = baseCF * at(-0.07, -0.05, -0.06) * CFrame.Angles(0, math.pi / 2, 0), color = D.Pink, wedge = true },
		{ name = "Head_EarInR" .. s, size = Vector3.new(0.06, 0.44, 0.14), offset = baseCF * at(0.07, -0.05, -0.06) * CFrame.Angles(0, -math.pi / 2, 0), color = D.Pink, wedge = true },
	}
end

local function eye(side: number): { Spec }
	local s = if side < 0 then "L" else "R"
	local x = side * 0.22
	return {
		{ name = "Head_EyeSocket" .. s, size = Vector3.new(0.24, 0.25, 0.14), offset = at(x, 2.66, -1.96), color = D.Mask, sphere = true },
		{ name = "Head_Eye" .. s, size = Vector3.new(0.18, 0.21, 0.11), offset = at(x, 2.66, -2.01), color = D.White, sphere = true },
		{ name = "Head_Pupil" .. s, size = Vector3.new(0.11, 0.14, 0.08), offset = at(x, 2.65, -2.045), color = D.Pupil, sphere = true },
		{ name = "Head_Shine" .. s, size = Vector3.new(0.045, 0.045, 0.045), offset = at(x + 0.03, 2.69, -2.075), color = D.White, shape = BALL, neon = true },
		{ name = "Head_Brow" .. s, size = Vector3.new(0.15, 0.075, 0.09), offset = at(x, 2.81, -1.97), color = D.TanLight, sphere = true },
	}
end

local function joinSpecs(lists: { { Spec } }): { Spec }
	local all = {}
	for _, list in lists do
		for _, spec in list do
			table.insert(all, spec)
		end
	end
	return all
end

local DOG: { Spec } = joinSpecs({
	{
		-- туловище овчарки: глубокая грудь, подтянутый живот, мускулистые бёдра, тёмная «попона»
		{ name = "Body_Torso", size = Vector3.new(1.06, 0.96, 2.26), offset = at(0, 1.56, 0.06), color = D.Tan, sphere = true },
		{ name = "Body_Chest", size = Vector3.new(1.1, 1.16, 1.06), offset = at(0, 1.52, -0.82), color = D.Tan, sphere = true },
		{ name = "Body_ChestRuff", size = Vector3.new(0.76, 0.72, 0.56), offset = at(0, 1.62, -1.24), color = D.TanLight, sphere = true },
		{ name = "Body_Hips", size = Vector3.new(1.04, 0.98, 1.04), offset = at(0, 1.58, 0.86), color = D.Tan, sphere = true },
		{ name = "Body_Saddle", size = Vector3.new(0.94, 0.44, 1.78), offset = at(0, 1.9, 0.34), color = D.Saddle, sphere = true },
		{ name = "Body_Belly", size = Vector3.new(0.84, 0.48, 1.6), offset = at(0, 1.18, 0.08), color = D.Cream, sphere = true },
		-- шея и красный ошейник с пряжкой, кольцом и золотым жетоном
		{ name = "Body_Neck", size = Vector3.new(0.76, 1.04, 0.76), offset = at(0, 2.02, -1.22) * CFrame.Angles(-0.46, 0, 0), color = D.Tan, sphere = true },
		{ name = "Body_Collar", size = Vector3.new(0.14, 0.86, 0.86), offset = at(0, 2.1, -1.26) * CFrame.Angles(-0.46, 0, 0) * ALONG_Y, color = D.Collar, shape = CYL },
		{ name = "Body_CollarBuckle", size = Vector3.new(0.12, 0.16, 0.14), offset = at(0.4, 2.13, -1.24) * CFrame.Angles(-0.46, 0, 0), color = hex("D6DCE4"), material = M.Metal },
		{ name = "Body_CollarRing", size = Vector3.new(0.05, 0.13, 0.13), offset = at(0, 1.97, -1.64), color = hex("D6DCE4"), material = M.Metal, shape = CYL },
		{ name = "Body_Tag", size = Vector3.new(0.05, 0.22, 0.22), offset = at(0, 1.85, -1.66) * ALONG_Z, color = D.Gold, material = M.Metal, shape = CYL },
		{ name = "Body_TagCore", size = Vector3.new(0.06, 0.12, 0.12), offset = at(0, 1.85, -1.665) * ALONG_Z, color = D.Vest, shape = CYL },
		-- облегающая тактическая шлейка K-9 в цветах кинолога (DogHandler: синий, тёмно-синий, янтарно-золотой)
		{ name = "Body_Vest", size = Vector3.new(1.16, 0.72, 1.12), offset = at(0, 1.72, -0.34), color = D.Vest, material = M.Fabric, sphere = true },
		{ name = "Body_VestGirth", size = Vector3.new(1.14, 0.88, 0.14), offset = at(0, 1.56, -0.18), color = D.VestDark, material = M.Fabric, sphere = true },
		{ name = "Body_VestChestStrap", size = Vector3.new(0.42, 0.12, 0.8), offset = at(0, 1.58, -1.02) * CFrame.Angles(-0.86, 0, 0), color = D.VestDark, material = M.Fabric },
		{ name = "Body_VestChestTrim", size = Vector3.new(0.46, 0.05, 0.74), offset = at(0, 1.56, -1.04) * CFrame.Angles(-0.86, 0, 0), color = D.Yellow },
		{ name = "Body_VestBadge", size = Vector3.new(0.22, 0.24, 0.08), offset = at(0, 1.62, -1.28) * CFrame.Angles(-0.58, 0, 0), color = D.Yellow, material = M.Metal },
		{ name = "Body_VestStripeA", size = Vector3.new(1.15, 0.9, 0.06), offset = at(0, 1.56, -0.18), color = D.Yellow, sphere = true },
		{ name = "Body_VestStripeB", size = Vector3.new(1.16, 0.74, 0.08), offset = at(0, 1.7, -0.66), color = D.Yellow, sphere = true },
		{ name = "Body_VestBuckleL", size = Vector3.new(0.06, 0.16, 0.2), offset = at(-0.57, 1.46, -0.18), color = hex("D6DCE4"), material = M.Metal },
		{ name = "Body_VestBuckleR", size = Vector3.new(0.06, 0.16, 0.2), offset = at(0.57, 1.46, -0.18), color = hex("D6DCE4"), material = M.Metal },
		{ name = "Body_PatchL", size = Vector3.new(0.05, 0.34, 0.52), offset = at(-0.58, 1.74, -0.34), color = D.VestDark, material = M.Fabric },
		{ name = "Body_PatchR", size = Vector3.new(0.05, 0.34, 0.52), offset = at(0.58, 1.74, -0.34), color = D.VestDark, material = M.Fabric },
		{ name = "Body_Handle", size = Vector3.new(0.44, 0.09, 0.1), offset = at(0, 2.18, -0.34), color = D.VestDark },
		{ name = "Body_HandlePostL", size = Vector3.new(0.07, 0.14, 0.08), offset = at(-0.18, 2.11, -0.34), color = D.VestDark },
		{ name = "Body_HandlePostR", size = Vector3.new(0.07, 0.14, 0.08), offset = at(0.18, 2.11, -0.34), color = D.VestDark },
		{ name = "Body_VestBeacon", size = Vector3.new(0.11, 0.07, 0.11), offset = at(0, 2.09, 0.08), color = hex("3BC6C1"), shape = BALL, neon = true },
	},
	leg("LegFL", -1, true),
	leg("LegFR", 1, true),
	leg("LegBL", -1, false),
	leg("LegBR", 1, false),
	{
		-- голова овчарки: пропорциональный череп, тёмная шапочка, выразительные щёки, тёмно-кремовая морда, чёрный нос
		{ name = "Head_Skull", size = Vector3.new(0.92, 0.84, 0.94), offset = at(0, 2.54, -1.62), color = D.Tan, sphere = true },
		{ name = "Head_Cap", size = Vector3.new(0.78, 0.38, 0.72), offset = at(0, 2.82, -1.54), color = D.Saddle, sphere = true },
		{ name = "Head_CheekL", size = Vector3.new(0.32, 0.34, 0.44), offset = at(-0.36, 2.42, -1.72), color = D.TanLight, sphere = true },
		{ name = "Head_CheekR", size = Vector3.new(0.32, 0.34, 0.44), offset = at(0.36, 2.42, -1.72), color = D.TanLight, sphere = true },
		{ name = "Head_MuzzleBridge", size = Vector3.new(0.4, 0.28, 0.56), offset = at(0, 2.54, -2.02) * CFrame.Angles(0.16, 0, 0), color = D.Mask, sphere = true },
		{ name = "Head_Snout", size = Vector3.new(0.5, 0.4, 0.72), offset = at(0, 2.41, -2.08), color = D.TanLight, sphere = true },
		{ name = "Head_MuzzleMask", size = Vector3.new(0.44, 0.32, 0.42), offset = at(0, 2.45, -2.22), color = D.Saddle, sphere = true },
		{ name = "Head_Nose", size = Vector3.new(0.24, 0.18, 0.2), offset = at(0, 2.51, -2.44), color = D.Nose, sphere = true },
	},
	eye(-1),
	eye(1),
	ear(-1),
	ear(1),
	{
		-- нижняя челюсть с языком и клыками: открывается, когда собака лает
		{ name = "Jaw_Lower", size = Vector3.new(0.4, 0.18, 0.56), offset = at(0, 2.23, -2.08), color = D.TanLight, sphere = true },
		{ name = "Jaw_Chin", size = Vector3.new(0.32, 0.14, 0.34), offset = at(0, 2.22, -2.22), color = D.Saddle, sphere = true },
		{ name = "Jaw_Tongue", size = Vector3.new(0.22, 0.06, 0.38), offset = at(0, 2.3, -2.14), color = D.Pink, sphere = true },
		{ name = "Jaw_ToothL", size = Vector3.new(0.05, 0.075, 0.05), offset = at(-0.1, 2.27, -2.23), color = D.White, wedge = true },
		{ name = "Jaw_ToothR", size = Vector3.new(0.05, 0.075, 0.05), offset = at(0.1, 2.27, -2.23), color = D.White, wedge = true },
		-- пушистый хвост овчарки из двух частей
		{ name = "Tail1_Base", size = Vector3.new(0.3, 0.3, 0.78), offset = at(0, 2.06, 1.66) * CFrame.Angles(-0.55, 0, 0), color = D.Tan, sphere = true },
		{ name = "Tail1_Fluff", size = Vector3.new(0.34, 0.32, 0.52), offset = at(0, 2.21, 1.84) * CFrame.Angles(-0.65, 0, 0), color = D.Saddle, sphere = true },
		{ name = "Tail2_Mid", size = Vector3.new(0.28, 0.28, 0.72), offset = at(0, 2.5, 2.16) * CFrame.Angles(-0.9, 0, 0), color = D.Saddle, sphere = true },
		{ name = "Tail2_Tip", size = Vector3.new(0.22, 0.22, 0.38), offset = at(0, 2.78, 2.38) * CFrame.Angles(-0.9, 0, 0), color = D.TanLight, sphere = true },
	},
})

export type Bone = { name: string, parent: string?, pivot: Vector3 }

-- Кости собаки по порядку (родитель раньше ребёнка). pivot — точка вращения в системе модели.
ClassModels.DogBones = {
	{ name = "Body", parent = nil, pivot = Vector3.new(0, 1.5, 0) },
	{ name = "Head", parent = "Body", pivot = Vector3.new(0, 2.32, -1.42) }, -- верх шеи
	{ name = "Jaw", parent = "Head", pivot = Vector3.new(0, 2.3, -1.84) }, -- шарнир челюсти
	{ name = "Tail1", parent = "Body", pivot = Vector3.new(0, 1.9, 1.32) }, -- корень хвоста
	{ name = "Tail2", parent = "Tail1", pivot = Vector3.new(0, 2.29, 1.96) },
	{ name = "LegFL", parent = "Body", pivot = Vector3.new(-0.38, 1.45, -0.9) }, -- плечи
	{ name = "LegFR", parent = "Body", pivot = Vector3.new(0.38, 1.45, -0.9) },
	{ name = "LegBL", parent = "Body", pivot = Vector3.new(-0.42, 1.5, 0.92) }, -- бёдра
	{ name = "LegBR", parent = "Body", pivot = Vector3.new(0.42, 1.5, 0.92) },
} :: { Bone }

local BONE_NAMES: { [string]: boolean } = {}
for _, bone in ClassModels.DogBones do
	BONE_NAMES[bone.name] = true
end

-- Кость детали: атрибут Bone или начало имени до «_»; иначе — туловище.
function ClassModels.boneOf(part: BasePart): string
	local attr = part:GetAttribute("Bone")
	if typeof(attr) == "string" and BONE_NAMES[attr] then
		return attr
	end
	local prefix = string.match(part.Name, "^(%w+)_")
	if prefix and BONE_NAMES[prefix] then
		return prefix
	end
	return "Body"
end

-- Нашивки K-9 на жилете (SurfaceGui видно в мире; в ViewportFrame карточки — нет).
local function labelDog(model: Model)
	for _, name in { "Body_PatchL", "Body_PatchR" } do
		local patch = model:FindFirstChild(name, true)
		if patch and patch:IsA("BasePart") then
			local gui = Instance.new("SurfaceGui")
			gui.Face = if name == "Body_PatchL" then Enum.NormalId.Left else Enum.NormalId.Right
			gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			gui.PixelsPerStud = 80
			gui.LightInfluence = 1
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.Size = UDim2.fromScale(1, 0.7)
			label.Position = UDim2.fromScale(0, 0.15)
			label.Text = "K-9"
			label.TextScaled = true
			label.Font = Enum.Font.FredokaOne
			label.TextColor3 = D.Yellow
			label.Parent = gui
			gui.Parent = patch
		end
	end
end

-- Собака: модель (своя или друга) и точки вращения костей (из Attachment Bone_* в модели друга, если есть).
function ClassModels.dog(): (Built, { [string]: Vector3 })
	local built = WeaponModels.fromSpecs(ClassModels.Names.Dog, DOG)
	local pivots: { [string]: Vector3 } = {}
	for _, bone in ClassModels.DogBones do
		pivots[bone.name] = bone.pivot
	end
	local folder = ReplicatedStorage:FindFirstChild("Models")
	local template = folder and folder:FindFirstChild(ClassModels.Names.Dog)
	if template and template:IsA("Model") then
		local origin = template:GetPivot()
		for _, descendant in template:GetDescendants() do
			if descendant:IsA("Attachment") then
				local boneName = string.match(descendant.Name, "^Bone_(%w+)$")
				if boneName and BONE_NAMES[boneName] then
					pivots[boneName] = origin:PointToObjectSpace(descendant.WorldPosition)
				end
			end
		end
	else
		labelDog(built.model)
	end
	return built, pivots
end

---------------------------------------------------------------- датчик движения

local S = {
	Body = hex("F8FAFC"),
	Bezel = hex("2E3545"),
	Lens = hex("D8F3FF"),
	Steel = hex("8D9BB2"),
	SteelDark = hex("2E3545"),
	Rubber = hex("14171F"),
	Yellow = hex("FFD036"),
	Green = hex("38F28A"),
	Red = hex("FF3B4E"),
}

-- Нога треноги: цилиндр от ступни до втулки.
local function tripodLeg(index: number): { Spec }
	local angle = math.rad(90 + index * 120)
	local foot = Vector3.new(math.cos(angle) * 0.62, 0.08, math.sin(angle) * 0.62)
	local top = Vector3.new(math.cos(angle) * 0.07, 1.22, math.sin(angle) * 0.07)
	local length = (top - foot).Magnitude
	return {
		{ name = "Leg" .. index, size = Vector3.new(length, 0.08, 0.08), offset = CFrame.lookAt((foot + top) / 2, top) * ALONG_Z, color = S.Steel, material = M.Metal, shape = CYL },
		{ name = "Foot" .. index, size = Vector3.new(0.17, 0.17, 0.17), offset = CFrame.new(foot), color = S.Rubber, shape = BALL },
	}
end

local SENSOR: { Spec } = joinSpecs({
	tripodLeg(0),
	tripodLeg(1),
	tripodLeg(2),
	{
		{ name = "Hub", size = Vector3.new(0.26, 0.34, 0.34), offset = at(0, 1.27, 0) * ALONG_Y, color = S.SteelDark, material = M.Metal, shape = CYL },
		{ name = "Stripe", size = Vector3.new(0.08, 0.31, 0.31), offset = at(0, 1.43, 0) * ALONG_Y, color = S.Yellow, shape = CYL },
		{ name = "Mast", size = Vector3.new(0.62, 0.12, 0.12), offset = at(0, 1.72, 0) * ALONG_Y, color = S.Steel, material = M.Metal, shape = CYL },
		{ name = "Bracket", size = Vector3.new(0.34, 0.2, 0.32), offset = at(0, 2.0, 0.04), color = S.SteelDark, material = M.Metal },
		-- корпус: белая «капсула», тёмная рамка, матовая линза Френеля, лампочка, антенна
		{ name = "Housing", size = Vector3.new(0.96, 0.76, 0.62), offset = at(0, 2.32, 0), color = S.Body, sphere = true },
		{ name = "Bezel", size = Vector3.new(0.7, 0.52, 0.08), offset = at(0, 2.3, -0.27), color = S.Bezel },
		{ name = "Lens", size = Vector3.new(0.52, 0.4, 0.3), offset = at(0, 2.3, -0.31), color = S.Lens, material = M.Glass, transparency = 0.12, sphere = true },
		{ name = "Lamp", size = Vector3.new(0.14, 0.14, 0.14), offset = at(0.29, 2.52, -0.24), color = S.Green, shape = BALL, neon = true },
		{ name = "Antenna", size = Vector3.new(0.5, 0.05, 0.05), offset = at(-0.3, 2.85, 0.14) * ALONG_Y, color = S.Rubber, shape = CYL },
		{ name = "AntennaTip", size = Vector3.new(0.1, 0.1, 0.1), offset = at(-0.3, 3.11, 0.14), color = S.Red, shape = BALL },
		{ name = "Label", size = Vector3.new(0.5, 0.16, 0.04), offset = at(0, 2.32, 0.31), color = S.Yellow },
	},
})

-- Датчик движения на треноге. Лампочка — деталь Lamp (мигает у клиентов).
function ClassModels.sensor(): Built
	local built = WeaponModels.fromSpecs(ClassModels.Names.Sensor, SENSOR)
	local label = built.model:FindFirstChild("Label")
	if label and label:IsA("BasePart") then
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Back
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 100
		local text = Instance.new("TextLabel")
		text.BackgroundTransparency = 1
		text.Size = UDim2.fromScale(1, 1)
		text.Text = "MOTION"
		text.TextScaled = true
		text.Font = Enum.Font.FredokaOne
		text.TextColor3 = S.Rubber
		text.Parent = gui
		gui.Parent = label
	end
	return built
end

---------------------------------------------------------------- картинки карточек

-- Кроссовок патруля с полосками скорости позади.
local SNEAKER: { Spec } = {
	{ name = "Sole", size = Vector3.new(1.0, 0.26, 2.3), offset = at(0, 0.13, 0.05), color = hex("F2F2EE") },
	{ name = "SoleToe", size = Vector3.new(1.0, 0.26, 0.7), offset = at(0, 0.13, -1.1), color = hex("F2F2EE"), sphere = true },
	{ name = "Tread", size = Vector3.new(1.02, 0.08, 2.6), offset = at(0, 0.04, -0.05), color = hex("2B2F3A") },
	{ name = "Upper", size = Vector3.new(0.94, 0.86, 1.9), offset = at(0, 0.62, 0.12), color = hex("1E2A44"), sphere = true },
	{ name = "Toe", size = Vector3.new(0.9, 0.56, 0.9), offset = at(0, 0.44, -0.78), color = hex("F2F2EE"), sphere = true },
	{ name = "Collar", size = Vector3.new(0.82, 0.3, 0.7), offset = at(0, 1.02, 0.55), color = hex("141C30"), sphere = true },
	{ name = "Tongue", size = Vector3.new(0.5, 0.5, 0.18), offset = at(0, 1.05, 0.1) * CFrame.Angles(-0.4, 0, 0), color = hex("2E4170") },
	{ name = "Lace1", size = Vector3.new(0.6, 0.06, 0.08), offset = at(0, 0.98, -0.12) * CFrame.Angles(-0.5, 0, 0), color = hex("FFFFFF") },
	{ name = "Lace2", size = Vector3.new(0.6, 0.06, 0.08), offset = at(0, 0.88, -0.32) * CFrame.Angles(-0.6, 0, 0), color = hex("FFFFFF") },
	{ name = "Lace3", size = Vector3.new(0.58, 0.06, 0.08), offset = at(0, 0.76, -0.5) * CFrame.Angles(-0.7, 0, 0), color = hex("FFFFFF") },
	{ name = "StripeL", size = Vector3.new(0.04, 0.16, 1.2), offset = at(-0.47, 0.55, 0.15) * CFrame.Angles(0.3, 0, 0), color = hex("D4A93A") },
	{ name = "StripeR", size = Vector3.new(0.04, 0.16, 1.2), offset = at(0.47, 0.55, 0.15) * CFrame.Angles(0.3, 0, 0), color = hex("D4A93A") },
	{ name = "Heel", size = Vector3.new(0.4, 0.4, 0.12), offset = at(0, 0.9, 1.04), color = hex("C8343A") },
	{ name = "Speed1", size = Vector3.new(0.1, 0.1, 1.6), offset = at(0, 0.95, 2.0), color = hex("3BC6C1"), neon = true },
	{ name = "Speed2", size = Vector3.new(0.1, 0.1, 1.1), offset = at(0, 0.6, 1.85), color = hex("3BC6C1"), neon = true },
	{ name = "Speed3", size = Vector3.new(0.1, 0.1, 1.4), offset = at(0, 0.28, 2.0), color = hex("3BC6C1"), neon = true },
}

-- Смартфон с картинкой камеры на экране и камера наблюдения на кронштейне.
local OPERATOR: { Spec } = {
	{ name = "Phone", size = Vector3.new(1.1, 2.0, 0.14), offset = at(-0.45, 1.0, 0) * CFrame.Angles(0, 0.25, 0.12), color = hex("141518") },
	{ name = "Screen", size = Vector3.new(0.96, 1.76, 0.03), offset = at(-0.45, 1.0, 0) * CFrame.Angles(0, 0.25, 0.12) * at(0, 0, -0.075), color = hex("3BC6C1"), neon = true },
	{ name = "ScreenCam", size = Vector3.new(0.5, 0.3, 0.02), offset = at(-0.45, 1.0, 0) * CFrame.Angles(0, 0.25, 0.12) * at(-0.05, 0.25, -0.095), color = hex("1E2A44") },
	{ name = "ScreenLens", size = Vector3.new(0.02, 0.2, 0.2), offset = at(-0.45, 1.0, 0) * CFrame.Angles(0, 0.25, 0.12) * at(0.27, 0.25, -0.095) * ALONG_Z, color = hex("1E2A44"), shape = CYL },
	{ name = "ScreenRec", size = Vector3.new(0.02, 0.1, 0.1), offset = at(-0.45, 1.0, 0) * CFrame.Angles(0, 0.25, 0.12) * at(-0.32, 0.72, -0.095) * ALONG_Z, color = hex("FF3B3B"), shape = CYL, neon = true },
	{ name = "ScreenBar", size = Vector3.new(0.7, 0.08, 0.02), offset = at(-0.45, 1.0, 0) * CFrame.Angles(0, 0.25, 0.12) * at(0, -0.55, -0.095), color = hex("1E2A44") },
	{ name = "Mount", size = Vector3.new(0.3, 1.4, 0.3), offset = at(0.85, 2.0, 0.3), color = hex("3A3F4B"), material = M.Metal },
	{ name = "Swivel", size = Vector3.new(0.4, 0.4, 0.4), offset = at(0.85, 2.75, 0.3), color = hex("3A3F4B"), material = M.Metal, shape = BALL },
	{ name = "CamBody", size = Vector3.new(0.7, 0.6, 1.2), offset = at(0.85, 2.85, -0.25) * CFrame.Angles(-0.2, -0.35, 0), color = hex("DDE1E6") },
	{ name = "CamHood", size = Vector3.new(0.82, 0.1, 1.4), offset = at(0.85, 2.85, -0.25) * CFrame.Angles(-0.2, -0.35, 0) * at(0, 0.36, -0.1), color = hex("3A3F4B"), material = M.Metal },
	{ name = "CamLens", size = Vector3.new(0.2, 0.42, 0.42), offset = at(0.85, 2.85, -0.25) * CFrame.Angles(-0.2, -0.35, 0) * at(0, 0, -0.65) * ALONG_Z, color = hex("15181F"), shape = CYL },
	{ name = "CamLed", size = Vector3.new(0.1, 0.1, 0.1), offset = at(0.85, 2.85, -0.25) * CFrame.Angles(-0.2, -0.35, 0) * at(0.25, 0.18, -0.6), color = hex("FF3B3B"), shape = BALL, neon = true },
}

-- Медицинская сумка и повязка с красным крестом.
local MEDIC: { Spec } = {
	{ name = "Bag", size = Vector3.new(2.0, 1.5, 0.9), offset = at(0, 0.9, 0), color = hex("F7F7F2") },
	{ name = "BagTop", size = Vector3.new(2.04, 0.32, 0.94), offset = at(0, 1.58, 0), color = hex("3FB56B") },
	{ name = "HandleL", size = Vector3.new(0.14, 0.36, 0.14), offset = at(-0.42, 1.9, 0), color = hex("2E3545") },
	{ name = "HandleR", size = Vector3.new(0.14, 0.36, 0.14), offset = at(0.42, 1.9, 0), color = hex("2E3545") },
	{ name = "HandleBar", size = Vector3.new(0.98, 0.14, 0.16), offset = at(0, 2.08, 0), color = hex("2E3545") },
	{ name = "CrossVF", size = Vector3.new(0.28, 0.86, 0.08), offset = at(0, 0.9, -0.47), color = hex("E63946"), neon = true },
	{ name = "CrossHF", size = Vector3.new(0.86, 0.28, 0.08), offset = at(0, 0.9, -0.47), color = hex("E63946"), neon = true },
	{ name = "CrossVB", size = Vector3.new(0.28, 0.86, 0.08), offset = at(0, 0.9, 0.47), color = hex("E63946"), neon = true },
	{ name = "CrossHB", size = Vector3.new(0.86, 0.28, 0.08), offset = at(0, 0.9, 0.47), color = hex("E63946"), neon = true },
}

-- Кепка задом наперёд и лёгкий кроссовок со стрелками скорости.
local SCOUT: { Spec } = {
	{ name = "Sole", size = Vector3.new(0.96, 0.22, 2.2), offset = at(0, 0.11, 0.05), color = hex("F2F2EE") },
	{ name = "Upper", size = Vector3.new(0.9, 0.78, 1.85), offset = at(0, 0.56, 0.1), color = hex("2E5B4F"), sphere = true },
	{ name = "Stripe", size = Vector3.new(0.96, 0.16, 1.3), offset = at(0, 0.56, 0.15), color = hex("A6E22E"), neon = true },
	{ name = "CapCrown", size = Vector3.new(1.3, 0.7, 1.35), offset = at(0, 1.48, 0), color = hex("387A4E"), sphere = true },
	{ name = "CapVisor", size = Vector3.new(1.1, 0.1, 0.78), offset = at(0, 1.24, 0.82) * CFrame.Angles(-0.12, 0, 0), color = hex("A6E22E") },
	{ name = "Speed1", size = Vector3.new(0.1, 0.1, 1.7), offset = at(-0.2, 0.85, 1.9), color = hex("A6E22E"), neon = true },
	{ name = "Speed2", size = Vector3.new(0.1, 0.1, 1.5), offset = at(0.2, 0.45, 1.8), color = hex("A6E22E"), neon = true },
}

-- Шляпа детектива и лупа.
local DETECTIVE: { Spec } = {
	{ name = "Brim", size = Vector3.new(2.2, 0.1, 2.3), offset = at(0, 1.32, 0), color = hex("5C4838") },
	{ name = "Crown", size = Vector3.new(1.35, 0.78, 1.45), offset = at(0, 1.72, 0), color = hex("5C4838") },
	{ name = "Ribbon", size = Vector3.new(1.4, 0.18, 1.5), offset = at(0, 1.42, 0), color = hex("231B16") },
	{ name = "GlassRim", size = Vector3.new(0.14, 1.05, 1.05), offset = at(0.35, 0.65, -0.75) * ALONG_Z, color = hex("D4A93A"), material = M.Metal, shape = CYL },
	{ name = "GlassLens", size = Vector3.new(0.18, 0.78, 0.78), offset = at(0.35, 0.65, -0.75) * ALONG_Z, color = hex("B07CFF"), material = M.Glass, transparency = 0.25, shape = CYL },
	{ name = "Handle", size = Vector3.new(0.16, 0.82, 0.16), offset = at(0.75, 0.15, -0.75) * CFrame.Angles(0, 0, -0.65), color = hex("4E3420"), shape = CYL },
}

-- Сейф с кодовым колесом и золотой ключ.
local KEEPER: { Spec } = {
	{ name = "Body", size = Vector3.new(1.8, 1.85, 1.55), offset = at(0, 1.0, 0.1), color = hex("364152"), material = M.Metal },
	{ name = "Door", size = Vector3.new(1.52, 1.55, 0.14), offset = at(0, 1.0, -0.7), color = hex("4B586E"), material = M.Metal },
	{ name = "Trim", size = Vector3.new(1.88, 0.14, 1.62), offset = at(0, 1.94, 0.1), color = hex("D4A93A"), material = M.Metal },
	{ name = "Wheel", size = Vector3.new(0.16, 0.68, 0.68), offset = at(0, 1.05, -0.82) * ALONG_Z, color = hex("D4A93A"), material = M.Metal, shape = CYL },
	{ name = "Hub", size = Vector3.new(0.22, 0.26, 0.26), offset = at(0, 1.05, -0.84) * ALONG_Z, color = hex("23262E"), material = M.Metal, shape = CYL },
	{ name = "KeyRing", size = Vector3.new(0.08, 0.42, 0.42), offset = at(0.85, 0.8, -0.65) * ALONG_Z, color = hex("D6DCE4"), material = M.Metal, shape = CYL },
	{ name = "KeyBlade", size = Vector3.new(0.1, 0.68, 0.18), offset = at(0.85, 0.32, -0.65), color = hex("D4A93A"), material = M.Metal },
}

-- Картинка карточки класса.
function ClassModels.icon(role: string): Built
	if role == "Operator" then
		return WeaponModels.fromSpecs(ClassModels.Names.IconOperator, OPERATOR)
	elseif role == "Medic" then
		return WeaponModels.fromSpecs(ClassModels.Names.IconMedic, MEDIC)
	elseif role == "Scout" then
		return WeaponModels.fromSpecs(ClassModels.Names.IconScout, SCOUT)
	elseif role == "Detective" then
		return WeaponModels.fromSpecs(ClassModels.Names.IconDetective, DETECTIVE)
	elseif role == "Keeper" then
		return WeaponModels.fromSpecs(ClassModels.Names.IconKeeper, KEEPER)
	end
	return WeaponModels.fromSpecs(ClassModels.Names.IconPatrol, SNEAKER)
end

return ClassModels
