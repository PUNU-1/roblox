-- One reusable leaf per outdoor tree. All motion stays on the client.
local player = game:GetService("Players").LocalPlayer
local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local schema = require(shared:WaitForChild("MapSchema"))
local state = require(shared:WaitForChild("GameState"))
local tween = game:GetService("TweenService")
local map = workspace:WaitForChild(schema.Root)
map:WaitForChild(schema.TeamPads)
local props = map:WaitForChild(schema.Props)
local rng = Random.new()
local function foliage(tree)
	local crown = tree:FindFirstChild("Crown",true)
	if not (crown and crown:IsA("BasePart")) then return end
	local leaf=Instance.new("Part")
	leaf.Name="FallingLeaf"
	leaf.Size=Vector3.new(.32,.045,.54)
	leaf.Color=crown.Color
	leaf.Anchored=true
	leaf.CanCollide,leaf.CanTouch,leaf.CanQuery,leaf.CastShadow=false,false,false,false
	leaf.Transparency=1
	leaf.Parent=tree
	while tree.Parent do
		task.wait(rng:NextNumber(1,4))
		local camera=workspace.CurrentCamera
		if camera and crown.Parent and not player:GetAttribute(state.PlayerAttr.SettingLowGraphics)
			and (camera.CFrame.Position-crown.Position).Magnitude<65 then
			local start=crown.Position+Vector3.new(rng:NextNumber(-2,2),0,0)
			leaf.CFrame=CFrame.new(start)*CFrame.Angles(.8,0,1)
			leaf.Transparency=0
			local goal=CFrame.new(start.X+3,.22,start.Z+rng:NextNumber(-3,3))*CFrame.Angles(0,2.8,0)
			local fall=tween:Create(leaf,TweenInfo.new(4,Enum.EasingStyle.Sine,Enum.EasingDirection.InOut),{CFrame=goal})
			fall:Play()
			fall.Completed:Wait()
			leaf.Transparency=1
		end
	end
end
for _,tree in props:GetChildren() do
	if tree:GetAttribute("Autumn") then task.spawn(foliage,tree) end
end
