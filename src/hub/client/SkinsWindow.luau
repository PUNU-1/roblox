--!strict
-- Окно скинов в хабе (этап 9, S7, решение 110): цвет формы, луч фонарика, значок на груди, наручники.
-- Открывается у ларька SKINS на площади или кнопкой SKINS слева (на телефоне — в «Меню»).
-- Показывает живой 3D-предпросмотр на копии персонажа игрока; покупка и надевание — через Remotes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local SkinModels = require(Shared:WaitForChild("SkinModels"))

local UI = script.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local PixelIcon = require(UI:WaitForChild("PixelIcon"))
local PixelButton = require(UI:WaitForChild("PixelButton"))
local PixelWindow = require(UI:WaitForChild("PixelWindow"))

local Colors = Theme.Colors
local PlayerAttr = GameState.PlayerAttr
local ProfileStatus = GameState.ProfileStatus
local SkinsCfg = Config.Skins

local localPlayer = Players.LocalPlayer

local SkinsWindow = {}

local PANEL_W, PANEL_H = 840, 560

local CATEGORY_HINTS: { [string]: string } = {
	Uniform = "Uniform color in hub & museum",
	Flashlight = "Flashlight beam color at night",
	Badge = "Chest badge on your uniform",
	Handcuffs = "Cuffs on belt & during arrests",
}

---------------------------------------------------------------- окно и шапка

local activeCategory = SkinsCfg.CategoryOrder[1]
local previewByCategory: { [string]: string } = {}
local busyAction = false
local confirmState: { category: string, skinId: string }? = nil

local onWindowOpen: () -> ()
local onWindowClose: () -> ()

local window = PixelWindow.new({
	name = "SkinsWindow",
	title = "SKINS",
	width = PANEL_W,
	height = PANEL_H,
	onOpen = function()
		onWindowOpen()
	end,
	onClose = function()
		onWindowClose()
	end,
})
local panel = window.panel
local content = window.content

-- Баланс алмазов справа в заголовке (как в CLASS SHOP)
local walletIcon = PixelIcon.new("Diamond", true, 3)
walletIcon.AnchorPoint = Vector2.new(1, 0)
walletIcon.Position = UDim2.new(1, -window.inset - 72, 0, window.inset + 6)
walletIcon.Size = PixelIcon.size("Diamond", 2)
walletIcon.Parent = panel
local walletLabel = Theme.pixelLabel({
	Name = "Wallet",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -window.inset - 112, 0, window.inset + 14),
	Size = UDim2.fromOffset(160, 20),
	TextColor3 = Colors.Diamond,
	TextXAlignment = Enum.TextXAlignment.Right,
	ZIndex = 3,
	Parent = panel,
}, 16, 2)

---------------------------------------------------------------- вкладки категорий

local tabsRow = Theme.new("Frame", {
	Name = "Tabs",
	Position = UDim2.fromOffset(8, 2),
	Size = UDim2.new(1, -16, 0, 42),
	BackgroundTransparency = 1,
	ZIndex = 3,
	Parent = content,
})

local tabButtons: { [string]: PixelButton.TextButtonObject } = {}
local selectCategory: (category: string) -> ()

do
	local tabCount = #SkinsCfg.CategoryOrder
	local gap = 8
	local tabW = math.floor((PANEL_W - 2 * window.inset - 32 - (tabCount - 1) * gap) / tabCount)
	for index, cat in SkinsCfg.CategoryOrder do
		local catInfo = GameState.skinCategoryInfo(cat)
		local label = if catInfo then tostring(catInfo.Title) else string.upper(cat)
		local btn = PixelButton.text({
			name = "Tab_" .. cat,
			text = label,
			color = Colors.NavyLight,
			textColor = Colors.Marble,
			textSize = 11,
			cell = 2,
			position = UDim2.fromOffset((index - 1) * (tabW + gap), 0),
			size = UDim2.fromOffset(tabW, 38),
			zIndex = 4,
			parent = tabsRow,
			onActivated = function()
				selectCategory(cat)
			end,
		})
		tabButtons[cat] = btn
	end
end

---------------------------------------------------------------- левая панель: живой 3D-предпросмотр

local PREVIEW_X = 8
local PREVIEW_Y = 50
local PREVIEW_W = 286
local PREVIEW_H = 382

