--!strict
-- Atmospheric cutscenes with strict anti-spam cooldowns and non-blocking banners for repeat events.
-- Scenes: Arrival (Shift start), Closing Time + CCTV (Night 1), Hall Unlock, First Blackout,
-- First Skylight Breach (Glazier), First Raid, Mastermind Boss, Morning Victory (N1 / every 5th),
-- and Defeat ("Nice Try" calling card + getaway van). Players can skip any scene via button or Space/E/Backspace.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UI = script.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))

local Cut = Config.Cutscenes
local Sounds = Config.Sounds
local PlayerAttr = GameState.PlayerAttr
local Phase = GameState.Phase

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

---------------------------------------------------------------- Cinema HUD, Tint & CCTV Overlay

local gui = Instance.new("ScreenGui")
gui.Name = "Cutscene"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 60
gui.Enabled = false
gui.Parent = playerGui

local bannerGui = Instance.new("ScreenGui")
bannerGui.Name = "CutsceneBanner"
bannerGui.IgnoreGuiInset = true
bannerGui.ResetOnSpawn = false
bannerGui.DisplayOrder = 45
bannerGui.Enabled = false
bannerGui.Parent = playerGui

local tintOverlay = Instance.new("Frame")
tintOverlay.Name = "TintOverlay"
tintOverlay.BackgroundColor3 = Color3.new(0, 0, 0)
tintOverlay.BackgroundTransparency = 1
tintOverlay.BorderSizePixel = 0
tintOverlay.Size = UDim2.fromScale(1, 1)
tintOverlay.ZIndex = 2
tintOverlay.Parent = gui

local cctvFrame = Instance.new("Frame")
cctvFrame.Name = "CctvOverlay"
cctvFrame.BackgroundColor3 = Color3.fromRGB(16, 48, 28)
cctvFrame.BackgroundTransparency = 0.78
cctvFrame.BorderSizePixel = 0
cctvFrame.Size = UDim2.fromScale(1, 1)
cctvFrame.ZIndex = 3
cctvFrame.Visible = false
cctvFrame.Parent = gui

for i = 1, 10 do
	local line = Instance.new("Frame")
	line.BackgroundColor3 = Color3.new(0, 0, 0)
	line.BackgroundTransparency = 0.78
	line.BorderSizePixel = 0
	line.Size = UDim2.new(1, 0, 0, 2)
	line.Position = UDim2.fromScale(0, (i - 0.5) / 10)
	line.ZIndex = 3
	line.Parent = cctvFrame
end

local function makeBracket(anchorX: number, anchorY: number, posX: number, posY: number, offX: number, offY: number)
	local h = Instance.new("Frame")
	h.BackgroundColor3 = Color3.fromRGB(185, 255, 200)
	h.BackgroundTransparency = 0.25
	h.BorderSizePixel = 0
	h.AnchorPoint = Vector2.new(anchorX, anchorY)
	h.Position = UDim2.new(posX, offX, posY, offY)
	h.Size = UDim2.fromOffset(36, 3)
	h.Parent = cctvFrame

	local v = Instance.new("Frame")
	v.BackgroundColor3 = Color3.fromRGB(185, 255, 200)
	v.BackgroundTransparency = 0.25
	v.BorderSizePixel = 0
	v.AnchorPoint = Vector2.new(anchorX, anchorY)
	v.Position = UDim2.new(posX, offX, posY, offY)
	v.Size = UDim2.fromOffset(3, 36)
	v.Parent = cctvFrame
end

makeBracket(0, 0, 0, 0, 28, 70)
makeBracket(1, 0, 1, 0, -28, 70)
makeBracket(0, 1, 0, 1, 28, -70)
makeBracket(1, 1, 1, 1, -28, -70)

local recDot = Instance.new("Frame")
recDot.Size = UDim2.fromOffset(14, 14)
recDot.Position = UDim2.new(0, 44, 0, 84)
recDot.BackgroundColor3 = Color3.fromRGB(255, 55, 55)
recDot.BorderSizePixel = 0
recDot.Parent = cctvFrame
local recCorner = Instance.new("UICorner")
recCorner.CornerRadius = UDim.new(1, 0)
recCorner.Parent = recDot

local recLabel = Instance.new("TextLabel")
recLabel.BackgroundTransparency = 1
recLabel.Position = UDim2.new(0, 66, 0, 78)
recLabel.Size = UDim2.fromOffset(180, 26)
recLabel.Font = Enum.Font.Code
recLabel.TextXAlignment = Enum.TextXAlignment.Left
recLabel.TextColor3 = Color3.fromRGB(215, 255, 220)
recLabel.TextSize = 20
recLabel.Text = "REC  00:00:02"
recLabel.Parent = cctvFrame

local camLabel = Instance.new("TextLabel")
camLabel.BackgroundTransparency = 1
camLabel.AnchorPoint = Vector2.new(1, 0)
camLabel.Position = UDim2.new(1, -44, 0, 78)
camLabel.Size = UDim2.fromOffset(340, 28)
camLabel.Font = Enum.Font.Code
camLabel.TextXAlignment = Enum.TextXAlignment.Right
camLabel.TextColor3 = Color3.fromRGB(215, 255, 220)
camLabel.TextSize = 20
camLabel.Text = "CAM 01  //  CENTER HALL"
camLabel.Parent = cctvFrame

local glitchFrame = Instance.new("Frame")
glitchFrame.Size = UDim2.fromScale(1, 1)
glitchFrame.BackgroundColor3 = Color3.fromRGB(14, 18, 22)
glitchFrame.BackgroundTransparency = 0.25
glitchFrame.BorderSizePixel = 0
glitchFrame.Visible = false
glitchFrame.ZIndex = 4
glitchFrame.Parent = cctvFrame

local glitchText = Instance.new("TextLabel")
glitchText.BackgroundTransparency = 1
glitchText.AnchorPoint = Vector2.new(0.5, 0.5)
glitchText.Position = UDim2.fromScale(0.5, 0.44)
glitchText.Size = UDim2.fromScale(0.6, 0.14)
glitchText.Font = Enum.Font.Code
glitchText.TextScaled = true
glitchText.TextColor3 = Color3.fromRGB(255, 75, 75)
glitchText.Text = "SIGNAL LOST  //  ERR 09"
glitchText.Parent = glitchFrame

local function bar(top: boolean): Frame
	local frame = Instance.new("Frame")
	frame.BackgroundColor3 = Color3.new(0, 0, 0)
	frame.BorderSizePixel = 0
	frame.AnchorPoint = Vector2.new(0, if top then 0 else 1)
	frame.Position = UDim2.fromScale(0, if top then 0 else 1)
	frame.Size = UDim2.fromScale(1, 0)
	frame.ZIndex = 4
	frame.Parent = gui
	return frame
end
local topBar, bottomBar = bar(true), bar(false)

local fade = Instance.new("Frame")
fade.BackgroundColor3 = Color3.new(0, 0, 0)
fade.BackgroundTransparency = 1
fade.BorderSizePixel = 0
fade.Size = UDim2.fromScale(1, 1)
fade.ZIndex = 6
fade.Parent = gui

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.AnchorPoint = Vector2.new(0.5, 0.5)
title.Position = UDim2.fromScale(0.5, 0.72)
title.Size = UDim2.fromScale(0.82, 0.11)
title.Font = Theme.Font
title.TextScaled = true
title.TextColor3 = Color3.new(1, 1, 1)
title.TextStrokeTransparency = 0
title.TextTransparency = 1
title.TextStrokeColor3 = Color3.fromRGB(16, 18, 32)
title.ZIndex = 5
title.Parent = gui
local titleSize = Instance.new("UITextSizeConstraint")
titleSize.MaxTextSize = 68
titleSize.Parent = title

local subtitle = Instance.new("TextLabel")
subtitle.BackgroundTransparency = 1
subtitle.AnchorPoint = Vector2.new(0.5, 0.5)
subtitle.Position = UDim2.fromScale(0.5, 0.805)
subtitle.Size = UDim2.fromScale(0.75, 0.045)
subtitle.Font = Theme.Font
subtitle.TextScaled = true
subtitle.TextColor3 = Color3.fromRGB(220, 228, 245)
subtitle.TextStrokeTransparency = 0.2
subtitle.TextTransparency = 1
subtitle.TextStrokeColor3 = Color3.fromRGB(12, 14, 24)
subtitle.ZIndex = 5
subtitle.Parent = gui
local subSize = Instance.new("UITextSizeConstraint")
subSize.MaxTextSize = 26
subSize.Parent = subtitle

local skip = Instance.new("TextButton")
skip.Name = "Skip"
skip.AnchorPoint = Vector2.new(1, 1)
skip.Position = UDim2.new(1, -18, 1, -12)
skip.Size = UDim2.fromOffset(164, 42)
skip.BackgroundColor3 = Color3.fromRGB(26, 30, 48)
skip.BackgroundTransparency = 0.15
skip.Text = "SKIP [SPACE] ▶"
skip.TextColor3 = Color3.new(1, 1, 1)
skip.Font = Theme.Font
skip.TextSize = 18
skip.AutoButtonColor = true
skip.Modal = true
skip.ZIndex = 7
skip.Parent = gui
local skipCorner = Instance.new("UICorner")
skipCorner.CornerRadius = UDim.new(0, 10)
skipCorner.Parent = skip
local skipStroke = Instance.new("UIStroke")
skipStroke.Thickness = 2
skipStroke.Color = Color3.fromRGB(255, 214, 64)
skipStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
skipStroke.Parent = skip

