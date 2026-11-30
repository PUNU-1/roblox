-- Фургоны команд хаба (этап 9, S2): 4 фургона охраны, в каждом до 5 мест (Seat).
-- Посадка — по подсказке Enter van (ProximityPrompt), выход — прыжком с сиденья.
-- Логика команды прежняя: первый вошедший — создатель (START NOW и Friends only), отсчёт 15 сек,
-- в конце отсчёта двери закрываются, фургон отъезжает (TweenService), затем команда телепортируется в музей.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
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
	members: { Player }, -- по порядку входа: первый — создатель
	seatOf: { [Player]: Seat },
	joinedAt: { [Player]: number },
	savedJump: { [Player]: SavedJump },
	friendsOnly: boolean,
	endsAt: number, -- когда кончится отсчёт; 0 — отсчёта нет
	state: string, -- GameState.PadState
	stateUntil: number, -- Blocked — до какого времени висит надпись; Launching — когда сдаться и открыть фургон
	launchToken: number,
	message: string,
}

export type Launcher = (team: { Player }) -> (boolean, string?)

local pads: { Pad } = {}
local launcher: Launcher = function(_team: { Player })
	return false, STUDIO_TEXT
end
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
	setAttr(pad.model, PadAttr.FriendsOnly, pad.friendsOnly)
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

local function resetVanTransform(pad: Pad)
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
	if index == 1 then
		pad.friendsOnly = false
	end
	if #pad.members == 0 then
		pad.endsAt = 0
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
	local center = pad.model:GetPivot().Position
	local flatDist = Vector2.new(root.Position.X - center.X, root.Position.Z - center.Z).Magnitude
	if flatDist <= Settings.Van.ExitRadius then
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
	pad.friendsOnly = false
	pad.message = ""
	pad.stateUntil = 0
	pad.endsAt = 0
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

local function animateVanDrive(pad: Pad)
	local cfVal = Instance.new("CFrameValue")
	cfVal.Value = pad.basePivot
	local conn = cfVal.Changed:Connect(function(cf: CFrame)
		pad.model:PivotTo(cf)
	end)
	local target = pad.basePivot * CFrame.new(0, 0, -Settings.Van.DriveDistance)
	local tween = TweenService:Create(cfVal, TweenInfo.new(Settings.Van.DriveSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Value = target,
	})
	tween:Play()
	tween.Completed:Wait()
	conn:Disconnect()
	cfVal:Destroy()
end

-- Отсчёт кончился: двери закрываются, фургон отъезжает, затем команда телепортируется.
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
		animateVanDrive(pad)
		if pad.state ~= PadState.Launching or pad.launchToken ~= token then
			return
		end
		pad.message = "Teleporting to the museum..."
		publish(pad)
		local ok, message = launcher(team)
		if not ok and pad.state == PadState.Launching and pad.launchToken == token then
			local text = message or "Teleport failed — try again"
			local lasting = text == STUDIO_TEXT or text == Teleporter.MuseumNotFoundText
			block(pad, text, if lasting then Settings.BlockedSeconds else Settings.FailedSeconds)
		end
	end)
end

local function findFreeSeat(pad: Pad): Seat?
	for _, seat in pad.seats do
		if seat.Occupant == nil then
			return seat
		end
	end
	return nil
end

local function trySeatPlayer(pad: Pad, player: Player)
	if pad.state ~= PadState.Open or PadService.isLaunching(player) then
		return
	end
	if table.find(pad.members, player) or padOfPlayer(player) ~= nil then
		return
	end
	local alive, humanoid, root = isAlive(player)
	if not (alive and humanoid and root) then
		return
	end
	local dist = (root.Position - pad.model:GetPivot().Position).Magnitude
	if dist > Settings.Van.MaxTriggerDistance then
		return
	end
	if #pad.members >= Config.Players.Max then
		banner({ player }, ("Van %d is full!"):format(pad.index), "danger")
		return
	end
	local creator = pad.members[1]
	if pad.friendsOnly and creator and creator ~= player then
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
				if ok and result == true and player.Parent then
					trySeatPlayer(pad, player)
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

	local seat = findFreeSeat(pad)
	if not seat then
		banner({ player }, ("Van %d is full!"):format(pad.index), "danger")
		return
	end

	table.insert(pad.members, player)
	pad.seatOf[player] = seat
	pad.joinedAt[player] = now()
	setPlayerPad(player, pad.index)
	seat:Sit(humanoid)
	AnalyticsService.funnelStep(player, Config.Analytics.Funnel.EnteredVan)
	if pad.endsAt == 0 then
		pad.endsAt = now() + Settings.CountdownSeconds
	end
	publish(pad)
end

local function update(pad: Pad)
	local time = now()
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
		pad.friendsOnly = false
	end

	if #kept == 0 then
		pad.endsAt = 0
	elseif pad.state == PadState.Open then
		if pad.endsAt == 0 then
			pad.endsAt = time + Settings.CountdownSeconds
		end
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

local function onPadAction(player: Player, action: any, value: any)
	local pad = padOfPlayer(player)
	if not pad or pad.members[1] ~= player or typeof(action) ~= "string" then
		return
	end
	if action == "Start" then
		if pad.state == PadState.Open then
			pad.endsAt = now()
			update(pad)
		end
	elseif action == "FriendsOnly" then
		if typeof(value) == "boolean" and pad.state ~= PadState.Launching then
			pad.friendsOnly = value
			publish(pad)
		end
	end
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
			members = {},
			seatOf = {},
			joinedAt = {},
			savedJump = {},
			friendsOnly = false,
			endsAt = 0,
			state = PadState.Open,
			stateUntil = 0,
			launchToken = 0,
			message = "",
		}
		table.insert(pads, pad)
		publish(pad)

		if prompt then
			prompt.Triggered:Connect(function(player)
				trySeatPlayer(pad, player)
			end)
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
							if player.Parent and pad.state ~= PadState.Launching then
								movePlayerToExit(pad, player, seatIndex)
							end
						end)
						break
					end
				end
			end)
		end
	end

	Remotes.get(Remotes.Names.PadAction).OnServerEvent:Connect(onPadAction)
	Players.PlayerAdded:Connect(function(player)
		setPlayerPad(player, 0)
	end)
	for _, player in Players:GetPlayers() do
		setPlayerPad(player, 0)
	end
	Players.PlayerRemoving:Connect(function(player)
		friendWaiters[player] = nil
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