local previewFrame = Theme.new("Frame", {
	Name = "PreviewBox",
	Position = UDim2.fromOffset(PREVIEW_X, PREVIEW_Y),
	Size = UDim2.fromOffset(PREVIEW_W, PREVIEW_H),
	BackgroundColor3 = Colors.Dark,
	ZIndex = 2,
	Parent = content,
}, {
	Theme.corner(12) :: Instance,
	Theme.stroke(Colors.Gold, 2) :: Instance,
})

local previewTitle = Theme.pixelLabel({
	Name = "PreviewTitle",
	Position = UDim2.fromOffset(10, 8),
	Size = UDim2.new(1, -20, 0, 20),
	Text = "PREVIEW",
	TextColor3 = Colors.Gold,
	ZIndex = 4,
	Parent = previewFrame,
}, 12, 2)

local previewSubtitle = Theme.label({
	Name = "PreviewSub",
	Position = UDim2.fromOffset(10, 28),
	Size = UDim2.new(1, -20, 0, 18),
	Font = Theme.BodyFont,
	Text = "",
	TextColor3 = Colors.Marble,
	MaxTextSize = 14,
	ZIndex = 4,
	Parent = previewFrame,
})

local viewport = Theme.new("ViewportFrame", {
	Name = "CharacterViewport",
	Position = UDim2.fromOffset(8, 48),
	Size = UDim2.fromOffset(PREVIEW_W - 16, 266),
	BackgroundColor3 = Color3.fromHex("101524"),
	BackgroundTransparency = 0.15,
	Ambient = Color3.fromRGB(160, 165, 180),
	LightColor = Color3.fromRGB(255, 246, 230),
	LightDirection = Vector3.new(-0.5, -1, -0.8),
	ZIndex = 3,
	Parent = previewFrame,
}, { Theme.corner(10) :: Instance })

local previewWorld = Instance.new("WorldModel")
previewWorld.Name = "PreviewWorld"
previewWorld.Parent = viewport

local previewCamera = Instance.new("Camera")
previewCamera.FieldOfView = 36
previewCamera.Parent = viewport
viewport.CurrentCamera = previewCamera

local actionButton: PixelButton.TextButtonObject
local onActionPressed: () -> ()

actionButton = PixelButton.text({
	name = "SkinAction",
	text = "EQUIP",
	color = Colors.Green,
	textSize = 13,
	cell = 3,
	anchor = Vector2.new(0.5, 1),
	position = UDim2.new(0.5, 0, 1, -10),
	size = UDim2.fromOffset(PREVIEW_W - 24, 48),
	zIndex = 4,
	parent = previewFrame,
	onActivated = function()
		onActionPressed()
	end,
})

---------------------------------------------------------------- правая панель: карточки категории

local LIST_X = PREVIEW_X + PREVIEW_W + 14
local LIST_W = PANEL_W - 2 * window.inset - 16 - LIST_X - 8

local categoryHint = Theme.label({
	Name = "CategoryHint",
	Position = UDim2.fromOffset(LIST_X, PREVIEW_Y),
	Size = UDim2.fromOffset(LIST_W, 22),
	Font = Theme.BodyFont,
	Text = "",
	TextColor3 = Colors.Marble,
	TextXAlignment = Enum.TextXAlignment.Left,
	MaxTextSize = 16,
	ZIndex = 3,
	Parent = content,
})

local cardsScroll = Theme.new("ScrollingFrame", {
	Name = "SkinsList",
	Position = UDim2.fromOffset(LIST_X, PREVIEW_Y + 26),
	Size = UDim2.fromOffset(LIST_W, PREVIEW_H - 26),
	CanvasSize = UDim2.fromOffset(0, 0),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 6,
	ScrollBarImageColor3 = Colors.Gold,
	ZIndex = 3,
	Parent = content,
})

local messageLabel = Theme.label({
	Name = "Message",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -4),
	Size = UDim2.new(1, -24, 0, 26),
	Font = Theme.BodyFont,
	Text = "Click a skin to preview it on your guard",
	TextColor3 = Colors.Gray,
	MaxTextSize = 18,
	ZIndex = 4,
	Parent = content,
})

local messageToken = 0
local function showMessage(text: string, color: Color3)
	messageToken += 1
	local token = messageToken
	messageLabel.Text = text
	messageLabel.TextColor3 = color
	task.delay(4, function()
		if messageToken == token then
			messageLabel.Text = "Click a skin to preview it on your guard"
			messageLabel.TextColor3 = Colors.Gray
		end
	end)
end

