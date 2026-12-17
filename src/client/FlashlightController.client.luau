-- Фонарик (решения 57, 91). Ночью в залах темно; у каждого охранника на смене в начале ночи фонарик включён,
-- и его можно включать и выключать (клавиша V или пункт меню на телефоне), батарейки нет.
--  • Свой фонарик светит туда, куда смотришь (от первого лица — из камеры), с тенями.
--  • Фонарики других охранников тоже видно: свет из головы вперёд, только если у владельца FlashlightOn = true.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local SkinModels = require(Shared:WaitForChild("SkinModels"))
local UI = script.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local MobileMenu = require(UI:WaitForChild("MobileMenu"))

local PlayerAttr = GameState.PlayerAttr
local Settings = Config.Flashlight

local localPlayer = Players.LocalPlayer
local setFlashlightRemote = Remotes.get(Remotes.Names.SetFlashlight)
local LIGHT_NAME = "GuardFlashlight"

-- Щелчок фонарика (работает и если строка в Config.Sounds.FlashlightClick пустая)
local clickSound: Sound? = nil
if Config.Sounds.FlashlightClick ~= "" then
	local sound = Instance.new("Sound")
	sound.Name = "FlashlightClick"
	sound.SoundId = Config.Sounds.FlashlightClick
	sound.Volume = Config.Sounds.FlashlightClickVolume
	sound.Parent = SoundService
	Theme.bindEffects(sound)
	clickSound = sound
end

-- Свой фонарик: невидимая деталь у камеры, видна только этому игроку
local holder = Instance.new("Part")
holder.Name = "MyFlashlight"
holder.Size = Vector3.new(0.2, 0.2, 0.2)
holder.Transparency = 1
holder.Anchored = true
holder.CanCollide = false
holder.CanQuery = false
holder.CanTouch = false
holder.CastShadow = false

local ownLight = Instance.new("SpotLight")
ownLight.Face = Enum.NormalId.Front
ownLight.Range = Settings.Range
ownLight.Angle = Settings.Angle
ownLight.Brightness = Settings.Brightness
ownLight.Color = Settings.Color
ownLight.Shadows = true
ownLight.Enabled = false
ownLight.Parent = holder

local function onShift(player: Player): boolean
	return GameState.phase() == GameState.Phase.Night and player:GetAttribute(PlayerAttr.InRound) == true
end

local function isFlashlightOn(player: Player): boolean
	return player:GetAttribute(PlayerAttr.FlashlightOn) == true
end

local function viewingCameras(): boolean
	return localPlayer:GetAttribute(PlayerAttr.ViewingCameras) == true or localPlayer:GetAttribute(PlayerAttr.Spectating) == true
end

local function canToggle(): boolean
	return onShift(localPlayer) and not viewingCameras()
end

local function beamColor(player: Player): Color3
	return SkinModels.flashlightColor(GameState.equippedSkin(player, "Flashlight"))
end

-- Фонарик в голове охранника (для других игроков, и для себя — когда смотришь камеры)
local function headLight(player: Player): SpotLight?
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) then
		return nil
	end
	local light = head:FindFirstChild(LIGHT_NAME)
	if light and light:IsA("SpotLight") then
		return light
	end
	local created = Instance.new("SpotLight")
	created.Name = LIGHT_NAME
	created.Face = Enum.NormalId.Front
	created.Range = Settings.OthersRange
	created.Angle = Settings.Angle
	created.Brightness = Settings.OthersBrightness
	created.Color = beamColor(player)
	created.Shadows = false
	created.Enabled = false
	created.Parent = head
	return created
end

local function refreshHeadLights()
	for _, player in Players:GetPlayers() do
		local on = onShift(player) and isFlashlightOn(player)
		if player == localPlayer then
			-- Свой свет из головы нужен, только когда смотришь камеры (иначе светит камера)
			on = on and viewingCameras()
		end
		local light = if on then headLight(player) else nil
		if light then
			light.Color = beamColor(player)
			light.Enabled = true
		elseif not on then
			local character = player.Character
			local head = character and character:FindFirstChild("Head")
			local existing = head and head:FindFirstChild(LIGHT_NAME)
			if existing and existing:IsA("SpotLight") then
				existing.Enabled = false
			end
		end
	end
end

local lastToggleAt = 0
local function toggleFlashlight()
	if not canToggle() then
		return
	end
	local now = Workspace:GetServerTimeNow()
	if now - lastToggleAt < Settings.ToggleCooldown then
		return
	end
	lastToggleAt = now
	local nextOn = not isFlashlightOn(localPlayer)
	setFlashlightRemote:FireServer(nextOn)
	if clickSound then
		SoundService:PlayLocalSound(clickSound)
	end
end

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed or UserInputService:GetFocusedTextBox() ~= nil then
		return
	end
	if input.KeyCode == Config.Keys.Flashlight then
		toggleFlashlight()
	end
end)

-- Телефон (этап 8, блок Q): переключение фонарика пунктом в «Меню»
MobileMenu.add({
	id = "Flashlight",
	icon = "Flashlight",
	label = "FLASHLIGHT",
	order = 10,
	visible = canToggle,
	text = function(): string
		return if isFlashlightOn(localPlayer) then "LIGHT: ON" else "LIGHT: OFF"
	end,
	dim = function(): boolean
		return not isFlashlightOn(localPlayer)
	end,
	onActivated = toggleFlashlight,
})

localPlayer:GetAttributeChangedSignal(PlayerAttr.FlashlightOn):Connect(refreshHeadLights)

local accumulator = 0
RunService.Heartbeat:Connect(function(dt)
	accumulator += dt
	if accumulator < 0.25 then
		return
	end
	accumulator = 0
	refreshHeadLights()
end)

-- Свой фонарик каждый кадр идёт за камерой, чуть правее и ниже глаз — как в руке + мягкое покачивание при ходьбе
local bobPhase = 0
local bobAmount = 0
RunService:BindToRenderStep("Flashlight", Enum.RenderPriority.Camera.Value + 1, function(dt: number)
	local camera = Workspace.CurrentCamera
	local on = onShift(localPlayer) and isFlashlightOn(localPlayer) and not viewingCameras()
	ownLight.Enabled = on and camera ~= nil
	if not on or not camera then
		return
	end
	if holder.Parent ~= camera then
		holder.Parent = camera -- деталь внутри камеры видна только этому игроку
	end
	ownLight.Color = beamColor(localPlayer)

	local speedRatio = 0
	if localPlayer:GetAttribute(PlayerAttr.SettingLowGraphics) ~= true then
		local char = localPlayer.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local v = root.AssemblyLinearVelocity
			local flatSpeed = Vector2.new(v.X, v.Z).Magnitude
			if flatSpeed > 2 then
				speedRatio = math.clamp(flatSpeed / 16, 0, 1.15)
			end
		end
	end
	bobAmount += (speedRatio - bobAmount) * math.min(1, dt * 10)
	bobPhase += dt * (4.5 + bobAmount * 4.5)
	local bobOffset = CFrame.new(
		math.cos(bobPhase) * 0.032 * bobAmount,
		math.abs(math.sin(bobPhase)) * -0.028 * bobAmount,
		0
	)
	holder.CFrame = camera.CFrame * Settings.HandOffset * bobOffset
end)
