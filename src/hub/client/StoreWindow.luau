--!strict
-- Окно STORE в хабе (этап 9, S8, решение 111): покупки за Robux (наборы алмазов и класс сразу).
-- Открывается у ларька STORE на площади или кнопкой STORE слева (на телефоне — в «Меню»).
-- Товары с ProductId = 0 скрыты; если нет ни одного активного товара, окно показывает COMING SOON.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local UI = script.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local PixelIcon = require(UI:WaitForChild("PixelIcon"))
local PixelButton = require(UI:WaitForChild("PixelButton"))
local PixelWindow = require(UI:WaitForChild("PixelWindow"))

local Colors = Theme.Colors
local PlayerAttr = GameState.PlayerAttr
local ProfileStatus = GameState.ProfileStatus
local RobuxCfg = Config.RobuxProducts

local localPlayer = Players.LocalPlayer

local StoreWindow = {}

local PANEL_W, PANEL_H = 760, 520

local CLASS_ICONS: { [string]: string } = {
	Operator = "Phone",
	Medic = "Medic",
	Technician = "Sensor",
	Scout = "Scout",
	DogHandler = "Classes",
	Assault = "Rifle",
	Detective = "Detective",
	Keeper = "Keeper",
}

local conns: { RBXScriptConnection } = {}
local function track(conn: RBXScriptConnection)
	table.insert(conns, conn)
end

local priceCache: { [number]: number } = {}
local priceFetching: { [number]: boolean } = {}
local promptBusy = false
local busyToken = 0

local onWindowOpen: () -> ()
local onWindowClose: () -> ()

local window = PixelWindow.new({
	name = "StoreWindow",
	title = "STORE",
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

-- Баланс алмазов справа в заголовке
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

---------------------------------------------------------------- заглушка COMING SOON (пока все ProductId = 0)

local soonBox = Theme.new("Frame", {
	Name = "ComingSoon",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.47),
	Size = UDim2.new(1, -48, 0, 250),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 3,
	Parent = content,
})
PixelWindow.box(soonBox, Colors.Navy, Colors.Green)

local soonIcon = PixelIcon.new("Store", true, 5)
soonIcon.AnchorPoint = Vector2.new(0.5, 0)
soonIcon.Position = UDim2.new(0.5, 0, 0, 28)
soonIcon.Size = PixelIcon.size("Store", 4)
soonIcon.Parent = soonBox

Theme.pixelLabel({
	Name = "Title",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 112),
	Size = UDim2.new(1, -32, 0, 32),
	Text = "COMING SOON",
	TextColor3 = Colors.Gold,
	ZIndex = 5,
	Parent = soonBox,
}, 22, 2)

Theme.pixelLabel({
	Name = "Sub",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 156),
	Size = UDim2.new(1, -48, 0, 60),
	Text = "Diamond packs and instant class unlocks for Robux are coming soon!",
	TextColor3 = Colors.Marble,
	TextWrapped = true,
	ZIndex = 5,
	Parent = soonBox,
}, 10, 1)

---------------------------------------------------------------- список товаров

local contentW = PANEL_W - 2 * window.inset - 16
local scroll = Theme.new("ScrollingFrame", {
	Name = "Products",
	Position = UDim2.fromOffset(8, 6),
	Size = UDim2.new(1, -16, 1, -48),
	CanvasSize = UDim2.fromOffset(0, 0),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 6,
	ScrollBarImageColor3 = Colors.Gold,
	ZIndex = 3,
	Parent = content,
})

local messageLabel = Theme.pixelLabel({
	Name = "Message",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -6),
	Size = UDim2.new(1, -24, 0, 22),
	Text = "",
	TextColor3 = Colors.Marble,
	ZIndex = 4,
	Parent = content,
}, 10, 1)

local flash = Theme.new("Frame", {
	Name = "Flash",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Colors.Green,
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ZIndex = 12,
	Parent = panel,
})

local celebrateLabel = Theme.pixelLabel({
	Name = "Celebrate",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.45),
	Size = UDim2.new(1, -40, 0, 64),
	Text = "",
	TextColor3 = Colors.Gold,
	Visible = false,
	ZIndex = 13,
	Parent = panel,
}, 24, 3)

local function showMessage(text: string, color: Color3?)
	messageLabel.Text = text
	messageLabel.TextColor3 = color or Colors.Marble
end

