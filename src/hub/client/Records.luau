--!strict
local Players = game:GetService("Players")
local Storage = game:GetService("ReplicatedStorage")
local Http = game:GetService("HttpService")
local UI = script.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local PixelWindow = require(UI:WaitForChild("PixelWindow"))
local PixelButton = require(UI:WaitForChild("PixelButton"))
local C = Theme.Colors
local player = Players.LocalPlayer
local GameState = require(Storage:WaitForChild("Shared"):WaitForChild("GameState"))
local scopes = {"AllTime", "Weekly", "Arrests", "Server"}
local titles = {"ALL TIME", "THIS WEEK", "ARRESTS", "PLAYERS"}
local levels = {"Normal", "Hard"}
local podium = {C.Gold, Color3.fromHex("D1E1FA"), Color3.fromHex("FFA775")}
local selected, level = 1, 1
local refresh: () -> ()
local window = PixelWindow.new({
	name = "Records", title = "HALL OF FAME", width = 710, height = 520,
	onOpen = function() refresh() end,
})
local parent = window.content
local tabs: {PixelButton.TextButtonObject} = {}
local function pageKey(): string
	return "Records" .. scopes[selected] .. (if selected == 3 then "" else levels[level])
end

for i, title in titles do
	tabs[i] = PixelButton.text({
		name = scopes[i], text = title, textSize = 17, parent = parent, zIndex = 4,
		position = UDim2.new((i-1)/4,6,0,6), size = UDim2.new(1/4,-12,0,48),
		onActivated = function()
			selected = i
			refresh()
		end,
	})
end
local mode = PixelButton.text({
	name = "Difficulty", text = "NORMAL  >", parent = parent, textSize = 14, zIndex = 4,
	position = UDim2.new(1,-161,0,60), size = UDim2.fromOffset(155,41),
	onActivated = function()
		level = 3 - level
		refresh()
	end,
})
local summary = Theme.label({
	TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = C.Marble,
	Position = UDim2.fromOffset(14,61), Size = UDim2.new(1,-180,0,38), MaxTextSize = 18,
	Parent = parent, ZIndex = 4,
})
local list = Theme.new("ScrollingFrame", {
	Name = "Standings", Position = UDim2.fromOffset(6,108), Size = UDim2.new(1,-12,1,-141),
	BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6, ScrollBarImageColor3 = C.Gold,
	ScrollingDirection = Enum.ScrollingDirection.Y, CanvasSize = UDim2.new(), Parent = parent, ZIndex = 4,
})
local note = Theme.label({
	Position = UDim2.new(0,0,1,-31), Size = UDim2.new(1,0,0,27), TextColor3 = C.Gray,
	MaxTextSize = 15, Parent = parent, ZIndex = 4,
})
local function serverData()
	local rows = {}
	for _, member in Players:GetPlayers() do
		local info = GameState.classInfo(GameState.roleOf(member))
		local class = if info then tostring(info.Title) else "Guard"
		table.insert(rows, {
			name = member.DisplayName .. "   /   " .. class,
			score = tonumber(member:GetAttribute(GameState.PlayerAttr.Level)) or 1,
			ids = {member.UserId},
		})
	end
	table.sort(rows, function(a,b)
		if a.score ~= b.score then return a.score > b.score end
		return a.ids[1] < b.ids[1]
	end)
	return {rows = rows}
end

local function message(text: string)
	Theme.label({
		Size = UDim2.new(1,-30,0,80), Position = UDim2.fromOffset(15,85), Text = text,
		TextWrapped = true, TextColor3 = C.Marble, MaxTextSize = 21, Parent = list,
	})
