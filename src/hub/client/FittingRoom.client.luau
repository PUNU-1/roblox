-- Client-only fitting room. No profile or purchase requests.
local Players = game:GetService("Players")
local prompts = game:GetService("ProximityPromptService")
local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local outfits = require(shared:WaitForChild("GuardOutfits"))
local state = require(shared:WaitForChild("GameState"))
local ui = script.Parent:WaitForChild("UI")
local Theme = require(ui:WaitForChild("Theme"))
local Button = require(ui:WaitForChild("PixelButton"))
local Window = require(ui:WaitForChild("PixelWindow"))
local skins = require(script.Parent:WaitForChild("SkinsWindow"))
local player = Players.LocalPlayer
local world = Instance.new("WorldModel")
local window = Window.new({name="FittingRoom",title="FITTING ROOM",width=620,height=544,
	onClose=function() world:ClearAllChildren() end})
local view = Theme.new("ViewportFrame",{
	Size=UDim2.new(1,0,1,-65),BackgroundColor3=Theme.Colors.Dark,BorderSizePixel=0,
	Ambient=Color3.fromRGB(177,183,202),LightColor=Color3.fromRGB(255,239,206),
	LightDirection=Vector3.new(-.4,-.7,1),ZIndex=3,Parent=window.content,
})
world.Parent=view
local camera=Instance.new("Camera")
camera.Parent=view
view.CurrentCamera=camera
local title=Theme.pixelLabel({Size=UDim2.new(1,0,0,32),Position=UDim2.fromOffset(0,4),
	Text="",TextColor3=Theme.Colors.Gold,Parent=view,ZIndex=5},15)
local index, angle, zoom = 0,0,false
local center, distance = Vector3.zero, 11
local function orbit()
	camera.FieldOfView=32
	camera.CFrame=CFrame.lookAt(center+Vector3.new(math.sin(angle),.06,-math.cos(angle))*distance*(zoom and .68 or 1),center)
end
local function display()
	world:ClearAllChildren()
	local model=skins.clonePlayerForPreview(world)
	if not model then
		title.Text="WAIT FOR YOUR CHARACTER"
		return
	end
	local role=outfits.order[index] or state.roleOf(player)
	if index~=0 then
		for _,item in model:GetChildren() do
			if item:GetAttribute("UniformKit") then item:Destroy() end
		end
		local palette=outfits.palette(role)
		local colors=model:FindFirstChildOfClass("BodyColors")
		if colors then
			colors.TorsoColor3=palette.torso
			colors.LeftArmColor3,colors.RightArmColor3=palette.arms,palette.arms
			colors.LeftLegColor3,colors.RightLegColor3=palette.legs,palette.legs
		end
		for _,limb in model:GetChildren() do
			if limb:IsA("BasePart") then
				if limb.Name:find("Torso") then limb.Color=palette.torso
				elseif limb.Name:find("Arm") or limb.Name:find("Hand") then limb.Color=palette.arms
				elseif limb.Name:find("Leg") or limb.Name:find("Foot") then limb.Color=palette.legs end
			end
		end
		outfits.build(role,model)
	end
	local cf,size=model:GetBoundingBox()
	center=cf.Position
	distance=math.max(11,size.Y*2.18,size.X*1.52)+size.Z*.4
	title.Text=(index==0 and "EQUIPPED" or "PREVIEW  "..index.."/"..#outfits.order).."   /   "..string.upper(outfits.names[role] or role)
	orbit()
end
local function control(i,text,action)
	Button.text({parent=window.content,position=UDim2.new(i/5,3,1,-51),
		size=UDim2.new(.2,-6,0,43),text=text,textSize=13,zIndex=6,onActivated=action})
end
control(0,"PREV",function() index=(index-1)%(#outfits.order+1); display() end)
control(1,"NEXT",function() index=(index+1)%(#outfits.order+1); display() end)
control(2,"ROTATE",function() angle+=math.pi/4; orbit() end)
control(3,"ZOOM",function() zoom=not zoom; orbit() end)
control(4,"MY LOOK",function() index=0; display() end)
prompts.PromptTriggered:Connect(function(prompt,who)
	if (prompt.Name=="OutfitMirror" or prompt.Name=="PreviewOutfit") and (not who or who==player) then
		index,angle,zoom=prompt:GetAttribute("OutfitIndex") or 0,0,false
		window.open()
		display()
	end
end)
player.CharacterRemoving:Connect(function() window.close() end)
