-- Фургоны команд хаба (этап 9, S2): 4 фургона охраны, в каждом до 5 мест (Seat).
-- Этап 11, U3 (решение 133): вокруг фургона светящийся барьер (стенки и крыша), внутрь не зайти. Касание барьера
-- (сервер: Touched + расстояние) открывает окно: пустой фургон — окно VAN создателю (места 1–5, кто может войти,
-- сложность, NEW GAME / CONTINUE), фургон с создателем — окно JOIN. Выход — прыжком с сиденья или LEAVE.
-- Отсчёт: создатель один — Config.Hub.AloneSeconds; кто-то присоединился — 15 сек; все места заняты — 5 сек;
-- ONLY ME и START — сразу. В конце отсчёта двери закрываются, фургон отъезжает, команда телепортируется в музей
-- с выбором создателя (TeleportTicket: difficulty, mode, saveOwner).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local PadAttr = GameState.PadAttr
local PadState = GameState.PadState
local PlayerAttr = GameState.PlayerAttr
local Settings = Config.Hub

local Teleporter = require(script.Parent:WaitForChild("Teleporter"))
local AnalyticsService = require(script.Parent:WaitForChild("AnalyticsService"))
local RunSave = require(script.Parent:WaitForChild("RunSave"))

local Barrier = Settings.Barrier

local STUDIO_TEXT = Teleporter.StudioText

local PadService = {}

type SavedJump = { useJumpPower: boolean, jumpPower: number, jumpHeight: number }

type Pad = {
	index: number,
	model: Model,
	basePivot: CFrame,
	seats: { Seat },
	prompt: ProximityPrompt?,
	exitPoint: BasePart?,
	doorLeft: BasePart?,
	doorRight: BasePart?,
	doorLeftOpenCF: CFrame?,
	doorRightOpenCF: CFrame?,
	hingeLeftCF: CFrame?,
	hingeRightCF: CFrame?,
	barrier: { BasePart },
	members: { Player }, -- по порядку входа: первый — создатель
	seatOf: { [Player]: Seat },
	joinedAt: { [Player]: number },
	savedJump: { [Player]: SavedJump },
	-- выбор создателя (окно VAN)
	access: string, -- "Everyone" | "Friends" | "OnlyMe"
	seatsWanted: number, -- 1–5
	difficulty: string,
	mode: string, -- "New" | "Continue"
	saveNight: number, -- CONTINUE: с какой ночи
	createdAt: number, -- когда создатель сел (отсчёт «один»)
	teamAt: number, -- когда присоединился первый после создателя (0 — никого)
	fullAt: number, -- когда заняли все места (0 — не все)
	startAt: number, -- START или ONLY ME: ехать в это время (0 — нет)
	endsAt: number, -- когда кончится отсчёт; 0 — отсчёта нет
	state: string, -- GameState.PadState
	stateUntil: number, -- Blocked — до какого времени висит надпись; Launching — когда сдаться и открыть фургон
	draft: number,
	launchToken: number,
	message: string,
}

export type Run = { difficulty: string, mode: string, saveOwner: number }
export type Launcher = (team: { Player }, run: Run) -> (boolean, string?)

local pads: { Pad } = {}
local launcher: Launcher = function(_team: { Player }, _run: Run)
	return false, STUDIO_TEXT
end
local lastTouch: { [Player]: number } = {}
local lastRemote: { [Player]: number } = {}
local lastSelect: { [Player]: number } = {}
local friendCache: { [string]: boolean } = {}
local friendPending: { [string]: boolean } = {}
local friendWaiters: { [Player]: boolean } = {}

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function isAlive(player: Player): (boolean, Humanoid?, BasePart?)
	local character = player.Character
	if not character then
		return false, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return true, humanoid, root
	end
	return false, nil, nil
end