---------------------------------------------------------------- окно подтверждения покупки

local confirmBackdrop = Theme.new("Frame", {
	Name = "ConfirmOverlay",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Colors.Dark,
	BackgroundTransparency = 0.35,
	Active = true,
	Visible = false,
	ZIndex = 20,
	Parent = panel,
})
local confirmBox = Theme.new("Frame", {
	Name = "ConfirmBox",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(420, 190),
	BackgroundTransparency = 1,
	Active = true,
	ZIndex = 21,
	Parent = confirmBackdrop,
})
PixelIcon.box(confirmBox, 3, { layers = { PixelIcon.Outline, Colors.Gold, Colors.Navy }, shadow = true, zIndex = 21 })

local confirmLabel = Theme.label({
	Name = "Prompt",
	Position = UDim2.fromOffset(22, 24),
	Size = UDim2.new(1, -44, 0, 72),
	Font = Theme.BodyFont,
	Text = "",
	TextColor3 = Colors.White,
	TextWrapped = true,
	MaxTextSize = 22,
	ZIndex = 23,
	Parent = confirmBox,
})

local function closeConfirm()
	confirmState = nil
	confirmBackdrop.Visible = false
end

PixelButton.text({
	name = "ConfirmYes",
	text = "YES",
	color = Colors.Green,
	textSize = 14,
	cell = 3,
	anchor = Vector2.new(1, 1),
	position = UDim2.new(0.5, -12, 1, -20),
	size = UDim2.fromOffset(150, 48),
	zIndex = 24,
	parent = confirmBox,
	onActivated = function()
		local state = confirmState
		closeConfirm()
		if state and not busyAction then
			busyAction = true
			Remotes.get(Remotes.Names.BuySkin):FireServer(state.category, state.skinId)
		end
	end,
})

PixelButton.text({
	name = "ConfirmNo",
	text = "NO",
	color = Colors.Red,
	textSize = 14,
	cell = 3,
	anchor = Vector2.new(0, 1),
	position = UDim2.new(0.5, 12, 1, -20),
	size = UDim2.fromOffset(150, 48),
	zIndex = 24,
	parent = confirmBox,
	onActivated = function()
		closeConfirm()
	end,
})

---------------------------------------------------------------- логика 3D-предпросмотра

local previewClone: Model? = nil
local previewExtra: Model? = nil
local previewCenter = Vector3.zero
local previewDistance = 6.2
local previewAngle = 0
local rotateConn: RBXScriptConnection? = nil

local function clearPreviewModel()
	if previewClone then
		previewClone:Destroy()
		previewClone = nil
	end
	if previewExtra then
		previewExtra:Destroy()
		previewExtra = nil
	end
end

local function clonePlayerForPreview(): Model?
	local source = localPlayer.Character
	if not source then
		return nil
	end
	local prevArch = source.Archivable
	source.Archivable = true
	local ok, cloned = pcall(source.Clone, source)
	source.Archivable = prevArch
	if not ok or not cloned or not cloned:IsA("Model") then
		return nil
	end
	local removeList: { Instance } = {}
	for _, desc in cloned:GetDescendants() do
		if desc:IsA("LuaSourceContainer")
			or desc:IsA("Animator")
			or desc:IsA("ForceField")
			or desc:IsA("ProximityPrompt")
			or desc:IsA("BillboardGui")
			or desc:IsA("SpotLight")
			or desc:IsA("PointLight")
			or desc:IsA("SurfaceLight")
			or desc:IsA("Sound")
			or desc:IsA("ParticleEmitter")
			or desc:IsA("Highlight")
		then
			table.insert(removeList, desc)
		elseif desc:IsA("Motor6D") then
			desc.Transform = CFrame.identity
		elseif desc:IsA("AnimationConstraint") then
			desc.Transform = CFrame.identity
		elseif desc:IsA("Humanoid") then
			desc.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			desc.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
			desc.PlatformStand = true
		elseif desc:IsA("BasePart") then
			desc.CanCollide = false
			desc.CanTouch = false
			desc.CanQuery = false
			desc.Massless = true
			desc.CastShadow = false
			desc.LocalTransparencyModifier = 0
		end
	end
	for _, inst in removeList do
		inst:Destroy()
	end
	local root = cloned:FindFirstChild("HumanoidRootPart") or cloned:FindFirstChild("UpperTorso")
	if root and root:IsA("BasePart") then
		cloned.PrimaryPart = root
		cloned.WorldPivot = root.CFrame
		cloned:PivotTo(CFrame.identity)
		root.Anchored = true
	end
	cloned.Parent = previewWorld
	return cloned
