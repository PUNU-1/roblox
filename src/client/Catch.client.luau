-- Поимка на экране (блок R, решение 116; этап 10, решение 121): толчок и арест одним нажатием.
--  • Каждые 0,05 сек ищем цель: лежащий вор ближе Catch.CuffRange (толчок, шокер; сдавшийся или оглушённый грабитель) —
--    ARREST; иначе вор ближе Catch.TackleRange, которого видно (не за стеной), — PUSH. Вор перед глазами важнее.
--  • Компьютер: F и ЛКМ; геймпад — X. ЛКМ с оружием в руках: лежащего рядом — арест (а не выстрел), стоящего —
--    толчок, если огнестрел сейчас не стреляет (вне налёта). Над целью подсказка «F PUSH» / «F ARREST».
--  • Громила и босс: толкнуть только сзади (Catch.BehindArc) или когда несёт добычу — спереди подсказка GET BEHIND!
--  • Телефон: умная кнопка PUSH / ARREST (Mobile.setCatchAction, SmartButton.client).
--  • Подкат: свой персонаж делает рывок к вору (LinearVelocity на Catch.TackleLungeSeconds), руки и вид — Weapons.client
--    и Guards.client по локальному атрибуту TackleLocalAt. Попал ли — решает сервер (CatchService).
--  • Переодетого Фальшивого охранника не предлагаем: у него кнопка Check ID, как у настоящих (иначе выдали бы его).
-- Клиент только шлёт намерения: Remote Catch("Tackle" | "Cuff", вор).

local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local UI = script.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local Mobile = require(UI:WaitForChild("Mobile"))
local PixelWindow = require(UI:WaitForChild("PixelWindow"))

local Catch = Config.Catch
local PlayerAttr = GameState.PlayerAttr
local ThiefAttr = GameState.ThiefAttr
local Anim = GameState.ThiefAnim

local localPlayer = Players.LocalPlayer
local touchOnly = Theme.touchOnly()
local catchRemote = Remotes.get(Remotes.Names.Catch)

local ACTION = "CatchAction"
local ARRESTABLE = "Arrestable" -- атрибут грабителя (RobberService.ArrestableAttr): сдался или оглушён
-- Вора в этих позах не сбить: уже пойман, лежит, режет стекло на крыше, сдался или «убит»
local NO_TACKLE: { [string]: boolean } = {
	[Anim.Arrest] = true,
	[Anim.Stunned] = true,
	[Anim.Tackled] = true,
	[Anim.Cut] = true,
	[Anim.Surrender] = true,
	[Anim.Knockout] = true,
}

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function number(attr: string): number
	return tonumber(localPlayer:GetAttribute(attr)) or 0
end

local function equipped(): string
	local value = localPlayer:GetAttribute(PlayerAttr.Equipped)
	return if typeof(value) == "string" then value else ""
end

-- Можно ловить: ночь, на смене, на ногах, не смотрит камеры и не в окне.
local function canCatch(): boolean
	if GameState.phase() ~= GameState.Phase.Night or localPlayer:GetAttribute(PlayerAttr.InRound) ~= true then
		return false
	end
	local time = now()
	return localPlayer:GetAttribute(PlayerAttr.ViewingCameras) ~= true
		and localPlayer:GetAttribute(PlayerAttr.Downed) ~= true
		and localPlayer:GetAttribute(PlayerAttr.Spectating) ~= true
		and number(PlayerAttr.KnockedUntil) <= time
		and number(PlayerAttr.StumbleUntil) <= time
		and number(PlayerAttr.ReviveTarget) == 0
		and not PixelWindow.anyOpen()
end

---------------------------------------------------------------- цель

type Mode = "Tackle" | "Cuff"
type Target = { model: Model, mode: Mode }

local function rootOf(instance: Instance?): BasePart?
	local root = instance and instance:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function isCuffable(model: Model): boolean
	if model:GetAttribute(ThiefAttr.Robber) == true then
		return model:GetAttribute(ARRESTABLE) == true
	end
	local anim = model:GetAttribute(GameState.NpcAttr.AnimState)
	return anim == Anim.Tackled or anim == Anim.Stunned or anim == Anim.Surrender
end

-- Громила и босс (решение 121): толкнуть можно со спины (дуга Catch.BehindArc) или когда несёт добычу.
local function pushableFromHere(model: Model, myPosition: Vector3): boolean
	local info = (Config.ThiefTypes :: any)[model:GetAttribute(ThiefAttr.Kind)]
	if not (info and info.NoTackle) then
		return true
	end
	if model:GetAttribute(GameState.NpcAttr.AnimState) == Anim.Carry then
		return true
	end
	local root = rootOf(model)
	if not root then
		return false
	end
	local look = root.CFrame.LookVector
	local toMe = myPosition - root.Position
	local flatLook, flatTo = Vector3.new(look.X, 0, look.Z), Vector3.new(toMe.X, 0, toMe.Z)
	if flatLook.Magnitude < 0.01 or flatTo.Magnitude < 0.01 then
		return false
	end
	return flatLook.Unit:Dot(flatTo.Unit) <= -math.cos(math.rad(Catch.BehindArc / 2))