local function isFriend(creator: Player, player: Player): boolean
	local key = ("%d:%d"):format(creator.UserId, player.UserId)
	local cached = friendCache[key]
	if cached ~= nil then
		return cached
	end
	if not friendPending[key] then
		friendPending[key] = true
		task.spawn(function()
			local ok, result = pcall(creator.IsFriendsWithAsync, creator, player.UserId)
			friendPending[key] = nil
			if not ok then
				warn(("[PadService] Не удалось проверить дружбу %s и %s: %s"):format(creator.Name, player.Name, tostring(result)))
			end
			if ok and creator.Parent and player.Parent then
				friendCache[key] = result == true
			end
		end)
	end
	return false
end

local function padOfPlayer(player: Player): Pad?
	for _, pad in pads do
		if table.find(pad.members, player) then
			return pad
		end
	end
	return nil
end

local function setPlayerPad(player: Player, index: number)
	if player:GetAttribute(PlayerAttr.Pad) ~= index then
		player:SetAttribute(PlayerAttr.Pad, index)
	end
end

local function setAttr(inst: Instance, name: string, value: any)
	if inst:GetAttribute(name) ~= value then
		inst:SetAttribute(name, value)
	end
end

local function publish(pad: Pad)
	local ids = {}
	for _, player in pad.members do
		table.insert(ids, tostring(player.UserId))
	end
	setAttr(pad.model, PadAttr.Team, table.concat(ids, ","))
	setAttr(pad.model, PadAttr.Access, pad.access)
	setAttr(pad.model, PadAttr.Seats, pad.seatsWanted)
	setAttr(pad.model, PadAttr.Difficulty, pad.difficulty)
	setAttr(pad.model, PadAttr.Mode, pad.mode)
	setAttr(pad.model, PadAttr.SaveNight, pad.saveNight)
	setAttr(pad.model, PadAttr.EndsAt, pad.endsAt)
	setAttr(pad.model, PadAttr.State, pad.state)
	setAttr(pad.model, PadAttr.Message, pad.message)
end

local function banner(team: { Player }, text: string, kind: string)
	local remote = Remotes.get(Remotes.Names.Banner)
	for _, player in team do
		if player.Parent then
			remote:FireClient(player, text, kind)
		end
	end
end

local function restoreJump(pad: Pad, player: Player)
	local saved = pad.savedJump[player]
	pad.savedJump[player] = nil
	if not saved then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.UseJumpPower = saved.useJumpPower
		humanoid.JumpPower = saved.jumpPower
		humanoid.JumpHeight = saved.jumpHeight
	end
end

local function lockJump(pad: Pad, player: Player)
	if pad.savedJump[player] then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		pad.savedJump[player] = {
			useJumpPower = humanoid.UseJumpPower,
			jumpPower = humanoid.JumpPower,
			jumpHeight = humanoid.JumpHeight,
		}
		humanoid.JumpPower = 0
		humanoid.JumpHeight = 0
	end
end

local function setPromptEnabled(pad: Pad, enabled: boolean)
	if pad.prompt then
		pad.prompt.Enabled = enabled
	end
end

-- Фургон опустел — выбор создателя по умолчанию.
local function resetConfig(pad: Pad)
	pad.access = "Everyone"
	pad.seatsWanted = Settings.DefaultSeats
	pad.difficulty = Config.DifficultyLevels.Default
	pad.mode = "New"
	pad.saveNight = 0
	pad.createdAt = 0
	pad.teamAt = 0
	pad.fullAt = 0
	pad.startAt = 0
	pad.endsAt = 0
end

-- Ушёл создатель — им становится следующий; сохранение было у прежнего, поэтому дальше новая игра.
local function creatorChanged(pad: Pad)
	if pad.state == PadState.Creating then
		pad.state = PadState.Open
		pad.stateUntil = 0
	end
	if #pad.members == 0 then
		resetConfig(pad)
		return
	end
	pad.mode = "New"
	pad.saveNight = 0
	if pad.access == "OnlyMe" then
		pad.access = "Everyone"
	end
end

local driveConns: { [Pad]: RBXScriptConnection } = {}

local function stopVanDrive(pad: Pad)
	local conn = driveConns[pad]
	if conn then
		conn:Disconnect()
		driveConns[pad] = nil
	end
end

