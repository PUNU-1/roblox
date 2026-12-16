-- Админка владельца (01.12, решение 130): кнопка ADMIN слева (и клавиша F8) открывает панель команд.
-- Скрипт ничего не делает, если UserId игрока нет в Config.Admin.UserIds. Сервер (AdminService) всё равно
-- проверяет UserId сам — кнопки только посылают имя команды.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Theme = require(script.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local localPlayer = Players.LocalPlayer
if not table.find(Config.Admin.UserIds, localPlayer.UserId) then
	return
end

local remote = Remotes.get(Remotes.Names.AdminCommand)
local Settings = Config.Admin

local gui = Instance.new("ScreenGui")
gui.Name = "Admin"
gui.ResetOnSpawn = false
gui.DisplayOrder = 55
gui.Parent = localPlayer:WaitForChild("PlayerGui")

local function style(button: TextButton, color: Color3)
	button.BackgroundColor3 = color
	button.TextColor3 = Color3.new(1, 1, 1)
	button.Font = Theme.Font
	button.TextScaled = true
	button.AutoButtonColor = true
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = button
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Theme.Colors.Dark
	stroke.Thickness = 2
	stroke.Parent = button
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 5)
	padding.PaddingBottom = UDim.new(0, 5)
	padding.Parent = button
end

local toggle = Instance.new("TextButton")
toggle.Name = "Toggle"
toggle.AnchorPoint = Vector2.new(0, 0.5)
toggle.Position = UDim2.new(0, 10, 0.36, 0)
toggle.Size = UDim2.fromOffset(84, 32)
toggle.Text = "ADMIN"
toggle.Parent = gui
style(toggle, Color3.fromRGB(200, 40, 60))

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.AnchorPoint = Vector2.new(0, 0)
panel.Position = UDim2.new(0, 10, 0.36, 22)
panel.Size = UDim2.fromOffset(170, 0)
panel.AutomaticSize = Enum.AutomaticSize.Y
panel.BackgroundColor3 = Theme.Colors.Navy
panel.BackgroundTransparency = 0.1
panel.Visible = false
panel.Parent = gui
local panelCorner = Instance.new("UICorner")
panelCorner.CornerRadius = UDim.new(0, 10)
panelCorner.Parent = panel
Theme.stroke(Theme.Colors.Marble, 2).Parent = panel
local list = Instance.new("UIListLayout")
list.Padding = UDim.new(0, 5)
list.SortOrder = Enum.SortOrder.LayoutOrder
list.Parent = panel
local panelPadding = Instance.new("UIPadding")
for _, side in { "PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight" } do
	(panelPadding :: any)[side] = UDim.new(0, 6)
end
panelPadding.Parent = panel

-- Кнопки: команда сервера и надпись. God — переключатель, надпись меняется по атрибуту AdminGod.
local entries = {
	{ "Money", ("+$%d"):format(Settings.Money), Color3.fromRGB(46, 150, 80) },
	{ "Diamonds", ("+%d DIAMONDS"):format(Settings.Diamonds), Color3.fromRGB(40, 140, 200) },
	{ "SkipPhase", "SKIP DAY / NIGHT", Color3.fromRGB(110, 90, 200) },
	{ "Thief", "SPAWN THIEF", Color3.fromRGB(150, 110, 60) },
	{ "Golden", "GOLDEN THIEF", Color3.fromRGB(200, 160, 40) },
	{ "Boss", "SPAWN BOSS", Color3.fromRGB(160, 50, 140) },
	{ "Raid", "START RAID", Color3.fromRGB(190, 70, 50) },
	{ "Clear", "REMOVE ALL THIEVES", Color3.fromRGB(90, 96, 110) },
	{ "God", "GOD MODE: OFF", Color3.fromRGB(70, 70, 90) },
}
local godButton: TextButton? = nil
for index, entry in entries do
	local button = Instance.new("TextButton")
	button.Name = entry[1]
	button.LayoutOrder = index
	button.Size = UDim2.new(1, 0, 0, 30)
	button.Text = entry[2]
	button.Parent = panel
	style(button, entry[3])
	button.Activated:Connect(function()
		remote:FireServer(entry[1])
	end)
	if entry[1] == "God" then
		godButton = button
	end
	if index == 1 then
		button.Modal = true -- пока панель открыта, мышь свободна (вид от первого лица её запирает)
	end
end

local function refreshGod()
	local on = localPlayer:GetAttribute(GameState.PlayerAttr.AdminGod) == true
	if godButton then
		godButton.Text = if on then "GOD MODE: ON" else "GOD MODE: OFF"
		godButton.BackgroundColor3 = if on then Color3.fromRGB(230, 170, 30) else Color3.fromRGB(70, 70, 90)
	end
end
localPlayer:GetAttributeChangedSignal(GameState.PlayerAttr.AdminGod):Connect(refreshGod)
refreshGod()

local function setOpen(open: boolean)
	panel.Visible = open
	toggle.Text = if open then "ADMIN ▲" else "ADMIN"
end
toggle.Activated:Connect(function()
	setOpen(not panel.Visible)
end)
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Settings.Key then
		setOpen(not panel.Visible)
	end
end)