end

local function makePreviewPart(spec: SkinModels.PartSpec): Part
	local part = Instance.new("Part")
	part.Name = spec.name
	if spec.shape then
		part.Shape = spec.shape
	end
	part.Size = spec.size
	part.Color = spec.color
	part.Material = spec.material or Enum.Material.SmoothPlastic
	part.Reflectance = spec.reflectance or 0
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end

local function applyPreviewSkins(model: Model, uniformId: string, flashlightId: string, badgeId: string, cuffsId: string)
	local palette = SkinModels.uniformPalette(uniformId)
	local bodyColors = model:FindFirstChildOfClass("BodyColors")
	if bodyColors then
		bodyColors.TorsoColor3 = palette.torso
		bodyColors.LeftArmColor3 = palette.arms
		bodyColors.RightArmColor3 = palette.arms
		bodyColors.LeftLegColor3 = palette.legs
		bodyColors.RightLegColor3 = palette.legs
	end

	-- Перекрасить рубашку и нашивки (если они надеты Uniform.luau)
	local shirtModel = model:FindFirstChild("guard_shirt_01")
	if shirtModel then
		local darkParts = { CollarL = true, CollarR = true, CollarBack = true, Placket = true, PocketL = true, PocketR = true, EpauletL = true, EpauletR = true }
		local trimParts = { PlacketBtn1 = true, PlacketBtn2 = true, ButtonL = true, ButtonR = true, NameTag = true, EpButtonL = true, EpButtonR = true }
		for _, part in shirtModel:GetDescendants() do
			if part:IsA("BasePart") then
				if darkParts[part.Name] then
					part.Color = palette.torsoDark
				elseif trimParts[part.Name] then
					part.Color = palette.trim
				elseif part.Name == "FlapL" or part.Name == "FlapR" then
					part.Color = palette.torso
				end
			end
		end
	end
	for _, child in model:GetChildren() do
		if child.Name == "guard_patch_01" then
			for _, part in child:GetDescendants() do
				if part:IsA("BasePart") then
					if part.Name == "Inner" then
						part.Color = palette.torsoDark
					elseif part.Name == "Patch" or part.Name == "Chevron" then
						part.Color = palette.trim
					end
				end
			end
		end
	end

	-- Обновить цвет наручников на поясе
	local beltModel = model:FindFirstChild("guard_belt_01")
	if beltModel then
		local cuffs = SkinModels.handcuffsStyle(cuffsId)
		for _, part in beltModel:GetDescendants() do
			if part:IsA("BasePart") then
				if part.Name == "CuffSnap" or part.Name == "BeltCuffRingA" or part.Name == "BeltCuffRingB" or part.Name == "BeltCuffChain" then
					part.Color = cuffs.color
					part.Material = cuffs.material
					part.Reflectance = cuffs.reflectance
				elseif part.Name == "BeltCuffHubA" or part.Name == "BeltCuffHubB" then
					part.Color = cuffs.accent
				end
			end
		end
	end

	-- Поставить выбранный значок на грудь
	local oldBadge = model:FindFirstChild(MapSchema.Models.GuardBadge) or model:FindFirstChild("PreviewBadge")
	if oldBadge then
		oldBadge:Destroy()
	end
	local upperTorso = model:FindFirstChild("UpperTorso")
	if upperTorso and upperTorso:IsA("BasePart") then
		local attach = upperTorso:FindFirstChild("BodyFrontAttachment")
		local baseOffset = if attach and attach:IsA("Attachment") then attach.CFrame else CFrame.new(0, 0, -upperTorso.Size.Z * 0.5)
		local badgeGroup = Instance.new("Model")
		badgeGroup.Name = "PreviewBadge"
		for _, spec in SkinModels.badgeStub(badgeId) do
			local part = makePreviewPart(spec)
			local weld = Instance.new("Weld")
			weld.Part0 = upperTorso
			weld.Part1 = part
			weld.C0 = baseOffset * spec.offset
			weld.Parent = part
			part.CFrame = upperTorso.CFrame * weld.C0
			part.Parent = badgeGroup
		end
		badgeGroup.Parent = model
	end

	-- Доп. визуал для фонарика (луч) и наручников (крупный план сбоку)
	if previewExtra then
		previewExtra:Destroy()
		previewExtra = nil
	end
	if activeCategory == "Flashlight" then
		local head = model:FindFirstChild("Head")
		if head and head:IsA("BasePart") then
			local beamColor = SkinModels.flashlightColor(flashlightId)
			local beamModel = Instance.new("Model")
			beamModel.Name = "PreviewBeam"
			local cone = Instance.new("Part")
			cone.Name = "BeamCone"
			cone.Shape = Enum.PartType.Cylinder
			cone.Size = Vector3.new(3.8, 2.2, 2.2)
			cone.Color = beamColor
			cone.Material = Enum.Material.Neon
			cone.Transparency = 0.62
			cone.Anchored = true
			cone.CanCollide = false
			cone.CanQuery = false
			cone.CanTouch = false
			cone.CastShadow = false
			cone.CFrame = head.CFrame * CFrame.new(0, -0.05, -2.5) * CFrame.Angles(0, math.pi / 2, 0)
			cone.Parent = beamModel

			local spot = Instance.new("SpotLight")
			spot.Face = Enum.NormalId.Front
			spot.Range = 14
			spot.Angle = 55
			spot.Brightness = 4
			spot.Color = beamColor
			spot.Parent = head

			beamModel.Parent = previewWorld
			previewExtra = beamModel
		end
	elseif activeCategory == "Handcuffs" then
		local cuffs = SkinModels.handcuffsStyle(cuffsId)
		local cuffsModel = Instance.new("Model")
		cuffsModel.Name = "PreviewCuffs"
		local anchor = CFrame.new(1.55, 0.2, -1.0) * CFrame.Angles(0, -0.35, 0)
		local specs: { SkinModels.PartSpec } = {
			{ name = "RingL", size = Vector3.new(0.12, 0.72, 0.72), offset = CFrame.new(-0.45, 0, 0), color = cuffs.color, material = cuffs.material, shape = Enum.PartType.Cylinder, reflectance = cuffs.reflectance },
			{ name = "RingR", size = Vector3.new(0.12, 0.72, 0.72), offset = CFrame.new(0.45, 0, 0), color = cuffs.color, material = cuffs.material, shape = Enum.PartType.Cylinder, reflectance = cuffs.reflectance },
			{ name = "CuffHubL", size = Vector3.new(0.2, 0.42, 0.42), offset = CFrame.new(-0.45, 0, 0), color = cuffs.accent, material = Enum.Material.Metal, shape = Enum.PartType.Cylinder, reflectance = 0.1 },
			{ name = "CuffHubR", size = Vector3.new(0.2, 0.42, 0.42), offset = CFrame.new(0.45, 0, 0), color = cuffs.accent, material = Enum.Material.Metal, shape = Enum.PartType.Cylinder, reflectance = 0.1 },
			{ name = "Chain", size = Vector3.new(0.55, 0.1, 0.1), offset = CFrame.new(0, -0.32, 0), color = cuffs.color, material = cuffs.material, reflectance = cuffs.reflectance },
		}
		for _, spec in specs do
			local part = makePreviewPart(spec)
			part.Anchored = true
			part.CFrame = anchor * spec.offset
			part.Parent = cuffsModel
		end
		cuffsModel.Parent = previewWorld
		previewExtra = cuffsModel
	end
