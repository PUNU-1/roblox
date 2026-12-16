--!strict
local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local State = require(Shared:WaitForChild("GameState"))
local Theme = require(script.Parent:WaitForChild("UI"):WaitForChild("Theme"))
local C = Theme.Colors
local remote = Remotes.get(Remotes.Names.Contract)
local gui = Instance.new("ScreenGui")
gui.Name = "HallContract"
gui.ResetOnSpawn = false
gui.Enabled = false
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
local body = Instance.new("Frame")
body.AnchorPoint = Vector2.new(1,0.5)
body.Position = UDim2.new(1,-12,0.4,0)
body.BackgroundColor3 = C.Navy
body.BorderSizePixel = 0
body.Size = UDim2.fromOffset(238,106)
body.Parent = gui
local scale = Instance.new("UIScale")
scale.Parent = body
local function rounded(box: GuiObject)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0,8)
	corner.Parent = box
end
rounded(body)
Theme.stroke(C.Marble, 2).Parent = body
local function button(x: number, y: number, w: number, h: number): TextButton
	local b = Instance.new("TextButton")
	b.Position = UDim2.fromOffset(x,y)
	b.Size = UDim2.fromOffset(w,h)
	b.Font = Theme.Font
	b.TextColor3 = C.Dark
	b.BackgroundColor3 = C.Turquoise
	b.TextSize = 14
	b.Text = ""
	b.Parent = body
	rounded(b)
	return b
end
local header = button(0,0,238,25)
header.BackgroundColor3 = C.Gold
local label = Theme.label({
	Position = UDim2.fromOffset(9,28), Size = UDim2.fromOffset(220,36), TextWrapped = true,
	Font = Theme.BodyFont, TextColor3 = C.Marble, MaxTextSize = 15, Parent = body,
})
local buttons: {TextButton} = {}
local token = 0
for i = 1,3 do
	local b = button(8+(i-1)*75,68,71,32)
	b.Activated:Connect(function() remote:FireServer(token,i) end)
	table.insert(buttons,b)
end
local small = false
local count = 0
local function layout()
	body.Size = UDim2.fromOffset(238, if small then 25 elseif count == 0 then 68 else 106)
	label.Visible = not small
	for i,b in buttons do b.Visible = not small and i <= count end
end
header.Activated:Connect(function() small = not small
 layout() end)
remote.OnClientEvent:Connect(function(id: number, text: string, options: {string})
	token, count = id, #options
	gui.Enabled = text ~= ""
	label.Text = text
	if count == 1 and options[1] == "ACCEPT" then small = false end
	for i, b in buttons do
		b.Text = options[i] or ""
		b.Size = UDim2.fromOffset(if count == 1 then 222 else 71,32)
	end
	layout()
end)
while gui.Parent do
	if gui.Enabled then
		scale.Scale = math.clamp(gui.AbsoluteSize.X / 1080,0.68,1)
		header.Text = ("TEAM CONTRACT    %ds    %s"):format(math.ceil(State.secondsLeft()), if small then "+" else "–")
	end
	task.wait(0.25)
end