-- Lightweight non-blocking banner (used on repeat Nights / Blackouts / cooldown-skipped minor events)
local lightBannerTitle = Instance.new("TextLabel")
lightBannerTitle.BackgroundTransparency = 1
lightBannerTitle.AnchorPoint = Vector2.new(0.5, 0.5)
lightBannerTitle.Position = UDim2.fromScale(0.5, 0.18)
lightBannerTitle.Size = UDim2.fromScale(0.75, 0.08)
lightBannerTitle.Font = Theme.Font
lightBannerTitle.TextScaled = true
lightBannerTitle.TextStrokeTransparency = 0
lightBannerTitle.TextTransparency = 1
lightBannerTitle.Parent = bannerGui

local lightBannerSub = Instance.new("TextLabel")
lightBannerSub.BackgroundTransparency = 1
lightBannerSub.AnchorPoint = Vector2.new(0.5, 0.5)
lightBannerSub.Position = UDim2.fromScale(0.5, 0.235)
lightBannerSub.Size = UDim2.fromScale(0.7, 0.036)
lightBannerSub.Font = Theme.Font
lightBannerSub.TextScaled = true
lightBannerSub.TextColor3 = Color3.fromRGB(230, 236, 250)
lightBannerSub.TextStrokeTransparency = 0.2
lightBannerSub.TextTransparency = 1
lightBannerSub.Parent = bannerGui

local activeSounds: { Sound } = {}

local function playSfx(soundId: string?, volume: number?, speed: number?)
	if not soundId or soundId == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = soundId
	sound.Volume = volume or 0.45
	sound.PlaybackSpeed = speed or 1
	sound.Parent = SoundService
	Theme.bindEffects(sound)
	table.insert(activeSounds, sound)
	sound.Ended:Connect(function()
		local idx = table.find(activeSounds, sound)
		if idx then
			table.remove(activeSounds, idx)
		end
		if sound.Parent then
			sound:Destroy()
		end
	end)
	sound:Play()
end

local function clearSounds()
	for _, s in activeSounds do
		if s.Parent then
			s:Stop()
			s:Destroy()
		end
	end
	table.clear(activeSounds)
end

local function showTitle(text: string, color: Color3?, subText: string?)
	title.Text = text
	title.TextColor3 = color or Color3.new(1, 1, 1)
	title.TextTransparency = 1
	title.Size = UDim2.fromScale(0.92, 0.13)
	TweenService:Create(title, TweenInfo.new(0.32, Enum.EasingStyle.Back), { TextTransparency = 0, Size = UDim2.fromScale(0.82, 0.11) }):Play()

	if subText and subText ~= "" then
		subtitle.Text = subText
		subtitle.TextTransparency = 1
		TweenService:Create(subtitle, TweenInfo.new(0.4, Enum.EasingStyle.Quad), { TextTransparency = 0.05 }):Play()
	else
		subtitle.TextTransparency = 1
	end
end