end

local function updatePreviewCamera()
	local dir = Vector3.new(math.sin(previewAngle), 0.18, -math.cos(previewAngle)).Unit
	previewCamera.CFrame = CFrame.lookAt(previewCenter + dir * previewDistance, previewCenter)
end

local function rebuildPreview()
	clearPreviewModel()
	local clone = clonePlayerForPreview()
	if not clone then
		return
	end
	previewClone = clone
	local uniformId = previewByCategory.Uniform or GameState.equippedSkin(localPlayer, "Uniform")
	local flashlightId = previewByCategory.Flashlight or GameState.equippedSkin(localPlayer, "Flashlight")
	local badgeId = previewByCategory.Badge or GameState.equippedSkin(localPlayer, "Badge")
	local cuffsId = previewByCategory.Handcuffs or GameState.equippedSkin(localPlayer, "Handcuffs")
	applyPreviewSkins(clone, uniformId, flashlightId, badgeId, cuffsId)

	local boxCF, size = clone:GetBoundingBox()
	if activeCategory == "Badge" then
		local torso = clone:FindFirstChild("UpperTorso")
		previewCenter = if torso and torso:IsA("BasePart") then torso.Position else boxCF.Position + Vector3.new(0, 0.5, 0)
		previewDistance = 3.2
		previewAngle = 0
	else
		previewCenter = boxCF.Position
		local radius = size.Magnitude / 2
		previewDistance = math.max(5.5, radius / math.tan(math.rad(previewCamera.FieldOfView / 2)) * 1.05)
	end
	updatePreviewCamera()