local purchaseSound: Sound? = nil
local function playPurchaseSound()
	local id = Config.Sounds.Purchase
	if id == "" then
		return
	end
	if not purchaseSound then
		local sound = Instance.new("Sound")
		sound.Name = "StorePurchase"
		sound.SoundId = id
		sound.Volume = Config.Sounds.ActionVolume
		sound.Parent = SoundService
		Theme.bindEffects(sound)
		purchaseSound = sound
	end
	SoundService:PlayLocalSound(purchaseSound :: Sound)
end

local function celebrate(text: string)
	flash.BackgroundTransparency = 0.65
	TweenService:Create(flash, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
	playPurchaseSound()
	celebrateLabel.Text = string.upper(text)
	celebrateLabel.Visible = true
	celebrateLabel.Size = UDim2.new(1, -40, 0, 36)
	TweenService:Create(celebrateLabel, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.new(1, -40, 0, 68) }):Play()
	local shown = celebrateLabel.Text
	task.delay(2.2, function()
		if celebrateLabel.Text == shown then
			celebrateLabel.Visible = false
		end
	end)
end

local refresh: () -> ()

local function ensurePrice(productId: number)
	if productId <= 0 or priceCache[productId] or priceFetching[productId] then
		return
	end
	priceFetching[productId] = true
	task.spawn(function()
		local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, productId, Enum.InfoType.Product)
		priceFetching[productId] = nil
		if ok and typeof(info) == "table" then
			local price = tonumber((info :: any).PriceInRobux)
			if price and price > 0 then
				priceCache[productId] = math.floor(price)
				if window.isOpen() then
					refresh()
				end
			end
		end
	end)
end

local function priceText(productId: number): string
	local price = priceCache[productId]
	if price and price > 0 then
		return ("R$ %d"):format(price)
	end
	return "BUY"
end

local function requestPurchase(kind: string, id: string)
	if promptBusy then
		return
	end
	local status = localPlayer:GetAttribute(PlayerAttr.ProfileStatus)
	if status == ProfileStatus.Loading or status == nil then
		showMessage("Profile is loading — try again in a moment", Colors.Gold)
		return
	elseif status == ProfileStatus.Error then
		showMessage("Profile is not responding — try again in a moment", Colors.Red)
		return
	end
	if kind == "Class" and GameState.ownsClass(localPlayer, id) then
		showMessage("Class is already unlocked!", Colors.Green)
		return
	end
	promptBusy = true
	busyToken += 1
	local token = busyToken
	task.delay(RobuxCfg.PromptCooldown, function()
		if busyToken == token then
			promptBusy = false
		end
	end)
	showMessage("Opening Roblox checkout...", Colors.Marble)
	Remotes.get(Remotes.Names.RequestRobuxPurchase):FireServer(kind, id)
end

---------------------------------------------------------------- карточки товаров

type ProductCard = {
	kind: string,
	id: string,
	productId: number,
	button: PixelButton.TextButtonObject,
}

local activeCards: { ProductCard } = {}

local function clearScroll()
	table.clear(activeCards)
	for _, child in scroll:GetChildren() do
		child:Destroy()
	end
end

