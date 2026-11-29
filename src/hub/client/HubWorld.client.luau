-- Интерактив площади хаба (этап 9, S3):
--  • Сундук ежедневного подарка и доска ежедневных заданий: подошёл или нажал F — открылись GIFTS / QUESTS.
--  • 3 ларька с продавцами: CLASSES открывает окно классов, SKINS / STORE показывают «COMING SOON!».
--  • Продавцы (VendorNpc) стоят за прилавком и машут рукой (учитывается SettingLowGraphics).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))

local Client = script.Parent
local ClassesWindow = require(Client:WaitForChild("ClassesWindow"))
local Gifts = require(Client:WaitForChild("Gifts"))
local Quests = require(Client:WaitForChild("Quests"))
local UI = Client:WaitForChild("UI")
local PixelWindow = require(UI:WaitForChild("PixelWindow"))
local Theme = require(UI:WaitForChild("Theme"))

local PlayerAttr = GameState.PlayerAttr
local PadAttr = GameState.PadAttr
local PadState = GameState.PadState
local Settings = Config.Hub

local localPlayer = Players.LocalPlayer
local conns: { RBXScriptConnection } = {}

local function track(conn: RBXScriptConnection)
	table.insert(conns, conn)
end

local map = Workspace:WaitForChild(MapSchema.Root)
local padsFolder = map:FindFirstChild(MapSchema.TeamPads)

local function isLaunching(): boolean
	local index = tonumber(localPlayer:GetAttribute(PlayerAttr.Pad)) or 0
	if index <= 0 or not padsFolder then
		return false
	end
	local pad = padsFolder:FindFirstChild(MapSchema.TeamPadPrefix .. index)
	return pad ~= nil and pad:GetAttribute(PadAttr.State) == PadState.Launching
end

---------------------------------------------------------------- окно «Coming soon!» для SKINS / STORE

local soonWindow = PixelWindow.new({ name = "StallSoon", title = "COMING SOON!", width = 480, height = 220 })
local soonText = Theme.pixelLabel({
	Name = "Text",
	Position = UDim2.fromOffset(16, 12),
	Size = UDim2.new(1, -32, 1, -24),
	TextColor3 = Theme.Colors.Marble,
	TextWrapped = true,
	ZIndex = 3,
	Parent = soonWindow.content,
}, 12, 2)

local function openSoon(title: string, message: string)
	if isLaunching() then
		return
	end
	soonWindow.setTitle(title)
	soonText.Text = message
	soonWindow.open()
end

---------------------------------------------------------------- сундук подарка и доска заданий (подошёл / F)

type TouchZone = { key: string, pad: BasePart, open: () -> (), inside: boolean }
local zones: { TouchZone } = {}

local function registerReward(folder: Instance, modelName: string, promptName: string, openFn: () -> ())
	local model = folder:WaitForChild(modelName, 15)
	if not model then
		return
	end
	local padInst = model:WaitForChild("Pad", 10)
	if not (padInst and padInst:IsA("BasePart")) then
		return
	end
	local prompt = padInst:WaitForChild(promptName, 10)
	if prompt and prompt:IsA("ProximityPrompt") then
		track(prompt.Triggered:Connect(function()
			if not isLaunching() then
				openFn()
			end
		end))
	end
	table.insert(zones, { key = modelName, pad = padInst, open = openFn, inside = false })
end

local worldFolder = map:WaitForChild(MapSchema.HubWorld, 15)
if worldFolder then
	registerReward(worldFolder, MapSchema.GiftChest, "GiftPrompt", Gifts.open)
	registerReward(worldFolder, MapSchema.QuestBoard, "QuestPrompt", function()
		Quests.open(nil)
	end)
end

local zoneAcc = 0
track(RunService.Heartbeat:Connect(function(dt)
	zoneAcc += dt
	if zoneAcc < 0.1 or #zones == 0 then
		return
	end
	zoneAcc = 0
	local char = localPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	local pos = root.Position
	for _, zone in zones do
		local delta = pos - zone.pad.Position
		local flatDist = math.sqrt(delta.X * delta.X + delta.Z * delta.Z)
		local closeY = math.abs(delta.Y) < 6
		if closeY and flatDist <= Settings.WorldTouchRadius then
			if not zone.inside then
				zone.inside = true
				if not isLaunching() and not PixelWindow.anyOpen() then
					zone.open()
				end
			end
		elseif not closeY or flatDist >= Settings.WorldTouchResetRadius then
			zone.inside = false
		end
	end
end))

