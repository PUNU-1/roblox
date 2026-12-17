-- Поимка (блок R, решение 116; этап 10, решение 121): толчок и арест одним нажатием.
--  • Толчок (Tackle): вор ближе Catch.TackleRange и виден — охранник жмёт F (ЛКМ, на телефоне PUSH).
--    Клиент сам делает рывок своим персонажем и шлёт Remote Catch("Tackle", вор). Сервер проверяет фазу, роль,
--    перезарядку, расстояние (с запасом на сеть) и видимость. Попал — вор лежит Catch.DownSeconds;
--    промах (вор уже дальше или увернулся) — охранник спотыкается; Громилу и босса спереди и сбоку не свалить —
--    отталкивает (толкать сзади, в дуге Catch.BehindArc, или когда несёт добычу; иначе сначала шокер).
--  • Арест: пока вор лежит (толчок или шокер) или грабитель сдался / оглушён — Catch("Cuff", вор), одно нажатие
--    (Catch.CuffTaps = 1; если больше — нажатия от всех охранников за Catch.CuffWindow). Не чаще MaxTapsPerSecond.
--  • Арест (блок R4): вор на коленях в наручниках просится (пузырь), монетки, штамп ARRESTED! у того, кто заковал;
--    через Catch.ArrestShowSeconds его забирает полиция. Экспонат — на место.
--    Серия: следующий арест за Combo.Window секунд — DOUBLE / TRIPLE ARREST и деньги ×1,5 / ×2.
--  • Check ID (блок 3): с ночи Фальшивого охранника на каждом охраннике кнопка «Check ID» (держать 1 сек). На настоящем
--    игроке — «ID OK» и короткая перезарядка; на переодетом Фальшивом охраннике та же кнопка — сразу арест.
-- Клиенту не доверяем: всё решает сервер.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local SkinModels = require(Shared:WaitForChild("SkinModels"))

local Server = script.Parent
local ModelLibrary = require(Server:WaitForChild("ModelLibrary"))
local RoleService = require(Server:WaitForChild("RoleService"))
local ScoreService = require(Server:WaitForChild("ScoreService"))
local ThiefService = require(Server:WaitForChild("ThiefService"))
local RobberService = require(Server:WaitForChild("RobberService"))
local Audio = require(Server:WaitForChild("Audio"))
local HeistFx = require(Server:WaitForChild("HeistFx"))

local CatchService = {}

local Catch = Config.Catch
local Sounds = Config.Sounds
local ThiefAttr = GameState.ThiefAttr
local PlayerAttr = GameState.PlayerAttr

local fxRemote = Remotes.get(Remotes.Names.CatchFx)
local bannerRemote = Remotes.get(Remotes.Names.Banner)

local SILVER = Color3.fromHex("C9CED6")
local HANDCUFFS_STUB: { ModelLibrary.StubPart } = {
	{ name = "CuffLeft", size = Vector3.new(0.4, 0.4, 0.15), offset = CFrame.new(-0.4, 0, 0), color = SILVER, material = Enum.Material.Metal },
	{ name = "CuffRight", size = Vector3.new(0.4, 0.4, 0.15), offset = CFrame.new(0.4, 0, 0), color = SILVER, material = Enum.Material.Metal },
	{ name = "Chain", size = Vector3.new(0.45, 0.08, 0.08), offset = CFrame.identity, color = SILVER, material = Enum.Material.Metal },
}

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function attachHandcuffs(model: Model, cuffsSkin: string?)
	local hand = model:FindFirstChild("LeftHand")
	if not (hand and hand:IsA("BasePart")) then
		return
	end
	local cuffs = ModelLibrary.build(MapSchema.Models.Handcuffs, HANDCUFFS_STUB)
	SkinModels.applyHandcuffsStyle(cuffs, cuffsSkin)
	-- Наручники привариваются к левой кисти: у клиентов кисть двигает анимация ареста,
	-- и наручники оказываются между сведёнными руками
	local offset = Catch.HandcuffsOffset
	ModelLibrary.weldTo(cuffs, hand, hand.CFrame * CFrame.new(offset.X, offset.Y, offset.Z))
	cuffs.Parent = model