end
local lastKey = ""
refresh = function()
	local key = pageKey()
	local reset = lastKey ~= key
	local y = if reset then 0 else list.CanvasPosition.Y
	lastKey = key
	for i, tab in tabs do
		tab.setColor(if selected == i then C.Gold else C.NavyLight)
	end
	mode.root.Visible = selected < 3
	mode.setText(string.upper(levels[level]) .. "  >")
	mode.setColor(if level == 1 then C.Turquoise else C.Red)
	summary.Text = if selected == 3 then "GUARD   /   TOTAL ARRESTS" else "TEAM   /   NIGHTS SURVIVED"
	note.Text = if selected == 2 then "Weekly records reset on Monday." elseif selected == 3 then "All shifts combined." else "Best run for each team. Solo runs count too."
	list:ClearAllChildren()
	list.CanvasSize = UDim2.new()
	local raw = Storage:GetAttribute(key)
	if selected == 4 then
		local current = serverData()
		summary.Text = "GUARD   /   CLASS                                     LEVEL"
		note.Text = ("In this plaza   •   %d players"):format(#current.rows)
		raw = Http:JSONEncode(current)
	end
	if typeof(raw) ~= "string" then
		message(if game:GetService("RunService"):IsStudio() then "Records are offline in Studio." else "Loading records…")
		return
	end
	local ok, data = pcall(Http.JSONDecode, Http, raw)
	if not ok or typeof(data) ~= "table" or typeof(data.rows) ~= "table" then
		message("Records unavailable. Please try later.")
		return
	end
	if #data.rows == 0 then
		message(data.message or "No entries yet. The first spot is open!")
		return
	end
	for i, entry in data.rows do
		local mine = table.find(entry.ids, player.UserId) ~= nil
		local row = Theme.new("Frame", {
			Name = "Rank"..i, Position = UDim2.fromOffset(2,(i-1)*49+2), Size = UDim2.new(1,-14,0,43),
			BackgroundColor3 = if mine then C.NavyLight else C.Dark, BorderSizePixel = 0, Parent = list,
		}, {Theme.corner(8) :: Instance})
		if mine then Theme.stroke(C.Turquoise,2).Parent = row end
		local tint = podium[i] or C.NavyLight
		Theme.label({Text = tostring(i), TextColor3 = Theme.ink(tint), MaxTextSize = 20,
			BackgroundColor3 = tint, BackgroundTransparency = 0, BorderSizePixel = 0,
			Position = UDim2.fromOffset(7,5), Size = UDim2.fromOffset(42,33), Parent = row})
		Theme.label({Text = (if mine then "YOU   /   " else "") .. entry.name, Font = Theme.BodyFont,
			TextColor3 = if mine then C.Turquoise else C.Marble, TextXAlignment = Enum.TextXAlignment.Left,
			TextWrapped = true, MaxTextSize = 17, Position = UDim2.fromOffset(62,3),
			Size = UDim2.new(1,-172,1,-6), Parent = row})
		Theme.label({Text = tostring(entry.score), MaxTextSize = 24, TextColor3 = C.Gold,
			Position = UDim2.new(1,-105,0,0), Size = UDim2.fromOffset(96,43), Parent = row})
	end
	list.CanvasSize = UDim2.fromOffset(0,#data.rows*49)
	list.CanvasPosition = Vector2.new(0,y)
end
Storage.AttributeChanged:Connect(function(key)
	if window.isOpen() and key == pageKey() then refresh() end
end)
local function refreshPlayers()
	if selected == 4 and window.isOpen() then task.defer(refresh) end
end
local function track(member: Player)
	for _, attribute in {GameState.PlayerAttr.Role, GameState.PlayerAttr.Level} do
		member:GetAttributeChangedSignal(attribute):Connect(refreshPlayers)
	end
	refreshPlayers()
end
Players.PlayerAdded:Connect(track)
Players.PlayerRemoving:Connect(refreshPlayers)
for _, member in Players:GetPlayers() do track(member) end

-- Tab in the plaza remains a shortcut to the live roster. The museum has separate controls.
local enabled = pcall(function()
	game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList,false)
end)
if enabled then
	game:GetService("UserInputService").InputBegan:Connect(function(input,processed)
		if processed or input.KeyCode ~= Enum.KeyCode.Tab then return end
		if window.isOpen() then
			window.close()
		elseif not PixelWindow.anyOpen() then
			selected = 4
			window.open()
		end
	end)
end
return {toggle=function()
	if window.isOpen() then window.close() else
		if selected == 4 then selected = 1 end
		window.open()
	end
end}
