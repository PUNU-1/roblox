--!strict
-- Ночная атмосфера музея на клиенте (этап 7, задание L2):
--   • мигающие лампы (дежурные NightLamp, напольные prop_floorlamp_01, люстры и потолочные);
--   • холодный голубой лунный свет и редкие пылинки из окон центра и стеклянных потолков;
--   • отключение мигания, пылинок и теней ламп при SettingLowGraphics = true.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))

local Phase = GameState.Phase
local Attr = GameState.Attr
local PlayerAttr = GameState.PlayerAttr
local FlickerCfg = Config.Lighting.Flicker
local MoonCfg = Config.Lighting.Moonlight

local localPlayer = Players.LocalPlayer
local rng = Random.new()

type FlickerLamp = {
	lights: { Light },
	parts: { BasePart },
	isDayLight: boolean,
	litMaterial: Enum.Material,
	busy: boolean,
}

type WindowGlass = {
	part: BasePart,
	dayColor: Color3,
}

local map = Workspace:WaitForChild(MapSchema.Root)

local moonlightFolder = Instance.new("Folder")
moonlightFolder.Name = "NightMoodMoonlight"
moonlightFolder.Parent = Workspace

local baseShadows: { [Light]: boolean } = {}
local lamps: { FlickerLamp } = {}
local registeredLights: { [Light]: boolean } = {}
local chandelierByCore: { [BasePart]: FlickerLamp } = {}
local moonLights: { SpotLight } = {}
local moonLightBase: { [SpotLight]: number } = {}
local moonTweens: { [SpotLight]: Tween } = {}
local dustEmitters: { ParticleEmitter } = {}
local windowGlasses: { WindowGlass } = {}
local processedSources: { [BasePart]: boolean } = {}
local connections: { RBXScriptConnection } = {}

local flickerGen = 0

local function isNight(): boolean
	return GameState.phase() == Phase.Night
end

local function isBlackout(): boolean
	return GameState.get(Attr.Blackout) == true
end

local function isLowGraphics(): boolean
	return localPlayer:GetAttribute(PlayerAttr.SettingLowGraphics) == true
end

local function randRange(minVal: number, maxVal: number): number
	return rng:NextNumber(minVal, maxVal)
end

local function makeAnchorPart(name: string, size: Vector3, cframe: CFrame): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Parent = moonlightFolder
	return part
end

local function addDustEmitter(parent: BasePart)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "MoonDust"
	-- Стандартная текстура ParticleEmitter (не переопределяем Texture)
	emitter.Color = ColorSequence.new(MoonCfg.Color)
	emitter.Size = NumberSequence.new(MoonCfg.DustSize)
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, MoonCfg.DustTransparency),
		NumberSequenceKeypoint.new(0.8, MoonCfg.DustTransparency),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(MoonCfg.DustLifetimeMin, MoonCfg.DustLifetimeMax)
	emitter.Speed = NumberRange.new(MoonCfg.DustSpeedMin, MoonCfg.DustSpeedMax)
	emitter.Rate = MoonCfg.DustRate
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.LightEmission = 0.4
	emitter.LightInfluence = 0.2
	emitter.Enabled = isNight() and not isLowGraphics()
	emitter.Parent = parent
	table.insert(dustEmitters, emitter)
end

local function buildWindowMoonlight(windowPart: BasePart)
	if processedSources[windowPart] then
		return
	end
	processedSources[windowPart] = true
	table.insert(windowGlasses, {
		part = windowPart,
		dayColor = windowPart.Color,
	})

	local beamCF = windowPart.CFrame
		* CFrame.new(0, 0, -0.5)
		* CFrame.Angles(math.rad(-MoonCfg.WindowTiltDegrees), 0, 0)
	local beamPart = makeAnchorPart("WindowMoonBeam", Vector3.new(0.5, 0.5, 0.5), beamCF)

	local spot = Instance.new("SpotLight")
	spot.Name = "MoonSpot"
	spot.Face = Enum.NormalId.Front
	spot.Color = MoonCfg.Color
	spot.Brightness = if isNight() then MoonCfg.WindowSpotBrightness else 0
	spot.Range = MoonCfg.WindowSpotRange
	spot.Angle = MoonCfg.WindowSpotAngle
	spot.Shadows = false
	spot.Enabled = isNight()
	spot.Parent = beamPart
	moonLightBase[spot] = MoonCfg.WindowSpotBrightness
	table.insert(moonLights, spot)

	local dustCF = windowPart.CFrame * CFrame.new(0, -5, -10)
	local dustBox = makeAnchorPart("WindowDustVolume", Vector3.new(5, 10, 14), dustCF)
	addDustEmitter(dustBox)
