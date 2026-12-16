-- Единое блочное тело R15. Голова, лицо и аксессуары головы и шеи остаются личными.
-- Костюмы классов крепятся только к туловищу и конечностям.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))
local SkinModels = require(Shared:WaitForChild("SkinModels"))
local ModelLibrary = require(script.Parent:WaitForChild("ModelLibrary"))

local Outfits = require(Shared:WaitForChild("GuardOutfits"))
local Uniform = {}

type Stub = { ModelLibrary.StubPart }

local KIT_ATTR = "UniformKit" -- у деталей формы и костюма класса: снимаются при переодевании

local function hex(value: string): Color3
	return Color3.fromHex(value)
end

local C = {
	Navy = Config.Uniform.Torso,
	NavyDark = hex("141C30"),
	Gold = hex("F5C542"),
	Silver = hex("D6DCE4"),
	Black = hex("15171C"),
	Leather = hex("2A2320"),
	Brown = hex("6B4A2E"),
	BrownDark = hex("4E3420"),
	Lime = hex("D4F53C"), -- светоотражающие полосы патруля
	White = hex("F7F7F2"),
	Red = hex("E63946"),
	Yellow = hex("FFC21A"),
	YellowDark = hex("D99A0E"),
	Steel = hex("8D9BB2"),
	Screen = hex("4FC3F7"),
	K9 = hex("1C1F26"),
	K9Yellow = hex("FFD036"),
	Armor = hex("3A4F7A"), -- стально-синий: штурмовика не спутать с грабителем в чёрном жилете
	ArmorDark = hex("26344F"),
	Turquoise = hex("3BC6C1"),
}
Uniform.Colors = C

-- Всё, что носят на голове, остаётся (решение 55): шапки, волосы, очки, брови.
local HEAD_ACCESSORY_TYPES: { [string]: boolean } = {
	Hat = true,
	Neck = true,
	Hair = true,
	Face = true,
	Eyebrow = true,
	Eyelash = true,
}
-- У старых аксессуаров тип бывает Unknown — тогда смотрим, к чему он крепится
local HEAD_ATTACHMENTS: { [string]: boolean } = {
	HatAttachment = true,
	NeckAttachment = true,
	HairAttachment = true,
	FaceFrontAttachment = true,
	FaceCenterAttachment = true,
}

function Uniform.keepsAccessory(kind: Enum.AccessoryType): boolean
	return HEAD_ACCESSORY_TYPES[kind.Name] == true
end

local function isHeadAccessory(accessory: Accessory): boolean
	if Uniform.keepsAccessory(accessory.AccessoryType) then
		return true
	end
	local handle = accessory:FindFirstChild("Handle")
	if handle then
		for _, child in handle:GetChildren() do
			if child:IsA("Attachment") and HEAD_ATTACHMENTS[child.Name] then
				return true
			end
		end
	end
	return false
end

local function sizeOf(character: Model, partName: string): Vector3
	local part = character:FindFirstChild(partName)
	return if part and part:IsA("BasePart") then part.Size else Vector3.new(1, 1, 1)
end

-- Надеть деталь формы на часть тела (снимется при следующем переодевании).
local function wear(character: Model, partName: string, name: string, stub: Stub, offset: CFrame?): Instance?
	local prop = ModelLibrary.attachTo(character, partName, name, stub, offset or CFrame.identity)
	if prop then
		prop:SetAttribute(KIT_ATTR, true)
	end
	return prop
end