local function resetVanTransform(pad: Pad)
	stopVanDrive(pad)
	pad.model:PivotTo(pad.basePivot)
	if pad.doorLeft and pad.doorLeftOpenCF then
		pad.doorLeft.CFrame = pad.doorLeftOpenCF
	end
	if pad.doorRight and pad.doorRightOpenCF then
		pad.doorRight.CFrame = pad.doorRightOpenCF
	end
end

local function removeMember(pad: Pad, player: Player)
	local index = table.find(pad.members, player)
	if not index then
		return
	end
	table.remove(pad.members, index)
	pad.seatOf[player] = nil
	pad.joinedAt[player] = nil
	restoreJump(pad, player)
	if player.Parent then
		setPlayerPad(player, 0)
	end
	if index == 1 or #pad.members == 0 then
		creatorChanged(pad)
	end
end

local function movePlayerToExit(pad: Pad, player: Player, slotIndex: number?)
	local exitPart = pad.exitPoint
	if not exitPart then
		return
	end
	local ok, humanoid, root = isAlive(player)
	if not ok or not humanoid or not root or humanoid.SeatPart ~= nil then
		return
	end
	-- внутри барьера (сам выйти не сможет) — ставим за дверями
	-- Базовая точка модели — Roof (сдвинута от центра пола), поэтому берём начало от ExitPoint
	local vanOrigin = exitPart.CFrame * CFrame.new(0, -2.5, -(Barrier.Front - Barrier.ExitBehind))
	local localPos = vanOrigin:PointToObjectSpace(root.Position)
	if math.abs(localPos.X) < Barrier.HalfWidth + 1 and localPos.Z > Barrier.Front - 1 and localPos.Z < Barrier.Back + 1 then
		local lateral = ((slotIndex or 3) - 3) * 1.4
		local targetCF = exitPart.CFrame * CFrame.new(lateral, 0, 0)
		local character = player.Character
		if character then
			character:PivotTo(targetCF)
		end
	end
end

local function block(pad: Pad, message: string, seconds: number)
	pad.state = PadState.Blocked
	pad.message = message
	pad.stateUntil = now() + seconds
	pad.endsAt = 0
	resetVanTransform(pad)
	for _, player in pad.members do
		restoreJump(pad, player)
	end
	setPromptEnabled(pad, false)
	publish(pad)
	banner(pad.members, message, "danger")
end

local function reopen(pad: Pad)
	pad.state = PadState.Open
	pad.message = ""
	pad.stateUntil = 0
	pad.startAt = 0
	pad.endsAt = 0
	if #pad.members > 0 then
		local t = now()
		pad.createdAt = t
		pad.teamAt = if #pad.members >= 2 then t else 0
		pad.fullAt = if #pad.members >= math.min(pad.seatsWanted, Config.Players.Max) then t else 0
	else
		pad.createdAt = 0
		pad.teamAt = 0
		pad.fullAt = 0
	end
	resetVanTransform(pad)
	for _, player in pad.members do
		restoreJump(pad, player)
	end
	setPromptEnabled(pad, true)
end

