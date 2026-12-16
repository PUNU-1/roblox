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

	local m1 = id=="Patrol" or id=="Detective" or id=="Timekeeper"
	if m1 then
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
			end
		end
		if not character and id~="Detective" then
			box("LowerTorso","Belt",0,.06,0,2.07,.24,1.07,ink)
			box("LowerTorso","Buckle",0,.06,-.56,.34,.2,.08,edge,0,metal)
		end
	else
		local long = id=="Keeper" or id=="Scientist" or id=="Curator"
		local formal = long or id=="Assault" or id=="Guide"
		trim("Placket",0,0,-.512,formal and .52 or .34,1.57,.055,panel)
		for _,s in {-1,1} do
			local side = s<0 and "Left" or "Right"
			local arm, wrist, thigh = side.."UpperArm",side.."LowerArm",side.."UpperLeg"
			body(arm,1.5*s,3.5,1,1,sleeve)
			body(wrist,1.5*s,2.65,1,.7,sleeve)
			body(side.."Hand",1.5*s,2.15,1,.3,ink)
			body(thigh,.5*s,1.55,1,.9,pants)
			body(side.."LowerLeg",.5*s,.7,1,.8,pants)
			body(side.."Foot",.5*s,.15,1,.3,ink)
			box(arm,"Shoulder",0,.39,0,1.045,.23,1.06,formal and edge or panel)
			box(arm,"Rank",0,.22,0,1.035,.08,1.05,edge)
			box(wrist,"Cuff",0,-.17,0,1.04,.32,1.05,panel)
			box(wrist,"Piping",0,-.04,0,1.055,.07,1.06,edge)
			box(side.."Foot","Toe",0,.02,-.07,.99,.29,1.18,ink)
			box(side.."Foot","Sole",0,-.09,-.07,.995,.085,1.19,edge)
			box(side.."LowerLeg","Boot",0,-.18,0,.99,.44,1.04,ink)
			if long then
				box(thigh,"Coat tail",.08*s,.09,0,.86,.82,1.1,coat)
				box(thigh,"Hem",.08*s,-.27,0,.87,.08,1.12,edge)
			else
				box(thigh,"Side stripe",.47*s,0,0,.085,.87,.26,edge)
			end
			trim("Lapel",s*.32,.4,-.56,.22,.81,.08,formal and sleeve or panel,-s*29)
			trim("Lapel edge",s*.215,.35,-.61,.055,.79,.055,edge,-s*29)
			trim("Back seam",s*.76,0,.52,.07,1.5,.06,edge)
		end
		if not character or id=="Technician" then
			box("LowerTorso","Belt",0,.06,0,2.07,.25,1.07,ink)
			box("LowerTorso","Buckle",0,.06,-.56,.37,.21,.08,edge,0,metal)
		end
	end
	local function pack(tint,w,h)
		trim("Pack",0,0,.72,w,h,.49,tint)
		trim("Flap",0,h*.26,.98,w+.04,h*.36,.1,edge)
		trim("Latch",0,h*.1,1.05,.24,.23,.07,ink)
	end
	local function strap()
		trim("Strap",0,0,-.643,.18,2.28,.075,"522F29",-49)
		trim("Clasp",.39,.34,-.695,.24,.17,.04,gold,-49,metal)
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
		pack(ink,1.32,1.2)
		trim("Monitor",0,-.26,-.64,1.48,.9,.21,ink)
		for _,x in {-1,1} do for _,y in {-1,1} do
			trim("Feed",.335*x,-.26+.18*y,-.755,.605,.3,.04,x==y and "128EAA" or "204877")
			trim("Signal",.335*x-.17,-.2+.18*y,-.785,.16,.045,.03,edge,0,glow)
		end end
		trim("Receiver",-.8,.3,.8,.09,1.21,.12,ink)
	elseif id=="Medic" then
		pack(panel,1.58,1.4)
		trim("First aid",0,-.3,-.66,1.23,.78,.28,"16B5A3")
		for _,z in {-.81,1.1} do
			for _,s in {-1,1} do trim("Heart",s*.102,-.24,z,.26,.42,.06,cream,-s*43) end
		end
		trim("Handle",0,.14,-.68,.54,.11,.1,ink)
	elseif id=="Technician" then
		pack(panel,1.32,1.3)
		for i=-2,2 do trim("Tool pouch",i*.39,-.67,-.63,.33,.43,.25,edge) end
		trim("Spanner",-.54,.06,-.7,.13,.86,.08,silver,-20,metal)
		disk("Jaw",-.41,.43,-.7,.36,silver)
		trim("Slot",-.38,.51,-.75,.15,.22,.06,coat,-20)
		disk("Sensor",.55,.1,-.6,.59,ink)
		disk("Lens",.55,.1,-.65,.37,cyan,glow)
	elseif id=="Scout" then
		for _,s in {-1,1} do
			for i=0,1 do
				trim("Chevron",s*.49,-.19-i*.29,-.62,1.07,.113,.065,edge,s*24)
				box((s<0 and "Left" or "Right").."Foot","Lace",0,.06,-.67,.54,.065,.04,edge,s*20)
			end
		end
		pack("246E46",.91,1.22)
		trim("Trail",0,-.2,1,.35,.35,.09,edge,45)
	elseif id=="Guide" then
		strap()
		trim("Satchel",-.52,-.49,-.76,.9,.66,.33,"9B5030")
		for i=0,1 do trim("Ticket",-.66+.31*i,-.1,-.8,.23,.46,.06,cream,10-20*i) end
		trim("Flap",-.52,-.37,-.96,.92,.29,.08,"CA7343")
		disk("Snap",-.52,-.5,-1.02,.15,gold)
		trim("Pennant pole",-.74,.02,.62,.07,1.56,.08,gold)
		for i=0,5 do trim("Pennant",-.61+.2*i,.39,.62,.21,.68-.1*i,.08,"F4444A") end
	elseif id=="DogHandler" then
		pack(panel,1.36,1.31)
		trim("K9 vest",0,-.27,-.6,1.34,.92,.17,panel)
		for _,z in {-.71,1.11} do
			disk("Pad",0,-.38,z,.41,edge)
			for i=-1,1 do disk("Toe",i*.24,-.02-.09*math.abs(i),z,.18,edge) end
		end
		trim("Whistle",-.79,.15,-.68,.14,.41,.12,silver,-15,metal)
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
		trim("Bib",0,-.25,-.61,1.45,1,.15,coat)
		for _,s in {-1,1} do
			trim("Buckle",s*.62,.22,-.72,.24,.2,.07,gold)
			trim("Rail",s*.72,0,.81,.18,1.63,.53,ink)
		end
		for i=-2,2 do trim("Bridge",0,i*.317,.85,1.47,.25,.32,edge) end
		mount(T,"Blueprint",V(1.36,.35,.35),CF(0,-.44,-.84),"318FF6",nil,Enum.PartType.Cylinder)
		for _,s in {-1,1} do mount(T,"Band",V(.13,.38,.38),CF(.39*s,-.44,-.84),cream,nil,Enum.PartType.Cylinder) end
	elseif id=="Assault" then
		for _,s in {-1,1} do
			for i=-1,1 do
				box((s<0 and "Left" or "Right").."UpperArm","Fringe",i*.27,.14,-.54,.12,.37,.07,gold)
				disk("Button",s*.3,i*.26-.33,-.61,.1,edge,metal)
			end
			trim("V",s*.38,.06,.59,.88,.13,.1,gold,-s*25)
		end
		for i=0,2 do
			trim("Ribbon",.48+.17*i,.22,-.6,.15,.32,.11,i==1 and cream or "348AD4")
			disk("Medal",.48+.17*i,.04,-.67,.17,edge,metal)
		end
		trim("Radio",-.68,.05,-.65,.4,.64,.24,ink)
		trim("Aerial",-.8,.49,-.65,.07,.37,.08,ink)
	elseif id=="Keeper" then
		pack(panel,1.68,1.53)
		disk("Vault rim",0,0,1.13,1.15,gold,metal)
		disk("Dial",0,0,1.18,.89,ink)
		for i=0,2 do trim("Spoke",0,0,1.24,.09,.8,.08,gold,i*60) end
		disk("Hub",0,0,1.3,.28,gold)
		trim("Key",0,-.22,-.72,.16,1.08,.13,edge,0,metal)
		disk("Bow",0,.28,-.72,.66,edge,metal)
		disk("Cutout",0,.28,-.77,.37,panel)
		for i=0,1 do trim("Bit",.14,-.69+.21*i,-.72,.32,.12,.12,edge) end
	elseif id=="Scientist" then
		for i=-1,1 do
			trim("Cell",i*.56,0,.79,.38,1.33,.39,"199CCE")
			for _,s in {-1,1} do trim("Cap",i*.56,.61*s,.79,.46,.21,.49,panel) end
			trim("Charge",i*.56,0,1,.13,.84,.045,cyan,0,glow)
		end
		trim("Projector",0,-.59,-.79,1,.25,.56,panel)
		for i,w in {.38,.54,.62,.49,.25,.35} do
			local vase = trim("Projection",0,-.39+.122*i,-.86,w,.105,.32,cyan,0,glow)
			if vase then vase.Transparency=.28 end
		end
	elseif id=="Curator" then
		trim("Cravat",0,.03,-.65,.29,.99,.09,panel)
		trim("Brooch",0,.32,-.72,.2,.2,.08,gold,45,metal)
		trim("Pocket",-.62,-.43,-.64,.64,.46,.18,"D8B782")
		for i=0,1 do
			trim("Brush",-.72+i*.25,.05,-.62,.09,.63,.09,"682D1F",-10)
			trim("Bristles",-.65+i*.25,.45,-.64,.16,.26,.13,i==0 and panel or gold,-10)
		end
		for i=0,2 do trim("Frame",0,0,.57+i*.055,.98-.25*i,.98-.25*i,.08,({edge,panel,gold})[i+1],45) end
	elseif id=="Phantom" then
		for i=-2,2 do
			local cape = trim("Cape",i*.41,-.72,.68,.42,2.95-.22*math.abs(i),.16,i%2==0 and panel or sleeve)
			if cape then cape.Transparency=.24 end
			trim("Rune",i*.41,-1.95+.11*math.abs(i),.78,.16,.16,.04,edge,45,glow)
		end
		for i=-1,1 do
			trim("Map",i*.42,-.27,-.71,.42,.8,.11,i==0 and "17658D" or "2AACBB")
			trim("Route",i*.42,-.25,-.8,.46,.055,.04,cyan,i==0 and -25 or 25,glow)
		end
		disk("Portal",.37,-.23,-.86,.42,edge,glow)
		disk("Void",.37,-.23,-.91,.27,panel)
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