end

---------------------------------------------------------------- список карточек и обновление UI

local cardFrames: { Frame } = {}

local function clearCards()
	for _, f in cardFrames do
		f:Destroy()
	end
	table.clear(cardFrames)
end

local function selectedIdFor(cat: string): string
	local current = previewByCategory[cat]
	if typeof(current) == "string" and (current == "" or GameState.skinInfo(cat, current)) then
		return current
	end
	local equipped = GameState.equippedSkin(localPlayer, cat)
	if equipped ~= "" then
		return equipped
	end
	local catInfo = GameState.skinCategoryInfo(cat)
	local order = if catInfo then catInfo.Order else nil
	return if typeof(order) == "table" and order[1] then order[1] else ""
end

local refresh: () -> ()

local function updateActionAndPreviewHeader()
	local catInfo = GameState.skinCategoryInfo(activeCategory)
	local skinId = selectedIdFor(activeCategory)
	local info = GameState.skinInfo(activeCategory, skinId)
	if not catInfo or not info then
		return
	end
	local catName = tostring(catInfo.Title)
	local skinName = tostring(info.Title)
	previewTitle.Text = string.upper(skinName)
	previewSubtitle.Text = catName

	local owned = GameState.ownsSkin(localPlayer, activeCategory, skinId)
	local equipped = GameState.equippedSkin(localPlayer, activeCategory)
	local isEquipped = equipped == skinId
	local price = GameState.skinPrice(activeCategory, skinId)
	local diamonds = GameState.diamondsOf(localPlayer)
	local status = localPlayer:GetAttribute(PlayerAttr.ProfileStatus)

	if isEquipped then
		if catInfo.AllowUnequip then
			actionButton.setText("UNEQUIP")
			actionButton.setColor(Colors.NavyLight, Colors.White)
			actionButton.setEnabled(true)
		else
			actionButton.setText("EQUIPPED")
			actionButton.setColor(Colors.Gray, Colors.Marble)
			actionButton.setEnabled(false)
		end
	elseif owned then
		actionButton.setText("EQUIP")
		actionButton.setColor(Colors.Green, Colors.White)
		actionButton.setEnabled(true)
	elseif status ~= ProfileStatus.Ready and status ~= ProfileStatus.Offline then
		actionButton.setText("LOADING...")
		actionButton.setColor(Colors.Gray, Colors.Marble)
		actionButton.setEnabled(false)
	elseif diamonds >= price then
		actionButton.setText(("BUY %d 💎"):format(price))
		actionButton.setColor(Colors.Gold, Colors.Dark)
		actionButton.setEnabled(true)
	else
		actionButton.setText(("NEED %d 💎"):format(price))
		actionButton.setColor(Colors.Red, Colors.White)
		actionButton.setEnabled(false)
	end
end

local function makeSwatch(parent: Frame, cat: string, skinId: string, info: { [string]: any })
	local swatch = Theme.new("Frame", {
		Name = "Swatch",
		Position = UDim2.fromOffset(10, 14),
		Size = UDim2.fromOffset(54, 54),
		BackgroundColor3 = Colors.Dark,
		ZIndex = 4,
		Parent = parent,
	}, { Theme.corner(10) :: Instance })

	if cat == "Uniform" then
		swatch.BackgroundColor3 = info.Torso
		Theme.new("Frame", {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, 0, 0.38, 0),
			BackgroundColor3 = info.TorsoDark,
			ZIndex = 5,
			Parent = swatch,
		}, { Theme.corner(6) :: Instance })
		Theme.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.35),
			Size = UDim2.fromOffset(14, 14),
			BackgroundColor3 = info.Trim,
			ZIndex = 6,
			Parent = swatch,
		}, { Theme.corner(4) :: Instance })
	elseif cat == "Flashlight" then
		swatch.BackgroundColor3 = Color3.fromHex("141926")
		Theme.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(36, 36),
			BackgroundColor3 = info.Color,
			ZIndex = 5,
			Parent = swatch,
		}, { Theme.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }) })
	elseif cat == "Badge" then
		swatch.BackgroundColor3 = Color3.fromHex("1A243B")
		local iconName = if skinId == "Crown" then "Medal" elseif skinId == "Shield" then "Classes" else "Exhibit"
		local icon = PixelIcon.new(iconName, true, 5)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		icon.Size = PixelIcon.size(iconName, 2)
		icon.Parent = swatch
	elseif cat == "Handcuffs" then
		swatch.BackgroundColor3 = Color3.fromHex("181C26")
		Theme.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.35, 0.45),
			Size = UDim2.fromOffset(20, 20),
			BackgroundColor3 = info.Color,
			ZIndex = 5,
			Parent = swatch,
		}, { Theme.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }) })
		Theme.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.65, 0.55),
			Size = UDim2.fromOffset(20, 20),
			BackgroundColor3 = info.Color,
			ZIndex = 5,
			Parent = swatch,
		}, { Theme.new("UICorner", { CornerRadius = UDim.new(0.5, 0) }) })
	end
