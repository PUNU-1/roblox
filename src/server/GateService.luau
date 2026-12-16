-- Решётки оператора (блок R2, решение 116): 8 решёток — в двери центра и в наружной двери каждого крыла (MapBuilder).
-- Тот, кто смотрит камеры (телефон оператора или пульт), нажимает LOCK GATE у камеры решётки (Remote LockGate).
-- Сервер проверяет: ночь, игрок смотрит камеры, камера решётки работает, решётка готова, закрытых меньше MaxClosed.
-- Решётка ждёт, пока из проёма уйдут (Pending), потом опускается на Gates.CloseSeconds: щит Blocker твёрдый — не
-- пройдёт никто, ни вор, ни охрана. Прутья и мигалки двигают клиенты (Gates.client) по атрибутам.
-- Воры с добычей бегут к ближайшему выходу, путь к которому не закрыт (routeBlocked, ThiefService); все выходы
-- закрыты и охранник рядом — вор сдаётся.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Server = script.Parent
local RoleService = require(Server:WaitForChild("RoleService"))
local CameraService = require(Server:WaitForChild("CameraService"))
local Audio = require(Server:WaitForChild("Audio"))

local Settings = Config.Gates
local Sounds = Config.Sounds
local GateAttr = GameState.GateAttr

local GateService = {}

type Gate = {
	model: Model,
	blocker: BasePart,
	side: string,
	kind: string, -- "Center" | "Outer"
	camera: number,
	closed: boolean,
	pending: boolean,
	closedUntil: number,
	readyAt: number,
}

local gates: { [string]: Gate } = {}
local byKey: { [string]: Gate } = {} -- side .. kind
local geometry: Instance? = nil
local cameraPoints: Instance? = nil
local connection: RBXScriptConnection? = nil

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function setState(gate: Gate)
	local model = gate.model
	model:SetAttribute(GateAttr.Closed, gate.closed)
	model:SetAttribute(GateAttr.Pending, gate.pending)
	model:SetAttribute(GateAttr.ClosedUntil, gate.closedUntil)
	model:SetAttribute(GateAttr.ReadyAt, gate.readyAt)
	gate.blocker.CanCollide = gate.closed
end

local function closedCount(): number
	local count = 0
	for _, gate in gates do
		if gate.closed or gate.pending then
			count += 1
		end
	end
	return count
end

local function isClosed(side: string, kind: string): boolean
	local gate = byKey[side .. kind]
	return gate ~= nil and gate.closed
end

-- В проёме кто-то стоит (охрана, вор, турист): решётка его не придавит — ждёт.
local function doorwayBusy(gate: Gate): boolean
	local frame = gate.model:GetPivot()
	local function inside(position: Vector3): boolean
		local offset = frame:PointToObjectSpace(position)
		return math.abs(offset.X) <= Settings.ClearHalfWidth and math.abs(offset.Z) <= Settings.ClearDepth and offset.Y > -3 and offset.Y < 9
	end
	for _, player in Players:GetPlayers() do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") and inside(root.Position) then
			return true
		end
	end
	for _, folderName in { MapSchema.Thieves, MapSchema.Tourists } do
		local folder = Workspace:FindFirstChild(folderName)
		if folder then
			for _, npc in folder:GetChildren() do
				local root = npc:FindFirstChild("HumanoidRootPart")
				if root and root:IsA("BasePart") and inside(root.Position) then
					return true
				end
			end
		end
	end
	return false
end

local function update()
	local time = now()
	for _, gate in gates do
		if gate.pending and not doorwayBusy(gate) then
			gate.pending = false
			gate.closed = true
			gate.closedUntil = time + Settings.CloseSeconds
			setState(gate)
			Audio.playOnce(Sounds.GateClose, gate.blocker, Sounds.GateVolume, nil, Sounds.GateCloseSpeed)
		elseif gate.closed and time >= gate.closedUntil then
			gate.closed = false
			setState(gate)
			Audio.playOnce(Sounds.GateOpen, gate.blocker, Sounds.GateVolume, nil, Sounds.GateOpenSpeed)
		end
	end
end

local function cameraPoint(index: number): BasePart?
	local folder = cameraPoints
	if not folder then
		return nil
	end
	local point = folder:FindFirstChild("Camera" .. index)
	return if point and point:IsA("BasePart") then point else nil
end

