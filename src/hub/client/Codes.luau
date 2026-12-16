-- Окно промокодов в хабе (этап 9, S4, решение 107): кнопка CODES слева (на телефоне — в «Меню»).
-- Игрок вводит код (регистр не важен) и нажимает REDEEM (или Enter); сервер (ProfileStore) проверяет код,
-- срок действия и профиль и отвечает CodeResult (+5 💎!, ALREADY USED, INVALID CODE, CODE EXPIRED).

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
local MaxLength = Config.CodeSettings.MaxLength

local localPlayer = Players.LocalPlayer

local Codes = {}

local window = PixelWindow.new({ name = "Codes", title = "REDEEM CODE", width = 480, height = 310 })
local content = window.content

Theme.pixelLabel({
	Name = "Hint",
	Position = UDim2.fromOffset(0, 6),
	Size = UDim2.new(1, 0, 0, 16),
	Text = "ENTER A PROMO CODE TO GET DIAMONDS",
	TextColor3 = Colors.Marble,
	ZIndex = 3,
	Parent = content,
}, 8, 1)

local inputFrame = Theme.new("Frame", {
	Name = "InputBox",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 36),
	Size = UDim2.new(1, -32, 0, 56),
	BackgroundTransparency = 1,
	ZIndex = 3,
	Parent = content,
})
local inputInset = PixelWindow.box(inputFrame, Colors.Dark, Colors.Turquoise)

local inputBox = Theme.new("TextBox", {
	Name = "CodeInput",
	Position = UDim2.fromOffset(inputInset + 8, inputInset),
	Size = UDim2.new(1, -2 * (inputInset + 8), 1, -2 * inputInset),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ClearTextOnFocus = false,
	FontFace = Theme.PixelFont,
	Text = "",
	TextSize = 16,
	TextColor3 = Colors.White,
	PlaceholderText = "TYPE OR PASTE A CODE",
	PlaceholderColor3 = Colors.Gray,
	TextXAlignment = Enum.TextXAlignment.Center,
	ZIndex = 5,
	Parent = inputFrame,
}) :: TextBox

local submit: () -> ()
local redeemButton = PixelButton.text({
	name = "Redeem",
	text = "REDEEM",
	color = Colors.Green,
	textSize = 16,
	anchor = Vector2.new(0.5, 0),
	position = UDim2.new(0.5, 0, 0, 108),
	size = UDim2.fromOffset(280, 56),
	zIndex = 4,
	parent = content,
	onActivated = function()
		submit()
	end,
})

local resultRow = Theme.new("Frame", {
	Name = "ResultRow",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 176),
	Size = UDim2.new(1, -24, 0, 32),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 3,
	Parent = content,
})
Theme.new("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	VerticalAlignment = Enum.VerticalAlignment.Center,
	SortOrder = Enum.SortOrder.LayoutOrder,
	Padding = UDim.new(0, 6),
	Parent = resultRow,
})
local resultPrefix = Theme.pixelLabel({
	Name = "Prefix",
	Size = UDim2.fromOffset(0, 20),
	AutomaticSize = Enum.AutomaticSize.X,
	Text = "",
	TextColor3 = Colors.Diamond,
	LayoutOrder = 1,
	ZIndex = 3,
	Parent = resultRow,
}, 14, 2)
local resultDiamond = PixelIcon.new("Diamond", true, 4)
resultDiamond.Size = PixelIcon.size("Diamond", 1)
resultDiamond.LayoutOrder = 2
resultDiamond.Parent = resultRow
Theme.pixelLabel({
	Name = "Suffix",
	Size = UDim2.fromOffset(0, 20),
	AutomaticSize = Enum.AutomaticSize.X,
	Text = "!",
	TextColor3 = Colors.Diamond,
	LayoutOrder = 3,
	ZIndex = 3,
	Parent = resultRow,
}, 14, 2)

local messageLabel = Theme.pixelLabel({
	Name = "Message",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 176),
	Size = UDim2.new(1, -24, 0, 32),
	Text = "",
	TextColor3 = Colors.Red,
	TextWrapped = true,
	ZIndex = 3,
	Parent = content,
}, 12, 2)

local note = Theme.pixelLabel({
	Name = "Note",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -4),
	Size = UDim2.new(1, -20, 0, 14),
	TextColor3 = Color3.fromHex("E8913A"),
	ZIndex = 3,
	Parent = content,
}, 8, 1)