end

local function isTackleable(model: Model): boolean
	if model:GetAttribute(ThiefAttr.Robber) == true or typeof(model:GetAttribute(ThiefAttr.Disguise)) == "string" then
		return false
	end
	local anim = model:GetAttribute(GameState.NpcAttr.AnimState)
	if typeof(anim) == "string" and NO_TACKLE[anim] then
		return false
	end
	-- Громилу спереди не свалить: с шокером в руках кнопка остаётся TASER
	if equipped() == "Taser" then
		local root = rootOf(localPlayer.Character)
		if root and not pushableFromHere(model, root.Position) then
			return false
		end
	end
	return true
end

-- Сквозь дымовое облако вора (блок R3, HeistFx.smokeCloud) не видно.
local function throughSmoke(from: Vector3, to: Vector3): boolean
	local folder = Workspace:FindFirstChild(MapSchema.Smoke)
	if not folder then
		return false
	end
	local time = now()
	local segment = to - from
	local length = segment.Magnitude
	if length < 0.01 then
		return false
	end
	for _, cloud in folder:GetChildren() do
		local radius = cloud:GetAttribute("SmokeRadius")
		local untilTime = cloud:GetAttribute("SmokeUntil")
		local center = cloud:GetAttribute("SmokeCenter")
		if typeof(radius) == "number" and typeof(untilTime) == "number" and typeof(center) == "Vector3" and untilTime > time then
			local t = math.clamp((center - from):Dot(segment) / (length * length), 0, 1)
			if (from + segment * t - center).Magnitude < radius then
				return true
			end
		end
	end
	return false
end

-- Луч — к корню вора (HumanoidRootPart позы не двигают): у лежащего торс у самого пола, и луч к нему упирался в пол —
-- оглушённого шокером нельзя было арестовать (этап 10, решение 121).
local function visible(from: Vector3, model: Model, thieves: Instance): boolean
	local body = model:FindFirstChild("HumanoidRootPart") or model:FindFirstChild("UpperTorso")
	if not (body and body:IsA("BasePart")) then
		return false
	end
	if throughSmoke(from, body.Position) then
		return false
	end
	local ignore: { Instance } = { thieves }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	local camera = Workspace.CurrentCamera
	if camera then
		table.insert(ignore, camera)
	end
	local localFx = Workspace:FindFirstChild("LocalFx")
	if localFx then
		table.insert(ignore, localFx)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	return Workspace:Raycast(from, body.Position - from, params) == nil
end

local function pickTarget(): Target?
	if not canCatch() then
		return nil
	end
	local thieves = Workspace:FindFirstChild(MapSchema.Thieves)
	local character = localPlayer.Character
	local myRoot = rootOf(character)
	local head = character and character:FindFirstChild("Head")
	if not (thieves and myRoot and head and head:IsA("BasePart")) then
		return nil
	end
	local camera = Workspace.CurrentCamera
	local look = if camera then camera.CFrame.LookVector else myRoot.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	flatLook = if flatLook.Magnitude > 0.01 then flatLook.Unit else Vector3.zAxis
	type Candidate = { model: Model, mode: Mode, score: number }
	local candidates: { Candidate } = {}
	for _, child in thieves:GetChildren() do
		if not child:IsA("Model") or child:GetAttribute(ThiefAttr.FakeAlarm) == true then
			continue -- фальшивый вор ложной тревоги есть только у этого клиента
		end
		local root = rootOf(child)
		if not root then
			continue
		end
		local offset = root.Position - myRoot.Position
		local distance = offset.Magnitude
		local mode: Mode? = nil
		if distance <= Catch.CuffRange and isCuffable(child) then
			mode = "Cuff"
		elseif distance <= Catch.TackleRange and isTackleable(child) then
			mode = "Tackle"
		end
		if mode then
			local flatOffset = Vector3.new(offset.X, 0, offset.Z)
			local dot = if flatOffset.Magnitude > 0.01 then flatLook:Dot(flatOffset.Unit) else 1
			-- Лежащего заковать важнее, чем сбить нового
			local score = distance - Catch.InFrontWeight * dot - (if mode == "Cuff" then 100 else 0)
			table.insert(candidates, { model = child, mode = mode, score = score })
		end
	end
	table.sort(candidates, function(a, b)
		return a.score < b.score
	end)
	for _, candidate in candidates do
		if visible(head.Position, candidate.model, thieves) then
			return { model = candidate.model, mode = candidate.mode }
		end
	end
	return nil
