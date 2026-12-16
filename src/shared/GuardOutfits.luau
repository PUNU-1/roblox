-- One set of part definitions for the wearable outfits and the display models.
local Outfits = {}
Outfits.order = {
	"Patrol","Operator","Medic", "Technician","Scout","Guide",
	"DogHandler","Detective","Engineer", "Assault","Keeper","Scientist",
	"Curator","Phantom","Timekeeper",
}
Outfits.names = { DogHandler = "K-9 Handler", Assault = "Commander" }
local colors = {
	-- jacket, sleeves, trousers, edging, inset
	Patrol={"2853A9","4176DD","152446","FFCA44","132D63"},
	Operator={"135568","228C99","10283F","57FFEB","102E48"},
	Medic={"F1F0E4","F55754","343251","5CFFCF","C9314B"},
	Technician={"12737B","249795","183849","FFCE37","123745"},
	Scout={"186753","289859","142F31","CDFF49","103E39"},
	Guide={"922643","AF3850","381F39","FFC95B","FDE7BE"},
	DogHandler={"164087","2861C1","142449","FFB832","10274F"},
	Detective={"BE773C","D99551","452C31","FFDA82","643428"},
	Engineer={"233E60","FF792C","172A47","FFCC36","FF852C"},
	Assault={"891E38","AF2438","301C38","FFCF59","4C1932"},
	Keeper={"086451","138365","10353A","FFD059","0A3936"},
	Scientist={"EEF8FF","C7E8F7","173854","36E6FF","133957"},
	Curator={"F7E8BF","FFF5DC","55344B","E8A232","832044"},
	Phantom={"271C52","433388","141332","A676FF","110F2C"},
	Timekeeper={"122D55","154471","141D3D","FFC554","14CEBF"},
}
function Outfits.palette(id: string)
	local c = colors[id] or colors.Patrol
	return {torso=Color3.fromHex(c[1]),arms=Color3.fromHex(c[2]),legs=Color3.fromHex(c[3])}
end