local flash = Theme.new("Frame", {
	Name = "Flash",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Colors.White,
	BackgroundTransparency = 1,
	ZIndex = 30,
	Parent = window.panel,
})
local purchaseSound: Sound? = nil
if Config.Sounds.Purchase ~= "" then
	local sound = Instance.new("Sound")
	sound.SoundId = Config.Sounds.Purchase
	sound.Volume = Config.Sounds.PurchaseVolume
	sound.Parent = window.gui
	Theme.bindEffects(sound)
	purchaseSound = sound
end

---------------------------------------------------------------- состояние и ввод

local waiting = false
local nextAttemptAt = 0
local messageToken = 0

local function clearMessage()
	messageToken += 1
	resultRow.Visible = false
	messageLabel.Text = ""
end

local function showTextMessage(text: string, color: Color3)
	messageToken += 1
	local token = messageToken
	resultRow.Visible = false
	messageLabel.Text = string.upper(Theme.pixelText(text))
	messageLabel.TextColor3 = color
	task.delay(5, function()
		if messageToken == token then
			messageLabel.Text = ""
		end
	end)
end

local function showRewardMessage(reward: number)
	messageToken += 1
	local token = messageToken
	messageLabel.Text = ""
	resultPrefix.Text = ("+%d"):format(reward)
	resultRow.Visible = true
	task.delay(5, function()
		if messageToken == token then
			resultRow.Visible = false
		end
	end)
end

local function refresh()
	local status = localPlayer:GetAttribute(PlayerAttr.ProfileStatus)
	local ready = status == ProfileStatus.Ready or status == ProfileStatus.Offline
	if waiting then
		redeemButton.setText("CHECKING...")
		redeemButton.setColor(Colors.NavyLight)
		redeemButton.setEnabled(false)
	elseif not ready then
		redeemButton.setText(if status == ProfileStatus.Error then "UNAVAILABLE" else "LOADING...")
		redeemButton.setColor(Colors.NavyLight)
		redeemButton.setEnabled(false)
	else
		redeemButton.setText("REDEEM")
		redeemButton.setColor(Colors.Green)
		redeemButton.setEnabled(true)
	end
	note.Text = if status == ProfileStatus.Offline then "NOT SAVED IN STUDIO" else ""
end

function submit()
	local status = localPlayer:GetAttribute(PlayerAttr.ProfileStatus)
	local ready = status == ProfileStatus.Ready or status == ProfileStatus.Offline
	if waiting or not ready then
		return
	end
	local code = string.match(inputBox.Text, "^%s*(.-)%s*$") or ""
	if code == "" then
		showTextMessage("ENTER A CODE", Colors.Red)
		return
	end
	local now = os.clock()
	if now < nextAttemptAt then
		showTextMessage("PLEASE WAIT...", Colors.Marble)
		return
	end
	nextAttemptAt = now + Config.CodeSettings.Cooldown
	waiting = true
	clearMessage()
	refresh()
	Remotes.get(Remotes.Names.RedeemCode):FireServer(code)
	-- Сервер не ответил (сбой сети) — кнопку не держим вечно
	task.delay(15, function()
		if waiting then
			waiting = false
			refresh()
		end
	end)
end

local conns: { RBXScriptConnection } = {}
local function track(conn: RBXScriptConnection)
	table.insert(conns, conn)
end

local fixingText = false
track(inputBox:GetPropertyChangedSignal("Text"):Connect(function()
	if fixingText then
		return
	end
	local clean = string.upper(string.sub(inputBox.Text, 1, MaxLength))
	if clean ~= inputBox.Text then
		fixingText = true
		inputBox.Text = clean
		fixingText = false
	end
end))

track(inputBox.FocusLost:Connect(function(enterPressed)
	if enterPressed then
		submit()
	end
end))

track(Remotes.get(Remotes.Names.CodeResult).OnClientEvent:Connect(function(ok, reward, text)
	waiting = false
	if ok == true and typeof(reward) == "number" and reward > 0 then
		inputBox.Text = ""
		flash.BackgroundTransparency = 0.3
		TweenService:Create(flash, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
		if purchaseSound then
			SoundService:PlayLocalSound(purchaseSound)
		end
		showRewardMessage(reward)
	elseif typeof(text) == "string" then
		showTextMessage(text, Colors.Red)
	end
	refresh()
end))

track(localPlayer:GetAttributeChangedSignal(PlayerAttr.ProfileStatus):Connect(function()
	if window.isOpen() then
		refresh()
	end
end))

window.gui.Destroying:Connect(function()
	for _, conn in conns do
		conn:Disconnect()
	end
	table.clear(conns)
end)

function Codes.open()
	clearMessage()
	refresh()
	window.open()
end

function Codes.toggle()
	if window.isOpen() then
		window.close()
	else
		Codes.open()
	end
end

Codes.close = window.close
Codes.isOpen = window.isOpen

return Codes