local function animateDoorsClose(pad: Pad)
	local hingeL, hingeR = pad.hingeLeftCF, pad.hingeRightCF
	local doorL, doorR = pad.doorLeft, pad.doorRight
	if not (hingeL and hingeR and doorL and doorR) then
		return
	end
	local openAngle = math.rad(Settings.Van.DoorOpenAngle)
	local angleVal = Instance.new("NumberValue")
	angleVal.Value = openAngle
	local conn = angleVal.Changed:Connect(function(a: number)
		doorL.CFrame = hingeL * CFrame.Angles(0, -a, 0) * CFrame.new(1.7, 0, 0)
		doorR.CFrame = hingeR * CFrame.Angles(0, a, 0) * CFrame.new(-1.7, 0, 0)
	end)
	local tween = TweenService:Create(angleVal, TweenInfo.new(Settings.Van.DoorSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Value = 0,
	})
	tween:Play()
	tween.Completed:Wait()
	conn:Disconnect()
	angleVal:Destroy()
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Continuously turns the van onto the E/W road and drives downrange so it never stops abruptly while teleporting.
local function startVanDrive(pad: Pad, token: number)
	stopVanDrive(pad)
	local turnDir = if pad.index <= 2 then -1 else 1
	local radius = 6.5
	local turnSeconds = 1.15
	local startedAt = os.clock()
	local lastAt = startedAt
	local cruiseDist = 0
	local turnEndCf = CFrame.new(-turnDir * radius, 0, -radius) * CFrame.Angles(0, turnDir * (math.pi / 2), 0)

	driveConns[pad] = RunService.Heartbeat:Connect(function()
		if pad.state ~= PadState.Launching or pad.launchToken ~= token or not pad.model.Parent then
			stopVanDrive(pad)
			return
		end
		local nowClock = os.clock()
		local dt = math.min(0.05, nowClock - lastAt)
		lastAt = nowClock
		local t = nowClock - startedAt

		if t <= turnSeconds then
			local k = smooth(t / turnSeconds)
			local absA = (math.pi / 2) * k
			local localOff = Vector3.new(-turnDir * radius * (1 - math.cos(absA)), 0, -radius * math.sin(absA))
			local cf = pad.basePivot * CFrame.new(localOff) * CFrame.Angles(0, turnDir * absA, 0)
			pad.model:PivotTo(cf)
		else
			local afterT = t - turnSeconds
			local speed = math.min(46, 18 + afterT * 18)
			cruiseDist += speed * dt
			if cruiseDist > 95 then
				stopVanDrive(pad)
				return
			end
			local bob = math.sin(afterT * 16) * 0.04
			local cf = pad.basePivot * turnEndCf * CFrame.new(0, bob, -cruiseDist)
			pad.model:PivotTo(cf)
		end
	end)
end

-- Countdown finished: doors close, van pulls smoothly onto the road and keeps driving while teleport runs in parallel.
local function launch(pad: Pad)
	pad.launchToken += 1
	local token = pad.launchToken
	pad.state = PadState.Launching
	pad.message = "Departing for the museum..."
	pad.stateUntil = now() + Settings.LaunchTimeout
	setPromptEnabled(pad, false)
	for _, player in pad.members do
		lockJump(pad, player)
	end
	publish(pad)

	local team = table.clone(pad.members)
	task.spawn(function()
		animateDoorsClose(pad)
		if pad.state ~= PadState.Launching or pad.launchToken ~= token then
			return
		end
		startVanDrive(pad, token)
		task.wait(0.95)
		if pad.state ~= PadState.Launching or pad.launchToken ~= token then
			return
		end
		pad.message = "Teleporting to the museum..."
		publish(pad)
		local creator = team[1]
		local ok, message = launcher(team, {
			difficulty = pad.difficulty,
			mode = pad.mode,
			saveOwner = if creator then creator.UserId else 0,
		})
		if not ok and pad.state == PadState.Launching and pad.launchToken == token then
			local text = message or "Teleport failed — try again"
			local lasting = text == STUDIO_TEXT or text == Teleporter.MuseumNotFoundText
			block(pad, text, if lasting then Settings.BlockedSeconds else Settings.FailedSeconds)
		end
	end)
end

local function findFreeSeat(pad: Pad): Seat?
	for _, seat in pad.seats do
		local assigned=false
		for _,taken in pad.seatOf do
			if taken==seat then assigned=true; break end
		end
		if seat.Occupant==nil and not assigned then
			return seat
		end
	end
	return nil
end

-- Посадить игрока (создателя из окна VAN или присоединившегося из окна JOIN). Места и друзей проверяют раньше.
local function seatPlayer(pad: Pad, player: Player): boolean
	local alive, humanoid = isAlive(player)
	local seat = findFreeSeat(pad)
	if not (alive and humanoid and seat) then
		return false
	end
	table.insert(pad.members, player)
	pad.seatOf[player] = seat
	pad.joinedAt[player] = now()
	setPlayerPad(player, pad.index)
	if player.Character then
		player.Character:PivotTo(seat.CFrame * CFrame.new(0, 2, 0))
	end
	seat:Sit(humanoid)
	AnalyticsService.funnelStep(player, Config.Analytics.Funnel.EnteredVan)
	if #pad.members == 2 and pad.teamAt == 0 then
		pad.teamAt = now()
	end
	return true
