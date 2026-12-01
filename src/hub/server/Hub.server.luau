-- Хаб (блок 6) — общее лобби игры, отдельное место Hub. Большая комната охраны: раздевалка, стена мониторов,
-- доска рекордов и 5 кругов на полу. Каждый круг — своя команда 1–5 человек; отсчёт кончился — команда
-- телепортируется на свой сервер места Museum. Класс выбирается здесь (карточки, клавиши 1–5) и летит с игроком.
-- Сервер решает всё: кто в команде, когда старт, какой класс уходит в данные телепорта.

local Lighting = game:GetService("Lighting")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local TeleportTicket = require(Shared:WaitForChild("TeleportTicket"))

local Server = script.Parent
local HubBuilder = require(Server:WaitForChild("HubBuilder"))
local PadService = require(Server:WaitForChild("PadService"))
local LeaderboardService = require(Server:WaitForChild("LeaderboardService"))
local HubGames = require(Server:WaitForChild("HubGames"))
local Teleporter = require(Server:WaitForChild("Teleporter"))
local PlaceFinder = require(Server:WaitForChild("PlaceFinder"))
local Uniform = require(Server:WaitForChild("Uniform"))
local ProfileStore = require(Server:WaitForChild("ProfileStore"))
local ProgressService = require(Server:WaitForChild("ProgressService"))
local FriendService = require(Server:WaitForChild("FriendService"))
local Audio = require(Server:WaitForChild("Audio"))
local AnalyticsService = require(Server:WaitForChild("AnalyticsService"))
local MapOptimizer = require(Server:WaitForChild("MapOptimizer"))

local PlayerAttr = GameState.PlayerAttr

-- Свет: тёплый закат на площади (S2, решение 105), фонари уже горят
local light = Config.Hub.Lighting
Lighting.GlobalShadows = true
Lighting.ClockTime = light.ClockTime
Lighting.Brightness = light.Brightness
Lighting.GeographicLatitude = light.GeographicLatitude
Lighting.Ambient = light.Ambient
Lighting.OutdoorAmbient = light.OutdoorAmbient
Lighting.ColorShift_Top = light.ColorShiftTop
Lighting.ColorShift_Bottom = light.ColorShiftBottom

local atmo = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
atmo.Density = light.Atmosphere.Density
atmo.Offset = light.Atmosphere.Offset
atmo.Color = light.Atmosphere.Color
atmo.Decay = light.Atmosphere.Decay
atmo.Glare = light.Atmosphere.Glare
atmo.Haze = light.Atmosphere.Haze
atmo.Parent = Lighting

local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect") or Instance.new("ColorCorrectionEffect")
cc.Brightness = light.ColorCorrection.Brightness
cc.Contrast = light.ColorCorrection.Contrast
cc.Saturation = light.ColorCorrection.Saturation
cc.TintColor = light.ColorCorrection.TintColor
cc.Parent = Lighting

local bloom = Lighting:FindFirstChildOfClass("BloomEffect") or Instance.new("BloomEffect")
bloom.Intensity = light.Bloom.Intensity
bloom.Size = light.Bloom.Size
bloom.Threshold = light.Bloom.Threshold
bloom.Parent = Lighting

PlaceFinder.init("Hub") -- место музея ищется в фоне; строка [PlaceFinder] в Output
Audio.init() -- группы SoundGroup "Music" и "Effects" для настроек громкости
ProfileStore.init() -- алмазы 💎 и купленные классы (этап 4, блок 1)
ProgressService.init() -- опыт, уровни, плашка над головой, задания (этап 6, блок H1); в хабе своя плашка видна
FriendService.startRecords() -- рекорды друзей (этап 6, блок H2)

local map, pads = HubBuilder.build()
PadService.init(pads)
LeaderboardService.init(map) -- доска рекордов: топ-10 команд за всё время и за неделю
HubGames.init(map) -- тир и полоса препятствий (этап 8, блок P), без наград
MapOptimizer.apply(map)
MapOptimizer.logCounts(map)

-- Доска события недели на площади (этап 9, S10): сервер считает неделю UTC по os.time() и обновляет текст
local function formatWeekLeft(seconds: number): string
	local total = math.max(0, math.floor(seconds))
	local days = total // 86400
	local hours = (total % 86400) // 3600
	local mins = (total % 3600) // 60
	if days > 0 then
		return ("ENDS IN %dD %02dH"):format(days, hours)
	end
	return ("ENDS IN %dH %02dM"):format(hours, mins)
end