local function hideTitle()
	TweenService:Create(title, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
	TweenService:Create(subtitle, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
end

local function flash(seconds: number)
	fade.BackgroundTransparency = 0
	TweenService:Create(fade, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { BackgroundTransparency = 1 }):Play()
end

local bannerToken = 0
local function playLightBanner(mainText: string, subText: string, color: Color3, soundId: string?)
	if not Cut.Enabled or localPlayer:GetAttribute(PlayerAttr.InRound) ~= true then
		return
	end
	bannerToken += 1
	local myBanner = bannerToken
	lightBannerTitle.Text = mainText
	lightBannerTitle.TextColor3 = color
	lightBannerTitle.TextTransparency = 1
	lightBannerSub.Text = subText
	lightBannerSub.TextTransparency = 1
	bannerGui.Enabled = true
	if soundId then
		playSfx(soundId, 0.35, 1)
	end
	TweenService:Create(lightBannerTitle, TweenInfo.new(0.28, Enum.EasingStyle.Quad), { TextTransparency = 0 }):Play()
	TweenService:Create(lightBannerSub, TweenInfo.new(0.32, Enum.EasingStyle.Quad), { TextTransparency = 0.1 }):Play()
	task.delay(1.45, function()
		if bannerToken ~= myBanner then
			return
		end
		TweenService:Create(lightBannerTitle, TweenInfo.new(0.45), { TextTransparency = 1 }):Play()
		TweenService:Create(lightBannerSub, TweenInfo.new(0.45), { TextTransparency = 1 }):Play()
		task.delay(0.48, function()
			if bannerToken == myBanner then
				bannerGui.Enabled = false
			end
		end)
	end)
end

---------------------------------------------------------------- Camera & Shot Playback Engine

local controls: any = nil
task.spawn(function()
	local ok, module = pcall(function()
		return require(localPlayer:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: ModuleScript) :: any
	end)
	if ok and module then
		controls = module:GetControls()
	end
end)

local function canPlay(allowResults: boolean?): boolean
	local phase = GameState.phase()
	local validPhase = phase == Phase.Day or phase == Phase.Night or (allowResults == true and phase == Phase.Results)
	local blockedByState = localPlayer:GetAttribute(PlayerAttr.ViewingCameras) == true
		or localPlayer:GetAttribute(PlayerAttr.Spectating) == true
		or (not allowResults and localPlayer:GetAttribute(PlayerAttr.Downed) == true)
	return Cut.Enabled
		and localPlayer:GetAttribute(PlayerAttr.InRound) == true
		and validPhase
		and not blockedByState
end

local function headCFrame(): CFrame?
	local character = localPlayer.Character
	local head = character and character:FindFirstChild("Head")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (head and head:IsA("BasePart") and root and root:IsA("BasePart")) then
		return nil
	end
	return CFrame.new(head.Position + Vector3.new(0, 0.3, 0)) * root.CFrame.Rotation
end

type CctvShot = {
	cam: string,
	label: string,
	glitch: boolean?,
}

type Shot = {
	from: CFrame | (() -> CFrame?),
	to: CFrame | (() -> CFrame?),
	seconds: number,
	cut: boolean?,
	fovFrom: number?,
	fovTo: number?,
	shake: number?,
	cctv: CctvShot?,
	tint: Color3?,
	tintAlpha: number?,
	start: (() -> ())?,
}

type Scene = {
	shots: { Shot },
	update: ((t: number) -> ())?,
	cleanup: (() -> ())?,
}

type PlayOptions = {
	allowResults: boolean?,
	bypassCooldown: boolean?,
}

local playing: { token: number, scene: Scene, allowResults: boolean }? = nil
local token = 0
local lastCutsceneEndedAt = -100
local hiddenGuis: { ScreenGui } = {}
local savedFov = 70

local function resolve(value: CFrame | (() -> CFrame?)): CFrame?
	if typeof(value) == "CFrame" then
		return value
	end
	return (value :: () -> CFrame?)()
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function stop()
	local current = playing
	if not current then
		return
	end
	playing = nil
	lastCutsceneEndedAt = os.clock()
	RunService:UnbindFromRenderStep("Cutscene")
	clearSounds()
	if current.scene.cleanup then
		pcall(current.scene.cleanup)
	end
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = savedFov
		local character = localPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			camera.CameraSubject = humanoid
		end
	end
	if controls then
		controls:Enable()
	end
	for _, other in hiddenGuis do
		if other.Parent then
			other.Enabled = true
		end
	end
	table.clear(hiddenGuis)
	cctvFrame.Visible = false
	glitchFrame.Visible = false
	tintOverlay.BackgroundTransparency = 1
	TweenService:Create(topBar, TweenInfo.new(0.25), { Size = UDim2.fromScale(1, 0) }):Play()
	TweenService:Create(bottomBar, TweenInfo.new(0.25), { Size = UDim2.fromScale(1, 0) }):Play()
	title.TextTransparency = 1
	subtitle.TextTransparency = 1
	task.delay(0.26, function()
		if not playing then
			gui.Enabled = false
		end
	end)
end

skip.Activated:Connect(stop)

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if not playing then
		return
	end
	if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.Backspace or (not gameProcessed and input.KeyCode == Enum.KeyCode.E) then
		stop()
	end
end)

local function isOnCooldown(): boolean
	return (os.clock() - lastCutsceneEndedAt) < (Cut.CooldownSeconds or 18)
end

local function play(scene: Scene, options: PlayOptions?): boolean
	local allowResults = if options then options.allowResults == true else false
	local bypassCooldown = if options then options.bypassCooldown == true else false
	if playing or not canPlay(allowResults) or (not bypassCooldown and isOnCooldown()) then
		if scene.cleanup then
			scene.cleanup()
		end
		return false
	end
	local camera = Workspace.CurrentCamera
	if not camera then
		if scene.cleanup then
			scene.cleanup()
		end
		return false
	end
	token += 1
	local myToken = token
	playing = { token = myToken, scene = scene, allowResults = allowResults }
	savedFov = camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = scene.shots[1].fovFrom or Cut.Fov
	if controls then
		controls:Disable()
	end
	for _, other in playerGui:GetChildren() do
		if other:IsA("ScreenGui") and other ~= gui and other ~= bannerGui and other.Enabled then
			other.Enabled = false
			table.insert(hiddenGuis, other)
		end
	end
	bannerGui.Enabled = false
	gui.Enabled = true
	title.TextTransparency = 1
	subtitle.TextTransparency = 1
	tintOverlay.BackgroundTransparency = 1
	topBar.Size = UDim2.fromScale(1, 0)
	bottomBar.Size = UDim2.fromScale(1, 0)
	TweenService:Create(topBar, TweenInfo.new(0.28), { Size = UDim2.fromScale(1, Cut.BarScale) }):Play()
	TweenService:Create(bottomBar, TweenInfo.new(0.28), { Size = UDim2.fromScale(1, Cut.BarScale) }):Play()

	local started = os.clock()
	local index = 0
	local shotStart = started
	local fromCf: CFrame = camera.CFrame
	local function beginShot(i: number)
		index = i
		shotStart = if i == 1 then started else shotStart + scene.shots[i - 1].seconds
		local shot = scene.shots[i]
		fromCf = resolve(shot.from) or camera.CFrame
		if shot.cctv then
			cctvFrame.Visible = true
			camLabel.Text = ("%s  //  %s"):format(shot.cctv.cam, shot.cctv.label)
			glitchFrame.Visible = shot.cctv.glitch == true
		else
			cctvFrame.Visible = false
			glitchFrame.Visible = false
		end
		if shot.tint then
			tintOverlay.BackgroundColor3 = shot.tint
			TweenService:Create(tintOverlay, TweenInfo.new(0.25), { BackgroundTransparency = shot.tintAlpha or 0.78 }):Play()
		else
			TweenService:Create(tintOverlay, TweenInfo.new(0.25), { BackgroundTransparency = 1 }):Play()
		end
		if shot.cut then
			flash(0.32)
		end
		if shot.start then
			shot.start()
		end
	end
	beginShot(1)
	RunService:BindToRenderStep("Cutscene", Enum.RenderPriority.Camera.Value + 2, function()
		local current = playing
		if not current or current.token ~= myToken then
			return
		end
		if not canPlay(current.allowResults) then
			stop()
			return
		end
		local now = os.clock()
		local shot = scene.shots[index]
		local k = (now - shotStart) / shot.seconds
		while k >= 1 do
			if index >= #scene.shots then
				stop()
				return
			end
			beginShot(index + 1)
			shot = scene.shots[index]
			k = (now - shotStart) / shot.seconds
		end
		local alpha = smooth(k)
		local toCf = resolve(shot.to) or fromCf
		local baseCf = fromCf:Lerp(toCf, alpha)
		local shakeAmp = (shot.shake or 0) * math.max(0, 1 - k * 0.7)
		if shakeAmp > 0.001 then
			baseCf *= CFrame.new(math.sin(now * 43) * shakeAmp, math.cos(now * 37) * shakeAmp * 0.8, 0)
		end
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = baseCf
		local f0 = shot.fovFrom or Cut.Fov
		local f1 = shot.fovTo or f0
		camera.FieldOfView = f0 + (f1 - f0) * alpha
		if cctvFrame.Visible then
			local elapsed = math.floor(now - started)
			recDot.Visible = math.floor(now * 2.5) % 2 == 0
			recLabel.Text = ("REC  00:%02d:%02d"):format(math.floor(elapsed / 60), elapsed % 60)
		end
		if scene.update then
			scene.update(now - started)
		end
	end)
	return true
end

---------------------------------------------------------------- Props & Avatar Clone Helpers

local fxFolder = Workspace:FindFirstChild("LocalFx") or Instance.new("Folder")
fxFolder.Name = "LocalFx"
fxFolder.Parent = Workspace

local function block(parent: Instance, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	if shape then
		part.Shape = shape
	end
	part.Parent = parent
	return part
end

type Van = {
	model: Model,
	wheels: { { part: BasePart, offset: CFrame } },
	sliding: { { part: BasePart, offset: CFrame } },
	red: BasePart,
	blue: BasePart,
	smoke: ParticleEmitter,
	parts: { { part: BasePart, offset: CFrame } },
}

local function buildVan(isDarkGetaway: boolean?): Van
	local model = Instance.new("Model")
	model.Name = if isDarkGetaway then "GetawayVan" else "CutsceneVan"
	local bodyColor = if isDarkGetaway then Color3.fromRGB(24, 26, 34) else Color3.fromRGB(240, 242, 246)
	local navy = if isDarkGetaway then Color3.fromRGB(45, 22, 26) else Color3.fromRGB(30, 50, 112)
	local dark = Color3.fromRGB(28, 30, 36)
	local glass = Color3.fromRGB(22, 32, 48)
	local parts: { { part: BasePart, offset: CFrame } } = {}
	local function add(size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
		local part = block(model, size, offset, color, material, shape)
		table.insert(parts, { part = part :: BasePart, offset = offset })
		return part
	end
	local function wedge(size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?): WedgePart
		local part = Instance.new("WedgePart")
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
		part.Size, part.CFrame, part.Color = size, offset, color
		part.Material = material or Enum.Material.SmoothPlastic
		part.Parent = model
		table.insert(parts, { part = part :: BasePart, offset = offset })
		return part
	end

	local body = add(Vector3.new(6, 4.2, 12.6), CFrame.new(0, 3.55, 0.3), bodyColor)
	model.PrimaryPart = body
	add(Vector3.new(6, 2.3, 1.9), CFrame.new(0, 2.6, -6.95), bodyColor)
	wedge(Vector3.new(5.9, 1.9, 1.9), CFrame.new(0, 4.7, -6.95), glass, Enum.Material.Glass)
	add(Vector3.new(6.06, 0.7, 12.66), CFrame.new(0, 3, 0.3), navy)
	add(Vector3.new(6.06, 0.7, 1.96), CFrame.new(0, 3, -6.95), navy)
	for _, side in { -1, 1 } do
		add(Vector3.new(0.1, 1.1, 2.6), CFrame.new(side * 3.02, 4.75, -4.6), glass, Enum.Material.Glass)
		add(Vector3.new(0.1, 1.1, 3.4), CFrame.new(side * 3.02, 4.75, 4.2), glass, Enum.Material.Glass)
		add(Vector3.new(0.45, 0.55, 0.4), CFrame.new(side * 3.3, 4.2, -5.75), dark)
		add(Vector3.new(1, 0.55, 0.12), CFrame.new(side * 2.25, 2.95, -7.93), Color3.fromRGB(255, 244, 214), Enum.Material.Neon)
		add(Vector3.new(0.6, 1, 0.12), CFrame.new(side * 2.55, 3.5, 6.63), Color3.fromRGB(235, 36, 36), Enum.Material.Neon)
	end
	add(Vector3.new(3.2, 0.9, 0.1), CFrame.new(0, 2.6, -7.93), dark)
	add(Vector3.new(6.2, 0.7, 0.5), CFrame.new(0, 1.65, -8), dark)
	add(Vector3.new(6.2, 0.7, 0.5), CFrame.new(0, 1.65, 6.75), dark)
	add(Vector3.new(5.9, 1.4, 0.08), CFrame.new(0, 4.6, 6.62), glass, Enum.Material.Glass)
	add(Vector3.new(3.6, 0.35, 1), CFrame.new(0, 5.82, -4.6), dark)
	local red = add(Vector3.new(1.6, 0.45, 0.9), CFrame.new(-0.9, 6.1, -4.6), Color3.fromRGB(255, 40, 40), Enum.Material.Neon)
	local blue = add(Vector3.new(1.6, 0.45, 0.9), CFrame.new(0.9, 6.1, -4.6), Color3.fromRGB(40, 100, 255), Enum.Material.Neon)
	for _, lamp in { red, blue } do
		if isDarkGetaway then
			lamp.Transparency = 1
		else
			local light = Instance.new("PointLight")
			light.Color, light.Range, light.Brightness = lamp.Color, 14, 2
			light.Parent = lamp
		end
	end
	local sliding = {
		{ part = block(model, Vector3.new(0.12, 3.5, 3.6), CFrame.new(3.07, 3.4, 0.2), bodyColor) :: BasePart, offset = CFrame.new(3.07, 3.4, 0.2) },
		{ part = block(model, Vector3.new(0.14, 0.7, 3.6), CFrame.new(3.08, 3, 0.2), navy) :: BasePart, offset = CFrame.new(3.08, 3, 0.2) },
	}
	local wheels: { { part: BasePart, offset: CFrame } } = {}
	for _, x in { -2.95, 2.95 } do
		for _, z in { -4.1, 4 } do
			local tire = block(model, Vector3.new(0.9, 2.5, 2.5), CFrame.new(x, 1.25, z), dark, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
			table.insert(wheels, { part = tire :: BasePart, offset = CFrame.new(x, 1.25, z) })
			local cap = block(model, Vector3.new(0.2, 1.3, 1.3), CFrame.new(x + math.sign(x) * 0.45, 1.25, z), Color3.fromRGB(200, 204, 212), Enum.Material.Metal, Enum.PartType.Cylinder)
			table.insert(wheels, { part = cap :: BasePart, offset = CFrame.new(x + math.sign(x) * 0.45, 1.25, z) })
			add(Vector3.new(1, 0.5, 3), CFrame.new(x, 2.7, z), dark)
		end
	end
	if not isDarkGetaway then
		for _, face in { Enum.NormalId.Right, Enum.NormalId.Left } do
			local sign = Instance.new("SurfaceGui")
			sign.Face = face
			sign.LightInfluence = 0.4
			sign.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			sign.PixelsPerStud = 30
			sign.Parent = body
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.AnchorPoint = Vector2.new(0.5, 0)
			label.Position = UDim2.fromScale(0.5, 0.52)
			label.Size = UDim2.fromScale(0.62, 0.17)
			label.Text = "MUSEUM SECURITY"
			label.TextScaled = true
			label.Font = Theme.Font
			label.TextColor3 = navy
			label.Parent = sign
		end
	end
	local exhaust = add(Vector3.new(0.4, 0.4, 0.4), CFrame.new(-1.8, 0.6, 6.8), dark)
	exhaust.Transparency = 1
	local smoke = Instance.new("ParticleEmitter")
	smoke.Color = ColorSequence.new(Color3.fromRGB(215, 220, 230))
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 2.8) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
	smoke.Lifetime = NumberRange.new(0.5, 0.9)
	smoke.Speed = NumberRange.new(3, 6)
	smoke.EmissionDirection = Enum.NormalId.Back
	smoke.Rate = 0
	smoke.Parent = exhaust

	local headlight = Instance.new("SpotLight")
	headlight.Face = Enum.NormalId.Front
	headlight.Angle, headlight.Range, headlight.Brightness = 70, 36, 2.5
	headlight.Color = Color3.fromRGB(255, 240, 210)
	headlight.Parent = body

	model.Parent = fxFolder
	return { model = model, wheels = wheels, sliding = sliding, red = red, blue = blue, smoke = smoke, parts = parts }
end

local function placeVan(van: Van, pivot: CFrame, spin: number, tilt: number, bob: number, open: number, flashClock: number, darkLightBar: boolean?)
	local bodyCf = pivot * CFrame.new(0, bob, 0) * CFrame.new(0, 1.4, -4) * CFrame.Angles(tilt, 0, 0) * CFrame.new(0, -1.4, 4)
	for _, item in van.parts do
		item.part.CFrame = bodyCf * item.offset
	end
	local slide = CFrame.new(0.18 * math.min(open * 4, 1), 0, 3.5 * open)
	for _, item in van.sliding do
		item.part.CFrame = bodyCf * item.offset * slide
	end
	for _, wheel in van.wheels do
		wheel.part.CFrame = pivot * wheel.offset * CFrame.Angles(spin, 0, 0)
	end
	if darkLightBar then
		return
	end
	local on = math.floor(flashClock * 4) % 2 == 0
	van.red.Transparency = if on then 0 else 0.7
	van.blue.Transparency = if on then 0.7 else 0
	local redLight = van.red:FindFirstChildOfClass("PointLight")
	local blueLight = van.blue:FindFirstChildOfClass("PointLight")
	if redLight and blueLight then
		redLight.Enabled, blueLight.Enabled = on, not on
	end
end

type Walker = { model: Model, root: BasePart, track: AnimationTrack?, heightScale: number, height: number }
local DEFAULT_WALK = "rbxassetid://507777826"
local function cloneGuard(character: Model): Walker?
	local walkId = DEFAULT_WALK
	local animate = character:FindFirstChild("Animate")
	local walkFolder = animate and animate:FindFirstChild("walk")
	local walkAnim = walkFolder and walkFolder:FindFirstChildOfClass("Animation")
	if walkAnim and walkAnim.AnimationId ~= "" then
		walkId = walkAnim.AnimationId
	end
	local wasArchivable = character.Archivable
	character.Archivable = true
	local ok, copy = pcall(function()
		return character:Clone()
	end)
	character.Archivable = wasArchivable
	if not ok or not copy then
		return nil
	end
	local model = copy :: Model
	for _, item in model:GetDescendants() do
		if item:IsA("BaseScript") or item:IsA("ProximityPrompt") or item:IsA("BillboardGui") or item:IsA("Sound") or item:IsA("Tool") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.Anchored = false
			item.LocalTransparencyModifier = 0
		elseif item:IsA("Motor6D") then
			item.Transform = CFrame.identity
		end
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and humanoid) then
		model:Destroy()
		return nil
	end
	root.Anchored = true
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.EvaluateStateMachine = false
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = humanoid
	model:PivotTo(CFrame.new(0, -500, 0))
	model.Parent = fxFolder
	local track: AnimationTrack? = nil
	local animation = Instance.new("Animation")
	animation.AnimationId = walkId
	local loaded, result = pcall(function()
		return animator:LoadAnimation(animation)
	end)
	if loaded and result then
		track = result
		result.Looped = true
		result.Priority = Enum.AnimationPriority.Movement
	end
	local heightScale = math.max(0.5, humanoid.HipHeight / 2)
	return { model = model, root = root, track = track, heightScale = heightScale, height = humanoid.HipHeight + root.Size.Y / 2 }
end

local function collectTeamWalkers(): { Walker }
	local list: { Walker } = {}
	for _, player in Players:GetPlayers() do
		if #list >= 5 then
			break
		end
		if player:GetAttribute(PlayerAttr.InRound) == true and player.Character then
			local w = cloneGuard(player.Character :: Model)
			if w then
				table.insert(list, w)
			end
		end
	end
	return list
end

local function findMapObject(folderName: string?, targetName: string): BasePart?
	local map = Workspace:FindFirstChild(MapSchema.Root)
	if not map then
		return nil
	end
	local root: Instance = if folderName then (map:FindFirstChild(folderName) or map) else map
	local inst = root:FindFirstChild(targetName, true)
	if inst and inst:IsA("BasePart") then
		return inst
	elseif inst and inst:IsA("Model") then
		return inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

---------------------------------------------------------------- 1. Arrival Scene (Shift Start)

local function alongPath(points: { Vector3 }, distance: number): (Vector3, Vector3, boolean)
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local length = (b - a).Magnitude
		if distance <= length or i == #points - 1 then
			local k = if length > 0 then math.clamp(distance / length, 0, 1) else 1
			return a:Lerp(b, k), (b - a).Unit, distance >= length and i == #points - 1
		end
		distance -= length
	end
	return points[#points], Vector3.new(0, 0, -1), true
end

local function arrivalScene(): Scene
	local A = Cut.Arrival
	local door = Vector3.new(0, 0, A.DoorZ)
	local function vanAt(x: number): CFrame
		return CFrame.lookAt(Vector3.new(x, 0, A.RoadZ), Vector3.new(x - 1, 0, A.RoadZ))
	end
	local parkCf = vanAt(A.ParkX)
	local van = buildVan(false)
	local road = block(fxFolder, Vector3.new(300, 0.1, 12), CFrame.new(0, 0.03, A.RoadZ), Color3.fromRGB(52, 54, 60), Enum.Material.Asphalt)
	local lines: { BasePart } = { road }
	for x = -140, 140, 10 do
		table.insert(lines, block(fxFolder, Vector3.new(4, 0.1, 0.35), CFrame.new(x, 0.05, A.RoadZ), Color3.fromRGB(240, 200, 60)))
	end

	local walkers = collectTeamWalkers()
	local exitAt = (parkCf * CFrame.new(3.4, 0, 0.6)).Position
	local landAt = (parkCf * CFrame.new(6.2, 0, 0.6)).Position
	local paths: { { Vector3 } } = {}
	for i = 1, #walkers do
		local lane = (i - (#walkers + 1) / 2) * 2.2
		paths[i] = { landAt, Vector3.new(lane, 0, A.DoorZ + 5), Vector3.new(lane * 0.6, 0, A.DoorZ - 6) }
	end

	local doorModel: Instance? = nil
	local doors = Workspace:FindFirstChild(MapSchema.Root)
	doors = doors and doors:FindFirstChild(MapSchema.Doors)
	if doors then
		doorModel = doors:FindFirstChild("SouthDoor")
	end
	local doorWasOpen = doorModel and doorModel:GetAttribute(GameState.DoorAttr.Open)
	local doorsOpened, braked, titled, untitled = false, false, false, false
	local stopAt = A.DriveSeconds
	local openAt = stopAt + 0.15
	local firstOut = openAt + A.DoorSeconds
	local shot2 = A.DriveSeconds + A.WalkSeconds

	return {
		shots = {
			{
				from = CFrame.lookAt(Vector3.new(-9, 3.2, A.RoadZ + 9), Vector3.new(30, 3.5, A.RoadZ - 1)),
				to = CFrame.lookAt(Vector3.new(-10, 3.6, A.RoadZ + 10), Vector3.new(A.ParkX + 1, 3.2, A.RoadZ - 2)),
				seconds = A.DriveSeconds,
				fovFrom = 64,
				fovTo = 56,
				shake = 0.08,
			},
			{
				from = CFrame.lookAt(Vector3.new(22, 4.5, A.DoorZ + 13.5), (parkCf * CFrame.new(3, 3, 0.6)).Position),
				to = CFrame.lookAt(Vector3.new(21, 4.8, A.DoorZ + 13.5), Vector3.new(3, 4, A.DoorZ + 9)),
				seconds = A.WalkSeconds,
				fovFrom = 58,
				fovTo = 54,
			},
			{
				from = CFrame.lookAt(Vector3.new(-1, 6.3, A.DoorZ + 16), door + Vector3.new(0, 5, -2)),
				to = CFrame.lookAt(Vector3.new(0, 6, A.DoorZ + 10), door + Vector3.new(0, 4.5, -20)),
				seconds = A.EnterSeconds,
				fovFrom = 56,
				fovTo = 64,
			},
			{
				cut = true,
				from = function(): CFrame?
					local head = headCFrame()
					return head and CFrame.lookAt(head.Position + head.LookVector * -14 + Vector3.new(0, 7, 0), head.Position)
				end,
				to = headCFrame,
				seconds = Cut.BlendBack,
			},
		},
		update = function(t: number)
			local total = A.StartX - A.ParkX
			local brakeFrom = A.DriveSeconds - A.BrakeSeconds
			local cruise = total / (A.DriveSeconds - A.BrakeSeconds / 2)
			local travelled, speed
			if t < brakeFrom then
				travelled, speed = cruise * t, 1
			else
				local tau = math.min(t - brakeFrom, A.BrakeSeconds)
				travelled = cruise * brakeFrom + cruise * tau - cruise * tau * tau / (2 * A.BrakeSeconds)
				speed = 1 - tau / A.BrakeSeconds
				if not braked then
					braked = true
					van.smoke:Emit(14)
					playSfx(Sounds.Smoke, 0.35, 1.15)
				end
			end
			local after = math.max(0, t - stopAt)
			local tilt = if t < brakeFrom then 0 elseif t < stopAt then -0.045 * math.min(1, (t - brakeFrom) / 0.25) else -0.045 * math.exp(-4 * after) * math.cos(8 * after)
			local bob = math.sin(t * 15) * 0.04 * speed
			local open = math.clamp((t - openAt) / A.DoorSeconds, 0, 1)
			placeVan(van, vanAt(A.StartX - travelled), travelled / 1.25, tilt, bob, smooth(open), t)

			for i, walker in walkers do
				local myT = t - firstOut - (i - 1) * A.Stagger
				if myT < 0 then
					walker.model:PivotTo(CFrame.new(0, -500, 0))
					continue
				end
				local pos: Vector3, facing: Vector3, done = Vector3.zero, Vector3.new(0, 0, -1), false
				if myT < A.HopSeconds then
					local k = myT / A.HopSeconds
					pos = exitAt:Lerp(landAt, k) + Vector3.new(0, 1.2 * (1 - k) + math.sin(math.pi * k) * 0.7, 0)
					facing = (landAt - exitAt).Unit
				else
					pos, facing, done = alongPath(paths[i], (myT - A.HopSeconds) * A.WalkSpeed)
				end
				walker.root.CFrame = CFrame.lookAt(pos + Vector3.new(0, walker.height, 0), pos + Vector3.new(0, walker.height, 0) + Vector3.new(facing.X, 0, facing.Z))
				local track = walker.track
				if track then
					local walking = not done
					if walking and not track.IsPlaying then
						track:Play(0.15)
					elseif not walking and track.IsPlaying then
						track:Stop(0.2)
					end
					track:AdjustSpeed(A.WalkSpeed / 16 * 1.25 / walker.heightScale / 0.5)
				end
			end
			if not doorsOpened and t > shot2 - 0.4 and doorModel then
				doorsOpened = true
				doorModel:SetAttribute(GameState.DoorAttr.Open, true)
			end
			if t > 0.45 and not titled then
				titled = true
				showTitle("NIGHT GUARD: MUSEUM", Color3.fromRGB(255, 224, 120), "SHIFT 1  //  SOUTH ENTRANCE")
			end
			if t > A.DriveSeconds and not untitled then
				untitled = true
				hideTitle()
			end
		end,
		cleanup = function()
			van.model:Destroy()
			for _, part in lines do
				part:Destroy()
			end
			for _, walker in walkers do
				walker.model:Destroy()
			end
			if doorModel and doorsOpened then
				doorModel:SetAttribute(GameState.DoorAttr.Open, doorWasOpen)
			end
		end,
	}
end

---------------------------------------------------------------- 2. Closing Time + CCTV Montage (Night 1 only; Night 2+ is banner)

local function night1Scene(): Scene
	local spotPart = findMapObject(MapSchema.Markers, MapSchema.PaintingSpot)
	local monaPos = if spotPart then spotPart.Position else Vector3.new(0, 5.1, -21.84)
	local compassPos = Vector3.new(0, 13, 6)
	local moonBeam = block(fxFolder, Vector3.new(12, 26, 12), CFrame.new(compassPos), Color3.fromRGB(130, 175, 255), Enum.Material.Neon, Enum.PartType.Cylinder)
	moonBeam.CFrame = CFrame.new(compassPos) * CFrame.Angles(0, 0, math.rad(90))
	moonBeam.Size = Vector3.new(26, 16, 16)
	moonBeam.Transparency = 0.88

	-- Distant thief silhouette gliding across West corridor end for CAM 04
	local shadow = block(fxFolder, Vector3.new(2, 5.4, 1.4), CFrame.new(-72, 2.7, -8), Color3.fromRGB(14, 16, 22))
	local shadowHead = block(fxFolder, Vector3.new(1.2, 1.2, 1.2), CFrame.new(-72, 6, -8), Color3.fromRGB(14, 16, 22), nil, Enum.PartType.Ball)

	return {
		shots = {
			-- Closing time inside Center Hall: moonlight beam illuminates compass & Mona Lisa Honor Stage
			{
				from = CFrame.lookAt(Vector3.new(28, 21, 32), monaPos + Vector3.new(0, 1, 14)),
				to = CFrame.lookAt(Vector3.new(16, 13, 14), monaPos + Vector3.new(0, 2, 0)),
				seconds = 1.25,
				fovFrom = 64,
				fovTo = 56,
				tint = Color3.fromRGB(70, 120, 220),
				tintAlpha = 0.86,
				start = function()
					playSfx(Sounds.GateClose, 0.45, 0.9)
					showTitle("MUSEUM LOCKDOWN", Color3.fromRGB(165, 200, 255), "MIDNIGHT • DOORS LOCKED")
				end,
			},
			-- CCTV Shot 1: Center Hall overhead angle
			{
				cut = true,
				from = CFrame.lookAt(Vector3.new(-32, 17, 36), monaPos + Vector3.new(4, 0, 12)),
				to = CFrame.lookAt(Vector3.new(-28, 17, 36), monaPos + Vector3.new(-4, 0, 12)),
				seconds = 0.75,
				fovFrom = 68,
				fovTo = 68,
				cctv = { cam = "CAM 01", label = "CENTER HALL" },
				start = function()
					hideTitle()
					playSfx(Sounds.CameraSwitch, 0.55, 1)
				end,
			},
			-- CCTV Shot 2: West corridor shadow crossing
			{
				cut = true,
				from = CFrame.lookAt(Vector3.new(-62, 11, 2), Vector3.new(-82, 4, 0)),
				to = CFrame.lookAt(Vector3.new(-62, 11, 0), Vector3.new(-82, 4, -2)),
				seconds = 0.75,
				fovFrom = 66,
				fovTo = 66,
				cctv = { cam = "CAM 04", label = "WEST CORRIDOR" },
				start = function()
					playSfx(Sounds.CameraSwitch, 0.55, 1.05)
				end,
			},
			-- CCTV Shot 3: Static glitch + NIGHT 1 card framing the Honor Stage
			{
				cut = true,
				from = CFrame.lookAt(monaPos + Vector3.new(0, 7, 36), monaPos + Vector3.new(0, 2, 0)),
				to = CFrame.lookAt(monaPos + Vector3.new(0, 7, 30), monaPos + Vector3.new(0, 2, 0)),
				seconds = 0.7,
				shake = 0.35,
				cctv = { cam = "CAM 09", label = "HONOR STAGE", glitch = true },
				start = function()
					playSfx(Sounds.Sparks, 0.4, 1.15)
					showTitle("NIGHT 1", Color3.fromRGB(165, 200, 255), "PROTECT THE MONA LISA UNTIL 6:00 AM")
				end,
			},
			{
				cut = true,
				from = function(): CFrame?
					local head = headCFrame()
					return head and CFrame.lookAt(head.Position + head.LookVector * -14 + Vector3.new(0, 7, 0), head.Position)
				end,
				to = headCFrame,
				seconds = Cut.BlendBack * 0.75,
			},
		},
		update = function(t: number)
			local p = math.clamp((t - 2.0) / 0.75, 0, 1)
			local z = -8 + 16 * p
			shadow.CFrame = CFrame.new(-74, 2.7, z)
			shadowHead.CFrame = CFrame.new(-74, 6, z)
		end,
		cleanup = function()
			moonBeam:Destroy()
			shadow:Destroy()
			shadowHead:Destroy()
		end,
	}
end

---------------------------------------------------------------- 3. Unlock Hall / Wing Scene

local function unlockScene(hall: string): Scene?
	local map = Workspace:FindFirstChild(MapSchema.Root)
	if not map then
		return nil
	end
	local target: Model? = nil
	for _, folderName in { MapSchema.WingDoors, MapSchema.HallDoors } do
		local folder = map:FindFirstChild(folderName)
		for _, child in (if folder then folder:GetChildren() else {}) do
			if child:IsA("Model") and (child:GetAttribute("Wing") == hall or child:GetAttribute("Hall") == hall) then
				target = child
			end
		end
	end
	local character = localPlayer.Character
	local myRoot = character and character:FindFirstChild("HumanoidRootPart")
	if not target or not (myRoot and myRoot:IsA("BasePart")) then
		return nil
	end
	local boxCf, size = target:GetBoundingBox()
	local normal = if size.X < size.Z then boxCf.RightVector else boxCf.LookVector
	normal = Vector3.new(normal.X, 0, normal.Z).Unit
	if normal:Dot(myRoot.Position - boxCf.Position) < 0 then
		normal = -normal
	end
	local floorY = boxCf.Position.Y - size.Y / 2
	local center = Vector3.new(boxCf.Position.X, floorY, boxCf.Position.Z)
	local U = Cut.Unlock
	local cratePos = center + normal * U.CrateOffset
	local crate = Instance.new("Model")
	crate.Name = "CutsceneCrate"
	local wood, dark = Color3.fromRGB(176, 122, 70), Color3.fromRGB(110, 70, 38)
	local s = U.CrateSize
	local sides: { Part } = {}
	local base = block(crate, Vector3.new(s, 0.4, s), CFrame.new(0, 0.2, 0), dark, Enum.Material.WoodPlanks)
	crate.PrimaryPart = base
	for i = 0, 3 do
		local angle = i * math.pi / 2
		local side = block(crate, Vector3.new(s, s, 0.4), CFrame.Angles(0, angle, 0) * CFrame.new(0, s / 2, s / 2 - 0.2), wood, Enum.Material.WoodPlanks)
		table.insert(sides, side)
	end
	local lid = block(crate, Vector3.new(s + 0.3, 0.5, s + 0.3), CFrame.new(0, s + 0.25, 0), dark, Enum.Material.WoodPlanks)
	local emblem = block(crate, Vector3.new(1.6, 1.6, 0.2), CFrame.new(0, s / 2, s / 2 + 0.05), Color3.fromRGB(255, 200, 60), Enum.Material.Neon)
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 220, 140)
	glow.Brightness = 0
	glow.Range = 22
	glow.Parent = base
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Color = ColorSequence.new(Color3.fromRGB(255, 230, 120))
	sparkles.LightEmission = 1
	sparkles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	sparkles.Lifetime = NumberRange.new(0.6, 1.2)
	sparkles.Speed = NumberRange.new(8, 16)
	sparkles.SpreadAngle = Vector2.new(30, 30)
	sparkles.EmissionDirection = Enum.NormalId.Top
	sparkles.Rate = 0
	sparkles.Parent = base
	local beam = block(crate, Vector3.new(0.2, s * 0.8, s * 0.8), CFrame.new(0, 0.5, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(255, 230, 150), Enum.Material.Neon, Enum.PartType.Cylinder)
	beam.Transparency = 1
	local parts: { [BasePart]: CFrame } = {}
	for _, part in crate:GetDescendants() do
		if part:IsA("BasePart") then
			parts[part] = part.CFrame
		end
	end
	crate.Parent = fxFolder
	local facing = CFrame.lookAt(cratePos, cratePos + normal)
	local placed = function(height: number): CFrame
		return facing + Vector3.new(0, height, 0)
	end
	local landed, opened = false, false
	local look = center + Vector3.new(0, 3, 0)
	return {
		shots = {
			{ from = CFrame.lookAt(center + normal * 22 + Vector3.new(6, 9, 0), look), to = CFrame.lookAt(center + normal * 16 + Vector3.new(3, 6, 0), look), seconds = U.DropSeconds + U.OpenSeconds, shake = 0.2 },
			{ from = CFrame.lookAt(center + normal * 16 + Vector3.new(3, 6, 0), look), to = CFrame.lookAt(center - normal * 6 + Vector3.new(0, 5, 0), center - normal * 30 + Vector3.new(0, 4, 0)), seconds = U.FlySeconds, fovFrom = 62, fovTo = 54 },
			{
				cut = true,
				from = function(): CFrame?
					local head = headCFrame()
					return head and CFrame.lookAt(head.Position + head.LookVector * -10 + Vector3.new(0, 5, 0), head.Position)
				end,
				to = headCFrame,
				seconds = Cut.BlendBack,
			},
		},
		update = function(t: number)
			local drop = math.clamp(t / U.DropSeconds, 0, 1)
			local height = if drop < 1 then (1 - drop * drop) * U.DropHeight else 0
			if drop >= 1 and not landed then
				landed = true
				sparkles:Emit(25)
			end
			local root = placed(height)
			local openT = t - U.DropSeconds
			for part, offset in parts do
				local cf = root * offset
				if openT > 0 then
					local k = math.clamp(openT / 0.6, 0, 1)
					if part == lid then
						cf = root * CFrame.new(0, s + 0.25 + k * 14, 0) * CFrame.Angles(k * 3, k * 2, 0)
						part.Transparency = math.max(0, k - 0.5) * 2
					elseif part == emblem then
						part.Transparency = k
					elseif part == beam then
						cf = root * CFrame.new(0, 0.5 + k * 20, 0) * CFrame.Angles(0, 0, math.rad(90))
						part.Size = Vector3.new(k * 40, s * 0.8, s * 0.8)
						part.Transparency = 0.25 + 0.5 * math.max(0, (openT - 1) / 1)
					else
						local index = table.find(sides, part :: Part)
						if index then
							local angle = (index - 1) * math.pi / 2
							cf = root * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0.2, s / 2 - 0.2) * CFrame.Angles(k * 1.5, 0, 0) * CFrame.new(0, s / 2, 0)
						end
					end
				end
				part.CFrame = cf
			end
			if openT > 0 and not opened then
				opened = true
				sparkles.Rate = 40
				glow.Brightness = 3
				playSfx(Sounds.HallOpen, 0.5, 1)
				showTitle(GameState.hallTitle(hall) .. " OPEN!", Color3.fromRGB(255, 214, 64), "NEW GALLERY EXPANSION UNLOCKED")
			end
		end,
		cleanup = function()
			crate:Destroy()
		end,
	}
end

---------------------------------------------------------------- 4. Domino Blackout (first blackout per shift)

local function blackoutScene(): Scene
	local fusePart = findMapObject(nil, MapSchema.FuseBox)
	local fusePos = if fusePart then fusePart.Position else Vector3.new(26, 5, 86)
	local sparkHolder = block(fxFolder, Vector3.new(0.4, 0.4, 0.4), CFrame.new(fusePos), Color3.fromRGB(160, 235, 255), Enum.Material.Neon)
	sparkHolder.Transparency = 1
	local sparks = Instance.new("ParticleEmitter")
	sparks.Color = ColorSequence.new(Color3.fromRGB(170, 235, 255))
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
	sparks.Lifetime = NumberRange.new(0.25, 0.55)
	sparks.Speed = NumberRange.new(8, 16)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Rate = 0
	sparks.Parent = sparkHolder
	local sparkLight = Instance.new("PointLight")
	sparkLight.Color = Color3.fromRGB(150, 225, 255)
	sparkLight.Range = 20
	sparkLight.Brightness = 4
	sparkLight.Parent = sparkHolder

	local pulseStep = 0
	return {
		shots = {
			{
				from = CFrame.lookAt(fusePos + Vector3.new(-8, 3, -8), fusePos),
				to = CFrame.lookAt(fusePos + Vector3.new(-5, 2, -6), fusePos),
				seconds = 0.8,
				fovFrom = 62,
				fovTo = 50,
				shake = 0.45,
				tint = Color3.fromRGB(30, 70, 140),
				tintAlpha = 0.72,
				start = function()
					sparks:Emit(32)
					playSfx(Sounds.Sparks, 0.65, 1)
				end,
			},
			{
				cut = true,
				from = CFrame.lookAt(Vector3.new(18, 14, 42), Vector3.new(0, 7, -4)),
				to = CFrame.lookAt(Vector3.new(14, 13, 38), Vector3.new(0, 7, -6)),
				seconds = 0.9,
				fovFrom = 60,
				fovTo = 52,
				tint = Color3.fromRGB(8, 10, 18),
				tintAlpha = 0.4,
				start = function()
					showTitle("POWER OUTAGE", Color3.fromRGB(255, 105, 85), "RESTORE THE FUSE BOX IN STAFF CORRIDOR")
				end,
			},
			{
				cut = true,
				from = function(): CFrame?
					local head = headCFrame()
					return head and CFrame.lookAt(head.Position + head.LookVector * -9 + Vector3.new(0, 4, 0), head.Position)
				end,
				to = headCFrame,
				seconds = Cut.BlendBack * 0.65,
			},
		},
		update = function(t: number)
			sparkLight.Brightness = if t < 0.7 and math.floor(t * 24) % 2 == 0 then 5 else 0
			if t >= 0.85 and t < 1.65 then
				local step = math.floor((t - 0.85) / 0.25) + 1
				if step > pulseStep and step <= 3 then
					pulseStep = step
					playSfx(Sounds.CameraSwitch, 0.35, 0.75)
					tintOverlay.BackgroundTransparency = math.max(0.15, 0.6 - step * 0.14)
				end
			end
		end,
		cleanup = function()
			sparkHolder:Destroy()
		end,
	}
end

---------------------------------------------------------------- 5. Skylight Breach (first Glazier thief per shift)

local function skylightScene(thiefModel: Model): Scene
	local skylightPart = findMapObject(nil, MapSchema.Skylight)
	local topPos = if skylightPart then skylightPart.Position else Vector3.new(0, 26, 0)
	local rope = block(fxFolder, Vector3.new(0.14, 24, 0.14), CFrame.new(topPos - Vector3.new(0, 12, 0)), Color3.fromRGB(18, 18, 22))
	local shards: { { part: BasePart, startPos: Vector3, rotSpeed: Vector3, speed: number } } = {}
	for i = 1, 7 do
		local sx = (i - 4) * 1.4
		local sz = ((i * 3) % 5 - 2) * 1.2
		local shard = block(fxFolder, Vector3.new(0.9, 0.15, 1.1), CFrame.new(topPos + Vector3.new(sx, -1, sz)), Color3.fromRGB(165, 220, 255), Enum.Material.Glass)
		shard.Transparency = 0.28
		table.insert(shards, {
			part = shard :: BasePart,
			startPos = topPos + Vector3.new(sx, -1, sz),
			rotSpeed = Vector3.new(2 + i * 0.6, 3 + i * 0.4, 1.5),
			speed = 15 + (i % 3) * 4,
		})
	end
	local smashed = false

	return {
		shots = {
			{
				from = CFrame.lookAt(Vector3.new(12, 4, 22), topPos),
				to = CFrame.lookAt(Vector3.new(8, 6, 16), topPos - Vector3.new(0, 6, 0)),
				seconds = 1.1,
				fovFrom = 66,
				fovTo = 52,
				shake = 0.25,
				tint = Color3.fromRGB(70, 125, 225),
				tintAlpha = 0.84,
				start = function()
					showTitle("SKYLIGHT BREACH", Color3.fromRGB(145, 215, 255), "GLASS CUTTER ABOVE CENTER HALL")
				end,
			},
			{
				from = function(): CFrame?
					local r = thiefModel:FindFirstChild("HumanoidRootPart")
					local pos = if r and r:IsA("BasePart") then r.Position else topPos - Vector3.new(0, 10, 0)
					return CFrame.lookAt(pos + Vector3.new(10, 2, 10), pos)
				end,
				to = function(): CFrame?
					local r = thiefModel:FindFirstChild("HumanoidRootPart")
					local pos = if r and r:IsA("BasePart") then r.Position else Vector3.new(0, 6, 0)
					return CFrame.lookAt(pos + Vector3.new(7, 1, 7), pos)
				end,
				seconds = 0.85,
				fovFrom = 54,
				fovTo = 50,
			},
			{
				cut = true,
				from = function(): CFrame?
					local head = headCFrame()
					return head and CFrame.lookAt(head.Position + head.LookVector * -9 + Vector3.new(0, 4, 0), head.Position)
				end,
				to = headCFrame,
				seconds = Cut.BlendBack * 0.65,
			},
		},
		update = function(t: number)
			if t > 0.25 and not smashed then
				smashed = true
				playSfx(Sounds.GlassSmash, 0.55, 1)
			end
			local dropT = math.max(0, t - 0.2)
			for _, item in shards do
				local yDrop = 0.5 * item.speed * dropT * dropT + 2 * dropT
				item.part.CFrame = CFrame.new(item.startPos - Vector3.new(0, math.min(25, yDrop), 0))
					* CFrame.Angles(item.rotSpeed.X * dropT, item.rotSpeed.Y * dropT, item.rotSpeed.Z * dropT)
			end
		end,
		cleanup = function()
			rope:Destroy()
			for _, item in shards do
				item.part:Destroy()
			end
		end,
	}
end

---------------------------------------------------------------- 6. Boss (Mastermind) & First Raid Close-Up

local function closeUpScene(model: Model, text: string, subText: string, color: Color3, seconds: number, isBoss: boolean): Scene?
	local root = model:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return nil
	end
	local auraHolder: Part? = nil
	if isBoss then
		local holder = block(fxFolder, Vector3.new(1, 1, 1), root.CFrame, Color3.fromRGB(22, 16, 20))
		holder.Transparency = 1
		local smoke = Instance.new("ParticleEmitter")
		smoke.Color = ColorSequence.new(Color3.fromRGB(36, 20, 26))
		smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.8), NumberSequenceKeypoint.new(1, 4.2) })
		smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
		smoke.Lifetime = NumberRange.new(0.8, 1.4)
		smoke.Speed = NumberRange.new(1.5, 3.5)
		smoke.SpreadAngle = Vector2.new(180, 40)
		smoke.Rate = 18
		smoke.Parent = holder
		local rim = Instance.new("PointLight")
		rim.Color = Color3.fromRGB(255, 65, 65)
		rim.Range = 16
		rim.Brightness = 2.6
		rim.Parent = holder
		auraHolder = holder
	end

	local function front(distance: number, height: number): CFrame?
		if not root.Parent then
			return nil
		end
		local cf = root.CFrame
		local pos = cf.Position + cf.LookVector * distance + Vector3.new(0, height, 0)
		return CFrame.lookAt(pos, cf.Position + Vector3.new(0, 1.6, 0))
	end
	return {
		shots = {
			{
				from = function(): CFrame?
					return front(14, 1)
				end,
				to = function(): CFrame?
					return front(7.5, 0.35)
				end,
				seconds = seconds,
				fovFrom = 62,
				fovTo = 48,
				shake = if isBoss then 0.22 else 0.14,
				tint = Color3.fromRGB(165, 24, 30),
				tintAlpha = 0.8,
				start = function()
					playSfx(if isBoss then Sounds.Smoke else Sounds.Alarm, 0.45, 1)
					showTitle(text, color, subText)
				end,
			},
			{
				cut = true,
				from = function(): CFrame?
					local head = headCFrame()
					return head and CFrame.lookAt(head.Position + head.LookVector * -8 + Vector3.new(0, 4, 0), head.Position)
				end,
				to = headCFrame,
				seconds = Cut.BlendBack * 0.75,
			},
		},
		update = function()
			if auraHolder and root.Parent then
				auraHolder.CFrame = root.CFrame
			end
		end,
		cleanup = function()
			if auraHolder then
				auraHolder:Destroy()
			end
		end,
	}
end

---------------------------------------------------------------- 7. Morning Victory & Defeat ("Empty Frame")

local function victoryScene(night: number): Scene
	local doorZ = Cut.Arrival.DoorZ
	local walkers = collectTeamWalkers()
	local beaconL = block(fxFolder, Vector3.new(1.2, 0.45, 1.2), CFrame.new(-14, 4, doorZ + 12), Color3.fromRGB(255, 50, 50), Enum.Material.Neon)
	local beaconR = block(fxFolder, Vector3.new(1.2, 0.45, 1.2), CFrame.new(14, 4, doorZ + 12), Color3.fromRGB(50, 125, 255), Enum.Material.Neon)
	local lightL = Instance.new("PointLight")
	lightL.Color, lightL.Range, lightL.Brightness = beaconL.Color, 18, 2.5
	lightL.Parent = beaconL
	local lightR = Instance.new("PointLight")
	lightR.Color, lightR.Range, lightR.Brightness = beaconR.Color, 18, 2.5
	lightR.Parent = beaconR

	for i, w in walkers do
		local x = (i - (#walkers + 1) / 2) * 3.0
		local pos = Vector3.new(x, w.height, doorZ + 9)
		w.root.CFrame = CFrame.lookAt(pos, pos + Vector3.new(0, 0, 1))
	end

	return {
		shots = {
			{
				from = CFrame.lookAt(Vector3.new(-12, 4.4, doorZ + 22), Vector3.new(-2, 4.2, doorZ + 8)),
				to = CFrame.lookAt(Vector3.new(12, 4.6, doorZ + 22), Vector3.new(2, 4.4, doorZ + 7)),
				seconds = Cut.VictorySeconds or 3.0,
				fovFrom = 58,
				fovTo = 50,
				tint = Color3.fromRGB(255, 210, 130),
				tintAlpha = 0.85,
				start = function()
					playSfx(Sounds.PoliceSiren, 0.3, 1)
					showTitle(("SHIFT %d SURVIVED"):format(night), Color3.fromRGB(255, 224, 110), "06:00 AM  //  MUSEUM SECURED")
				end,
			},
		},
		update = function(t: number)
			local on = math.floor(t * 4) % 2 == 0
			beaconL.Transparency = if on then 0 else 0.75
			beaconR.Transparency = if on then 0.75 else 0
			lightL.Enabled = on
			lightR.Enabled = not on
		end,
		cleanup = function()
			beaconL:Destroy()
			beaconR:Destroy()
			for _, w in walkers do
				w.model:Destroy()
			end
		end,
	}
end

local function defeatScene(): Scene
	local spotPart = findMapObject(MapSchema.Markers, MapSchema.PaintingSpot)
	local frameCf = if spotPart then spotPart.CFrame else CFrame.new(0, 7, 1)
	local card = block(fxFolder, Vector3.new(1.9, 1.25, 0.08), frameCf * CFrame.new(0.2, -0.3, -0.3) * CFrame.Angles(0, 0, math.rad(-7)), Color3.fromRGB(250, 244, 228))
	local cardGui = Instance.new("SurfaceGui")
	cardGui.Face = Enum.NormalId.Front
	cardGui.LightInfluence = 0.2
	cardGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	cardGui.PixelsPerStud = 120
	cardGui.Parent = card
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Theme.Font
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(165, 28, 34)
	label.Text = "NICE TRY,\nGUARDS"
	label.Parent = cardGui

	local alarmGlow = Instance.new("PointLight")
	alarmGlow.Color = Color3.fromRGB(255, 45, 45)
	alarmGlow.Range = 22
	alarmGlow.Brightness = 3
	alarmGlow.Parent = card

	local van = buildVan(true)
	local A = Cut.Arrival
	local function vanAt(x: number): CFrame
		return CFrame.lookAt(Vector3.new(x, 0, A.RoadZ), Vector3.new(x - 1, 0, A.RoadZ))
	end

	return {
		shots = {
			{
				from = CFrame.lookAt(frameCf.Position + frameCf.LookVector * 14 + Vector3.new(2, 1, 0), frameCf.Position),
				to = CFrame.lookAt(frameCf.Position + frameCf.LookVector * 5.2, frameCf.Position),
				seconds = 1.85,
				fovFrom = 62,
				fovTo = 44,
				shake = 0.2,
				tint = Color3.fromRGB(185, 22, 28),
				tintAlpha = 0.72,
				start = function()
					playSfx(Sounds.Alarm, 0.5, 0.95)
					showTitle("MONA LISA STOLEN", Color3.fromRGB(255, 85, 85), "SHIFT FAILED  //  THIEF ESCAPED")
				end,
			},
			{
				cut = true,
				from = CFrame.lookAt(Vector3.new(-6, 4.2, A.RoadZ + 11), Vector3.new(-35, 3.2, A.RoadZ)),
				to = CFrame.lookAt(Vector3.new(-10, 4.6, A.RoadZ + 12), Vector3.new(-75, 3.2, A.RoadZ)),
				seconds = 1.35,
				fovFrom = 58,
				fovTo = 64,
				tint = Color3.fromRGB(120, 20, 28),
				tintAlpha = 0.8,
				start = function()
					van.smoke.Rate = 25
					playSfx(Sounds.Smoke, 0.4, 0.9)
				end,
			},
		},
		update = function(t: number)
			alarmGlow.Brightness = if math.floor(t * 5) % 2 == 0 then 3.2 else 0.4
			local runT = math.max(0, t - 1.85)
			local dist = runT * 46
			placeVan(van, vanAt(-12 - dist), dist / 1.25, 0.02, math.sin(t * 20) * 0.03, 0, t, true)
		end,
		cleanup = function()
			card:Destroy()
			van.model:Destroy()
		end,
	}
end

---------------------------------------------------------------- Event Triggers & Anti-Spam Gating

local night1Shown = false
local blackoutShown = false
local skylightShown = false
local raidShown = false

localPlayer:GetAttributeChangedSignal(PlayerAttr.InRound):Connect(function()
	if localPlayer:GetAttribute(PlayerAttr.InRound) ~= true then
		stop()
		return
	end
	night1Shown = false
	blackoutShown = false
	skylightShown = false
	raidShown = false
	task.delay(Cut.Arrival.Delay, function()
		if canPlay() and GameState.phase() == Phase.Day then
			play(arrivalScene(), { bypassCooldown = true })
		end
	end)
end)

local folder = GameState.folder()

folder:GetAttributeChangedSignal(GameState.Attr.Phase):Connect(function()
	local phase = GameState.phase()
	if phase ~= Phase.Night then
		if phase ~= Phase.Day and phase ~= Phase.Results then
			stop()
		end
		return
	end
	local night = tonumber(GameState.get(GameState.Attr.NightNumber)) or 1
	task.delay(Cut.Night.Delay, function()
		if GameState.phase() ~= Phase.Night then
			return
		end
		if night == 1 and not night1Shown then
			night1Shown = true
			if not play(night1Scene()) then
				playLightBanner("NIGHT 1", "PROTECT THE MONA LISA UNTIL 06:00", Color3.fromRGB(165, 200, 255), Sounds.GateClose)
			end
		else
			playLightBanner(("NIGHT %d"):format(night), "LOCKDOWN ENGAGED  //  WATCH THE ENTRANCES", Color3.fromRGB(165, 200, 255), Sounds.GateClose)
		end
	end)
end)

folder:GetAttributeChangedSignal(GameState.Attr.Blackout):Connect(function()
	if GameState.get(GameState.Attr.Blackout) ~= true or GameState.phase() ~= Phase.Night then
		return
	end
	if not blackoutShown then
		blackoutShown = true
		if play(blackoutScene()) then
			return
		end
	end
	playLightBanner("POWER OUTAGE", "RESTORE THE FUSE BOX IN STAFF CORRIDOR", Color3.fromRGB(255, 110, 90), Sounds.Sparks)
end)

local hallOpen: { [string]: boolean } = {}
local allHalls: { string } = {}
for _, id in GameState.PaidHalls do
	table.insert(allHalls, id)
end
for _, id in GameState.WingOrder do
	table.insert(allHalls, id)
end
for _, id in allHalls do
	local attr = GameState.hallOpenAttr(id)
	hallOpen[id] = GameState.get(attr) == true
	folder:GetAttributeChangedSignal(attr):Connect(function()
		local open = GameState.get(attr) == true
		local was = hallOpen[id]
		hallOpen[id] = open
		if open and not was and GameState.phase() == Phase.Day then
			local scene = unlockScene(id)
			if scene then
				if not play(scene) then
					playLightBanner(GameState.hallTitle(id) .. " OPEN!", "NEW GALLERY ACCESSIBLE", Color3.fromRGB(255, 214, 64), Sounds.HallOpen)
				end
			end
		end
	end)
end

folder:GetAttributeChangedSignal(GameState.Attr.Raid):Connect(function()
	if GameState.get(GameState.Attr.Raid) ~= true then
		raidShown = false
	end
end)

local function watchThieves(thieves: Instance)
	thieves.ChildAdded:Connect(function(child)
		if not child:IsA("Model") then
			return
		end
		task.wait(Cut.SpawnWait)
		if not child.Parent or GameState.phase() ~= Phase.Night then
			return
		end
		local kind = child:GetAttribute(GameState.ThiefAttr.Kind)
		if kind == "Mastermind" then
			local scene = closeUpScene(child, "THE MASTERMIND", "HIGH-VALUE THREAT ENTERED", Color3.fromRGB(255, 90, 90), Cut.BossSeconds, true)
			if scene then
				play(scene, { bypassCooldown = true })
			end
		elseif kind == "Glazier" and not skylightShown then
			skylightShown = true
			if not play(skylightScene(child)) then
				playLightBanner("SKYLIGHT BREACH", "GLASS CUTTER ABOVE CENTER HALL", Color3.fromRGB(145, 215, 255), Sounds.GlassSmash)
			end
		elseif child:GetAttribute(GameState.ThiefAttr.Robber) == true and not raidShown and GameState.get(GameState.Attr.Raid) == true then
			raidShown = true
			local scene = closeUpScene(child, "ARMED RAID!", "PROTECT THE GALLERY", Color3.fromRGB(255, 75, 75), Cut.RaidSeconds, false)
			if scene and not play(scene) then
				playLightBanner("ARMED RAID!", "ROBBERY TEAM BREACHED", Color3.fromRGB(255, 75, 75), Sounds.Alarm)
			end
		end
	end)
end

task.spawn(function()
	watchThieves(Workspace:WaitForChild(MapSchema.Thieves, math.huge))
end)

Remotes.get(Remotes.Names.NightResults).OnClientEvent:Connect(function(results)
	if typeof(results) ~= "table" or localPlayer:GetAttribute(PlayerAttr.InRound) ~= true then
		return
	end
	if results.gameOver == true then
		task.defer(function()
			play(defeatScene(), { allowResults = true, bypassCooldown = true })
		end)
	elseif results.survived == true then
		local night = tonumber(results.night) or tonumber(GameState.get(GameState.Attr.NightNumber)) or 1
		if night == 1 or night % 5 == 0 then
			task.delay(0.35, function()
				play(victoryScene(night), { allowResults = true, bypassCooldown = true })
			end)
		end
	end
end)

localPlayer.CharacterAdded:Connect(function()
	stop()
end)