end

local function tryJoin(pad: Pad, player: Player)
	if pad.state ~= PadState.Open or PadService.isLaunching(player) then
		return
	end
	if table.find(pad.members, player) or padOfPlayer(player) ~= nil then
		return
	end
	local creator = pad.members[1]
	if not creator then
		return -- пустой фургон создают через окно VAN
	end
	if #pad.members >= math.min(pad.seatsWanted, Config.Players.Max) then
		banner({ player }, ("Van %d is full!"):format(pad.index), "danger")
		return
	end
	if pad.access == "OnlyMe" then
		banner({ player }, ("%s plays alone"):format(creator.DisplayName), "danger")
		return
	end
	if pad.access == "Friends" then
		local key = ("%d:%d"):format(creator.UserId, player.UserId)
		if friendCache[key] == nil then
			if friendWaiters[player] then
				return
			end
			friendWaiters[player] = true
			task.spawn(function()
				local ok, result = pcall(creator.IsFriendsWithAsync, creator, player.UserId)
				friendWaiters[player] = nil
				if ok and creator.Parent and player.Parent then
					friendCache[key] = result == true
				end
				if ok and result == true and player.Parent and pad.members[1]==creator then
					tryJoin(pad, player)
				elseif player.Parent then
					banner({ player }, ("Friends of %s only"):format(creator.DisplayName), "danger")
				end
			end)
			return
		elseif not isFriend(creator, player) then
			banner({ player }, ("Friends of %s only"):format(creator.DisplayName), "danger")
			return
		end
	end
	if seatPlayer(pad, player) then
		publish(pad)
	end
end

local function onLeave(player: Player)
	local pad = padOfPlayer(player)
	if not pad or pad.state == PadState.Launching then
		return
	end
	local seat = pad.seatOf[player]
	local slot = if seat then table.find(pad.seats, seat) else nil
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid then
		humanoid.Sit = false
	end
	if seat then
		local weld = seat:FindFirstChild("SeatWeld")
		if weld then
			weld:Destroy()
		end
	end
	removeMember(pad, player)
	publish(pad)
	task.delay(0.05, function()
		if player.Parent and not padOfPlayer(player) and pad.state ~= PadState.Launching then
			movePlayerToExit(pad, player, slot)
		end
	end)
end

local function update(pad: Pad)
	local time = now()
	if pad.state == PadState.Creating and time >= pad.stateUntil and pad.members[1] then
		local owner = pad.members[1]
		onLeave(owner)
		banner({owner}, "Room setup expired. Choose a van again.", "info")
		return
	end
	if pad.state == PadState.Launching then
		local still: { Player } = {}
		for _, player in pad.members do
			if player.Parent then
				table.insert(still, player)
			else
				pad.seatOf[player] = nil
				pad.joinedAt[player] = nil
				pad.savedJump[player] = nil
			end
		end
		pad.members = still
		if #still == 0 or time >= pad.stateUntil then
			reopen(pad)
		end
		publish(pad)
		return
	end
	if pad.state == PadState.Blocked and time >= pad.stateUntil then
		reopen(pad)
	end

	local kept: { Player } = {}
	local creatorLeft = false
	for index, player in pad.members do
		local seat = pad.seatOf[player]
		local alive, humanoid = isAlive(player)
		local grace = (time - (pad.joinedAt[player] or 0)) < 0.6
		local seated = alive and humanoid ~= nil and seat ~= nil and (seat.Occupant == humanoid or grace)
		if player.Parent and seated then
			table.insert(kept, player)
		else
			if index == 1 then
				creatorLeft = true
			end
			pad.seatOf[player] = nil
			pad.joinedAt[player] = nil
			restoreJump(pad, player)
			if player.Parent then
				setPlayerPad(player, 0)
			end
		end
	end
	pad.members = kept
	if creatorLeft or #kept == 0 then
		creatorChanged(pad)
	end

	if #kept == 0 then
		pad.endsAt = 0
	elseif pad.state == PadState.Open then
		-- Отсчёт — самое раннее из: создатель один, кто-то присоединился, все места заняты, START
		if #kept < 2 then
			pad.teamAt = 0
		elseif pad.teamAt == 0 then
			pad.teamAt = time
		end
		if #kept < math.min(pad.seatsWanted, Config.Players.Max) then
			pad.fullAt = 0
		elseif pad.fullAt == 0 then
			pad.fullAt = time
		end
		if pad.createdAt == 0 then
			pad.createdAt = time
		end
		local target = pad.createdAt + Settings.AloneSeconds
		if pad.teamAt > 0 then
			target = math.min(target, pad.teamAt + Settings.CountdownSeconds)
		end
		if pad.fullAt > 0 then
			target = math.min(target, pad.fullAt + Settings.FullSeconds)
		end
		if pad.startAt > 0 then
			target = math.min(target, pad.startAt)
		end
		pad.endsAt = target
		if time >= pad.endsAt then
			launch(pad)
			return
		end
	end
	publish(pad)
