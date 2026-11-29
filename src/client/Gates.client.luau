-- Решётки оператора (блок R2): опускает и поднимает прутья по атрибуту Closed и мигает лампами над проёмом.
-- Закрыта ли решётка, решает сервер (GateService, щит Blocker твёрдый). Двигаем только у себя: плавно и без сети.
-- Поднятые прутья прячутся (Transparency 1) — они внутри толщины стены.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))

local Settings = Config.Gates
local GateAttr = GameState.GateAttr
local LAMP_OFF = Color3.fromHex("4A1414")
local LAMP_RED = Color3.fromHex("FF3030")
local LAMP_YELLOW = Color3.fromHex("FFC830")

if not game:IsLoaded() then
	game.Loaded:Wait()
end
local map = Workspace:WaitForChild(MapSchema.Root)
local gatesFolder = map:WaitForChild(MapSchema.Gates, 60)
if not gatesFolder then
	return
end

type BarPart = { part: BasePart, down: CFrame }
type GateView = {
	model: Model,
	bars: { BarPart },
	lamps: { BasePart },
	lift: number, -- на сколько поднимаются прутья
	amount: number, -- 0 — поднята, 1 — опущена
}

local views: { GateView } = {}

local function setup(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local barsModel = model:WaitForChild("Bars", 10)
	if not barsModel then
		return
	end
	local view: GateView = { model = model, bars = {}, lamps = {}, lift = 10, amount = 0 }
	local top, bottom = -math.huge, math.huge
	for _, part in barsModel:GetChildren() do
		if part:IsA("BasePart") then
			table.insert(view.bars, { part = part, down = part.CFrame })
			top = math.max(top, part.Position.Y + part.Size.Y / 2)
			bottom = math.min(bottom, part.Position.Y - part.Size.Y / 2)
		end
	end
	if top > bottom then
		view.lift = top - bottom + 0.2
	end
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and child.Name == "Lamp" then
			table.insert(view.lamps, child)
		end
	end
	view.amount = if model:GetAttribute(GateAttr.Closed) == true then 1 else 0
	table.insert(views, view)
end

for _, child in gatesFolder:GetChildren() do
	task.spawn(setup, child)
end
gatesFolder.ChildAdded:Connect(function(child)
	task.spawn(setup, child)
end)

local lastAmount: { [GateView]: number } = {}

RunService.Heartbeat:Connect(function(dt)
	local blinkOn = (os.clock() % (Settings.BlinkSeconds * 2)) < Settings.BlinkSeconds
	for _, view in views do
		local model = view.model
		if not model.Parent then
			continue
		end
		local closed = model:GetAttribute(GateAttr.Closed) == true
		local pending = model:GetAttribute(GateAttr.Pending) == true
		-- Падает быстро, поднимается медленнее
		local speed = if closed then 1 / Settings.DropSeconds else 0.5 / Settings.DropSeconds
		local target = if closed then 1 else 0
		local amount = view.amount + math.clamp(target - view.amount, -speed * dt, speed * dt)
		view.amount = amount
		if lastAmount[view] ~= amount then
			lastAmount[view] = amount
			local eased = if closed then amount * amount else 1 - (1 - amount) * (1 - amount)
			local offset = CFrame.new(0, (1 - eased) * view.lift, 0)
			for _, bar in view.bars do
				bar.part.CFrame = offset * bar.down
				bar.part.Transparency = if amount <= 0.001 then 1 else 0
			end
		end
		-- Мигалка: красная — закрыта, жёлтая — ждёт, пока из проёма уйдут
		local lit = (closed or pending) and blinkOn
		local color = if lit then (if closed then LAMP_RED else LAMP_YELLOW) else LAMP_OFF
		for _, lamp in view.lamps do
			if lamp.Color ~= color then
				lamp.Color = color
			end
			local light = lamp:FindFirstChildOfClass("PointLight")
			if light then
				light.Enabled = lit
				light.Color = color
			end
		end
	end
end)