local function belt(character: Model, cuffsId: string)
	local l = sizeOf(character, "LowerTorso")
	local cuffs = SkinModels.handcuffsStyle(cuffsId)
	wear(character, "LowerTorso", "guard_belt_01", {
		{ name = "Belt", size = Vector3.new(l.X * 1.05, math.min(0.26, l.Y * 0.6), l.Z * 1.06), offset = CFrame.new(0, l.Y * 0.18, 0), color = C.Black, material = Enum.Material.Leather },
		{ name = "Buckle", size = Vector3.new(0.34, math.min(0.24, l.Y * 0.54), 0.07), offset = CFrame.new(0, l.Y * 0.18, -l.Z * 0.53 - 0.02), color = C.Silver, material = Enum.Material.Metal },
		{ name = "KeeperL", size = Vector3.new(0.08, math.min(0.28, l.Y * 0.64), 0.08), offset = CFrame.new(-0.24, l.Y * 0.18, -l.Z * 0.53 - 0.01), color = C.Black, material = Enum.Material.Leather },
		{ name = "KeeperR", size = Vector3.new(0.08, math.min(0.28, l.Y * 0.64), 0.08), offset = CFrame.new(0.24, l.Y * 0.18, -l.Z * 0.53 - 0.01), color = C.Black, material = Enum.Material.Leather },
		{ name = "Keys", size = Vector3.new(0.18, 0.26, 0.06), offset = CFrame.new(-l.X * 0.2, -l.Y * 0.2, -l.Z * 0.55), color = C.Silver, material = Enum.Material.Metal },
		{ name = "CuffPouch", size = Vector3.new(0.42, 0.42, 0.22), offset = CFrame.new(l.X * 0.24, -0.1, l.Z * 0.54), color = C.Black, material = Enum.Material.Leather },
		{ name = "CuffFlap", size = Vector3.new(0.44, 0.12, 0.24), offset = CFrame.new(l.X * 0.24, 0.08, l.Z * 0.54), color = C.Leather, material = Enum.Material.Leather },
		{ name = "CuffSnap", size = Vector3.new(0.08, 0.08, 0.04), offset = CFrame.new(l.X * 0.24, 0.04, l.Z * 0.66), color = cuffs.color, material = cuffs.material, reflectance = cuffs.reflectance },
		-- Видимые наручники сбоку на поясе (меняются скином Handcuffs в хабе и музее)
		{ name = "BeltCuffRingA", size = Vector3.new(0.06, 0.28, 0.28), offset = CFrame.new(l.X * 0.55, -l.Y * 0.22, -0.05), color = cuffs.color, material = cuffs.material, reflectance = cuffs.reflectance, shape = Enum.PartType.Cylinder },
		{ name = "BeltCuffHubA", size = Vector3.new(0.08, 0.16, 0.16), offset = CFrame.new(l.X * 0.55, -l.Y * 0.22, -0.05), color = cuffs.accent, material = Enum.Material.Metal, shape = Enum.PartType.Cylinder },
		{ name = "BeltCuffRingB", size = Vector3.new(0.06, 0.28, 0.28), offset = CFrame.new(l.X * 0.56, -l.Y * 0.48, 0.1), color = cuffs.color, material = cuffs.material, reflectance = cuffs.reflectance, shape = Enum.PartType.Cylinder },
		{ name = "BeltCuffHubB", size = Vector3.new(0.08, 0.16, 0.16), offset = CFrame.new(l.X * 0.56, -l.Y * 0.48, 0.1), color = cuffs.accent, material = Enum.Material.Metal, shape = Enum.PartType.Cylinder },
		{ name = "BeltCuffChain", size = Vector3.new(0.04, 0.18, 0.04), offset = CFrame.new(l.X * 0.55, -l.Y * 0.35, 0.03) * CFrame.Angles(0.5, 0, 0), color = cuffs.color, material = cuffs.material, reflectance = cuffs.reflectance },
		-- Этап 11, U6: рация слева (корпус, антенна, огонёк) и фонарь в кобуре справа спереди
		{ name = "Radio", size = Vector3.new(0.26, 0.44, 0.16), offset = CFrame.new(-l.X * 0.56, -0.02, -l.Z * 0.2), color = C.Black, material = Enum.Material.SmoothPlastic },
		{ name = "RadioFace", size = Vector3.new(0.2, 0.18, 0.04), offset = CFrame.new(-l.X * 0.56, 0.06, -l.Z * 0.2 - 0.09), color = hex("2F3A4A"), material = Enum.Material.Glass },
		{ name = "RadioAntenna", size = Vector3.new(0.05, 0.36, 0.05), offset = CFrame.new(-l.X * 0.56 - 0.06, 0.38, -l.Z * 0.2), color = C.Black, material = Enum.Material.Rubber },
		{ name = "RadioLed", size = Vector3.new(0.06, 0.06, 0.06), offset = CFrame.new(-l.X * 0.56 + 0.07, 0.22, -l.Z * 0.2 - 0.06), color = hex("3FE07A"), material = Enum.Material.Neon, shape = Enum.PartType.Ball },
		{ name = "TorchHolster", size = Vector3.new(0.2, 0.3, 0.2), offset = CFrame.new(l.X * 0.5, -0.06, -l.Z * 0.4), color = C.Leather, material = Enum.Material.Leather },
		{ name = "Torch", size = Vector3.new(0.5, 0.14, 0.14), offset = CFrame.new(l.X * 0.5, -0.2, -l.Z * 0.4) * CFrame.Angles(0, 0, math.pi / 2), color = C.Steel, material = Enum.Material.Metal, shape = Enum.PartType.Cylinder },
		{ name = "TorchHead", size = Vector3.new(0.14, 0.2, 0.2), offset = CFrame.new(l.X * 0.5, -0.46, -l.Z * 0.4) * CFrame.Angles(0, 0, math.pi / 2), color = C.Black, material = Enum.Material.Metal, shape = Enum.PartType.Cylinder },
	})
end

-- Этап 11, U6: чёрные ботинки охраны (у патруля — свои кроссовки).
local function undress(character: Model)
	for _, child in character:GetChildren() do
		if child:GetAttribute(KIT_ATTR) then
			child:Destroy()
		end
	end
end