end

function PadService.isLaunching(player: Player): boolean
	local pad = padOfPlayer(player)
	return pad ~= nil and pad.state == PadState.Launching
end

function PadService.cancelLaunch(player: Player)
	local pad = padOfPlayer(player)
	if not pad or pad.state ~= PadState.Launching then
		return
	end
	removeMember(pad, player)
	if #pad.members == 0 then
		reopen(pad)
	end
	publish(pad)
end

function PadService.setLauncher(fn: Launcher)
	launcher = fn
end

---------------------------------------------------------------- окна фургона (этап 11, U3)

local function padByIndex(index: any): Pad?
	if typeof(index) ~= "number" or index ~= math.floor(index) then
		return nil
	end
	return pads[index]
end

local function remoteRateOk(player: Player): boolean
	local t = os.clock()
	local last = lastRemote[player]
	if last and t - last < Settings.RemoteCooldown then
		return false
	end
	lastRemote[player] = t
	return true
end

local function ownsDraft(pad: Pad, player: Player, draft: any): boolean
	return pad.state == PadState.Creating and pad.members[1] == player and pad.draft == draft
end

local function selectVan(player: Player, pad: Pad, expectedLeader: any, solo: boolean?)
	if padOfPlayer(player) or not isAlive(player) then return end
	if pad.state ~= PadState.Open or (pad.members[1] and pad.members[1].UserId or nil) ~= expectedLeader then
		banner({player}, "Van unavailable. Please choose another.", "info")
		return
	end
	if pad.members[1] then
		Remotes.get(Remotes.Names.VanOpen):FireClient(player,pad.index,nil,nil,expectedLeader)
		return
	end
	-- Lock before any yielding save lookup. A new draft invalidates older callbacks.
	pad.draft += 1
	local draft=pad.draft
	pad.state=PadState.Creating
	pad.stateUntil=now()+90
	if not seatPlayer(pad,player) then
		creatorChanged(pad)
		publish(pad)
		banner({player}, "Unable to sit. Try again.", "info")
		return
	end
	publish(pad)
	task.spawn(function()
		local ok,save,loaded=pcall(RunSave.summary,player.UserId,solo == true)
		if not player.Parent or not ownsDraft(pad,player,draft) then return end
		if not ok or loaded == false then
			onLeave(player)
			banner({player},"Could not load your save. Please retry.","danger")
			return
		end
		pad.stateUntil=now()+90
		Remotes.get(Remotes.Names.VanOpen):FireClient(player,pad.index,save,draft,nil,pad.stateUntil,solo == true)
	end)
end