local function onLock(player: Player, name: any)
	if typeof(name) ~= "string" or GameState.phase() ~= GameState.Phase.Night then
		return
	end
	if not RoleService.isParticipant(player) or not RoleService.isViewing(player) then
		return -- решётки — только из вида камер
	end
	local gate = gates[name]
	if not gate or gate.closed or gate.pending or now() < gate.readyAt - 0.2 then
		return
	end
	if closedCount() >= Settings.MaxClosed then
		return
	end
	local point = cameraPoint(gate.camera)
	if not point or not CameraService.isWorking(point) then
		return -- камера решётки не куплена, сломана или погасла
	end
	gate.pending = true
	gate.readyAt = now() + Settings.Cooldown
	setState(gate)
	update() -- проём пуст — опускается сразу
end

-- Сторона музея, где стоит точка (по полу под ней): крыло или зал этой стороны; nil — центр.
function GateService.zoneOf(position: Vector3): string?
	local folder = geometry
	if not folder then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { folder }
	local hit = Workspace:Raycast(position + Vector3.new(0, 2, 0), Vector3.new(0, -12, 0), params)
	local hall = hit and hit.Instance:GetAttribute("Hall")
	if typeof(hall) ~= "string" then
		return nil
	end
	local wing = if GameState.isWing(hall) then hall else nil
	if typeof(wing) ~= "string" then
		return nil
	end
	for side, name in GameState.Wings do
		if name == wing then
			return side
		end
	end
	return nil
end

-- Путь от точки к выходу (точка входа из WingService.entrances()) закрыт решёткой.
-- Выход в тамбуре за дверью центра (крыло закрыто) — за решёткой двери центра; наружная дверь крыла — за решёткой
-- наружной двери и, если идти из центра или другого крыла, ещё и за решёткой двери центра этой стороны.
-- Из другого крыла сначала надо вернуться в центр — через решётку двери центра своей стороны.
function GateService.routeBlocked(from: Vector3, exit: BasePart, zone: string?): boolean
	local side = exit:GetAttribute("Side")
	if typeof(side) ~= "string" then
		return false
	end
	local inner = exit:GetAttribute(GameState.EntranceAttr.UntilWing) ~= nil
	-- Both open galleries on a side connect the atrium and the side passage.
	local function separated(direction: string): boolean
		if not isClosed(direction,"Center") then return false end
		if direction=="West" then
			return not (GameState.isHallOpen("Dinosaurs") and GameState.isHallOpen("Sculptures"))
		elseif direction=="East" then
			return not (GameState.isHallOpen("Jewelry") and GameState.isHallOpen("Space"))
		end
		return true
	end
	if zone ~= side then
		if zone and separated(zone) then
			return true
		end
		if separated(side) then
			return true
		end
	end
	return not inner and isClosed(side, "Outer")
end

function GateService.anyClosed(): boolean
	for _, gate in gates do
		if gate.closed then
			return true
		end
	end
	return false
end

local function openAll()
	for _, gate in gates do
		gate.closed = false
		gate.pending = false
		gate.closedUntil = 0
		gate.readyAt = 0
		setState(gate)
	end
end

function GateService.beginNight()
	openAll()
end

function GateService.endNight()
	openAll()
end

function GateService.init(builtMap: Instance)
	geometry = builtMap:FindFirstChild(MapSchema.Geometry)
	cameraPoints = builtMap:FindFirstChild(MapSchema.CameraPoints)
	local folder = builtMap:FindFirstChild(MapSchema.Gates)
	if folder then
		for _, model in folder:GetChildren() do
			local blocker = model:FindFirstChild("Blocker")
			local side = model:GetAttribute(GateAttr.Side)
			local kind = model:GetAttribute(GateAttr.Kind)
			if model:IsA("Model") and blocker and blocker:IsA("BasePart") and typeof(side) == "string" and typeof(kind) == "string" then
				local gate: Gate = {
					model = model,
					blocker = blocker,
					side = side,
					kind = kind,
					camera = tonumber(model:GetAttribute(GateAttr.Camera)) or 1,
					closed = false,
					pending = false,
					closedUntil = 0,
					readyAt = 0,
				}
				gates[model.Name] = gate
				byKey[side .. kind] = gate
				setState(gate)
			end
		end
	else
		warn("[GateService] На карте нет решёток")
	end
	Remotes.get(Remotes.Names.LockGate).OnServerEvent:Connect(onLock)
	if connection then
		connection:Disconnect()
	end
	local accumulator = 0
	connection = RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= Settings.CheckSeconds then
			accumulator = 0
			update()
		end
	end)
end

return GateService