end

local function buildSkylightMoonlight(glass: BasePart)
	if processedSources[glass] then
		return
	end
	processedSources[glass] = true

	local isCenter = glass.Name == MapSchema.Skylight
	local offsets: { { number } } = if isCenter
		then { { -12, -12, 25 }, { 12, -12, -25 }, { -12, 12, 155 }, { 12, 12, -155 } }
		else { { -7, 0, 20 }, { 7, 0, -20 } }

	for _, offset in offsets do
		local beamCF = glass.CFrame
			* CFrame.new(offset[1], -glass.Size.Y / 2 - 0.6, offset[2])
			* CFrame.Angles(math.rad(MoonCfg.SkylightTiltDegrees), math.rad(offset[3]), 0)
		local beamPart = makeAnchorPart("SkylightMoonBeam", Vector3.new(0.5, 0.5, 0.5), beamCF)

		local spot = Instance.new("SpotLight")
		spot.Name = "MoonSpot"
		spot.Face = Enum.NormalId.Bottom
		spot.Color = MoonCfg.Color
		spot.Brightness = if isNight() then MoonCfg.SkylightSpotBrightness else 0
		spot.Range = MoonCfg.SkylightSpotRange
		spot.Angle = MoonCfg.SkylightSpotAngle
		spot.Shadows = false
		spot.Enabled = isNight()
		spot.Parent = beamPart
		moonLightBase[spot] = MoonCfg.SkylightSpotBrightness
		table.insert(moonLights, spot)
	end

	local dustHeight = 14
	local dustCF = glass.CFrame * CFrame.new(0, -glass.Size.Y / 2 - dustHeight * 0.65, 0)
	local dustSize = Vector3.new(math.max(8, glass.Size.X * 0.65), dustHeight, math.max(8, glass.Size.Z * 0.65))
	local dustBox = makeAnchorPart("SkylightDustVolume", dustSize, dustCF)
	addDustEmitter(dustBox)
end

local function findNearbyChandelierBulbs(core: BasePart): { BasePart }
	local parts: { BasePart } = {}
	local parent = core.Parent
	if not parent then
		return parts
	end
	local origin = core.Position
	for _, child in parent:GetChildren() do
		if child:IsA("BasePart") and child.Name == "Bulb" and (child.Position - origin).Magnitude <= 8.0 then
			table.insert(parts, child)
		end
	end
	return parts
end

local function registerLight(light: Light)
	if baseShadows[light] == nil then
		baseShadows[light] = light.Shadows
		if isLowGraphics() then
			light.Shadows = false
		end
	end

	if registeredLights[light] then
		return
	end

	local parent = light.Parent
	if not (parent and parent:IsA("BasePart")) then
		return
	end

	if parent:GetAttribute("NightLamp") == true then
		registeredLights[light] = true
		table.insert(lamps, {
			lights = { light },
			parts = { parent },
			isDayLight = false,
			litMaterial = parent.Material,
			busy = false,
		})
	elseif parent.Name == "Bulb" and parent.Parent and parent.Parent.Name == MapSchema.Models.FloorLamp then
		registeredLights[light] = true
		table.insert(lamps, {
			lights = { light },
			parts = { parent },
			isDayLight = true,
			litMaterial = Enum.Material.Neon,
			busy = false,
		})
	elseif parent.Name == "CeilingSpot" then
		registeredLights[light] = true
		table.insert(lamps, {
			lights = { light },
			parts = { parent },
			isDayLight = true,
			litMaterial = Enum.Material.Neon,
			busy = false,
		})
	elseif parent.Name == "ChandelierCore" then
		registeredLights[light] = true
		local entry: FlickerLamp = {
			lights = { light },
			parts = findNearbyChandelierBulbs(parent),
			isDayLight = true,
			litMaterial = Enum.Material.Neon,
			busy = false,
		}
		chandelierByCore[parent] = entry
		table.insert(lamps, entry)
	end
end