local V, CF = Vector3.new, CFrame.new
local ink, silver, gold, cyan, cream = "111B31","CEE2ED","FFBB36","58F3FF","FFF1CA"
local metal, glow = Enum.Material.Metal, Enum.Material.Neon
local T = "UpperTorso"
Outfits.badgeOffset = CF(.69,.42,-.21)
function Outfits.build(id: string, character: Model?, override: {torso: Color3, arms: Color3, legs: Color3}?)
	local model = Instance.new("Model")
	model.Name = if character then "guard_shirt_01" else Outfits.names[id] or id
	model:SetAttribute("UniformKit",true)
	model:SetAttribute("OutfitId",id)
	local c = colors[id] or colors.Patrol
	local palette = override or Outfits.palette(id)
	local coat, sleeve, pants = palette.torso:ToHex(),palette.arms:ToHex(),palette.legs:ToHex()
	local edge, panel = c[4], c[5]
	local bones: {[string]: BasePart} = {}
	local ratios: {[string]: Vector3} = {}
	local function part(name, size, frame, tint, material, shape)
		local p = Instance.new("Part")
		p.Name, p.Size, p.CFrame = name, size, frame
		p.Shape = shape or Enum.PartType.Block
		p.Color, p.Material = Color3.fromHex(tint), material or Enum.Material.SmoothPlastic
		p.Anchored, p.Massless = character == nil,true
		p.CanCollide,p.CanQuery,p.CanTouch,p.CastShadow = false,false,false,false
		p.Parent = model
		return p
	end
	local function body(name,x,y,w,h,tint)
		local size = V(w,h,1)
		local bone = if character then character:FindFirstChild(name) else part(name,size,CF(x,y,0),tint)
		if bone and bone:IsA("BasePart") then
			bones[name],ratios[name] = bone,bone.Size / size
		end
	end
	body(T,0,3.2,2,1.6,coat)
	body("LowerTorso",0,2.2,2,.4,pants)
	if not character then
		part("Head",V(1.15,1.25,1.25),CF(0,4.58,0)*CFrame.Angles(0,0,math.pi/2),"E9AE71",nil,Enum.PartType.Cylinder)
		for _,s in {-1,1} do
			part("Eye",V(.075,.15,.08),CF(.19*s,4.65,-.59),ink)
			part("Smile",V(.18,.045,.08),CF(.08*s,4.4,-.61)*CFrame.Angles(0,0,.22*s),ink)
		end
	end
	local function mount(bone,name,size,frame,tint,material,shape)
		local limb = bones[bone]
		if not limb then return end
		local ratio = ratios[bone]
		local offset = CF(frame.Position * ratio) * frame.Rotation
		local p = part(name,size,limb.CFrame * offset,tint,material,shape)
		if character then
			local weld = Instance.new("Weld")
			weld.Part0,weld.Part1,weld.C0 = limb,p,offset
			weld.Parent = p
		end
		return p
	end
	local function box(bone,name,x,y,z,w,h,d,tint,angle,material)
		return mount(bone,name,V(w,h,d),CF(x,y,z)*CFrame.Angles(0,0,math.rad(angle or 0)),tint,material)
	end
	local function rbox(bone,name,x,y,z,w,h,d,tint,rx,ry,rz,material)
		return mount(bone,name,V(w,h,d),CF(x,y,z)*CFrame.Angles(math.rad(rx or 0),math.rad(ry or 0),math.rad(rz or 0)),tint,material)
	end
	local function trim(name,x,y,z,w,h,d,tint,angle,material)
		return box(T,name,x,y,z,w,h,d,tint,angle,material)
	end
	local function disk(name,x,y,z,diam,tint,material,depth)
		mount(T,name,V(depth or .064,diam,diam),CF(x,y,z)*CFrame.Angles(0,math.pi/2,0),tint,material,Enum.PartType.Cylinder)
	end
	local function collar(tint,edgeTint)
		trim("Collar back",0,.74,.5,1.32,.11,.1,tint)
		for _,s in {-1,1} do
			trim("Collar side",s*.62,.74,0,.16,.11,1.04,tint)
			if edgeTint then
				trim("Collar trim",s*.58,.795,0,.1,.035,1.05,edgeTint)
			end
		end
	end
	local function jacketHem(tint,edgeTint)
		trim("Jacket hem",0,-.76,0,2.06,.09,1.06,tint)
		if edgeTint then
			trim("Hem piping",0,-.705,0,2.07,.045,1.07,edgeTint)
		end
	end
	local function coatSkirt(s,thigh,skirtTint,hemTint,liningTint)
		box(thigh,"Coat tail",.025*s,.05,0,1.01,.84,1.1,skirtTint)
		box(thigh,"Hem",.025*s,-.34,0,1.02,.075,1.11,hemTint)
		if liningTint then
			box(thigh,"Lining",-.41*s,-.06,-.53,.045,.58,.05,liningTint)
		end
	end
	local function epaulette(s,arm,tint,edgeTint)
		box(arm,"Epaulette",.02*s,.44,0,1.03,.14,.36,tint)
		if edgeTint then
			box(arm,"Epaulette trim",.02*s,.5,0,1.04,.04,.38,edgeTint)
		end
	end
	local function cuffs(s,wrist,cuffTint,pipeTint,doublePipe)
		box(wrist,"Cuff",.015*s,-.17,0,1.035,.28,1.05,cuffTint)
		box(wrist,"Piping",.015*s,-.04,0,1.05,.055,1.06,pipeTint)
		if doublePipe then
			box(wrist,"Piping2",.015*s,-.26,0,1.05,.045,1.06,pipeTint)
		end
	end
	local function boots(s,side,bootTint,soleTint)
		box(side.."Foot","Toe",.02*s,.01,-.06,1.03,.3,1.16,bootTint)
		box(side.."Foot","Sole",.02*s,-.105,-.06,1.045,.09,1.18,soleTint)
		box(side.."LowerLeg","Boot",.02*s,-.17,0,1.03,.48,1.05,bootTint)
	end

	local gDark, gMid = "1D222D", "2E3546"
	local cmdCoat = if override then coat else gMid
	local cmdSleeve = if override then sleeve else gMid
	for _,s in {-1,1} do
		local side = s<0 and "Left" or "Right"
		local arm, wrist, thigh = side.."UpperArm",side.."LowerArm",side.."UpperLeg"
		body(arm,1.5*s,3.5,1,1,sleeve)
		body(wrist,1.5*s,2.65,1,.7,sleeve)
		body(side.."Hand",1.5*s,2.15,1,.3,ink)
		body(thigh,.5*s,1.55,1,.9,pants)
		body(side.."LowerLeg",.5*s,.7,1,.8,pants)
		body(side.."Foot",.5*s,.15,1,.3,ink)
		if id=="Patrol" then
			epaulette(s,arm,panel,edge)
			for i=0,1 do
				rbox(arm,"Arm chevron",s*.52,.04-i*.16,-.085,.045,.22,.06,edge,-34,0,0)
				rbox(arm,"Arm chevron",s*.52,.04-i*.16,.085,.045,.22,.06,edge,34,0,0)
			end
			cuffs(s,wrist,panel,edge,true)
			boots(s,side,ink,edge)
			box(thigh,"Side stripe",.485*s,0,0,.07,.88,.2,edge)
		elseif id=="Detective" then
			epaulette(s,arm,sleeve,panel)
			box(arm,"Coat sleeve",.015*s,.15,0,1.02,.52,1.04,coat)
			cuffs(s,wrist,coat,panel,false)
			box(wrist,"Cuff buckle",.38*s,-.12,-.53,.16,.12,.05,gold,0,metal)
			boots(s,side,panel,ink)
			coatSkirt(s,thigh,coat,panel)
			box(thigh,"Vent fold",-.25*s,-.02,.54,.32,.76,.05,sleeve)
		elseif id=="Timekeeper" then
			epaulette(s,arm,coat,gold)
			box(arm,"Epaulette stud",.02*s,.44,-.15,.1,.08,.1,gold,0,metal)
			cuffs(s,wrist,coat,edge,true)
			box(wrist,"Cuff trim",.015*s,-.15,0,1.045,.04,1.06,panel)
			boots(s,side,ink,edge)
			coatSkirt(s,thigh,coat,edge,panel)
		elseif id=="Operator" then
			epaulette(s,arm,panel,edge)
			box(arm,"Tech guard",.02*s,.02,0,1.03,.32,1.04,sleeve)
			cuffs(s,wrist,panel,edge,false)
			boots(s,side,ink,edge)
			box(thigh,"Side stripe",.485*s,0,0,.07,.88,.24,edge)
		elseif id=="Medic" then
			box(arm,"Light sleeve",.015*s,0,0,1.02,1.01,1.03,coat)
			box(arm,"Med band",.015*s,.22,0,1.045,.22,1.055,panel)
			box(wrist,"Light cuff",.015*s,0,0,1.02,.71,1.03,coat)
			box(wrist,"Med cuff",.015*s,-.12,0,1.045,.18,1.055,panel)
			boots(s,side,ink,edge)
			box(thigh,"Side stripe",.485*s,0,0,.07,.88,.2,panel)
		elseif id=="Technician" then
			epaulette(s,arm,panel,edge)
			cuffs(s,wrist,panel,edge,false)
			boots(s,side,ink,edge)
			box(thigh,"Side stripe",.485*s,0,0,.07,.88,.22,edge)
		elseif id=="Scout" then
			box(arm,"Runner stripe",.02*s,.28,0,1.035,.1,1.05,edge)
			cuffs(s,wrist,panel,edge,false)
			box(side.."Foot","Toe",.02*s,.03,-.06,1.03,.24,1.16,coat)
			box(side.."Foot","Sole",.02*s,-.09,-.06,1.05,.12,1.19,cream)
			box(side.."Foot","Tongue",.02*s,.11,-.55,.46,.14,.18,edge)
			box(thigh,"Side stripe",.485*s,0,0,.07,.88,.18,edge)
		elseif id=="Guide" then
			box(arm,"Shirt sleeve",.015*s,0,0,1.02,1.01,1.03,panel)
			box(arm,"Vest shoulder",.02*s,.42,0,1.035,.16,1.05,coat)
			box(wrist,"Shirt sleeve",.015*s,.08,0,1.02,.55,1.03,panel)
			cuffs(s,wrist,coat,edge,false)
			boots(s,side,ink,edge)
			box(thigh,"Side stripe",.485*s,0,0,.06,.88,.16,edge)
		elseif id=="DogHandler" then
			epaulette(s,arm,panel,edge)
			box(arm,"K9 band",.015*s,.18,0,1.035,.1,1.05,edge)
			cuffs(s,wrist,panel,edge,false)
			boots(s,side,ink,edge)
			box(thigh,"Side stripe",.485*s,0,0,.07,.88,.22,edge)
		elseif id=="Engineer" then
			box(arm,"Sleeve pad",.02*s,.38,0,1.035,.24,1.05,coat)
			box(arm,"Hazard band",.02*s,.18,0,1.04,.09,1.055,edge)
			cuffs(s,wrist,coat,edge,false)
			box(side.."Foot","Toe",.02*s,.02,-.06,1.03,.28,1.16,ink)
			box(side.."Foot","Steel cap",.02*s,-.02,-.57,.98,.16,.18,panel)
			box(side.."Foot","Sole",.02*s,-.105,-.06,1.05,.09,1.18,edge)
			box(side.."LowerLeg","Boot",.02*s,-.17,0,1.03,.48,1.05,ink)
			box(thigh,"Knee pad",.02*s,-.16,-.515,.68,.42,.08,panel)
			box(thigh,"Knee trim",.02*s,.06,-.52,.68,.06,.07,edge)
		elseif id=="Assault" then
			box(arm,"Graphite sleeve",.015*s,0,0,1.02,1.01,1.03,cmdSleeve)
			box(arm,"Shoulder stripe",.02*s,.32,0,1.05,.24,1.06,gDark)
			box(arm,"Stripe top",.02*s,.45,0,1.06,.065,1.07,gold,0,metal)
			box(arm,"Stripe bot",.02*s,.19,0,1.06,.065,1.07,gold,0,metal)
			for i=0,1 do
				rbox(arm,"Rank bar",s*.53,-.06-i*.14,-.08,.045,.2,.055,gold,-32,0,0)
				rbox(arm,"Rank bar",s*.53,-.06-i*.14,.08,.045,.2,.055,gold,32,0,0)
			end
			box(wrist,"Graphite wrist",.015*s,0,0,1.02,.71,1.03,cmdSleeve)
			cuffs(s,wrist,gDark,gold,true)
			boots(s,side,ink,gold)
			box(thigh,"Side stripe",.485*s,0,0,.075,.88,.22,gold)
		elseif id=="Keeper" then
			epaulette(s,arm,panel,edge)
			cuffs(s,wrist,panel,edge,true)
			boots(s,side,ink,edge)
			coatSkirt(s,thigh,coat,edge,panel)
		elseif id=="Scientist" then
			box(arm,"Coat sleeve",.015*s,0,0,1.02,1.01,1.03,coat)
			box(wrist,"Coat sleeve",.015*s,.08,0,1.02,.55,1.03,coat)
			cuffs(s,wrist,sleeve,edge,false)
			boots(s,side,ink,edge)
			coatSkirt(s,thigh,coat,edge)
		elseif id=="Curator" then
			box(arm,"Suit sleeve",.015*s,0,0,1.02,1.01,1.03,coat)
			box(wrist,"Suit sleeve",.015*s,.08,0,1.02,.55,1.03,coat)
			cuffs(s,wrist,panel,edge,false)
			boots(s,side,panel,ink)
			coatSkirt(s,thigh,coat,panel,edge)
		elseif id=="Phantom" then
			epaulette(s,arm,panel,edge)
			cuffs(s,wrist,panel,edge,false)
			boots(s,side,ink,edge)
			box(thigh,"Side stripe",.485*s,0,0,.06,.88,.18,edge)
		end
	end
	if id=="Technician" or (not character and id~="Detective" and id~="Scout" and id~="Engineer") then
		box("LowerTorso","Belt",0,.06,0,2.07,.24,1.07,ink)
		box("LowerTorso","Buckle",0,.06,-.56,.34,.2,.08,edge,0,metal)
	end
	if id=="Patrol" then
		-- Tailored blue guard jacket with shirt V-neck, gold piping, chest pockets and back chevron
		collar(panel,edge)
		trim("Shirt",0,.47,-.512,.48,.6,.04,cream)
		trim("Tie",0,.27,-.542,.13,.46,.04,ink)
		trim("Knot",0,.54,-.548,.16,.16,.05,ink,45)
		trim("Placket",0,-.28,-.515,.22,.98,.045,panel)
		trim("Placket piping",0,-.28,-.536,.045,.98,.035,edge)
		for i=0,1 do disk("Button",0,-.14-i*.28,-.56,.09,gold,metal) end
		jacketHem(panel,edge)
		for _,s in {-1,1} do
			trim("Lapel",s*.29,.44,-.55,.22,.72,.07,panel,-s*28)
			trim("Lapel edge",s*.19,.41,-.585,.05,.71,.05,edge,-s*28)
			trim("Pocket",s*.57,-.33,-.54,.54,.4,.09,panel)
			trim("Flap",s*.57,-.17,-.565,.56,.12,.06,sleeve)
			trim("Pocket trim",s*.57,-.22,-.585,.56,.035,.04,edge)
			disk("Stud",s*.57,-.2,-.6,.075,gold,metal)
			for i=0,1 do
				trim("Back chevron",s*.27,.02-i*.21,.54,.64,.11,.07,edge,-s*28)
			end
		end
		trim("Back yoke",0,.55,.525,1.98,.38,.06,panel)
		trim("Back yoke trim",0,.35,.535,1.98,.06,.06,edge)
	elseif id=="Operator" then
		-- Tactical teal jacket with angled turquoise panels, left-chest comms unit and slim back pack
		collar(panel,edge)
		trim("Placket",0,0,-.512,.22,1.54,.045,panel)
		trim("Zip line",0,0,-.535,.04,1.52,.03,edge)
		jacketHem(panel,edge)
		for _,s in {-1,1} do
			trim("Tech plate",s*.52,-.32,-.53,.74,.58,.06,sleeve)
			trim("Tech trim",s*.52,-.04,-.55,.74,.05,.04,edge)
			trim("Back plate",s*.52,.04,.52,.78,1.3,.05,panel)
		end
		trim("Comms block",-.54,.24,-.555,.46,.46,.1,ink)
		trim("Comms bar",-.54,.31,-.61,.32,.07,.03,edge,0,glow)
		trim("Comms screen",-.54,.17,-.605,.32,.14,.03,"128EAA")
		box("LeftLowerArm","Wrist pad",0,.04,-.53,.42,.26,.06,ink)
		box("LeftLowerArm","Wrist led",0,.04,-.565,.28,.07,.03,edge,0,glow)
		trim("Pack",0,-.04,.67,1.22,1.06,.34,panel)
		trim("Pack lid",0,.33,.69,1.26,.34,.36,sleeve)
		for i=0,1 do trim("Signal bar",0,.06-i*.2,.85,.74,.08,.04,edge,0,glow) end
		trim("Aerial",-.52,.52,.74,.07,.6,.07,ink)
	elseif id=="Medic" then
		-- Crisp light uniform with red collar/bands and red medical bag with heart emblem
		collar(panel,nil)
		trim("Shirt",0,.5,-.512,.46,.54,.04,coat)
		trim("Placket",0,-.24,-.512,.2,1,.04,panel)
		jacketHem(panel,edge)
		local function heart(x,y,z,scale)
			for _,s in {-1,1} do
				trim("Heart",x+s*.078*scale,y,z,.21*scale,.33*scale,.05,cream,-s*42)
			end
			trim("Heart core",x,y-.03*scale,z,.14*scale,.16*scale,.05,cream,45)
		end
		for _,s in {-1,1} do
			trim("Lapel",s*.29,.44,-.545,.2,.7,.06,panel,-s*28)
		end
		trim("Strap",0,0,-.58,.15,2.24,.055,"522F29",46)
		trim("Hip bag",-.52,-.42,-.585,.66,.52,.17,panel)
		trim("Hip flap",-.52,-.24,-.61,.68,.16,.18,sleeve)
		heart(-.52,-.44,-.68,.65)
		trim("Back bag",0,-.04,.69,1.42,1.16,.4,panel)
		trim("Back flap",0,.35,.72,1.46,.38,.42,sleeve)
		trim("Bag handle",0,.62,.69,.46,.12,.14,ink)
		heart(0,-.08,.92,1.2)
	elseif id=="Technician" then
		-- Teal work jacket with utility chest pocket, back safety stripe and loaded tool belt
		collar(panel,edge)
		trim("Chest yoke",-.42,.42,-.515,.96,.52,.04,panel)
		trim("Placket",0,-.02,-.512,.2,1.5,.045,panel)
		trim("Chest pocket",-.54,.18,-.54,.46,.36,.07,panel)
		trim("Pocket clip",-.44,.32,-.57,.07,.16,.04,edge)
		jacketHem(panel,nil)
		trim("Back yoke",0,.5,.52,1.98,.48,.055,panel)
		trim("Safety bar",0,.3,.54,1.98,.1,.055,edge)
		trim("Tool roll",0,-.16,.66,1.24,.76,.32,panel)
		for _,s in {-1,1} do trim("Roll strap",s*.38,-.16,.68,.14,.8,.36,edge) end
		for _,x in {-.72,-.36,.36,.72} do
			box("LowerTorso","Tool pouch",x,-.02,-.56,.3,.34,.14,edge)
		end
		for _,x in {-.55,.55} do
			box("LowerTorso","Back pouch",x,-.02,.56,.44,.34,.14,panel)
		end
		box("LowerTorso","Spanner",-.84,-.04,-.64,.11,.66,.06,silver,-18,metal)
		box("LowerTorso","Spanner jaw",-.94,.26,-.64,.2,.14,.06,silver,-18,metal)
		box("LowerTorso","Screwdriver",.84,-.02,-.64,.09,.56,.06,edge,16)
	elseif id=="Scout" then
		-- Cropped short green athletic jacket with diagonal strap and slim back sling pack
		collar(panel,edge)
		trim("Zipper",0,.12,-.515,.1,1.24,.04,edge)
		trim("Crop band",0,-.46,0,2.06,.11,1.06,panel)
		trim("Crop trim",0,-.4,0,2.07,.045,1.07,edge)
		trim("Lower waist",0,-.66,0,2.02,.29,1.02,pants)
		for _,s in {-1,1} do
			trim("Chest stripe",s*.5,.22,-.52,.78,.08,.045,edge,s*22)
		end
		trim("Strap",0,.02,-.57,.16,2.14,.06,ink,46)
		trim("Back strap",0,.02,.57,.16,2.14,.06,ink,46)
		trim("Buckle",-.24,.24,-.605,.24,.15,.045,silver,46,metal)
		trim("Sling pack",0,.02,.68,.96,1.12,.3,panel)
		for _,s in {-1,1} do
			trim("Trail arrow",s*.135,.04,.84,.36,.095,.04,edge,-s*36)
		end
	elseif id=="Guide" then
		-- Burgundy museum waistcoat over cream shirt with name badge and guidebook pocket
		collar(coat,edge)
		trim("Shirt front",0,.42,-.512,.52,.68,.04,panel)
		for i=0,2 do disk("Vest button",0,.06-i*.24,-.55,.08,gold,metal) end
		trim("Vest hem",0,-.73,0,2.06,.08,1.06,coat)
		for _,s in {-1,1} do
			trim("Vest lapel",s*.31,.42,-.54,.22,.72,.055,sleeve,-s*28)
			trim("Lapel trim",s*.21,.39,-.57,.04,.7,.04,edge,-s*28)
			trim("Back panel",s*.48,.1,.52,.88,1.3,0.045,sleeve)
		end
		trim("Name badge",-.57,.3,-.55,.42,.24,.045,gold,0,metal)
		trim("Badge plate",-.57,.3,-.575,.34,.16,.02,panel)
		trim("Guide pocket",-.55,-.42,-.565,.58,.46,.14,sleeve)
		trim("Pocket trim",-.55,-.2,-.58,.6,.045,.15,edge)
		trim("Guidebook",-.55,-.18,-.605,.4,.32,.05,panel,-8)
		trim("Guide stripe",-.55,-.12,-.63,.32,.06,.02,coat,-8)
		trim("Cinch strap",0,-.36,.545,1.4,.13,.06,coat)
		trim("Cinch trim",0,-.36,.555,1.4,.035,.06,edge)
		trim("Cinch buckle",0,-.36,.58,.2,.16,.04,gold,0,metal)
	elseif id=="DogHandler" then
		-- Tactical K-9 handler uniform with paw emblem matching dog harness colors
		collar(panel,edge)
		trim("K9 vest",0,-.04,-.53,1.56,1.32,.07,panel)
		trim("Back plate",0,-.02,.55,1.54,1.32,.14,panel)
		for _,s in {-1,1} do
			trim("Harness strap",s*.52,.42,-.56,.22,.68,.05,edge)
			trim("Back strap",s*.52,.42,.62,.22,.68,.05,edge)
		end
		trim("Vest trim",0,-.66,-.555,1.58,.07,.06,edge)
		trim("Back trim",0,-.64,.62,1.56,.07,.06,edge)
		local function paw(x,y,z,sc)
			disk("Paw pad",x,y-.11*sc,z,.31*sc,edge)
			for i=-1.5,1.5,1 do
				local a = i*.48
				disk("Paw toe",x+math.sin(a)*.27*sc,y+math.cos(a)*.23*sc,z,.12*sc,edge)
			end
		end
		paw(-.44,.18,-.58,.85)
		paw(0,.02,.64,1.25)
		trim("Leash clip",-.72,.35,-.57,.12,.22,.05,silver,0,metal)
	elseif id=="Detective" then
		-- Double-breasted sandy trench coat with waist belt, storm cape and back pleat
		collar(sleeve,edge)
		trim("Shirt",0,.5,-.512,.44,.52,.04,cream)
		trim("Tie",0,.38,-.536,.11,.36,.035,panel)
		trim("Front overlap",0,-.2,-.518,.88,1.04,.05,sleeve)
		trim("Gun flap",-.49,.42,-.54,.84,.48,.06,sleeve)
		for _,s in {-1,1} do
			trim("Lapel",s*.31,.43,-.55,.28,.72,.065,sleeve,-s*27)
			trim("Lapel edge",s*.2,.39,-.582,.045,.7,.045,edge,-s*27)
			for i=0,1 do disk("Button",s*.23,-.02-i*.28,-.556,.09,panel) end
			trim("Pleat fold",s*.25,-.28,.53,.34,1.02,.06,sleeve,s*4)
			trim("Belt loop",s*.65,-.52,.58,.11,.24,.07,coat)
		end
		trim("Trench belt",0,-.52,0,2.1,.21,1.14,panel)
		trim("Trench buckle",-.05,-.52,-.59,.3,.23,.06,gold,0,metal)
		trim("Belt tail",-.45,-.73,-.57,.16,.34,.055,panel,-12)
		box("LowerTorso","Coat waist",0,.01,0,2.04,.41,1.04,coat)
		box("LowerTorso","Vent shadow",0,-.02,.525,.16,.38,.05,panel)
		trim("Storm cape",0,.45,.56,1.96,.62,.11,sleeve)
		trim("Cape edge",0,.15,.575,1.98,.05,.11,edge)
		trim("Back pleat",0,-.26,.518,.16,1.02,.05,panel)
	elseif id=="Engineer" then
		-- Reinforced industrial coveralls with orange inserts, harness and back power frame
		collar(panel,edge)
		trim("Bib",0,-.12,-.525,1.44,1.22,.07,coat)
		trim("Chest insert",0,-.36,-.565,1.2,.44,.06,panel)
		trim("Chest stripe",0,-.12,-.565,1.24,.06,.06,edge)
		for _,s in {-1,1} do
			trim("Shoulder strap",s*.33,.4,-.565,.18,.7,.055,panel)
			trim("Strap clasp",s*.33,.08,-.595,.22,.14,.05,gold,0,metal)
			trim("Side insert",s*.86,-.18,0,.32,1.02,1.04,panel)
		end
		trim("Power frame",0,-.04,.64,1.32,1.18,.26,ink)
		for _,s in {-1,1} do trim("Orange rib",s*.48,-.04,.68,.24,1.1,.3,panel) end
		trim("Hazard bar",0,.34,.78,.86,.12,.06,edge)
		trim("Back bar",0,-.3,.78,.86,.12,.06,edge)
	elseif id=="Assault" then
		-- Graphite commander uniform with broad shoulder stripes and rank insignia
		trim("Graphite torso",0,0,0,2.03,1.58,1.03,cmdCoat)
		collar(gDark,"891E38")
		trim("Armor front",0,-.08,-.53,1.52,1.26,.07,gDark)
		trim("Placket",0,-.08,-.565,.18,1.24,.04,cmdCoat)
		for i=0,2 do disk("Button",0,.24-i*.32,-.59,.085,gold,metal) end
		jacketHem(gDark,gold)
		trim("Ribbons",-.46,.34,-.58,.46,.15,.04,"891E38")
		trim("Cmd star",-.46,.16,-.58,.2,.2,.04,gold,45,metal)
		trim("Armor back",0,-.04,.55,1.56,1.32,.12,gDark)
		for _,s in {-1,1} do
			trim("Back rank",s*.24,.02,.62,.58,.11,.05,gold,-s*28,metal)
			trim("Back rank2",s*.24,-.16,.62,.58,.11,.05,gold,-s*28,metal)
		end
		trim("Back star",0,.3,.62,.24,.24,.05,gold,45,metal)
	elseif id=="Keeper" then
		-- Deep-emerald vault keeper coat with symmetric gold filigree and key emblem
		collar(panel,edge)
		trim("Placket",0,0,-.515,.46,1.54,.045,panel)
		box("LowerTorso","Coat waist",0,.01,0,2.04,.41,1.04,coat)
		for _,s in {-1,1} do
			trim("Lapel",s*.31,.42,-.545,.22,.74,.06,sleeve,-s*28)
			trim("Filigree",s*.21,.39,-.575,.05,.72,.045,edge,-s*28)
			trim("Front trim",s*.26,-.36,-.54,.055,.78,.045,edge)
			trim("Back frame",s*.58,0,.52,.06,1.36,.05,edge)
		end
		trim("Front key",0,-.04,-.56,.09,.56,.05,edge,0,metal)
		disk("Front bow",0,.25,-.56,.3,edge,metal)
		disk("Front cut",0,.25,-.585,.15,panel)
		trim("Front bit",.07,-.22,-.56,.14,.08,.05,edge)
		trim("Back top",0,.66,.52,1.22,.06,.05,edge)
		trim("Back bot",0,-.66,.52,1.22,.06,.05,edge)
		trim("Back plate",0,0,.53,1.08,1.22,.06,panel)
		trim("Back key",0,-.14,.575,.14,.9,.07,edge,0,metal)
		disk("Back bow",0,.32,.575,.52,edge,metal)
		disk("Back cut",0,.32,.605,.26,panel)
		for i=0,1 do trim("Back bit",.13,-.48+.17*i,.575,.24,.09,.06,edge) end
	elseif id=="Scientist" then
		-- White lab coat with cyan piping, pockets with sample vials and sleek back vent
		collar(coat,edge)
		trim("Inner shirt",0,.46,-.512,.48,.6,.04,panel)
		trim("Lab tie",0,.34,-.536,.12,.38,.035,edge)
		trim("Coat seam",0,-.28,-.515,.06,.98,.04,sleeve)
		box("LowerTorso","Coat waist",0,.01,0,2.04,.41,1.04,coat)
		for _,s in {-1,1} do
			trim("Lapel",s*.29,.43,-.545,.22,.72,.06,coat,-s*28)
			trim("Lapel pipe",s*.19,.4,-.575,.045,.7,.04,edge,-s*28)
			trim("Lab pocket",s*.55,-.36,-.535,.56,.44,.07,sleeve)
			trim("Pocket trim",s*.55,-.15,-.555,.58,.04,.05,edge)
			trim("Back pleat",s*.34,0,.52,.05,1.4,.04,sleeve)
		end
		trim("Vial 1",-.62,-.06,-.55,.08,.24,.05,edge,0,glow)
		trim("Vial 2",-.46,-.08,-.55,.08,.2,.05,gold)
		trim("Half belt",0,-.36,.54,1.38,.14,.06,sleeve)
		trim("Belt trim",0,-.36,.575,1.4,.045,.04,edge)
		trim("Lab module",0,.24,.55,.52,.78,.12,panel)
		trim("Module glow",0,.24,.615,.14,.52,.04,edge,0,glow)
	elseif id=="Curator" then
		-- Tailored cream curator suit with waistcoat, peaked lapels and back museum wax seal
		collar(sleeve,edge)
		trim("Waistcoat",0,.12,-.515,.64,1.22,.045,panel)
		trim("Cravat",0,.44,-.54,.18,.44,.04,panel)
		for i=0,2 do disk("Vest button",0,.06-i*.24,-.55,.08,gold,metal) end
		box("LowerTorso","Coat waist",0,.01,0,2.04,.41,1.04,coat)
		for _,s in {-1,1} do
			trim("Lapel",s*.31,.42,-.55,.26,.76,.065,sleeve,-s*26)
			trim("Lapel gold",s*.2,.39,-.582,.04,.74,.04,edge,-s*26)
		end
		trim("Pocket sq",-.54,.18,-.54,.3,.18,.04,panel,12)
		trim("Lapel seal",-.29,.34,-.59,.14,.14,.04,gold,0,metal)
		trim("Back yoke",0,.56,.52,1.98,.36,.05,sleeve)
		trim("Back belt",0,-.46,.535,1.36,.12,.06,panel)
		disk("Seal rim",0,.16,.55,.72,gold,metal,.07)
		disk("Seal wax",0,.16,.58,.52,panel,nil,.06)
		trim("Seal crest",0,.16,.61,.22,.22,.04,gold,45,metal)
		trim("Seal ribbon",-.14,-.14,.55,.12,.38,.04,panel,10)
		trim("Seal ribbon",.14,-.14,.55,.12,.38,.04,panel,-10)
	elseif id=="Phantom" then
		-- Stealth violet tunic with multi-layered jagged-edge back cloak
		collar(panel,edge)
		trim("Placket",0,0,-.515,.22,1.54,.045,panel)
		trim("Chest trim",-.34,.3,-.53,.52,.06,.04,edge,28,glow)
		trim("Chest trim2",.34,-.18,-.53,.52,.06,.04,edge,28,glow)
		trim("Cloak clasp",-.48,.48,-.56,.26,.2,.06,edge,0,glow)
		jacketHem(panel,edge)
		trim("Mantle",0,.5,.56,2.02,.48,.14,panel)
		trim("Mantle trim",0,.26,.58,2.04,.05,.12,edge,0,glow)
		local heights = {2.15, 2.55, 2.85, 2.45, 2.05}
		for i=-2,2 do
			local h = heights[i+3]
			local y = .45 - h*.5
			local z = .61 + (math.abs(i)%2)*.07
			local tint = if i%2==0 then sleeve else coat
			local strip = trim("Cloak strip",i*.39,y,z,.43,h,.09,tint)
			if strip and math.abs(i)==2 then strip.Transparency = .14 end
			trim("Jagged tip",i*.39,.45-h-.04,z+.02,.28,.28,.06,tint,45)
			trim("Edge rune",i*.39,.45-h+.04,z+.05,.13,.13,.03,edge,45,glow)
		end
	elseif id=="Timekeeper" then
		-- Dark-navy ceremonial coat with asymmetric brass clasps and back clock dial
		collar(coat,edge)
		trim("Inner front",.08,0,-.512,.76,1.54,.045,sleeve)
		trim("Asym flap",-.28,0,-.522,.82,1.52,.055,coat)
		trim("Asym seam",-.16,0,-.545,.06,1.5,.04,edge,-16)
		for i=0,3 do
			local y = .46 - i*.3
			local x = -.35 + i*.1
			trim("Frog clasp",x,y,-.566,.3,.07,.045,gold,-14,metal)
			disk("Clasp stud",x+.13,y,-.572,.085,edge,metal)
		end
		trim("Waist trim",0,-.73,0,2.06,.08,1.06,edge)
		disk("Fob rim",-.56,-.45,-.56,.34,gold,metal)
		disk("Fob face",-.56,-.45,-.585,.23,ink)
		trim("Fob chain",-.37,-.36,-.56,.32,.04,.04,gold,22,metal)
		box("LowerTorso","Coat waist",0,.01,0,2.04,.41,1.04,coat)
		disk("Clock",0,.06,.56,1.38,gold,metal,.085)
		disk("Enamel",0,.06,.605,1.14,ink,nil,.075)
		for i=0,3 do
			local a=math.rad(i*90)
			trim("Tick",.46*math.sin(a),.06+.46*math.cos(a),.645,.06,.16,.045,edge,-90*i)
		end
		trim("Minute",0,.24,.66,.055,.42,.05,cyan,0,glow)
		trim("Hour",.12,.12,.66,.32,.07,.055,cream,30)
		disk("Clock hub",0,.06,.675,.14,gold,metal)
	end
	model.Parent = character
	return model
end
return Outfits
