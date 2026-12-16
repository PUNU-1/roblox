-- Animate only the decorative parts. Interactive exhibits stay fixed.
local shared=game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local schema=require(shared:WaitForChild("MapSchema"))
local state=require(shared:WaitForChild("GameState"))
local player=game:GetService("Players").LocalPlayer
local tween=game:GetService("TweenService")
local decor=workspace:WaitForChild(schema.Root):WaitForChild("Decor")
local motions={}
local function register(item)
	if not item:IsA("BasePart") then return end
	local goal
	if item.Name=="CrystalCore" then
		goal={CFrame=item.CFrame*CFrame.Angles(0,math.pi/2,0)}
	elseif item.Name=="OrbitNode" then
		goal={Color=Color3.fromHex("5AE5FF")}
	else
		return
	end
	local motion=tween:Create(item,TweenInfo.new(5,Enum.EasingStyle.Sine,Enum.EasingDirection.InOut,-1,true),goal)
	table.insert(motions,motion)
	if not player:GetAttribute(state.PlayerAttr.SettingLowGraphics) then motion:Play() end
end
for _,item in decor:GetChildren() do register(item) end
decor.ChildAdded:Connect(register)
player:GetAttributeChangedSignal(state.PlayerAttr.SettingLowGraphics):Connect(function()
	for _,motion in motions do
		if player:GetAttribute(state.PlayerAttr.SettingLowGraphics) then motion:Pause() else motion:Play() end
	end
end)
