--!strict
-- Внешний вид скинов (этап 9, S7, решение 110): значки на грудь, палитры формы, стиль наручников.
-- Общий модуль для сервера (Uniform, CatchService) и клиента (ActionProps, SkinsWindow).

local Config = require(script.Parent:WaitForChild("Config"))

local SkinModels = {}

export type PartSpec = {
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
	reflectance: number?,
}

export type UniformPalette = {
	torso: Color3,
	torsoDark: Color3,
	arms: Color3,
	legs: Color3,
	trim: Color3,
}

export type HandcuffsStyle = {
	color: Color3,
	accent: Color3,
	material: Enum.Material,
	reflectance: number,
}

local DEFAULT_BADGE: { PartSpec } = {
	{ name = "Shield", size = Vector3.new(0.48, 0.52, 0.08), offset = CFrame.identity, color = Color3.fromHex("F5C542"), material = Enum.Material.Metal, reflectance = 0.35 },
	{ name = "Core", size = Vector3.new(0.34, 0.36, 0.09), offset = CFrame.new(0, 0, -0.01), color = Color3.fromHex("243B6B"), material = Enum.Material.SmoothPlastic },
	{ name = "Star", size = Vector3.new(0.18, 0.18, 0.1), offset = CFrame.new(0, 0.02, -0.02) * CFrame.Angles(0, 0, math.rad(45)), color = Color3.fromHex("FFE066"), material = Enum.Material.Neon },
}

local STAR_BADGE: { PartSpec } = {
	{ name = "Backing", size = Vector3.new(0.5, 0.5, 0.08), offset = CFrame.identity, color = Color3.fromHex("1E2A44"), material = Enum.Material.Metal, shape = Enum.PartType.Cylinder, reflectance = 0.25 },
	{ name = "StarA", size = Vector3.new(0.42, 0.42, 0.09), offset = CFrame.new(0, 0, -0.01), color = Color3.fromHex("FFE066"), material = Enum.Material.Metal, reflectance = 0.4 },
	{ name = "StarB", size = Vector3.new(0.42, 0.42, 0.09), offset = CFrame.new(0, 0, -0.01) * CFrame.Angles(0, 0, math.rad(45)), color = Color3.fromHex("FFE066"), material = Enum.Material.Metal, reflectance = 0.4 },
	{ name = "Gem", size = Vector3.new(0.16, 0.16, 0.11), offset = CFrame.new(0, 0, -0.02) * CFrame.Angles(0, 0, math.rad(45)), color = Color3.fromHex("3BC6C1"), material = Enum.Material.Neon },
}

local SHIELD_BADGE: { PartSpec } = {
	{ name = "Plate", size = Vector3.new(0.54, 0.62, 0.08), offset = CFrame.identity, color = Color3.fromHex("F5C542"), material = Enum.Material.Metal, reflectance = 0.4 },
	{ name = "Body", size = Vector3.new(0.42, 0.48, 0.09), offset = CFrame.new(0, 0.01, -0.01), color = Color3.fromHex("183868"), material = Enum.Material.SmoothPlastic },
	{ name = "CrossV", size = Vector3.new(0.1, 0.34, 0.1), offset = CFrame.new(0, 0.02, -0.015), color = Color3.fromHex("4FC3F7"), material = Enum.Material.Neon },
	{ name = "CrossH", size = Vector3.new(0.28, 0.1, 0.1), offset = CFrame.new(0, 0.06, -0.015), color = Color3.fromHex("4FC3F7"), material = Enum.Material.Neon },
	{ name = "Tip", size = Vector3.new(0.22, 0.22, 0.08), offset = CFrame.new(0, -0.22, 0) * CFrame.Angles(0, 0, math.rad(45)), color = Color3.fromHex("F5C542"), material = Enum.Material.Metal, reflectance = 0.4 },
}