local function setupWeeklyBoard()
	local world = map:FindFirstChild(MapSchema.HubWorld)
	local board = world and world:FindFirstChild(MapSchema.WeeklyEventBoard)
	local face = board and board:FindFirstChild("BoardFace")
	if not (board and face and face:IsA("BasePart")) then
		return
	end
	local old = face:FindFirstChild("WeeklyBoard")
	if old then
		old:Destroy()
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = "WeeklyBoard"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Parent = face

	local root = Instance.new("Frame")
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = Color3.fromHex("141B2E")
	root.BorderSizePixel = 0
	root.Parent = gui

	local function makeText(y: number, h: number, color: Color3, font: Enum.Font): TextLabel
		local lbl = Instance.new("TextLabel")
		lbl.BackgroundTransparency = 1
		lbl.Position = UDim2.fromScale(0.06, y)
		lbl.Size = UDim2.fromScale(0.88, h)
		lbl.Font = font
		lbl.TextScaled = true
		lbl.TextWrapped = true
		lbl.TextColor3 = color
		lbl.Parent = root
		return lbl
	end

	local titleLbl = makeText(0.08, 0.24, Color3.fromHex("FFD34D"), Enum.Font.FredokaOne)
	local ruleLbl = makeText(0.35, 0.22, Color3.fromHex("E8DCC4"), Enum.Font.GothamBold)
	local questLbl = makeText(0.60, 0.18, Color3.fromHex("6FE3FF"), Enum.Font.GothamBold)
	local timerLbl = makeText(0.81, 0.12, Color3.fromHex("8A93A6"), Enum.Font.GothamBold)

	local function refresh()
		local nowTime = os.time()
		local week = GameState.weekNumber(nowTime)
		local eventId = GameState.weeklyEventIdForWeek(week)
		GameState.set(GameState.Attr.WeeklyEvent, eventId)
		local info = GameState.weeklyEventInfo(eventId)
		if info then
			titleLbl.Text = tostring(info.Title)
			titleLbl.TextColor3 = if typeof(info.Color) == "Color3" then info.Color else Color3.fromHex("FFD34D")
			ruleLbl.Text = tostring(info.Rule)
			questLbl.Text = ("QUEST: %s (+%d DIAMONDS)"):format(tostring(info.QuestText), tonumber(info.QuestReward) or 5)
		end
		timerLbl.Text = formatWeekLeft(GameState.weekEndsAt(week) - nowTime)
	end

	refresh()
	task.spawn(function()
		while board.Parent do
			task.wait(Config.WeeklyEvents.RefreshSeconds)
			refresh()
		end
	end)
	return true
end

GameState.set(GameState.Attr.WeeklyEvent, GameState.weeklyEventId(os.time()))
setupWeeklyBoard()

local bannerRemote = Remotes.get(Remotes.Names.Banner)

---------------------------------------------------------------- телепорт команды в музей

-- Отсчёт круга кончился: свой отдельный сервер музея (ReserveServer) и TeleportAsync всей команды
-- с данными { team, classes }. Место музея находит PlaceFinder. В Studio — надпись «Teleport works only in the
-- published game», в опубликованной игре без места музея — «Museum place not found — ask the owner to publish it».
PadService.setLauncher(function(team: { Player }, run: PadService.Run): (boolean, string?)
	return Teleporter.toReserved(PlaceFinder.museumId(), team, TeleportTicket.pack(team, run))
end)

-- Кто-то не улетел (Roblox отказал уже после отправки) — он остаётся в хабе и видит надпись
Teleporter.onFailed(function(player: Player, message: string)
	PadService.cancelLaunch(player)
	bannerRemote:FireClient(player, message, "danger")
end)

---------------------------------------------------------------- игроки

local connections: { [Player]: { RBXScriptConnection } } = {}

local function onPlayerAdded(player: Player)
	AnalyticsService.funnelStep(player, Config.Analytics.Funnel.JoinedHub)
	-- Вид от третьего лица (решение 75): обычная камера Roblox, мышь свободна. В музее — от первого лица.
	local camera = Config.Hub.Camera
	player.CameraMode = Enum.CameraMode.Classic
	player.CameraMinZoomDistance = camera.MinZoom
	player.CameraMaxZoomDistance = camera.MaxZoom
	player:SetAttribute(PlayerAttr.Role, Config.Classes.Default)
	-- Форма охраны: в хабе все уже в смене (шапки и волосы остаются)
	connections[player] = {
		player.CharacterAppearanceLoaded:Connect(function(character)
			Uniform.apply(character) -- форма и костюм класса (решение 82)
		end),
		Uniform.watch(player), -- выбрал другой класс — костюм переодевается
	}
	-- Вернулся из музея — «Welcome back» и сколько ночей продержалась команда.
	-- Место музея может ещё искаться (PlaceFinder) — ждём в отдельном потоке.
	task.spawn(function()
		local museumPlaceId = PlaceFinder.museumId()
		local ok, joinData = pcall(player.GetJoinData, player)
		local nights = if ok then TeleportTicket.readReturn(joinData, museumPlaceId) else nil
		if nights then
			task.delay(4, function()
				if player.Parent then
					local text = if nights == 1 then "WELCOME BACK! YOUR TEAM SURVIVED 1 NIGHT" else ("WELCOME BACK! YOUR TEAM SURVIVED %d NIGHTS"):format(nights)
					bannerRemote:FireClient(player, text, "info")
				end
			end)
		end
	end)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	onPlayerAdded(player)
	if player.Character and player:HasAppearanceLoaded() then
		Uniform.apply(player.Character)
	end
