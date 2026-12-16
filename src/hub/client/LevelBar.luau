-- Уровень и звание в хабе (этап 6, блок H1, решение 85): слева сверху под кнопками Roblox — пиксельная рамка,
-- «LV 7» золотом, звание его цветом и полоска опыта «120/380 XP». Пока профиль грузится — не видна.
-- Читает атрибуты игрока (Xp, Level, ProfileStatus), пишет их только сервер (ProfileStore).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local Progress = require(Shared:WaitForChild("Progress"))
local UI = script.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local PixelIcon = require(UI:WaitForChild("PixelIcon"))
local PixelButton = require(UI:WaitForChild("PixelButton"))

local Colors = Theme.Colors
local PlayerAttr = GameState.PlayerAttr
local ProfileStatus = GameState.ProfileStatus

local localPlayer = Players.LocalPlayer

local LevelBar = {}

export type Bar = {
	frame: Frame,
	height: number,
}

function LevelBar.new(parent: Instance, touchOnly: boolean, onActivated: (() -> ())?): Bar
	local width = if touchOnly then 200 else 250
	local height = 56
	local frame = Theme.new("Frame", {
		Name = "LevelBar",
		Size = UDim2.fromOffset(width, height),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = parent,
	})
	local box, inset = PixelIcon.box(frame, 3, {
		layers = { PixelIcon.Outline, Colors.Marble, Colors.Navy },
		shadow = true,
	})
	local portrait = PixelIcon.new("Guard", false, 4)
	portrait.Size = UDim2.fromOffset(38, 38)
	portrait.Position = UDim2.fromOffset(inset, inset)
	portrait.Parent = frame
	local topRow = Theme.new("Frame", {
		Name = "TopRow",
		Position = UDim2.fromOffset(inset + 42, inset + 1),
		Size = UDim2.fromOffset(108, 18),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = frame,
	})
	Theme.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 4),
		Parent = topRow,
	})
	local starIcon = PixelIcon.new("Favorite", false, 4)
	starIcon.Size = UDim2.fromOffset(12, 12)
	starIcon.LayoutOrder = 1
	starIcon.Visible = false
	starIcon.Parent = topRow
	local prestigeLabel = Theme.pixelLabel({
		Name = "Prestige",
		LayoutOrder = 2,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 14),
		TextColor3 = Colors.Gold,
		TextXAlignment = Enum.TextXAlignment.Left,
		Visible = false,
		ZIndex = 3,
		Parent = topRow,
	}, 10, 1)
	local levelLabel = Theme.pixelLabel({
		Name = "Level",
		LayoutOrder = 3,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 16),
		TextColor3 = Colors.Gold,
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 3,
		Parent = topRow,
	}, if touchOnly then 12 else 14, 2)
	local rankLabel = Theme.pixelLabel({
		Name = "Rank",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -inset - 6, 0, inset + 4),
		Size = UDim2.new(1, -2 * inset - 121, 0, 14),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 3,
		Parent = frame,
	}, 11, 1)
	local track = Theme.new("Frame", {
		Name = "Track",
		Position = UDim2.fromOffset(inset + 42, inset + 23),
		Size = UDim2.new(1, -2 * inset - 48, 0, 15),
		BackgroundColor3 = Colors.Dark,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = frame,
	})
	local fill = Theme.new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Colors.Turquoise,
		BorderSizePixel = 0,
		ZIndex = 4,
		Parent = track,
	})
	Theme.corner(7).Parent = track
	Theme.corner(7).Parent = fill
	local xpLabel = Theme.pixelLabel({
		Name = "Xp",
		Size = UDim2.fromScale(1, 1),
		ZIndex = 5,
		Parent = track,
	}, 11, 1)

	local readyDot = PixelIcon.new("Dot", true, 8)
	readyDot.AnchorPoint = Vector2.new(1, 0)
	readyDot.Position = UDim2.new(1, -4, 0, -4)
	readyDot.Size = PixelIcon.size("Dot", 2)
	readyDot.Visible = false
	readyDot.Parent = frame

	if onActivated then
		local hit = Theme.new("TextButton", {
			Name = "OpenButton",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Text = "",
			ZIndex = 7,
			Parent = frame,
		}) :: TextButton
		hit.MouseEnter:Connect(function()
			PixelIcon.recolor(box, 3, Colors.NavyLight)
		end)
		hit.MouseLeave:Connect(function()
			PixelIcon.recolor(box, 3, Colors.Navy)
		end)
		hit.Activated:Connect(function()
			PixelButton.click()
			onActivated()
		end)
	end

	local function refresh()
		local status = localPlayer:GetAttribute(PlayerAttr.ProfileStatus)
		local ready = status == ProfileStatus.Ready or status == ProfileStatus.Offline
		frame.Visible = ready
		if not ready then
			return
		end
		local xp = tonumber(localPlayer:GetAttribute(PlayerAttr.Xp)) or 0
		local prestige = math.clamp(math.floor(tonumber(localPlayer:GetAttribute(PlayerAttr.Prestige)) or 0), 0, Config.Prestige.Max)
		local level, into, need = Progress.levelOf(xp)
		local rank = Progress.rankOf(level)
		local hasPrestige = prestige > 0
		local prestigeColor = if hasPrestige then Progress.prestigeColor(prestige) else Colors.Gold
		starIcon.Visible = hasPrestige
		prestigeLabel.Visible = hasPrestige
		if hasPrestige then
			prestigeLabel.Text = Progress.prestigeLabel(prestige)
			prestigeLabel.TextColor3 = prestigeColor
		end
		PixelIcon.recolor(box, 2, prestigeColor)

		levelLabel.Text = ("LV %d"):format(level)
		rankLabel.Text = rank.Name
		rankLabel.TextColor3 = rank.Color
		fill.BackgroundColor3 = Colors.Turquoise
		local part = if need > 0 then into / need else 1
		TweenService:Create(fill, TweenInfo.new(0.4, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(part, 1) }):Play()
		local canPrestige = Progress.canPrestige(xp, prestige)
		readyDot.Visible = canPrestige
		if canPrestige then
			xpLabel.Text = "PRESTIGE READY!"
			xpLabel.TextColor3 = Colors.Gold
		else
			xpLabel.Text = if need > 0 then ("%d/%d XP"):format(into, need) else "MAX LEVEL"
			xpLabel.TextColor3 = Colors.White
		end
	end

	local conns: { RBXScriptConnection } = {}
	for _, name in { PlayerAttr.Xp, PlayerAttr.Prestige, PlayerAttr.ProfileStatus } do
		table.insert(conns, localPlayer:GetAttributeChangedSignal(name):Connect(refresh))
	end
	frame.Destroying:Connect(function()
		for _, conn in conns do
			conn:Disconnect()
		end
		table.clear(conns)
	end)
	refresh()
	return { frame = frame, height = height }
end

return LevelBar
