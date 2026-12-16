-- Local scenery never participates in round logic or physics.
local Players=game:GetService("Players")
local RunService=game:GetService("RunService")
local shared=game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local schema=require(shared:WaitForChild("MapSchema"))
local state=require(shared:WaitForChild("GameState"))
local outfits=require(shared:WaitForChild("GuardOutfits"))
local map=workspace:WaitForChild(schema.Root)
map:WaitForChild(schema.TeamPads)
local player=Players.LocalPlayer
local V,CF,rot=Vector3.new,CFrame.new,CFrame.Angles
local scenery=Instance.new("Folder")
scenery.Name="PlazaLife"
scenery.Parent=map
local function piece(parent,name,size,cf,hex,round)
	local p=Instance.new("Part")
	p.Name=name
	p.Color=Color3.fromHex(hex)
	p.Material=Enum.Material.SmoothPlastic
	p.Anchored=true
	p.CanCollide,p.CanTouch,p.CanQuery,p.CastShadow=false,false,false,false
	p.Size,p.CFrame=size,cf
	if round then p.Shape=Enum.PartType.Ball end
	p.Parent=parent
	return p
end
local function model(name)
	local m=Instance.new("Model")
	m.Name=name
	m.WorldPivot=CF()
	m.Parent=scenery
	return m
end

-- The hands show the player's local time.
local hands={}
for i,length in {1,1.52} do
	hands[i]=piece(scenery,"ClockHand",V(.14,length,.07),CF(0,27.6,-34),"FFE6A4")
	hands[i].Material=Enum.Material.Neon
end
task.spawn(function()
	while scenery.Parent do
		local now=DateTime.now():ToLocalTime()
		for i,value in {now.Hour/12+now.Minute/720,now.Minute/60} do
			hands[i].CFrame=CF(0,27.6,-34.07+i*.08)*rot(0,0,-value*math.pi*2)*CF(0,hands[i].Size.Y/2,0)
		end
		task.wait(10)
	end
end)

-- Only public top-three entries get a statuette. Keep an empty pedestal on API failure.
for slot=1,3 do
	local base=map:WaitForChild("Podium"..slot) :: BasePart
	local function update()
		local old=base:FindFirstChild("Champion")
		if old then old:Destroy() end
		local id=base:GetAttribute("GuardId")
		if not id then return end
		local ok,avatar=pcall(function() return Players:CreateHumanoidModelFromUserIdAsync(id) end)
		if not ok then return end
		if base:GetAttribute("GuardId")~=id or not base.Parent then avatar:Destroy(); return end
		avatar.Name="Champion"
		for _,v in avatar:GetDescendants() do
			if v:IsA("BasePart") then
				v.Anchored=true
				v.CanCollide,v.CanQuery,v.CanTouch,v.CastShadow=false,false,false,false
			elseif v:IsA("Humanoid") then
				v.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.None
			elseif v:IsA("LuaSourceContainer") then v:Destroy() end
		end
		local _,size=avatar:GetBoundingBox()
		avatar:ScaleTo(avatar:GetScale()*2.55/math.max(size.X,size.Y,size.Z,.1))
		local cf,extent=avatar:GetBoundingBox()
		avatar:PivotTo(base.CFrame*CF(0,(base.Size.Y+extent.Y)/2+.08,0)*cf:ToObjectSpace(avatar:GetPivot()))
		avatar.Parent=base
	end
	base:GetAttributeChangedSignal("GuardId"):Connect(update)
	task.spawn(update)
end

local cab=model("CityTaxi")
piece(cab,"Body",V(9,1.7,4),CF(0,1.5,0),"D99128")
piece(cab,"Glass",V(5,1.45,3.7),CF(0,2.98,0),"253951")
piece(cab,"Roof",V(5.2,.22,3.9),CF(0,3.72,0),"ECAF42")
for _,s in {-1,1} do
	piece(cab,"Lamp",V(.15,.63,.96),CF(4.5,1.74,1.28*s),"FFE6AC").Material=Enum.Material.Neon
	for _,x in {-2.95,2.95} do
		piece(cab,"Wheel",V(.6,1.64,1.64),CF(x,.82,1.9*s)*rot(0,math.pi/2,0),"1A2231").Shape=Enum.PartType.Cylinder
	end