end
Players.PlayerRemoving:Connect(function(player)
	local list = connections[player]
	if list then
		for _, connection in list do
			connection:Disconnect()
		end
		connections[player] = nil
	end
end)

-- Магазин классов (этап 4, блок 1): покупка за алмазы. Всё проверяет ProfileStore (класс, цена, хватает ли
-- алмазов, не куплен ли уже) по сохранённым данным; один запрос игрока за раз. Ответ — ShopResult.
local shopResultRemote = Remotes.get(Remotes.Names.ShopResult)
local buying: { [Player]: boolean } = {}
Remotes.get(Remotes.Names.BuyClass).OnServerEvent:Connect(function(player, role)
	if typeof(role) ~= "string" or not GameState.classInfo(role) or buying[player] then
		return
	end
	buying[player] = true
	local ok, message = ProfileStore.buyClass(player, role)
	buying[player] = nil
	if player.Parent then
		shopResultRemote:FireClient(player, ok, role, message)
	end
end)
Players.PlayerRemoving:Connect(function(player)
	buying[player] = nil
end)

-- Ежедневный подарок (этап 5, блок A): аргументов нет, день и серию проверяет ProfileStore по сохранённым
-- данным; один запрос игрока за раз. Ответ — GiftResult.
local giftResultRemote = Remotes.get(Remotes.Names.GiftResult)
local claiming: { [Player]: boolean } = {}
Remotes.get(Remotes.Names.ClaimGift).OnServerEvent:Connect(function(player)
	if claiming[player] then
		return
	end
	claiming[player] = true
	local ok, reward, day, message = ProfileStore.claimGift(player)
	claiming[player] = nil
	if player.Parent then
		giftResultRemote:FireClient(player, ok, reward, day, message)
	end
end)
Players.PlayerRemoving:Connect(function(player)
	claiming[player] = nil
end)

-- Промокоды (этап 9, S4): строка до 20 символов, не чаще 1 раза в 2 сек на игрока.
-- Проверку кода, срока и профиля делает ProfileStore (UpdateAsync). Ответ — CodeResult.
local codeResultRemote = Remotes.get(Remotes.Names.CodeResult)
local redeeming: { [Player]: boolean } = {}
local lastRedeemAt: { [Player]: number } = {}
Remotes.get(Remotes.Names.RedeemCode).OnServerEvent:Connect(function(player, rawCode)
	if typeof(rawCode) ~= "string" or #rawCode > Config.CodeSettings.MaxLength or redeeming[player] then
		return
	end
	local now = os.clock()
	if lastRedeemAt[player] and now - lastRedeemAt[player] < Config.CodeSettings.Cooldown then
		return
	end
	lastRedeemAt[player] = now
	redeeming[player] = true
	local ok, reward, message = ProfileStore.redeemCode(player, rawCode)
	redeeming[player] = nil
	if player.Parent then
		codeResultRemote:FireClient(player, ok, reward, message)
	end
end)
Players.PlayerRemoving:Connect(function(player)
	redeeming[player] = nil
	lastRedeemAt[player] = nil
end)

-- Класс (карточки, клавиши 1–5): любой купленный из Config.Classes.Order, пока команда игрока не улетает.
-- Этап 6, блок H1: некупленный — на пробу, если у игрока остался бесплатный забег (тратит его музей).
Remotes.get(Remotes.Names.SetRole).OnServerEvent:Connect(function(player, role)
	if not GameState.classInfo(role) or PadService.isLaunching(player) then
		return
	end
	if not ProfileStore.owns(player, role) and ProfileStore.freeTries(player) <= 0 then
		return
	end
	player:SetAttribute(PlayerAttr.Role, role)
end)