local function onMapDescendant(inst: Instance)
	if inst:IsA("Light") then
		registerLight(inst)
	elseif inst:IsA("BasePart") then
		if inst.Name == MapSchema.CenterWindow then
			buildWindowMoonlight(inst)
		elseif inst.Name == MapSchema.Skylight or inst.Name == "HallSkylight" then
			buildSkylightMoonlight(inst)
		elseif inst.Name == "Bulb" then
			for core, entry in chandelierByCore do
				if core.Parent == inst.Parent and (inst.Position - core.Position).Magnitude <= 8.0 then
					if not table.find(entry.parts, inst) then
						table.insert(entry.parts, inst)
					end
				end
			end
		end
	end
end

local function setLampLit(lamp: FlickerLamp, lit: boolean)
	for _, light in lamp.lights do
		if light.Parent then
			light.Enabled = lit
		end
	end
	for _, part in lamp.parts do
		if part.Parent then
			part.Material = if lit then lamp.litMaterial else Enum.Material.SmoothPlastic
		end
	end
end

local function flickerLamp(lamp: FlickerLamp, gen: number)
	if lamp.busy then
		return
	end
	lamp.busy = true
	local normalLit = not lamp.isDayLight
	local pulses = rng:NextInteger(FlickerCfg.MinPulses, FlickerCfg.MaxPulses)
	for _ = 1, pulses do
		if flickerGen ~= gen then
			break
		end
		setLampLit(lamp, not normalLit)
		task.wait(randRange(FlickerCfg.MinOffSeconds, FlickerCfg.MaxOffSeconds))
		if flickerGen ~= gen then
			break
		end
		setLampLit(lamp, normalLit)
		task.wait(randRange(FlickerCfg.MinOnSeconds, FlickerCfg.MaxOnSeconds))
	end
	-- Возвращаем точное состояние фазы (не включаем NightLamp в блэкаут и DayLight ночью)
	if lamp.isDayLight then
		setLampLit(lamp, GameState.phase() == Phase.Day)
	elseif not isBlackout() then
		setLampLit(lamp, true)
	end
	lamp.busy = false
end