end

---------------------------------------------------------------- рывок

-- Короткая скорость по полу у своего персонажа (сеть: персонажем владеет клиент).
local function push(direction: Vector3, speed: number, seconds: number)
	local root = rootOf(localPlayer.Character)
	if not root or speed < 1 then
		return
	end
	local attachment = root:FindFirstChild("RootAttachment")
	if not (attachment and attachment:IsA("Attachment")) then
		local created = Instance.new("Attachment")
		created.Name = "CatchAttachment"
		created.Parent = root
		attachment = created
	end
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 0.01 then
		return
	end
	flat = flat.Unit
	local old = root:FindFirstChild("CatchPush")
	if old then
		old:Destroy()
	end
	local velocity = Instance.new("LinearVelocity")
	velocity.Name = "CatchPush"
	velocity.Attachment0 = attachment :: Attachment
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	velocity.PrimaryTangentAxis = Vector3.xAxis
	velocity.SecondaryTangentAxis = Vector3.zAxis
	velocity.PlaneVelocity = Vector2.new(flat.X, flat.Z) * speed
	velocity.MaxForce = 1e6
	velocity.Parent = root
	Debris:AddItem(velocity, seconds)
end

local function lunge(model: Model)
	local myRoot, thiefRoot = rootOf(localPlayer.Character), rootOf(model)
	if not (myRoot and thiefRoot) then
		return
	end
	local offset = thiefRoot.Position - myRoot.Position
	local travel = math.max(0, Vector3.new(offset.X, 0, offset.Z).Magnitude - Catch.TackleStopShort)
	push(offset, math.min(Catch.TackleLungeSpeed, travel / Catch.TackleLungeSeconds), Catch.TackleLungeSeconds)
end

---------------------------------------------------------------- нажатие

local current: Target? = nil
local lastTackle = -math.huge
local lastTap = -math.huge

-- true — нажатие ушло в поимку (клавишу дальше не пропускаем)
local function press(): boolean
	local target = current
	if not target or not target.model.Parent then
		return false
	end
	if target.mode == "Tackle" then
		local time = now()
		if time - lastTackle >= Catch.TackleCooldown then
			lastTackle = time
			lunge(target.model)
			localPlayer:SetAttribute(PlayerAttr.TackleLocalAt, time)
			catchRemote:FireServer("Tackle", target.model)
		end
	else
		local clock = os.clock()
		if clock - lastTap >= 1 / (Catch.MaxTapsPerSecond - 2) then
			lastTap = clock
			catchRemote:FireServer("Cuff", target.model)
		end
	end
	return true
end

local sunk = false
local function onAction(_name: string, state: Enum.UserInputState): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		sunk = press()
		return if sunk then Enum.ContextActionResult.Sink else Enum.ContextActionResult.Pass
	end
	if state == Enum.UserInputState.End and sunk then
		sunk = false
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end

-- F и X — выше подсказок ProximityPrompt: есть цель — нажатие наше, нет — идёт дальше как обычно
local bound = false
local function setBound(on: boolean)
	if on == bound then
		return
	end
	bound = on
	if on then
		ContextActionService:BindActionAtPriority(ACTION, onAction, false, Enum.ContextActionPriority.High.Value + 50, Config.Keys.Action, Enum.KeyCode.ButtonX)
	else
		ContextActionService:UnbindAction(ACTION)
		sunk = false
	end
end

-- ЛКМ толкает или арестует (решение 121), если сейчас это важнее выстрела: в руках ничего; лежащий вор рядом;
-- огнестрел вне налёта (он всё равно не стреляет). Шокер по стоящему вору и аптечка — как раньше (Weapons.client).
local FIREARMS = { Pistol = true, Rifle = true, Shotgun = true }
local function mouseClaims(target: Target?): boolean
	if not target then
		return false
	end
	local kind = equipped()
	if kind == "" or target.mode == "Cuff" then
		return true
	end
	return FIREARMS[kind] == true and GameState.get(GameState.Attr.Raid) ~= true
end

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed or input.UserInputType ~= Enum.UserInputType.MouseButton1 then
		return
	end
	if mouseClaims(current) and (equipped() ~= "" or UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter) then
		press()
	end
end)

-- Ответ сервера тому, кто ловил: Громила оттолкнул — отбрасывает назад
Remotes.get(Remotes.Names.CatchFx).OnClientEvent:Connect(function(kind, target)
	if kind == "Bounce" and typeof(target) == "Instance" then
		local myRoot, thiefRoot = rootOf(localPlayer.Character), rootOf(target)
		if myRoot and thiefRoot then
			push(myRoot.Position - thiefRoot.Position, Catch.BounceSpeed, Catch.TackleLungeSeconds)
		end
	end
end)