-- Создатель настроил пустой фургон в окне VAN и нажал START.
local function onConfigure(player: Player, index: any, seats: any, access: any, difficulty: any, mode: any, draft: any)
	local pad = padByIndex(index)
	if not pad or not ownsDraft(pad,player,draft) then
		return
	end
	if typeof(seats) ~= "number" or seats ~= math.floor(seats) or seats < 1 or seats > Config.Players.Max then
		return
	end
	if typeof(access) ~= "string" or not table.find(Settings.Access, access) then
		return
	end
	if typeof(difficulty) ~= "string" or not table.find(Config.DifficultyLevels.Order, difficulty) then
		return
	end
	if mode ~= "New" and mode ~= "Continue" then
		return
	end
	local saveNight = 0
	local level: string = difficulty
	if mode == "Continue" then
		local ok,save,loaded = pcall(RunSave.summary,player.UserId,true)
		if not ownsDraft(pad,player,draft) then return end
		if not ok or loaded == false or not save then
			onLeave(player)
			banner({ player }, "No saved run", "danger")
			return
		end
		level = save.difficulty -- при CONTINUE сложность из сохранения
		saveNight = save.night
	end
	-- пока ждали DataStore, фургон могли занять
	if not player.Parent or not ownsDraft(pad,player,draft) then
		return
	end
	resetConfig(pad)
	pad.access = access
	pad.seatsWanted = if access == "OnlyMe" then 1 else seats
	pad.difficulty = level
	pad.mode = mode
	pad.saveNight = saveNight
	pad.state = PadState.Open
	pad.stateUntil = 0
	pad.createdAt = now()
	AnalyticsService.custom(player, if access == "OnlyMe" then "SoloConfigured" else "TeamConfigured", 1)
	if access == "OnlyMe" then
		pad.startAt = now() -- только я — едет сразу
	end
	update(pad)
end

local function onJoin(player: Player, index: any, leaderId: any)
	if not remoteRateOk(player) then
		return
	end
	local pad = padByIndex(index)
	if pad and pad.members[1] and pad.members[1].UserId==leaderId then
		tryJoin(pad, player)
	end
end

local function onStart(player: Player)
	if not remoteRateOk(player) then
		return
	end
	local pad = padOfPlayer(player)
	if pad and pad.members[1] == player and pad.state == PadState.Open then
		pad.startAt = now()
		update(pad)
	end
end

-- Касание барьера: окно VAN (пустой фургон) или JOIN (есть создатель). Сидящим в фургоне окно не нужно.
local function onBarrierTouched(pad: Pad, hit: BasePart)
	local character = hit.Parent
	local player = if character then Players:GetPlayerFromCharacter(character) else nil
	if not player or padOfPlayer(player) ~= nil then
		return
	end
	local time = os.clock()
	local last = lastTouch[player]
	if last and time - last < Barrier.TouchCooldown then
		return
	end
	local alive, _, root = isAlive(player)
	if not (alive and root) or (root.Position - pad.model:GetPivot().Position).Magnitude > Barrier.TouchDistance then
		return
	end
	lastTouch[player] = time
	if pad.state==PadState.Creating then
		banner({player},"Room locked while the host sets up.","info")
		return
	end
	if pad.state ~= PadState.Open then
		banner({ player }, if pad.message ~= "" then pad.message else ("Van %d is leaving"):format(pad.index), "info")
		return
	end
	selectVan(player,pad,if pad.members[1] then pad.members[1].UserId else nil)
end