local function refreshMood()
	local night = isNight()
	local low = isLowGraphics()
	local blackout = isBlackout()

	if not night or low or blackout then
		flickerGen += 1
	end

	local moonDuration = Config.Lighting.TransitionSeconds or Config.Lighting.AtmosphereTweenSeconds or 1.8
	local moonInfo = TweenInfo.new(moonDuration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	for _, spot in moonLights do
		if spot.Parent then
			if moonTweens[spot] then
				moonTweens[spot]:Cancel()
				moonTweens[spot] = nil
			end
			local baseBrightness = moonLightBase[spot] or spot.Brightness
			local targetBrightness = if night then baseBrightness else 0
			if night then
				spot.Enabled = true
			end
			local tween = TweenService:Create(spot, moonInfo, { Brightness = targetBrightness })
			moonTweens[spot] = tween
			tween.Completed:Connect(function()
				if moonTweens[spot] == tween then
					moonTweens[spot] = nil
				end
				if not night and not isNight() and spot.Parent then
					spot.Enabled = false
				end
			end)
			tween:Play()
		end
	end

	local showDust = night and not low
	for _, emitter in dustEmitters do
		if emitter.Parent then
			emitter.Enabled = showDust
		end
	end

	for _, win in windowGlasses do
		if win.part.Parent then
			win.part.Color = if night then MoonCfg.WindowGlassColor else win.dayColor
		end
	end

	for light, origShadow in baseShadows do
		if light.Parent then
			light.Shadows = if low then false else origShadow
		else
			baseShadows[light] = nil
		end
	end
end

for _, desc in map:GetDescendants() do
	onMapDescendant(desc)
end

table.insert(connections, map.DescendantAdded:Connect(onMapDescendant))
table.insert(connections, map.DescendantRemoving:Connect(function(inst: Instance)
	if inst:IsA("Light") then
		baseShadows[inst] = nil
		registeredLights[inst] = nil
	end
end))
table.insert(connections, Workspace:GetAttributeChangedSignal(Attr.Phase):Connect(refreshMood))
table.insert(connections, Workspace:GetAttributeChangedSignal(Attr.Blackout):Connect(refreshMood))
table.insert(connections, localPlayer:GetAttributeChangedSignal(PlayerAttr.SettingLowGraphics):Connect(refreshMood))

refreshMood()

local running = true
table.insert(connections, script.AncestryChanged:Connect(function(_, parent)
	if not parent then
		running = false
		flickerGen += 1
		for _, conn in connections do
			conn:Disconnect()
		end
		table.clear(connections)
		if moonlightFolder.Parent then
			moonlightFolder:Destroy()
		end
	end
end))

task.spawn(function()
	while running do
		task.wait(randRange(FlickerCfg.MinInterval, FlickerCfg.MaxInterval))
		if not running then
			break
		end
		if not isNight() or isLowGraphics() or isBlackout() then
			continue
		end

		local available: { FlickerLamp } = {}
		for _, lamp in lamps do
			if not lamp.busy and #lamp.lights > 0 and lamp.lights[1].Parent then
				table.insert(available, lamp)
			end
		end
		if #available == 0 then
			continue
		end

		local targetCount = math.min(#available, rng:NextInteger(FlickerCfg.MinLamps, FlickerCfg.MaxLamps))
		local gen = flickerGen
		for _ = 1, targetCount do
			local idx = rng:NextInteger(1, #available)
			local chosen = table.remove(available, idx)
			if chosen then
				task.spawn(flickerLamp, chosen, gen)
			end
		end
	end
end)

-- Storm event: occasional skylight & window lightning flash + distant thunder rumble
local SoundService = game:GetService("SoundService")
local Theme = require(script.Parent:WaitForChild("UI"):WaitForChild("Theme"))

-- Emergency red lamp pulse during last-second thief escape chase (Attr.Danger)
local origNightLampColors: { [Light]: Color3 } = {}
local dangerPulseActive = false

local function restoreDangerLamps()
	if not dangerPulseActive then
		return
	end
	dangerPulseActive = false
	for light, origColor in origNightLampColors do
		if light.Parent then
			light.Color = origColor
		end
	end
	table.clear(origNightLampColors)
end

task.spawn(function()
	local redAlert = Color3.fromRGB(255, 52, 52)
	local step = false
	while running do
		task.wait(0.32)
		if not running then
			break
		end
		if isNight() and not isBlackout() and not isLowGraphics() and GameState.get(Attr.Danger) == true then
			dangerPulseActive = true
			step = not step
			for _, lamp in lamps do
				if not lamp.isDayLight and not lamp.busy then
					for _, light in lamp.lights do
						if light.Parent then
							local baseColor = origNightLampColors[light]
							if not baseColor then
								local saved = light.Color
								origNightLampColors[light] = saved
								baseColor = saved
							end
							light.Color = if step then redAlert else baseColor
						end
					end
				end
			end
		else
			restoreDangerLamps()
		end
	end
end)

local function playThunder()
	if Config.Sounds.Smoke == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.Name = "StormThunder"
	sound.SoundId = Config.Sounds.Smoke
	sound.Volume = 0.42
	sound.PlaybackSpeed = randRange(0.26, 0.36)
	sound.Parent = SoundService
	Theme.bindEffects(sound)
	sound.Ended:Connect(function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
	sound:Play()
end

task.spawn(function()
	local flashColor = Color3.fromRGB(220, 240, 255)
	while running do
		local waitMin, waitMax = if isLowGraphics() then 14 else 7, if isLowGraphics() then 22 else 14
		task.wait(randRange(waitMin, waitMax))
		if not running then
			break
		end
		if not isNight() or isBlackout() or GameState.get(Attr.NightEvent) ~= "Storm" then
			continue
		end
		local savedBright: { [Light]: number } = {}
		local function pulse(on: boolean)
			for _, win in windowGlasses do
				if win.part.Parent then
					win.part.Color = if on then flashColor elseif isNight() then MoonCfg.WindowGlassColor else win.dayColor
				end
			end
			for _, spot in moonLights do
				if spot.Parent then
					if on then
						if savedBright[spot] == nil then
							savedBright[spot] = spot.Brightness
						end
						spot.Brightness = savedBright[spot] + 2.2
					elseif savedBright[spot] ~= nil then
						spot.Brightness = savedBright[spot]
					end
				end
			end
		end
		pulse(true)
		task.wait(0.07)
		pulse(false)
		if not isLowGraphics() then
			task.wait(0.08)
			pulse(true)
			task.wait(0.11)
			pulse(false)
		end
		task.delay(randRange(0.45, 0.95), playThunder)
	end
end)