-- Скины за алмазы (этап 9, S7): покупка и надевание. Сервер проверяет категорию, скин, частоту,
-- цену и владение в ProfileStore (UpdateAsync). Один запрос на игрока за раз. Ответ — SkinResult.
local skinResultRemote = Remotes.get(Remotes.Names.SkinResult)
local skinBusy: { [Player]: boolean } = {}
local lastSkinAt: { [Player]: number } = {}

local function skinRateOk(player: Player): boolean
	if skinBusy[player] then
		return false
	end
	local now = os.clock()
	if lastSkinAt[player] and now - lastSkinAt[player] < Config.Skins.Cooldown then
		return false
	end
	lastSkinAt[player] = now
	return true
end

Remotes.get(Remotes.Names.BuySkin).OnServerEvent:Connect(function(player, category, skinId)
	if typeof(category) ~= "string" or typeof(skinId) ~= "string" or not GameState.skinInfo(category, skinId) then
		return
	end
	if not skinRateOk(player) then
		return
	end
	skinBusy[player] = true
	local ok, message = ProfileStore.buySkin(player, category, skinId)
	skinBusy[player] = nil
	if player.Parent then
		skinResultRemote:FireClient(player, ok, "Buy", category, skinId, message)
	end
end)

Remotes.get(Remotes.Names.EquipSkin).OnServerEvent:Connect(function(player, category, skinId)
	if typeof(category) ~= "string" or typeof(skinId) ~= "string" then
		return
	end
	local catInfo = GameState.skinCategoryInfo(category)
	if not catInfo then
		return
	end
	local unequip = skinId == "" and catInfo.AllowUnequip == true
	if not unequip and not GameState.skinInfo(category, skinId) then
		return
	end
	if not skinRateOk(player) then
		return
	end
	skinBusy[player] = true
	local ok, message = ProfileStore.equipSkin(player, category, skinId)
	skinBusy[player] = nil
	if player.Parent then
		skinResultRemote:FireClient(player, ok, "Equip", category, skinId, message)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	skinBusy[player] = nil
	lastSkinAt[player] = nil
end)

-- Магазин за Robux (этап 9, S8): наборы алмазов и класс сразу (ProductId = 0 скрыт).
-- Сервер проверяет аргументы, частоту, загрузку профиля и отсутствие класса перед показом окна Roblox.
local storeResultRemote = Remotes.get(Remotes.Names.StoreResult)
local lastPromptAt: { [Player]: number } = {}
Remotes.get(Remotes.Names.RequestRobuxPurchase).OnServerEvent:Connect(function(player, kind, id)
	if typeof(kind) ~= "string" or typeof(id) ~= "string" or #kind > 20 or #id > 40 then
		return
	end
	local now = os.clock()
	if lastPromptAt[player] and now - lastPromptAt[player] < Config.RobuxProducts.PromptCooldown then
		return
	end
	lastPromptAt[player] = now
	local ok, productId, message = ProfileStore.canPromptRobux(player, kind, id)
	if not ok then
		if player.Parent then
			storeResultRemote:FireClient(player, false, kind, id, message or "Unavailable")
		end
		return
	end
	local prompted, promptErr = pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, player, productId)
	if not prompted then
		warn(("[Hub] PromptProductPurchase failed (%s): %s"):format(tostring(productId), tostring(promptErr)))
		if player.Parent then
			storeResultRemote:FireClient(player, false, kind, id, "Store is not available right now")
		end
	end
end)
Players.PlayerRemoving:Connect(function(player)
	lastPromptAt[player] = nil
end)

-- Престиж (этап 9, S9, решение 112): на 30+ уровне сбросить уровень и опыт до 1 ради звезды P1..P10,
-- постоянного бонуса к опыту и +5 💎. Сервер проверяет частоту, телепорт и профиль в UpdateAsync.
local prestigeResultRemote = Remotes.get(Remotes.Names.PrestigeResult)
local prestiging: { [Player]: boolean } = {}
local lastPrestigeAt: { [Player]: number } = {}
Remotes.get(Remotes.Names.RequestPrestige).OnServerEvent:Connect(function(player)
	if prestiging[player] or PadService.isLaunching(player) then
		return
	end
	local now = os.clock()
	if lastPrestigeAt[player] and now - lastPrestigeAt[player] < Config.Prestige.Cooldown then
		return
	end
	lastPrestigeAt[player] = now
	prestiging[player] = true
	local ok, newPrestige, diamonds, message = ProgressService.prestige(player)
	prestiging[player] = nil
	if player.Parent then
		prestigeResultRemote:FireClient(player, ok, newPrestige, diamonds, message)
	end
end)
Players.PlayerRemoving:Connect(function(player)
	prestiging[player] = nil
	lastPrestigeAt[player] = nil
end)