---------------------------------------------------------------- подсказка над вором (компьютер)

local hint = Instance.new("BillboardGui")
hint.Name = "CatchHint"
hint.Size = UDim2.fromOffset(150, 34)
hint.StudsOffset = Vector3.new(0, 3.4, 0)
hint.AlwaysOnTop = true
hint.LightInfluence = 0
hint.MaxDistance = Catch.TackleRange + 6
hint.Enabled = false
hint.ResetOnSpawn = false
local hintFrame = Instance.new("Frame")
hintFrame.Size = UDim2.fromScale(1, 1)
hintFrame.BackgroundColor3 = Color3.fromRGB(20, 22, 30)
hintFrame.BackgroundTransparency = 0.25
hintFrame.Parent = hint
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 10)
corner.Parent = hintFrame
local keyBox = Instance.new("TextLabel")
keyBox.Size = UDim2.fromOffset(26, 26)
keyBox.Position = UDim2.fromOffset(4, 4)
keyBox.BackgroundColor3 = Color3.fromRGB(245, 245, 245)
keyBox.Text = "F"
keyBox.TextColor3 = Color3.fromRGB(20, 22, 30)
keyBox.Font = Theme.Font
keyBox.TextScaled = true
keyBox.Parent = hintFrame
local keyCorner = Instance.new("UICorner")
keyCorner.CornerRadius = UDim.new(0, 6)
keyCorner.Parent = keyBox
local hintLabel = Instance.new("TextLabel")
hintLabel.BackgroundTransparency = 1
hintLabel.Size = UDim2.new(1, -38, 1, -6)
hintLabel.Position = UDim2.fromOffset(34, 3)
hintLabel.Font = Theme.Font
hintLabel.TextScaled = true
hintLabel.TextXAlignment = Enum.TextXAlignment.Left
hintLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
hintLabel.TextStrokeTransparency = 0.4
hintLabel.Parent = hintFrame
hint.Parent = localPlayer:WaitForChild("PlayerGui")

local function cuffText(model: Model): string
	if Catch.CuffTaps <= 1 then
		return "ARREST"
	end
	local taps = tonumber(model:GetAttribute(ThiefAttr.CuffTaps)) or 0
	return ("ARREST %d/%d"):format(math.clamp(taps, 0, Catch.CuffTaps), Catch.CuffTaps)
end

-- Подпись толчка: Громиле спереди — «зайди сзади» (нажать всё равно можно: он оттолкнёт)
local function pushText(model: Model): (string, boolean)
	local root = rootOf(localPlayer.Character)
	if root and not pushableFromHere(model, root.Position) then
		return "GET BEHIND!", false
	end
	return "PUSH", true
end

---------------------------------------------------------------- умная кнопка телефона

Mobile.setCatchAction(function(): Mobile.Action?
	local target = current
	if not target then
		return nil
	end
	return {
		label = if target.mode == "Tackle" then (pushText(target.model)) else cuffText(target.model),
		icon = "Thief",
		press = function()
			press()
		end,
		release = function() end,
	}
end)

---------------------------------------------------------------- кадр

local nextPick = 0
RunService.Heartbeat:Connect(function()
	local clock = os.clock()
	if clock >= nextPick then
		nextPick = clock + 0.05
		current = pickTarget()
		local claim = if mouseClaims(current) then true else nil
		if localPlayer:GetAttribute(PlayerAttr.CatchClaimLocal) ~= claim then
			localPlayer:SetAttribute(PlayerAttr.CatchClaimLocal, claim)
		end
	end
	local target = current
	if target and not target.model.Parent then
		current, target = nil, nil
	end
	setBound(GameState.phase() == GameState.Phase.Night and localPlayer:GetAttribute(PlayerAttr.InRound) == true)
	local head = target and (target.model:FindFirstChild("Head") or rootOf(target.model))
	if target and head and not touchOnly then
		hint.Adornee = head
		hint.Enabled = true
		keyBox.Text = if UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then "X" else "F"
		if target.mode == "Tackle" then
			local text, ok = pushText(target.model)
			hintLabel.Text = text
			hintLabel.TextColor3 = if ok then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(255, 150, 60)
		else
			hintLabel.Text = cuffText(target.model)
			hintLabel.TextColor3 = Color3.fromRGB(255, 214, 64)
		end
	else
		hint.Enabled = false
		hint.Adornee = nil
	end
end)

localPlayer.CharacterAdded:Connect(function()
	current = nil
	sunk = false
end)
