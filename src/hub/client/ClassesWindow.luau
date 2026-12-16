-- Окно CLASSES в хабе (этап 5, блок A, решение 75; этап 9 S5 — 9 классов): карточки классов (UI/ClassCards).
-- Открывается кнопкой CLASSES слева или клавишей C; пока окно открыто, работают клавиши 1–9.
-- Выбрал купленный класс — окно закрывается, сверху «Your class: Technician». Некупленный — открывается CLASS SHOP
-- на этом классе. Что можно, решает тот, кто создал окно (HubHUD: команда улетает — нельзя), и сервер.
-- Этап 6, блок H1: у новичка на некупленных карточках «TRY FREE (1)» — нажал, и этот класс летит с ним в музей
-- на один забег (бесплатный забег тратит музей, проверяя профиль).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameState = require(Shared:WaitForChild("GameState"))
local UI = script.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local ClassCards = require(UI:WaitForChild("ClassCards"))
local PixelWindow = require(UI:WaitForChild("PixelWindow"))

local localPlayer = Players.LocalPlayer
local touchOnly = Theme.touchOnly()

local ClassesWindow = {}

local cards: ClassCards.Cards? = nil

local window = PixelWindow.new({
	name = "ClassesWindow",
	title = "CLASSES",
	width = 730,
	height = 500,
	onOpen = function()
		local current = cards
		if current then
			current.refresh(GameState.roleOf(localPlayer))
			current.setVisible(true)
		end
	end,
	onClose = function()
		local current = cards
		if current then
			current.setVisible(false) -- картинки не крутятся, пока окно закрыто
		end
	end,
})

local Outfits = require(Shared:WaitForChild("GuardOutfits"))
local PixelButton = require(UI:WaitForChild("PixelButton"))
local page, rotation = 1, 0
local tiers = {"COMMON","UNCOMMON","RARE","EPIC","LEGENDARY"}
local accents = {"72DBEE","7DE6B2","80ACFF","CB92FF","FFC44B"}
local cameras: {Camera} = {}
local shelf = Instance.new("Frame")
shelf.Size = UDim2.new(1,0,1,-54)
shelf.BackgroundTransparency = 1
local function showPage()
	shelf:ClearAllChildren()
	table.clear(cameras)
	local accent = Color3.fromHex(accents[page])
	for i=1,3 do
		local id = Outfits.order[(page-1)*3+i]
		local info = GameState.classInfo(id)
		local slot = Theme.new("Frame", {
			Position=UDim2.new((i-1)/3,5,0,0), Size=UDim2.new(1/3,-10,1,0),
			BackgroundColor3=Theme.Colors.Dark, BorderSizePixel=0, Parent=shelf, ZIndex=3,
		})
		local viewport = Theme.new("ViewportFrame",{
			Size=UDim2.new(1,0,1,-76), Position=UDim2.fromOffset(0,30),
			BackgroundTransparency=1, Ambient=Color3.fromRGB(178,183,205),
			LightColor=Color3.fromRGB(255,242,225), LightDirection=Vector3.new(-.5,-1,.8),
			ZIndex=4, Parent=slot,
		})
		cameras[i]=ClassCards.outfit(viewport,id,rotation)
		local function caption(text: string,y: UDim, color: Color3, size: number)
			Theme.pixelLabel({Size=UDim2.new(1,0,0,24), Position=UDim2.new(UDim.new(),y),
				Text=text,TextColor3=color,Parent=slot,ZIndex=5},size)
		end
		caption(string.upper(Outfits.names[id] or id),UDim.new(0,9),accent,15)
		caption(if info then "CLASS / "..string.upper(info.Title) else "PREVIEW ONLY",UDim.new(1,-35),Theme.Colors.Marble,11)
	end
end
local gallery = PixelWindow.new({
	name="OutfitGallery",title="CLASS OUTFITS",width=730,height=500,
	onOpen=showPage,
	onClose=function()
		shelf:ClearAllChildren()
		table.clear(cameras)
	end,
})
shelf.Parent=gallery.content
local function control(x,w,text,callback)
	PixelButton.text({text=text,textSize=13,parent=gallery.content,zIndex=6,
		position=UDim2.new(0,x,1,-42),size=UDim2.fromOffset(w,38),onActivated=callback})
end
local counter = Theme.pixelLabel({Size=UDim2.fromOffset(230,38),Position=UDim2.new(.5,-115,1,-42),
	Text="COMMON  1/5",TextColor3=Theme.Colors.Marble,Parent=gallery.content,ZIndex=5},14)
local function turn(delta)
	page=(page-1+delta)%#tiers+1
	counter.Text=tiers[page].."  "..page.."/"..#tiers
	showPage()
end
control(4,115,"CLASSES",window.open)
control(133,88,"PREV",function() turn(-1) end)
control(475,88,"NEXT",function() turn(1) end)
control(577,112,"ROTATE",function()
	rotation=(rotation+1)%4
	for _,camera in cameras do ClassCards.orbit(camera,rotation) end
end)
PixelButton.text({text="15 OUTFITS",textSize=12,parent=window.content,zIndex=9,
	position=UDim2.new(1,-159,0,1),size=UDim2.fromOffset(148,32),onActivated=gallery.open})

-- onChoose — что делать при выборе карточки (клавиша 1–5 или нажатие); окно закрывает тот, кто выбрал.
function ClassesWindow.init(onChoose: (role: string) -> ())
	local scroll = Instance.new("ScrollingFrame")
 scroll.Size = UDim2.new(1,0,1,-35)
 scroll.Position = UDim2.fromOffset(0,35)
 scroll.ScrollBarThickness = 6
 scroll.BackgroundTransparency = 1
 scroll.BorderSizePixel = 0
 scroll.Parent = window.content
 local list = ClassCards.new(scroll, touchOnly, onChoose, true, true)
 list.frame.AnchorPoint = Vector2.new(0.5,0)
 list.frame.Position = UDim2.fromScale(0.5,0)
 scroll.CanvasSize = UDim2.fromOffset(0,list.frame.Size.Y.Offset+8)
 cards = list
end

function ClassesWindow.refresh()
	local current = cards
	if current and window.isOpen() then
		current.refresh(GameState.roleOf(localPlayer))
	end
end

ClassesWindow.open = window.open
ClassesWindow.close = window.close
ClassesWindow.toggle = window.toggle
ClassesWindow.isOpen = window.isOpen

return ClassesWindow