end

refresh = function()
	walletLabel.Text = tostring(GameState.diamondsOf(localPlayer))
	categoryHint.Text = CATEGORY_HINTS[activeCategory] or ""

	for cat, btn in tabButtons do
		if cat == activeCategory then
			btn.setColor(Colors.Gold, Colors.Dark)
		else
			btn.setColor(Colors.NavyLight, Colors.Marble)
		end
	end

	clearCards()
	local catInfo = GameState.skinCategoryInfo(activeCategory)
	if not catInfo or typeof(catInfo.Order) ~= "table" then
		return
	end
	local selectedId = selectedIdFor(activeCategory)
	local equippedId = GameState.equippedSkin(localPlayer, activeCategory)

	local cols = 2
	local gap = 10
	local cardW = math.floor((LIST_W - 12 - gap) / cols)
	local cardH = 88

	for index, skinId in catInfo.Order do
		local info = GameState.skinInfo(activeCategory, skinId)
		if not info then
			continue
		end
		local col = (index - 1) % cols
		local row = (index - 1) // cols
		local owned = GameState.ownsSkin(localPlayer, activeCategory, skinId)
		local isSelected = selectedId == skinId
		local isEquipped = equippedId == skinId
		local price = GameState.skinPrice(activeCategory, skinId)

		local card = Theme.new("Frame", {
			Name = "Card_" .. skinId,
			Position = UDim2.fromOffset(col * (cardW + gap), 4 + row * (cardH + gap)),
			Size = UDim2.fromOffset(cardW, cardH),
			BackgroundColor3 = if isSelected then Color3.fromHex("26365A") else Colors.Navy,
			ZIndex = 3,
			Parent = cardsScroll,
		}, {
			Theme.corner(10) :: Instance,
			Theme.stroke(if isSelected then Colors.Gold elseif isEquipped then Colors.Green else Colors.Gray, if isSelected then 3 else 2) :: Instance,
		})
		table.insert(cardFrames, card)

		makeSwatch(card, activeCategory, skinId, info)

		Theme.pixelLabel({
			Name = "Title",
			Position = UDim2.fromOffset(74, 14),
			Size = UDim2.new(1, -84, 0, 22),
			Text = string.upper(tostring(info.Title)),
			TextColor3 = Colors.White,
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 4,
			Parent = card,
		}, 12, 2)

		local statusText: string
		local statusColor: Color3
		if isEquipped then
			statusText = "EQUIPPED"
			statusColor = Colors.Green
		elseif owned and price > 0 then
			statusText = "OWNED"
			statusColor = Colors.Turquoise
		elseif price <= 0 then
			statusText = "FREE"
			statusColor = Colors.Marble
		else
			statusText = ("%d 💎"):format(price)
			statusColor = Colors.Diamond
		end

		Theme.label({
			Name = "Status",
			Position = UDim2.fromOffset(74, 42),
			Size = UDim2.new(1, -84, 0, 22),
			Font = Theme.BodyFont,
			Text = statusText,
			TextColor3 = statusColor,
			TextXAlignment = Enum.TextXAlignment.Left,
			MaxTextSize = 16,
			ZIndex = 4,
			Parent = card,
		})

		local click = Theme.new("TextButton", {
			Name = "Hit",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Text = "",
			Active = true,
			ZIndex = 6,
			Parent = card,
		})
		click.Activated:Connect(function()
			PixelButton.click()
			previewByCategory[activeCategory] = skinId
			refresh()
			rebuildPreview()
		end)
	end

	local rows = math.max(1, math.ceil(#catInfo.Order / cols))
	cardsScroll.CanvasSize = UDim2.fromOffset(0, 8 + rows * cardH + (rows - 1) * gap)
	updateActionAndPreviewHeader()
end

selectCategory = function(cat: string)
	if activeCategory == cat then
		return
	end
	activeCategory = cat
	previewAngle = 0
	refresh()
	rebuildPreview()
end

onActionPressed = function()
	if busyAction then
		return
	end
	local catInfo = GameState.skinCategoryInfo(activeCategory)
	local skinId = selectedIdFor(activeCategory)
	local info = GameState.skinInfo(activeCategory, skinId)
	if not catInfo or not info then
		return
	end
	local equipped = GameState.equippedSkin(localPlayer, activeCategory)
	if equipped == skinId then
		if catInfo.AllowUnequip then
			busyAction = true
			Remotes.get(Remotes.Names.EquipSkin):FireServer(activeCategory, "")
		end
		return
	end
	if GameState.ownsSkin(localPlayer, activeCategory, skinId) then
		busyAction = true
		Remotes.get(Remotes.Names.EquipSkin):FireServer(activeCategory, skinId)
		return
	end
	local price = GameState.skinPrice(activeCategory, skinId)
	local name = ("%s %s"):format(tostring(info.Title), string.lower(tostring(catInfo.Title)))
	confirmState = { category = activeCategory, skinId = skinId }
	confirmLabel.Text = ("Buy %s for %d 💎?"):format(name, price)
	confirmBackdrop.Visible = true
end

---------------------------------------------------------------- открытие / закрытие и сеть

local function setRotateRunning(running: boolean)
	if running and not rotateConn then
		rotateConn = RunService.RenderStepped:Connect(function(dt: number)
			if activeCategory ~= "Badge" then
				local speed = if localPlayer:GetAttribute(PlayerAttr.SettingLowGraphics) == true then 0.2 else 0.55
				previewAngle += dt * speed
				updatePreviewCamera()
			end
		end)
	elseif not running and rotateConn then
		rotateConn:Disconnect()
		rotateConn = nil
	end
end

onWindowOpen = function()
	closeConfirm()
	for _, cat in SkinsCfg.CategoryOrder do
		previewByCategory[cat] = GameState.equippedSkin(localPlayer, cat)
	end
	previewAngle = 0
	refresh()
	rebuildPreview()
	setRotateRunning(true)
end

onWindowClose = function()
	closeConfirm()
	setRotateRunning(false)
	clearPreviewModel()
end

local purchaseSound: Sound? = nil
local function playPurchaseSound()
	local id = Config.Sounds.Purchase
	if id == "" then
		return
	end
	if not purchaseSound then
		local sound = Instance.new("Sound")
		sound.Name = "SkinPurchase"
		sound.SoundId = id
		sound.Volume = Config.Sounds.ActionVolume
		sound.Parent = SoundService
		Theme.bindEffects(sound)
		purchaseSound = sound
	end
	SoundService:PlayLocalSound(purchaseSound :: Sound)
end

Remotes.get(Remotes.Names.SkinResult).OnClientEvent:Connect(function(ok: boolean, action: string, category: string, skinId: string, message: string)
	busyAction = false
	if ok then
		if typeof(category) == "string" and typeof(skinId) == "string" then
			previewByCategory[category] = skinId
		end
		if action == "Buy" then
			playPurchaseSound()
		end
		showMessage(message, Colors.Green)
	else
		showMessage(message, Colors.Red)
	end
	if window.isOpen() then
		refresh()
		rebuildPreview()
	end
end)

local function onAttrChanged()
	if window.isOpen() then
		refresh()
	end
end

for _, attr in {
	PlayerAttr.Diamonds,
	PlayerAttr.OwnedSkins,
	PlayerAttr.ProfileStatus,
	PlayerAttr.SkinUniform,
	PlayerAttr.SkinFlashlight,
	PlayerAttr.SkinBadge,
	PlayerAttr.SkinHandcuffs,
} do
	localPlayer:GetAttributeChangedSignal(attr):Connect(onAttrChanged)
end

SkinsWindow.open = window.open
SkinsWindow.close = window.close
SkinsWindow.toggle = window.toggle
SkinsWindow.isOpen = window.isOpen

return SkinsWindow