end
local birds={}
for i=1,4 do
	local bird=model("Pigeon")
	piece(bird,"Body",V(.54,.53,.86),CF(0,.36,0),"7C899F",true)
	piece(bird,"Head",V(.39,.44,.39),CF(0,.7,-.29),"38565D",true)
	piece(bird,"Bill",V(.12,.1,.18),CF(0,.66,-.51),"E9B46E")
	piece(bird,"Tail",V(.34,.1,.45),CF(0,.36,.45)*rot(-.28,0,0),"44516B")
	for _,side in {-1,1} do
		piece(bird,"Wing",V(.17,.35,.7),CF(.225*side,.38,.09),"53637B",true)
		piece(bird,"Feet",V(.06,.14,.16),CF(.115*side,.075,0),"D97647")
	end
	birds[i]=bird
end
local walkers={}
for i,role in {"Guide","Curator"} do
	local rig=outfits.build(role)
	rig.WorldPivot=CF()
	rig.Parent=scenery
	local limbs={}
	for _,p in rig:GetChildren() do
		if p:IsA("BasePart") then
			local pos=p.Position
			local side=math.sign(pos.X)
			local leg=pos.Y<2
			if leg or (math.abs(pos.X)>1.08 and pos.Y<4) then
				local hip=CF(0,if leg then 2 else 3.85,0)
				table.insert(limbs,{part=p,hip=hip,offset=hip:Inverse()*p.CFrame,side=if leg then side else -side})
			end
		end
	end
	walkers[i]={rig=rig,limbs=limbs}
end
local cloud=piece(scenery,"Rain",V(86,.1,86),CF(0,30,0),"FFFFFF")
cloud.Transparency=1
local rain=Instance.new("ParticleEmitter")
rain.Texture="rbxasset://textures/particles/sparkles_main.dds"
rain.Enabled=false
rain.LockedToPart=false
rain.EmissionDirection=Enum.NormalId.Bottom
rain.Orientation=Enum.ParticleOrientation.VelocityParallel
rain.Speed=NumberRange.new(46,50)
rain.Acceleration=V(-5,-8,0)
rain.Size=NumberSequence.new(.32)
rain.Squash=NumberSequence.new(-.89)
rain.Lifetime=NumberRange.new(.57,.61)
rain.Rate=330
rain.Transparency=NumberSequence.new(.42)
rain.Parent=cloud
local elapsed=0
local sleeping=false
local connection
connection=RunService.Heartbeat:Connect(function(dt)
	elapsed+=dt
	if elapsed<.05 then return end
	elapsed=0
	local lite=player:GetAttribute(state.PlayerAttr.SettingLowGraphics)==true
	if lite and sleeping then return end
	if lite then
		rain.Enabled=false
		cab:PivotTo(CF(0,-70,0))
		for _,w in walkers do w.rig:PivotTo(CF(0,-70,0)) end
		for i,bird in birds do bird:PivotTo(CF(-25+math.sin(i*1.5)*8,.1,14+math.cos(i*1.5)*8)) end
		sleeping=true
		return
	end
	sleeping=false
	local t=workspace:GetServerTimeNow()
	local camera=workspace.CurrentCamera
	if not camera then return end
	local eye=camera.CFrame.Position
	local wet=t%240>208 and eye.Z>0 and eye.X<38
	rain.Enabled=wet
	if wet then cloud.CFrame=CF(eye.X,30,eye.Z) end
	local x=t%17*6-22
	cab:PivotTo(CF(if x>22 then -22 else x,0,59))
	for i,bird in birds do
		local a=t*.22+i*1.48
		local hop=math.max(0,math.sin(t*4+i))*.15
		bird:PivotTo(CF(-25+math.sin(a)*8,.1+hop,14+math.cos(a)*8)*rot(0,a-math.pi/2,0))
	end
	for i,w in walkers do
		local a=t*.32+i*math.pi
		local pos=V(0,0,0)
		if i==1 then pos=V(-26+12*math.sin(a),0,33.5+1.55*math.cos(a))
		else pos=V(38.8+1.4*math.cos(a),0,13+10*math.sin(a)) end
		local dir=if i==1 then V(12*math.cos(a),0,-1.55*math.sin(a)) else V(-1.4*math.sin(a),0,10*math.cos(a))
		local step=t*5+i
		local base=CFrame.lookAt(pos, pos+dir)*CF(0,.08*math.abs(math.sin(step)),0)
		w.rig:PivotTo(base)
		for _,limb in w.limbs do
			limb.part.CFrame=base*limb.hip*rot(.38*limb.side*math.sin(step),0,0)*limb.offset
		end
	end
end)
script.Destroying:Connect(function() connection:Disconnect(); scenery:Destroy() end)