end

local function rootOf(instance: Instance?): BasePart?
	local root = instance and instance:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Охранник видит вора: между головой и телом вора нет стены и дымового облака (персонажи и воры не мешают).
local function canSee(player: Player, model: Model): boolean
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	local body = model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso") or model:FindFirstChild("HumanoidRootPart")
	if not (head and head:IsA("BasePart") and body and body:IsA("BasePart")) then
		return false
	end
	local ignore: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	local thieves = Workspace:FindFirstChild(MapSchema.Thieves)
	if thieves then
		table.insert(ignore, thieves)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	if HeistFx.throughSmoke(head.Position, body.Position) then
		return false -- дым Карманника (блок R3)
	end
	return Workspace:Raycast(head.Position, body.Position - head.Position, params) == nil
end

-- Серия арестов игрока (блок R4): сколько подряд и когда был последний.
local streaks: { [Player]: { count: number, at: number } } = {}
local random = Random.new()

-- Арест: вор встаёт на колени в наручниках, деньги (с бонусом серии) тому, кто заковал, потом его забирает полиция.
-- Возвращает true, если арест получился.
local function completeArrest(player: Player, model: Model, robber: boolean): boolean
	local thiefRoot = rootOf(model)
	if not thiefRoot then
		return false
	end
	local arrested = if robber then RobberService.arrest(model) else ThiefService.arrest(model)
	if not arrested then
		return false
	end
	local prompt = thiefRoot:FindFirstChild("ArrestPrompt")
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.Enabled = false
	end
	model:SetAttribute(ThiefAttr.CuffTaps, nil)
	model:SetAttribute(ThiefAttr.CuffStartedAt, nil)
	-- Серия: следующий арест за Combo.Window секунд
	local time = now()
	local combo = Catch.Combo
	local streak = streaks[player]
	if streak and time - streak.at <= combo.Window then
		streak.count += 1
		streak.at = time
	else
		streak = { count = 1, at = time }
		streaks[player] = streak
	end
	local multiplier = combo.Multipliers[math.min(streak.count, #combo.Multipliers)] or 1
	local golden = not robber and model:GetAttribute(ThiefAttr.Golden) == true
	local kind = model:GetAttribute(ThiefAttr.Kind)
	local reward = ScoreService.addCatch(player, kind, golden, multiplier)
 local markedBy = tonumber(model:GetAttribute("MarkedBy"))
 if markedBy and markedBy ~= player.UserId and (tonumber(model:GetAttribute("MarkedUntil")) or 0) > now() then
  local helper = Players:GetPlayerByUserId(markedBy)
  if helper and RoleService.isParticipant(helper) then
   local attr = GameState.PlayerAttr.Money
   helper:SetAttribute(attr, (tonumber(helper:GetAttribute(attr)) or 0) + 5)
   Remotes.get(Remotes.Names.Banner):FireClient(helper, "MARK ASSIST  +$5", "info")
  end
 end
	if not robber and kind == "Mastermind" then
		ScoreService.addBossReward(RoleService.participants())
		bannerRemote:FireAllClients(("MASTERMIND CAUGHT! +%d DIAMONDS"):format(Config.Boss.RewardDiamonds), "info")
	elseif not robber and kind == "Phantom" then
		ScoreService.addMiniBossReward(RoleService.participants())
		bannerRemote:FireAllClients(("THE PHANTOM CAUGHT! +%d DIAMOND  +$%d"):format(Config.MiniBoss.RewardDiamonds, Config.MiniBoss.RewardCash), "info")
	end
	model:SetAttribute(ThiefAttr.ArrestReward, reward)
	model:SetAttribute(ThiefAttr.Plea, Catch.Pleas[random:NextInteger(1, #Catch.Pleas)])
	model:SetAttribute(ThiefAttr.ArrestedBy, player.UserId) -- после суммы: «+$» у клиента сразу с бонусом серии
	attachHandcuffs(model, GameState.equippedSkin(player, "Handcuffs"))

	-- Quiet removal; reward and streak were recorded above.
	task.delay(Catch.ArrestShowSeconds, function()
		if not model.Parent then return end
		if robber then RobberService.remove(model) else ThiefService.remove(model) end
	end)
	return true
end

---------------------------------------------------------------- подкат и наручники (блок R)

local lastTackle: { [Player]: number } = {}
local lastTap: { [Player]: number } = {}

local function onTackle(player: Player, model: Model)
	if not ThiefService.isThief(model) or RoleService.isStumbling(player) then
		return -- грабителей налёта не сбивают: их оглушают или они сдаются
	end
	local time = now()
	-- Небольшой запас: часы клиента и сервера чуть расходятся
	if time - (lastTackle[player] or -math.huge) < Catch.TackleCooldown - 0.2 then
		return
	end
	local playerRoot, thiefRoot = rootOf(player.Character), rootOf(model)
	if not (playerRoot and thiefRoot) then
		return
	end
	local distance = (playerRoot.Position - thiefRoot.Position).Magnitude
	local reach = Catch.TackleRange + Catch.ServerDistanceSlack
	if distance > reach * 2 then
		return -- совсем далеко: такого клиент не шлёт
	end
	lastTackle[player] = time
	player:SetAttribute(PlayerAttr.TackleAt, time)
	local result = if distance <= reach and canSee(player, model) then ThiefService.tackle(model, playerRoot.Position) else "miss"
	if result == "hit" then
		Audio.playOnce(Sounds.TackleHit, thiefRoot, Sounds.TackleHitVolume, nil, Sounds.TackleHitSpeed)
		fxRemote:FireClient(player, "Hit", model)
	elseif result == "bounce" then
		-- Громила (решение 117): подкат отскакивает, охранник летит назад — сначала шокер
		RoleService.stumble(player, Catch.MissStumble)
		Audio.playOnce(Sounds.Punch, thiefRoot, Sounds.PunchVolume, nil, Sounds.PunchSpeed)
		fxRemote:FireClient(player, "Bounce", model)
	elseif result == "miss" or result == "dodge" then
		RoleService.stumble(player, Catch.MissStumble)
		Audio.playOnce(Sounds.TackleMiss, playerRoot, Sounds.TackleMissVolume, nil, Sounds.TackleMissSpeed)
		fxRemote:FireClient(player, "Miss", model)
	end
end

-- Можно ли заковывать: вор лежит после подката или шокера; грабитель сдался или оглушён.
local function cuffable(model: Model): (boolean, boolean)
	if ThiefService.isThief(model) then
		return ThiefService.isCuffable(model), false
	elseif RobberService.isRobber(model) then
		return model:GetAttribute(RobberService.ArrestableAttr) == true, true
	end
	return false, false
end

local function onCuff(player: Player, model: Model)
	local time = now()
	if time - (lastTap[player] or -math.huge) < 1 / Catch.MaxTapsPerSecond then
		return
	end
	lastTap[player] = time
	local ok, robber = cuffable(model)
	if not ok then
		return
	end
	local playerRoot, thiefRoot = rootOf(player.Character), rootOf(model)
	if not (playerRoot and thiefRoot) then
		return
	end
	if (playerRoot.Position - thiefRoot.Position).Magnitude > Catch.CuffRange + Catch.ServerDistanceSlack or not canSee(player, model) then
		return
	end
	local started = model:GetAttribute(ThiefAttr.CuffStartedAt)
	local taps = tonumber(model:GetAttribute(ThiefAttr.CuffTaps)) or 0
	if typeof(started) ~= "number" or time - started > Catch.CuffWindow then
		started, taps = time, 0 -- окно кончилось — заново
	end
	taps += 1
	model:SetAttribute(ThiefAttr.CuffStartedAt, started)
	model:SetAttribute(ThiefAttr.CuffTaps, taps)
	GameState.setAction(player, "Arrest", Catch.CuffActionSeconds) -- наручники в руках у себя и у других
	if taps >= Catch.CuffTaps then
		completeArrest(player, model, robber)
	end
end

local function onCatch(player: Player, action: any, target: any)
	if typeof(action) ~= "string" or typeof(target) ~= "Instance" or not target:IsA("Model") then
		return
	end
	if GameState.phase() ~= GameState.Phase.Night or not RoleService.canAct(player) then
		return -- смотрит камеры, лежит после удара Громилы или без сил
	end
	if action == "Tackle" then
		onTackle(player, target)
	elseif action == "Cuff" then
		onCuff(player, target)
	end
end

---------------------------------------------------------------- Фальшивый охранник: Check ID — его арест

-- Когда игрок начал держать F на кнопке (сервер сам проверяет время удержания).
local holdStarted: { [Player]: { prompt: ProximityPrompt, at: number } } = {}
local HOLD_GRACE = 0.5 -- сколько ещё помнить начало удержания после «отпустил» (Triggered может прийти позже)

local function tryCheckArrest(player: Player, model: Model, prompt: ProximityPrompt)
	if GameState.phase() ~= GameState.Phase.Night or not RoleService.canAct(player) then
		return
	end
	local entry = holdStarted[player]
	holdStarted[player] = nil
	-- Начало удержания не дошло до сервера — пускаем (держать F требует сам Roblox); дошло — держал почти полную секунду
	if entry and entry.prompt == prompt and now() - entry.at < Catch.HoldSeconds - 0.3 then
		return
	end
	local playerRoot, thiefRoot = rootOf(player.Character), rootOf(model)
	if not (playerRoot and thiefRoot) then
		return
	end
	if (playerRoot.Position - thiefRoot.Position).Magnitude > Catch.MaxDistance + Catch.ServerDistanceSlack then
		return
	end
	completeArrest(player, model, false)
end

local function hookHold(prompt: ProximityPrompt)
	GameState.holdAction(prompt, "Arrest") -- охранник надевает наручники, пока держит F (этап 8, блок O)
	prompt.PromptButtonHoldBegan:Connect(function(player)
		if RoleService.canAct(player) then
			holdStarted[player] = { prompt = prompt, at = now() }
		end
	end)
	prompt.PromptButtonHoldEnded:Connect(function(player)
		-- Додержал до конца — «отпустил» может прийти раньше Triggered: стираем не сразу
		local entry = holdStarted[player]
		task.delay(HOLD_GRACE, function()
			if entry and holdStarted[player] == entry then
				holdStarted[player] = nil
			end
		end)
	end)
end

-- Кнопка «Check ID» видна, только пока Фальшивый охранник переодет (с ником игрока над головой).
-- Схватил экспонат или его оглушили — кнопка гаснет, дальше его ловят подкатом и наручниками, как всех.
local function syncDisguisePrompt(model: Model, prompt: ProximityPrompt)
	local disguise = model:GetAttribute(ThiefAttr.Disguise)
	prompt.Enabled = typeof(disguise) == "string"
	if typeof(disguise) == "string" then
		prompt.ObjectText = disguise
	end
end

local function onThiefSpawned(model: Model)
	local root = rootOf(model)
	if not root or typeof(model:GetAttribute(ThiefAttr.Disguise)) ~= "string" then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ArrestPrompt"
	prompt.ActionText = "Check ID"
	prompt.HoldDuration = Catch.HoldSeconds
	prompt.MaxActivationDistance = Catch.MaxDistance
	prompt.KeyboardKeyCode = Config.Keys.Action
	prompt.RequiresLineOfSight = false
	syncDisguisePrompt(model, prompt)
	model:GetAttributeChangedSignal(ThiefAttr.Disguise):Connect(function()
		syncDisguisePrompt(model, prompt)
	end)
	prompt.Parent = root
	hookHold(prompt)
	prompt.Triggered:Connect(function(player)
		tryCheckArrest(player, model, prompt)
	end)
end

---------------------------------------------------------------- Check ID на охранниках

local CHECK_PROMPT = "CheckIdPrompt"
local checkActive = false

local function onCheckId(checker: Player, target: Player, prompt: ProximityPrompt)
	if GameState.phase() ~= GameState.Phase.Night or checker == target then
		return
	end
	if not RoleService.canAct(checker) or RoleService.isDowned(target) then
		return
	end
	local checkerRoot, targetRoot = rootOf(checker.Character), rootOf(target.Character)
	if not (checkerRoot and targetRoot) then
		return
	end
	if (checkerRoot.Position - targetRoot.Position).Magnitude > Catch.MaxDistance + Catch.ServerDistanceSlack then
		return
	end
	-- Настоящий охранник: «ID OK» тому, кто проверял, и кнопка ненадолго гаснет
	Remotes.get(Remotes.Names.Banner):FireClient(checker, ("ID OK — %s is a real guard"):format(target.DisplayName), "info")
	prompt.Enabled = false
	task.delay(Catch.CheckIdCooldown, function()
		if prompt.Parent and checkActive and not RoleService.isDowned(target) then
			prompt.Enabled = true
		end
	end)
end

local function addCheckPrompt(player: Player)
	local root = rootOf(player.Character)
	if not root or root:FindFirstChild(CHECK_PROMPT) or not RoleService.isParticipant(player) then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = CHECK_PROMPT
	prompt.ActionText = "Check ID"
	prompt.ObjectText = player.DisplayName
	prompt.HoldDuration = Catch.HoldSeconds
	prompt.MaxActivationDistance = Catch.MaxDistance
	prompt.KeyboardKeyCode = Config.Keys.Action
	prompt.RequiresLineOfSight = false
	prompt.Enabled = not RoleService.isDowned(player) -- на лежащем без сил охраннике — кнопка Revive
	prompt.Parent = root
	prompt.Triggered:Connect(function(checker)
		onCheckId(checker, player, prompt)
	end)
end

local function removeCheckPrompts()
	for _, player in Players:GetPlayers() do
		local root = rootOf(player.Character)
		local prompt = root and root:FindFirstChild(CHECK_PROMPT)
		if prompt then
			prompt:Destroy()
		end
	end
end

-- Ночь началась: с ночи Фальшивого охранника на всех охранниках кнопка Check ID (чтобы его не выдала его кнопка).
function CatchService.beginNight(night: number)
	removeCheckPrompts()
	checkActive = Config.Waves.TestUnlockAll or night >= Config.Plans.FakeGuard.FromNight
	if checkActive then
		for _, player in RoleService.participants() do
			addCheckPrompt(player)
		end
	end
end

function CatchService.endNight()
	checkActive = false
	removeCheckPrompts()
end

local function watchPlayer(player: Player)
	-- Упал без сил — Check ID на нём прячется (на одной клавише F Roblox покажет только Revive), встал — снова видна
	player:GetAttributeChangedSignal(PlayerAttr.Downed):Connect(function()
		local root = rootOf(player.Character)
		local prompt = root and root:FindFirstChild(CHECK_PROMPT)
		if prompt and prompt:IsA("ProximityPrompt") then
			prompt.Enabled = checkActive and not RoleService.isDowned(player)
		end
	end)
	player.CharacterAdded:Connect(function(character)
		-- Новый персонаж посреди ночи тоже получает кнопку (когда появится HumanoidRootPart)
		character:WaitForChild("HumanoidRootPart", 10)
		if checkActive then
			addCheckPrompt(player)
		end
	end)
end

function CatchService.init()
	ThiefService.Spawned.Event:Connect(onThiefSpawned)
	Remotes.get(Remotes.Names.Catch).OnServerEvent:Connect(onCatch)
	Players.PlayerAdded:Connect(watchPlayer)
	Players.PlayerRemoving:Connect(function(player)
		holdStarted[player] = nil
		lastTackle[player] = nil
		lastTap[player] = nil
		streaks[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
end

return CatchService