function PadService.init(models: { Model })
	local openAngle = math.rad(Settings.Van.DoorOpenAngle)
	for index, model in models do
		local seats: { Seat } = {}
		local seatsFolder = model:FindFirstChild("Seats")
		if seatsFolder then
			for i = 1, Config.Players.Max do
				local s = seatsFolder:FindFirstChild("Seat" .. i)
				if s and s:IsA("Seat") then
					table.insert(seats, s)
				end
			end
		end
		local promptPoint = model:FindFirstChild("PromptPoint")
		local prompt = if promptPoint then promptPoint:FindFirstChildOfClass("ProximityPrompt") else nil
		local exitInst = model:FindFirstChild("ExitPoint")
		local exitPoint = if exitInst and exitInst:IsA("BasePart") then exitInst else nil
		local doorLInst = model:FindFirstChild("DoorLeft")
		local doorRInst = model:FindFirstChild("DoorRight")
		local doorLeft = if doorLInst and doorLInst:IsA("BasePart") then doorLInst else nil
		local doorRight = if doorRInst and doorRInst:IsA("BasePart") then doorRInst else nil

		local pad: Pad = {
			index = index,
			model = model,
			basePivot = model:GetPivot(),
			seats = seats,
			prompt = prompt,
			exitPoint = exitPoint,
			doorLeft = doorLeft,
			doorRight = doorRight,
			doorLeftOpenCF = if doorLeft then doorLeft.CFrame else nil,
			doorRightOpenCF = if doorRight then doorRight.CFrame else nil,
			hingeLeftCF = if doorLeft then doorLeft.CFrame * CFrame.new(-1.7, 0, 0) * CFrame.Angles(0, openAngle, 0) else nil,
			hingeRightCF = if doorRight then doorRight.CFrame * CFrame.new(1.7, 0, 0) * CFrame.Angles(0, -openAngle, 0) else nil,
			barrier = {},
			members = {},
			seatOf = {},
			joinedAt = {},
			savedJump = {},
			access = "Everyone",
			seatsWanted = Settings.DefaultSeats,
			difficulty = Config.DifficultyLevels.Default,
			mode = "New",
			saveNight = 0,
			createdAt = 0,
			teamAt = 0,
			fullAt = 0,
			startAt = 0,
			endsAt = 0,
			state = PadState.Open,
			stateUntil = 0,
			draft = 0,
			launchToken = 0,
			message = "",
		}
		table.insert(pads, pad)
		publish(pad)

		if prompt then
			prompt.Enabled = false -- этап 11: вместо подсказки Enter van — барьер и окно
		end
		local barrierFolder = model:FindFirstChild("Barrier")
		if barrierFolder then
			for _, part in barrierFolder:GetChildren() do
				if part:IsA("BasePart") then
					table.insert(pad.barrier, part)
					part.Touched:Connect(function(hit)
						onBarrierTouched(pad, hit)
					end)
				end
			end
		end

		for seatIndex, seat in seats do
			seat:GetPropertyChangedSignal("Occupant"):Connect(function()
				if seat.Occupant ~= nil or pad.state == PadState.Launching then
					return
				end
				for _, player in table.clone(pad.members) do
					if pad.seatOf[player] == seat then
						removeMember(pad, player)
						publish(pad)
						task.defer(function()
							if player.Parent and not padOfPlayer(player) and pad.state ~= PadState.Launching then
								movePlayerToExit(pad, player, seatIndex)
							end
						end)
						break
					end
				end
			end)
		end
	end

	Remotes.get(Remotes.Names.VanSelect).OnServerEvent:Connect(function(player,index,leaderId,solo)
		if os.clock()-(lastSelect[player] or -math.huge)<Settings.RemoteCooldown then return end
		lastSelect[player]=os.clock()
		local pad=padByIndex(index)
		if pad then selectVan(player,pad,leaderId,solo == true) end
	end)
	Remotes.get(Remotes.Names.VanCancel).OnServerEvent:Connect(function(player,index,draft)
		local pad=padByIndex(index)
		if pad and ownsDraft(pad,player,draft) then onLeave(player) end
	end)
	Remotes.get(Remotes.Names.VanConfigure).OnServerEvent:Connect(onConfigure)
	Remotes.get(Remotes.Names.VanJoin).OnServerEvent:Connect(onJoin)
	Remotes.get(Remotes.Names.VanLeave).OnServerEvent:Connect(onLeave)
	Remotes.get(Remotes.Names.VanStart).OnServerEvent:Connect(onStart)
	local function onPlayerAdded(player: Player)
		setPlayerPad(player, 0)
		task.spawn(RunSave.summary, player.UserId) -- кнопка CONTINUE в окне VAN без ожидания
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		friendWaiters[player] = nil
		lastTouch[player] = nil
		lastRemote[player] = nil
		lastSelect[player] = nil
		RunSave.forget(player.UserId)
		local pad = padOfPlayer(player)
		if pad then
			removeMember(pad, player)
			publish(pad)
		end
		local id = tostring(player.UserId)
		for key in friendCache do
			local a, b = string.match(key, "^(-?%d+):(-?%d+)$")
			if a == id or b == id then
				friendCache[key] = nil
			end
		end
	end)

	task.spawn(function()
		while true do
			task.wait(Settings.CheckSeconds)
			for _, pad in pads do
				update(pad)
			end
		end
	end)
end

return PadService
