-- Shared ticket windows. The original content rectangle stays stable across layouts.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local PixelIcon = require(script.Parent:WaitForChild("PixelIcon"))
local PixelButton = require(script.Parent:WaitForChild("PixelButton"))
local Mobile = require(script.Parent:WaitForChild("Mobile"))

local Colors = Theme.Colors

local PixelWindow = {}

export type Window = {
	gui: ScreenGui,
	overlay: Frame,
	panel: Frame, -- вся панель (координаты от левого верхнего угла каймы)
	content: Frame, -- место под заголовком внутри каймы
	title: TextLabel,
	inset: number, -- толщина каймы в пикселях
	open: () -> (),
	close: () -> (),
	toggle: () -> (),
	isOpen: () -> boolean,
	setTitle: (text: string) -> (),
}

export type Props = {
	name: string,
	title: string,
	width: number,
	height: number,
	displayOrder: number?,
	onOpen: (() -> ())?,
	onClose: (() -> ())?,
}

local TITLE_H = 44 -- высота строки заголовка под каймой

local windows: { Window } = {}

-- Цвета каймы снаружи внутрь: чёрный контур, золото, тёмное золото, заливка
local function frameLayers(): { Color3 }
	return { Colors.Dark, Colors.Marble, Colors.Dark, Colors.Navy }
end