-- Рубашка, ремень и костюм класса role. Персонаж может быть и копией игрока (Фальшивый охранник).
function Uniform.dressClass(character: Model, role: string, uniformId: string?, cuffsId: string?)
	undress(character)
	if not character:FindFirstChild("UpperTorso") then
		return -- не R15: на старом теле детали не встанут
	end
	local player = Players:GetPlayerFromCharacter(character)
	local resolvedUniform = uniformId or GameState.equippedSkin(player, "Uniform")
	local resolvedCuffs = cuffsId or GameState.equippedSkin(player, "Handcuffs")
	local custom = resolvedUniform ~= "" and resolvedUniform ~= "Navy"
	local palette = if custom then SkinModels.uniformPalette(resolvedUniform) else Outfits.palette(role)
	Uniform.applyBodyColors(character, palette)
	Outfits.build(role, character, palette)
	if role ~= GameState.Role.Technician then
		belt(character, resolvedCuffs)
	end
end

-- Значок охраны на груди (учитывает скин Badge игрока).
function Uniform.badge(character: Model, badgeId: string?)
	local existing = character:FindFirstChild(MapSchema.Models.GuardBadge)
	if existing then
		existing:Destroy()
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local player = Players:GetPlayerFromCharacter(character)
	local resolvedBadge = if badgeId ~= nil then badgeId else GameState.equippedSkin(player, "Badge")
	local create = if resolvedBadge ~= "" then ModelLibrary.stubAccessory else ModelLibrary.accessory
	local badge = create(MapSchema.Models.GuardBadge, SkinModels.badgeStub(resolvedBadge) :: any, "BodyFrontAttachment")
	local handle = badge:FindFirstChild("Handle")
	local attachment = handle and handle:FindFirstChild("BodyFrontAttachment")
	if attachment and attachment:IsA("Attachment") then
		attachment.CFrame = Outfits.badgeOffset:Inverse()
	end
	humanoid:AddAccessory(badge)
end

function Uniform.applyBodyColors(character: Model, palette: {torso: Color3, arms: Color3, legs: Color3})
	local bodyColors = character:FindFirstChildOfClass("BodyColors")
	if not bodyColors then
		bodyColors = Instance.new("BodyColors")
		local head = character:FindFirstChild("Head")
		if head and head:IsA("BasePart") then bodyColors.HeadColor3 = head.Color end
	end
	bodyColors.TorsoColor3 = palette.torso
	bodyColors.LeftArmColor3 = palette.arms
	bodyColors.RightArmColor3 = palette.arms
	bodyColors.LeftLegColor3 = palette.legs
	bodyColors.RightLegColor3 = palette.legs
	bodyColors.Parent = character
end

-- Меняем только тело в уже загруженном описании. Head, HeadScale, Face,
-- HeadColor, анимации лица и параметры личных аксессуаров остаются от Roblox.
local function dressSpawn(player: Player, character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or player.Character ~= character or character:GetAttribute("GuardDressing") then return end
	if humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		warn("Guard uniform requires Avatar Settings > R15")
		return
	end
	character:SetAttribute("GuardDressing", true)
	local ok, err = pcall(function()
		local look = humanoid:GetAppliedDescription()
		look.Torso, look.LeftArm, look.RightArm = 0, 0, 0
		look.LeftLeg, look.RightLeg = 0, 0
		look.HeightScale, look.WidthScale, look.DepthScale = 1, 1, 1
		look.BodyTypeScale, look.ProportionScale = 0, 0
		look.Shirt, look.Pants, look.GraphicTShirt = 0, 0, 0
		humanoid:ApplyDescriptionAsync(look)
		look:Destroy()
	end)
	if player.Character ~= character or not player.Parent then return end
	if not ok then warn("Unable to normalize guard body", err) end
	-- У старых аксессуаров тип Unknown, поэтому проверяем и точку крепления.
	for _, child in character:GetChildren() do
		if (child:IsA("Accessory") and not isHeadAccessory(child)) or child:IsA("Clothing") or child:IsA("ShirtGraphic") then
			child:Destroy()
		end
	end
	Uniform.badge(character)
	Uniform.dressClass(character, GameState.roleOf(player))
	character:SetAttribute("GuardDressed", true)
end

function Uniform.bindCharacter(player: Player): RBXScriptConnection
	local function spawnGuard(character: Model)
		task.defer(dressSpawn, player, character)
	end
	local connection = player.CharacterAppearanceLoaded:Connect(spawnGuard)
	if player.Character and player:HasAppearanceLoaded() then
		spawnGuard(player.Character)
	end
	return connection
end

-- Класс или скин игрока поменялись (карточки или окно SKINS) — переодеть текущего персонажа.
-- Возвращает подключение: отключить, когда игрок вышел.
function Uniform.watch(player: Player): RBXScriptConnection
	return player.AttributeChanged:Connect(function(attrName)
		local character = player.Character
		if not character or not character.Parent or not character:GetAttribute("GuardDressed") then
			return
		end
		if attrName == GameState.PlayerAttr.SkinUniform then
			Uniform.dressClass(character, GameState.roleOf(player))
		elseif attrName == GameState.PlayerAttr.SkinBadge then
			Uniform.badge(character)
		elseif attrName == GameState.PlayerAttr.Role or attrName == GameState.PlayerAttr.SkinHandcuffs then
			Uniform.dressClass(character, GameState.roleOf(player))
		end
	end)
end

return Uniform