local CROWN_BADGE: { PartSpec } = {
	{ name = "Backing", size = Vector3.new(0.58, 0.52, 0.08), offset = CFrame.identity, color = Color3.fromHex("5E1622"), material = Enum.Material.Metal, reflectance = 0.3 },
	{ name = "CrownBase", size = Vector3.new(0.46, 0.16, 0.1), offset = CFrame.new(0, -0.1, -0.015), color = Color3.fromHex("FFD23F"), material = Enum.Material.Metal, reflectance = 0.45 },
	{ name = "SpikeL", size = Vector3.new(0.11, 0.22, 0.1), offset = CFrame.new(-0.17, 0.08, -0.015) * CFrame.Angles(0, 0, 0.18), color = Color3.fromHex("FFD23F"), material = Enum.Material.Metal, reflectance = 0.45 },
	{ name = "SpikeM", size = Vector3.new(0.13, 0.28, 0.1), offset = CFrame.new(0, 0.11, -0.015), color = Color3.fromHex("FFD23F"), material = Enum.Material.Metal, reflectance = 0.45 },
	{ name = "SpikeR", size = Vector3.new(0.11, 0.22, 0.1), offset = CFrame.new(0.17, 0.08, -0.015) * CFrame.Angles(0, 0, -0.18), color = Color3.fromHex("FFD23F"), material = Enum.Material.Metal, reflectance = 0.45 },
	{ name = "Ruby", size = Vector3.new(0.12, 0.12, 0.11), offset = CFrame.new(0, -0.09, -0.025) * CFrame.Angles(0, 0, math.rad(45)), color = Color3.fromHex("FF4B5C"), material = Enum.Material.Neon },
}

local BADGE_STUBS: { [string]: { PartSpec } } = {
	[""] = DEFAULT_BADGE,
	Star = STAR_BADGE,
	Shield = SHIELD_BADGE,
	Crown = CROWN_BADGE,
}

function SkinModels.badgeStub(badgeId: any): { PartSpec }
	if typeof(badgeId) == "string" and BADGE_STUBS[badgeId] then
		return BADGE_STUBS[badgeId]
	end
	return DEFAULT_BADGE
end

function SkinModels.uniformPalette(uniformId: any): UniformPalette
	local items = Config.Skins.Uniform.Items :: { [string]: any }
	local spec = if typeof(uniformId) == "string" then items[uniformId] else nil
	if not spec then
		spec = items[Config.Skins.Uniform.Default]
	end
	return {
		torso = spec.Torso,
		torsoDark = spec.TorsoDark,
		arms = spec.Arms,
		legs = spec.Legs,
		trim = spec.Trim,
	}
end

function SkinModels.flashlightColor(flashlightId: any): Color3
	local items = Config.Skins.Flashlight.Items :: { [string]: any }
	local spec = if typeof(flashlightId) == "string" then items[flashlightId] else nil
	if spec and typeof(spec.Color) == "Color3" then
		return spec.Color
	end
	return Config.Flashlight.Color
end

function SkinModels.handcuffsStyle(cuffsId: any): HandcuffsStyle
	local items = Config.Skins.Handcuffs.Items :: { [string]: any }
	local spec = if typeof(cuffsId) == "string" then items[cuffsId] else nil
	if not spec then
		spec = items[Config.Skins.Handcuffs.Default]
	end
	return {
		color = spec.Color,
		accent = spec.Accent,
		material = spec.Material,
		reflectance = spec.Reflectance,
	}
end

function SkinModels.applyHandcuffsStyle(root: Instance, cuffsId: any)
	local style = SkinModels.handcuffsStyle(cuffsId)
	local function paint(part: BasePart)
		if part.Name == "CuffHub" then
			part.Color = style.accent
			part.Material = Enum.Material.Metal
			part.Reflectance = 0.1
		else
			part.Color = style.color
			part.Material = style.material
			part.Reflectance = style.reflectance
		end
	end
	if root:IsA("BasePart") then
		paint(root)
	end
	for _, desc in root:GetDescendants() do
		if desc:IsA("BasePart") then
			paint(desc)
		end
	end
end

return SkinModels