-- Hub tickets share the same hit boxes, inset and mobile scale.
local icons: {[string]:string} = {
	ClassShop="Shop", ClassesWindow="Classes", OutfitGallery="Skins", FittingRoom="Skins",
	SkinsWindow="Skins", Gifts="Gift", Quests="Quests", Codes="Codes", Collection="Collection",
	Directory="Van",Van="Van",HowToPlay="HowToPlay",Settings="Settings",More="Settings",
	Level="Diamond",StoreWindow="Store",Records="Medal",Stats="Medal",
}
function PixelWindow.new(props: Props): Window
	local cell = Config.PixelUI.WindowCell
	local gui = Theme.screenGui(props.name, props.displayOrder or 5)

	-- Затемнение экрана: ловит нажатия, чтобы они не уходили в мир за окном
	-- На телефоне ScreenGui окна — в безопасной зоне, поэтому затемнение шире на 100 с каждой стороны (закрывает вырез)
	local overlay = Theme.new("Frame", {
		Name = "Overlay",
		Position = if Mobile.enabled then UDim2.fromOffset(-100, -100) else UDim2.new(),
		Size = if Mobile.enabled then UDim2.new(1, 200, 1, 200) else UDim2.fromScale(1, 1),
		BackgroundColor3 = Colors.Dark,
		BackgroundTransparency = 0.4,
		Active = true,
		Visible = false,
		Parent = gui,
	})

	local panel = Theme.new("Frame", {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(props.width, props.height),
		BackgroundTransparency = 1,
		Active = true,
		Parent = overlay,
	})
	local frames = Config.PixelUI.Real.Frames
	local _, inset = PixelIcon.box(panel, cell, {
		layers = frameLayers(),
		shadow = true,
		image = frames.Window, -- этап 11, U7: рамка окна картинкой Meta AI (пусто — кодом)
		slice = frames.WindowSlice,
		sliceScale = frames.WindowSliceScale,
	})
	local scale = Theme.new("UIScale", { Parent = panel })

	local header = Theme.new("Frame", {
		Name = "TicketHeader", Position = UDim2.fromOffset(inset, inset),
		Size = UDim2.new(1, -2 * inset, 0, TITLE_H - 3), BackgroundColor3 = Colors.Dark,
		BorderSizePixel = 0, ZIndex = 2, Parent = panel,
	}, { Theme.corner(7) })
	local symbol=icons[props.name] or "Shield"
	local accent=if symbol=="Van" or symbol=="Quests" or symbol=="HowToPlay" then Colors.Turquoise
		elseif symbol=="Skins" or symbol=="Classes" or symbol=="Diamond" then Colors.Diamond else Colors.Gold
	if symbol then
		header.BackgroundColor3=Colors.White
		Theme.new("UIGradient",{Color=ColorSequence.new({
			ColorSequenceKeypoint.new(0,Colors.NavyLight),ColorSequenceKeypoint.new(.45,Colors.Dark),
			ColorSequenceKeypoint.new(1,Colors.Navy)}),Parent=header})
		Theme.new("Frame",{Size=UDim2.fromOffset(42,34),Position=UDim2.fromOffset(9,2),
			BackgroundColor3=Colors.Dark,BorderSizePixel=0,ZIndex=2,Parent=header},{Theme.corner(7),Theme.stroke(accent,1)})
	end
	local badge = PixelIcon.new(symbol or "Shield", false, 3)
	badge.Size = UDim2.fromOffset(46, 44)
	badge.Position = UDim2.fromOffset(7, -3)
	if symbol then
		badge.Size=UDim2.fromOffset(30,30)
		badge.Position=UDim2.fromOffset(15,4)
		badge.ZIndex=4
	end
	badge.Parent = header
	local title = Theme.label({
		Name = "Title", Position = UDim2.fromOffset(57, 0),
		Size = UDim2.new(1, -114, 1, -2), Text = props.title, MaxTextSize = 28,
		TextColor3 = Colors.Marble, ZIndex = 3, Parent = header,
	})
	Theme.new("Frame", {
		Name = "GoldRule", Position = UDim2.new(0, 9, 1, -2),
		Size = UDim2.new(1, -18, 0, 2), BackgroundColor3 = accent,
		BorderSizePixel = 0, ZIndex = 3, Parent = header,
	})
	Theme.notches(panel, 2)
	local content = Theme.new("Frame", {
		Name = "Content",
		Position = UDim2.fromOffset(inset, inset + TITLE_H),
		Size = UDim2.new(1, -2 * inset, 1, -2 * inset - TITLE_H),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = panel,
	})

	local openFlag = false
	local window: Window

	local closeHit: TextButton? = nil
	local function rescale()
		scale.Scale = Mobile.fitScale(props.width, props.height, gui.AbsoluteSize)
		local hit = closeHit
		if hit then
			local size = Mobile.touchSize(54, scale.Scale)
			hit.Size = UDim2.fromOffset(size, size)
		end
	end
	rescale()
	if Workspace.CurrentCamera then
		Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	end

	local function close()
		if not openFlag then
			return
		end
		openFlag = false
		overlay.Visible = false
		if props.onClose then
			props.onClose()
		end
	end

	local function open()
		for _, other in windows do
			if other ~= window and other.isOpen() then
				other.close()
			end
		end
		local wasOpen = openFlag
		openFlag = true
		overlay.Visible = true
		if props.onOpen then
			props.onOpen()
		end
		if not wasOpen then
			rescale()
			local target = scale.Scale
			scale.Scale = target * 0.9
			TweenService:Create(scale, TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = target }):Play()
		end
	end

	local closeButton = PixelButton.new({
		icon = "Close",
		name = "Close",
		cell = 2,
		zIndex = 4,
		parent = panel,
		onActivated = close,
	})
	closeButton.root.Position = UDim2.new(1, -inset - 45, 0, inset + 3)
	if Mobile.enabled then
		-- Невидимая зона нажатия вокруг крестика: после уменьшения окна крестик меньше пальца, а зона — нет
		local hit = Theme.new("TextButton", {
			Name = "CloseHit",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, -inset - 27, 0, inset + 20),
			Size = UDim2.fromOffset(54, 54),
			BackgroundTransparency = 1,
			Text = "",
			ZIndex = 3,
			Parent = panel,
		})
		hit.Activated:Connect(function()
			PixelButton.click()
			close()
		end)
		closeHit = hit
		rescale()
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(rescale)

	window = {
		gui = gui,
		overlay = overlay,
		panel = panel,
		content = content,
		title = title,
		inset = inset,
		open = open,
		close = close,
		toggle = function()
			if openFlag then
				close()
			else
				open()
			end
		end,
		isOpen = function(): boolean
			return openFlag
		end,
		setTitle = function(text: string)
			title.Text = text
		end,
	}
	table.insert(windows, window)
	return window
end

-- Открыто ли сейчас хоть одно окно.
function PixelWindow.anyOpen(): boolean
	for _, window in windows do
		if window.isOpen() then
			return true
		end
	end
	return false
end

function PixelWindow.closeAll()
	for _, window in windows do
		window.close()
	end
end

-- Пиксельная рамка для части окна (карточка, подтверждение): тёмная заливка, золотой контур.
function PixelWindow.box(parent: Instance, fill: Color3?, border: Color3?): number
	local frames = Config.PixelUI.Real.Frames
	local _, inset = PixelIcon.box(parent, 3, {
		layers = { PixelIcon.Outline, border or Colors.Marble, fill or Colors.Navy },
		shadow = true,
		-- этап 11, U7: картинка рамки окна (только золотая рамка по умолчанию — у цветных своя рамка кодом)
		image = if border == nil and fill == nil then frames.Window else nil,
		slice = frames.WindowSlice,
		sliceScale = frames.WindowSliceScale * 0.7,
	})
	return inset
end

GuiService.MenuOpened:Connect(PixelWindow.closeAll)

return PixelWindow