---------------------------------------------------------------- ларьки с NPC-продавцами

type Joint = Motor6D | AnimationConstraint
type VendorRig = {
	root: BasePart,
	shoulder: Joint,
	elbow: Joint?,
	neck: Joint?,
	waist: Joint?,
	phase: number,
	lastTick: number,
}

local vendors: { VendorRig } = {}

local function findJoint(model: Model, name: string): Joint?
	local inst = model:FindFirstChild(name, true)
	if inst and (inst:IsA("Motor6D") or inst:IsA("AnimationConstraint")) then
		return inst
	end
	return nil
end

local function wireStall(stall: Instance, index: number)
	local kind = stall:GetAttribute("StallKind")
	local counter = stall:WaitForChild("Counter", 10)
	local prompt = counter and counter:WaitForChild("StallPrompt", 10)
	if prompt and prompt:IsA("ProximityPrompt") then
		track(prompt.Triggered:Connect(function()
			if isLaunching() then
				return
			end
			if kind == "Classes" then
				ClassesWindow.open()
			elseif kind == "Skins" then
				openSoon("SKINS - SOON", "Custom uniform colors, flashlight beams, badges, and handcuffs are coming soon!")
			elseif kind == "Store" then
				openSoon("STORE - SOON", "Diamond packs and instant class unlocks are coming soon!")
			end
		end))
	end

	local npc = stall:WaitForChild("VendorNpc", 10)
	if npc and npc:IsA("Model") then
		local root = npc:FindFirstChild("HumanoidRootPart")
		local shoulder = findJoint(npc, "RightShoulder")
		if root and root:IsA("BasePart") and shoulder then
			table.insert(vendors, {
				root = root,
				shoulder = shoulder,
				elbow = findJoint(npc, "RightElbow"),
				neck = findJoint(npc, "Neck"),
				waist = findJoint(npc, "Waist"),
				phase = (index - 1) * 1.3,
				lastTick = 0,
			})
		end
	end
end

local stallsFolder = map:WaitForChild(MapSchema.Stalls, 15)
if stallsFolder then
	for index, stall in stallsFolder:GetChildren() do
		wireStall(stall, index)
	end
	track(stallsFolder.ChildAdded:Connect(function(stall)
		wireStall(stall, #vendors + 1)
	end))
end

RunService:BindToRenderStep("HubVendorsWave", Enum.RenderPriority.Last.Value, function()
	if #vendors == 0 then
		return
	end
	local cam = Workspace.CurrentCamera
	local camPos = if cam then cam.CFrame.Position else nil
	local now = os.clock()
	local low = localPlayer:GetAttribute(PlayerAttr.SettingLowGraphics) == true
	local speed = Settings.VendorWaveSpeed
	local swing = math.rad(Settings.VendorWaveAngle)

	for _, vendor in vendors do
		if not vendor.root.Parent then
			continue
		end
		if camPos and (vendor.root.Position - camPos).Magnitude > Settings.VendorWaveDistance then
			continue
		end
		if low and now - vendor.lastTick < Settings.VendorWaveLowStep then
			continue
		end
		vendor.lastTick = now
		local t = now * speed + vendor.phase
		vendor.shoulder.Transform = CFrame.Angles(math.rad(15), 0, math.rad(145) + math.sin(t) * swing)
		if vendor.elbow then
			vendor.elbow.Transform = CFrame.Angles(math.rad(25), 0, math.rad(15) + math.sin(t - 0.5) * (swing * 0.6))
		end
		if vendor.neck then
			vendor.neck.Transform = CFrame.Angles(math.rad(3) * math.sin(t * 0.35), math.rad(7) * math.sin(t * 0.25), 0)
		end
		if vendor.waist then
			vendor.waist.Transform = CFrame.Angles(0, 0, math.rad(2) * math.sin(t * 0.3))
		end
	end
end)

script.Destroying:Connect(function()
	RunService:UnbindFromRenderStep("HubVendorsWave")
	for _, conn in conns do
		conn:Disconnect()
	end
	table.clear(conns)
end)