local function rebuildProducts()
	clearScroll()

	local activePacks: { { key: string, productId: number, amount: number, title: string } } = {}
	for _, packKey in RobuxCfg.DiamondOrder do
		local pid = GameState.robuxDiamondProductId(packKey)
		if pid > 0 then
			local pack = (RobuxCfg.Diamonds :: any)[packKey]
			local amount = if typeof(pack) == "table" then math.max(0, math.floor(tonumber(pack.Amount) or 0)) else 0
			if amount > 0 then
				table.insert(activePacks, {
					key = packKey,
					productId = pid,
					amount = amount,
					title = tostring(pack.Title or (amount .. " DIAMONDS")),
				})
				ensurePrice(pid)
			end
		end
	end

	local activeClasses: { { role: string, productId: number, title: string, ability: string, color: Color3 } } = {}
	for _, role in Config.Classes.Order do
		local pid = GameState.robuxClassProductId(role)
		if pid > 0 then
			local info = GameState.classInfo(role)
			if info then
				table.insert(activeClasses, {
					role = role,
					productId = pid,
					title = tostring(info.Title),
					ability = tostring(info.AbilityTitle or ""),
					color = info.Color :: Color3,
				})
				ensurePrice(pid)
			end
		end
	end

	local hasAny = #activePacks > 0 or #activeClasses > 0
	soonBox.Visible = not hasAny
	scroll.Visible = hasAny
	if not hasAny then
		scroll.CanvasSize = UDim2.fromOffset(0, 0)
		return
	end

	local areaW = contentW - 16
	local y = 4

	if #activePacks > 0 then
		Theme.pixelLabel({
			Name = "PacksHeader",
			Position = UDim2.fromOffset(4, y),
			Size = UDim2.fromOffset(areaW - 8, 20),
			Text = "DIAMOND PACKS",
			TextColor3 = Colors.Diamond,
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 4,
			Parent = scroll,
		}, 12, 1)
		y += 28

		local gap = 12
		local count = #activePacks
		local cardW = math.min(240, math.floor((areaW - (count - 1) * gap) / count))
		local rowW = count * cardW + (count - 1) * gap
		local startX = math.max(0, math.floor((areaW - rowW) / 2))
		local cardH = 164

		for index, pack in activePacks do
			local card = Theme.new("Frame", {
				Name = "Pack_" .. pack.key,
				Position = UDim2.fromOffset(startX + (index - 1) * (cardW + gap), y),
				Size = UDim2.fromOffset(cardW, cardH),
				BackgroundTransparency = 1,
				ZIndex = 3,
				Parent = scroll,
			})
			PixelWindow.box(card, Colors.Navy, Colors.Diamond)

			Theme.pixelLabel({
				Name = "Title",
				Position = UDim2.fromOffset(8, 12),
				Size = UDim2.new(1, -16, 0, 18),
				Text = pack.title,
				TextColor3 = Colors.Marble,
				ZIndex = 5,
				Parent = card,
			}, 9, 1)

			local gemRow = Theme.new("Frame", {
				Name = "AmountRow",
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 42),
				Size = UDim2.new(1, -16, 0, 42),
				BackgroundTransparency = 1,
				ZIndex = 4,
				Parent = card,
			})
			Theme.new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 8),
				Parent = gemRow,
			})
			local gemIcon = PixelIcon.new("Diamond", true, 4)
			gemIcon.Size = PixelIcon.size("Diamond", 2)
			gemIcon.LayoutOrder = 1
			gemIcon.Parent = gemRow
			Theme.pixelLabel({
				Name = "Amount",
				Size = UDim2.fromOffset(0, 26),
				AutomaticSize = Enum.AutomaticSize.X,
				Text = "+" .. tostring(pack.amount),
				TextColor3 = Colors.Diamond,
				LayoutOrder = 2,
				ZIndex = 5,
				Parent = gemRow,
			}, 18, 2)

			local btn = PixelButton.text({
				name = "Buy_" .. pack.key,
				text = priceText(pack.productId),
				color = Colors.Green,
				textSize = 12,
				cell = 2,
				anchor = Vector2.new(0.5, 1),
				position = UDim2.new(0.5, 0, 1, -14),
				size = UDim2.new(1, -28, 0, 42),
				zIndex = 5,
				parent = card,
				onActivated = function()
					requestPurchase("Diamonds", pack.key)
				end,
			})
			table.insert(activeCards, {
				kind = "Diamonds",
				id = pack.key,
				productId = pack.productId,
				button = btn,
			})
		end
		y += cardH + 18
	end

	if #activeClasses > 0 then
		Theme.pixelLabel({
			Name = "ClassesHeader",
			Position = UDim2.fromOffset(4, y),
			Size = UDim2.fromOffset(areaW - 8, 20),
			Text = "INSTANT CLASS UNLOCKS",
			TextColor3 = Colors.Gold,
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 4,
			Parent = scroll,
		}, 12, 1)
		y += 28

		local cols = 2
		local gap = 12
		local cardW = math.floor((areaW - gap) / cols)
		local cardH = 78

		for index, item in activeClasses do
			local col = (index - 1) % cols
			local row = (index - 1) // cols
			local card = Theme.new("Frame", {
				Name = "Class_" .. item.role,
				Position = UDim2.fromOffset(col * (cardW + gap), y + row * (cardH + 10)),
				Size = UDim2.fromOffset(cardW, cardH),
				BackgroundTransparency = 1,
				ZIndex = 3,
				Parent = scroll,
			})
			PixelWindow.box(card, Colors.Navy, item.color)

			local iconName = CLASS_ICONS[item.role] or "Classes"
			local icon = PixelIcon.new(iconName, true, 4)
			icon.AnchorPoint = Vector2.new(0, 0.5)
			icon.Position = UDim2.new(0, 14, 0.5, 0)
			icon.Size = PixelIcon.size(iconName, 2)
			icon.Parent = card

			Theme.pixelLabel({
				Name = "Title",
				Position = UDim2.fromOffset(58, 16),
				Size = UDim2.fromOffset(cardW - 178, 20),
				Text = string.upper(item.title),
				TextColor3 = Colors.White,
				TextXAlignment = Enum.TextXAlignment.Left,
				ZIndex = 5,
				Parent = card,
			}, 11, 1)

			Theme.pixelLabel({
				Name = "Ability",
				Position = UDim2.fromOffset(58, 40),
				Size = UDim2.fromOffset(cardW - 178, 18),
				Text = item.ability,
				TextColor3 = item.color,
				TextXAlignment = Enum.TextXAlignment.Left,
				ZIndex = 5,
				Parent = card,
			}, 8, 1)

			local btn = PixelButton.text({
				name = "Buy_" .. item.role,
				text = priceText(item.productId),
				color = Colors.Gold,
				textSize = 11,
				cell = 2,
				anchor = Vector2.new(1, 0.5),
				position = UDim2.new(1, -12, 0.5, 0),
				size = UDim2.fromOffset(104, 42),
				zIndex = 5,
				parent = card,
				onActivated = function()
					requestPurchase("Class", item.role)
				end,
			})
			table.insert(activeCards, {
				kind = "Class",
				id = item.role,
				productId = item.productId,
				button = btn,
			})
		end
		local totalRows = math.ceil(#activeClasses / cols)
		y += totalRows * (cardH + 10)
	end

	scroll.CanvasSize = UDim2.fromOffset(0, y + 6)
end

refresh = function()
	walletLabel.Text = tostring(GameState.diamondsOf(localPlayer))
	if not GameState.hasActiveRobuxProducts() then
		soonBox.Visible = true
		scroll.Visible = false
		return
	end
	if #activeCards == 0 then
		rebuildProducts()
	end
	for _, card in activeCards do
		if card.kind == "Class" and GameState.ownsClass(localPlayer, card.id) then
			card.button.setText("OWNED")
			card.button.setColor(Colors.Gray)
			card.button.setEnabled(false)
		else
			card.button.setText(priceText(card.productId))
			card.button.setColor(if card.kind == "Diamonds" then Colors.Green else Colors.Gold)
			card.button.setEnabled(true)
		end
	end
end

---------------------------------------------------------------- события

track(Remotes.get(Remotes.Names.StoreResult).OnClientEvent:Connect(function(ok, kind, id, message)
	promptBusy = false
	local text = if typeof(message) == "string" then message else ""
	if ok == true then
		celebrate(text)
		showMessage(text, Colors.Green)
		if kind == "Class" and typeof(id) == "string" and GameState.classInfo(id) then
			Remotes.get(Remotes.Names.SetRole):FireServer(id)
		end
	elseif text ~= "" then
		showMessage(text, Colors.Red)
	end
	refresh()
end))

track(MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId: number)
	if userId == localPlayer.UserId then
		promptBusy = false
	end
end))

for _, attr in { PlayerAttr.Diamonds, PlayerAttr.OwnedClasses, PlayerAttr.ProfileStatus } do
	track(localPlayer:GetAttributeChangedSignal(attr):Connect(function()
		if window.isOpen() then
			refresh()
		end
	end))
end

function onWindowOpen()
	promptBusy = false
	celebrateLabel.Visible = false
	scroll.CanvasPosition = Vector2.new(0, 0)
	if GameState.hasActiveRobuxProducts() then
		showMessage("Fixed items only — choose diamonds or unlock a class", Colors.Marble)
	else
		showMessage("Robux products are not configured yet", Colors.Gray)
	end
	refresh()
end

function onWindowClose()
	promptBusy = false
end

StoreWindow.open = window.open
StoreWindow.close = window.close
StoreWindow.toggle = window.toggle
StoreWindow.isOpen = window.isOpen

script.Destroying:Connect(function()
	for _, conn in conns do
		conn:Disconnect()
	end
	table.clear(conns)
end)

return StoreWindow
