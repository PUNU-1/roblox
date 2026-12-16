local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))
local VanOptions = require(Shared:WaitForChild("VanOptions"))
local friendOf = require(script.Parent:WaitForChild("VanFriends"))
local HowToPlay = require(script.Parent:WaitForChild("HowToPlay"))
local Difficulty = require(Shared:WaitForChild("Difficulty"))
local UI = script.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local PixelButton = require(UI:WaitForChild("PixelButton"))
local PixelIcon = require(UI:WaitForChild("PixelIcon"))
local PixelWindow = require(UI:WaitForChild("PixelWindow"))
local MobileMenu = require(UI:WaitForChild("MobileMenu"))
local Colors = Theme.Colors
local Attr = GameState.PadAttr
local Directory = {}

function Directory.new(gui: ScreenGui, pads: Instance, banner: (string, string?) -> ())
	local touch = Theme.touchOnly()
	local window = PixelWindow.new({ name = "Directory", title = "CREATE OR JOIN", width = 610, height = 194 + Config.Hub.Pads * 62 })
	local rows = {}
	local function vanStatus(pad: Instance): (boolean, string)
		if pad:GetAttribute(Attr.State)==GameState.PadState.Creating then return false,"SETTING UP   /   LOCKED" end
		local members = GameState.padTeam(pad)
		local seats = tonumber(pad:GetAttribute(Attr.Seats)) or Config.Players.Max
		local access = pad:GetAttribute(Attr.Access)
		local available, status = VanOptions.status(pad:GetAttribute(Attr.State) == GameState.PadState.Open,
			#members, seats, access, friendOf(members[1], access))
		if status == "EMPTY" then return true, "EMPTY   /   Create a team" end
		if status == "DEPARTING" then return false, status end
		local endsAt = tonumber(pad:GetAttribute(Attr.EndsAt)) or 0
		local timer = if endsAt > 0 then "   /   " .. Theme.formatTime(endsAt - workspace:GetServerTimeNow()) else ""
		local leader = members[1] and Players:GetPlayerByUserId(members[1])
  local name = if leader then leader.Name else "Host"
  local start = math.max(1, tonumber(pad:GetAttribute(Attr.SaveNight)) or 1)
  return available, ("%d/%d • %s • N%d • %s%s\nSave owner: %s"):format(#members, seats, Difficulty.title(pad:GetAttribute(Attr.Difficulty)), start, status, timer, name)
	end
	local function selectVan(model: Model, solo: boolean?)
		local leader=GameState.padTeam(model)[1]
		window.close()
		Remotes.get(Remotes.Names.VanSelect):FireServer(model:GetAttribute(Attr.Index),leader,solo == true)
	end
	local function shortcut(empty: boolean, solo: boolean?)
		for i=1,Config.Hub.Pads do
			local pad=pads:FindFirstChild(MapSchema.TeamPadPrefix..i)
			if pad and pad:IsA("Model") and (#GameState.padTeam(pad)==0)==empty and vanStatus(pad) then
				selectVan(pad,solo)
				return
			end
		end
		banner(if empty then "No empty vans right now." else "No open teams yet. Choose CREATE.", "info")
	end
	for index,name in {"SOLO • NORMAL","CREATE TEAM","JOIN TEAM"} do
		PixelButton.text({name="Quick"..index, text=name, textSize=15,parent=window.content,
			color=if index==1 then Colors.Gold else Colors.Turquoise,
			size=UDim2.new(1/3,-16,0,50),position=UDim2.new((index-1)/3,8,0,8),
			onActivated=function() shortcut(index~=3,index==1) end})
	end
	local function updateRows()
		for index, row in rows do
			local pad = pads:FindFirstChild(MapSchema.TeamPadPrefix .. index)
			local available, text = false, "LOADING..."
			if pad then available, text = vanStatus(pad) end
			row.setEnabled(available == true)
			row.setColor(if pad and pad:GetAttribute(Attr.State)==GameState.PadState.Creating then Colors.Red elseif available then Colors.Turquoise else Colors.Gray)
			row.setText(("VAN %d     %s"):format(index, text))
		end
	end
	for i = 1, Config.Hub.Pads do
		local row = PixelButton.text({
			name = "Van" .. i, text = "", textSize = 14, parent = window.content,
			size = UDim2.new(1, -24, 0, 52), position = UDim2.fromOffset(12, 77 + (i - 1) * 62),
			onActivated = function()
				updateRows()
				local model = pads:FindFirstChild(MapSchema.TeamPadPrefix .. i)
				if rows[i].enabled() and model and model:IsA("Model") then
					selectVan(model)
				end
			end,
		})
		rows[i] = row
		local van = PixelIcon.new("Van", false, 5)
		van.Size = UDim2.fromOffset(40, 40)
		van.Position = UDim2.fromOffset(12, 5)
		van.Parent = row.root
		row.label.Position = UDim2.fromOffset(60, 4)
		row.label.Size = UDim2.new(1, -76, 1, -9)
	end
	Theme.label({ Position = UDim2.new(0, 0, 1, -36), Size = UDim2.new(1, 0, 0, 28),
		Text = "Solo starts immediately. Existing saves open for review.", MaxTextSize = 17, Parent = window.content })
	local function browse()
		updateRows()
		window.open()
	end
	local play = PixelButton.text({
		name = "Play", text = "PLAY", textSize = 25, parent = gui,
		size = UDim2.fromOffset(if touch then 180 else 254, if touch then 48 else 62),
		anchor = Vector2.new(0.5, 1), position = UDim2.new(0.5, 0, 1, if touch then -10 else -24),
		onActivated = browse,
	})
	local help = PixelButton.text({
		name = "QuickHelp", text = if touch then "?" else "HOW TO PLAY", textSize = if touch then 24 else 16,
		color = Colors.Marble, size = UDim2.fromOffset(if touch then 48 else 146, if touch then 48 else 46),
		anchor = Vector2.new(0, 1), position = UDim2.new(0.5, if touch then 77 else 137, 1, if touch then -10 else -32),
		parent = gui, onActivated = HowToPlay.open,
	})
	if touch then play.root.Position = UDim2.new(0.5, -22, 1, -10) end
	local van = PixelIcon.new("Van", false, 4)
	van.Position = UDim2.new(0, 12, 0.5, -19)
	van.Size = UDim2.fromOffset(38, 38)
	van.Parent = play.root
	play.label.Position = UDim2.fromOffset(52, 4)
	play.label.Size = UDim2.new(1, -66, 1, -10)
	game:GetService("ProximityPromptService").PromptTriggered:Connect(function(prompt,player)
		if player~=Players.LocalPlayer or not play.root.Visible then return end
		if prompt.Name=="BrowseRooms" then browse()
		elseif prompt.Name=="MeetGuide" then HowToPlay.open() end
	end)
	HowToPlay.finished.Event:Connect(function()
		if (tonumber(Players.LocalPlayer:GetAttribute(GameState.PlayerAttr.Pad)) or 0)<=0 then browse() end
	end)
	return function(idle: boolean)
		if window.isOpen() then updateRows() end
		play.root.Visible = idle and not PixelWindow.anyOpen() and not MobileMenu.isOpen()
		help.root.Visible = play.root.Visible and gui.AbsoluteSize.X >= (if touch then 500 else 805)
	end
end
return Directory
