-- Local-space gallery models. The origin is the centre of the plinth at floor level.
local Art={}
local V,F,R=Vector3.new,CFrame.new,CFrame.Angles
local pi=math.pi
local ivory,edge,shadow="FFF3D9","DFCCA9","AF9875"
local ink,green,gold,brass="18273D","107B78","F1BE56","A56D35"
local function sculpt()
	local parts={}
	local function put(name,cf,size,color,form)
		local metal=color==gold or color==brass
		local spec={name=name,size=size,offset=cf,color=Color3.fromHex(color),
			material=if metal then Enum.Material.Metal else Enum.Material.Marble,
			sphere=form=="oval",collide=false}
		if form=="round" then spec.shape=Enum.PartType.Cylinder end
		table.insert(parts,spec)
		return spec
	end
	local function oval(name,x,y,z,w,h,d,c,angle)
		put(name,F(x,y,z)*R(0,0,angle or 0),V(w,h,d),c,"oval")
	end
	local function tier(y,h,d,c)
		put("TurnedBand",F(0,y,0)*R(0,0,pi/2),V(h,d,d),c,"round")
	end
	local function arc(name,a,b,w,c)
		local cf=CFrame.lookAt((a+b)/2,b)
		put(name,cf,V(w,w,(b-a).Magnitude+w*.48),c,"oval")
	end
	local function pedestal(w,d)
		put("Plinth",F(0,.075,0),V(w,.15,d),ink)
		put("Gilt",F(0,.17,0),V(w-.06,.05,d-.06),gold)
		put("Socle",F(0,.27,0),V(w-.16,.16,d-.16),green)
		put("Plaque",F(0,.23,-d/2+.048),V(w*.58,.18,.07),gold)
	end
	local function face(base,k)
		local function carve(name,x,y,z,w,h,d,c,a)
			put(name,base*F(x*k,y*k,z*k)*R(0,0,a or 0),V(w*k,h*k,d*k),c,"oval")
		end
		carve("Face",0,0,0,.92,1.15,.92,ivory)
		carve("Jaw",0,-.26,-.11,.72,.62,.68,ivory)
		carve("Chin",0,-.46,-.28,.38,.22,.32,ivory)
		carve("Bridge",0,-.04,-.46,.13,.38,.2,ivory)
		carve("Lip",0,-.295,-.45,.24,.048,.05,shadow)
		carve("Hair",0,.32,.08,1.04,.74,1.02,edge)
		for _,s in {-1,1} do
			carve("Ear",s*.45,-.04,.01,.16,.29,.15,edge)
			carve("Brow",s*.186,.105,-.415,.32,.085,.095,edge,s*.15)
			carve("Lid",s*.179,.005,-.424,.175,.048,.043,shadow,s*.13)
			for j=0,4 do
				local a=j*.49+.19
				carve("Curl",s*.42*math.sin(a),.35-.15*math.sin(a),-.405*math.cos(a),.24,.26,.224,edge,s*.3)
				carve("Laurel",s*.495*math.sin(a),.49-.19*math.sin(a),-.48*math.cos(a),.145,.29,.105,gold,-s*.68)
			end
		end
	end
	return parts,put,oval,tier,arc,pedestal,face
end

function Art.bust()
	local list,_,oval,tier,arc,base,face=sculpt()
	base(1.86,1.34)
	tier(.42,.15,1.18,brass)
	tier(.60,.26,.82,edge)
	tier(.76,.11,1.18,gold)
	oval("Mantle",0,1.18,0,2.28,.92,1.14,edge)
	oval("Clavicle",0,1.45,-.12,1.56,.46,.76,ivory)
	oval("Neck",0,1.66,0,.68,.92,.66,ivory)
	for i=0,3 do
		arc("Toga",V(-.96+.11*i,1.18+.095*i,-.25),V(.6,.84+.13*i,-.43),.19,if i%2==0 then ivory else edge)
	end
	oval("Fibula",.66,1.25,-.43,.39,.39,.16,gold)
	oval("Jade",.66,1.25,-.51,.23,.23,.12,green)
	face(F(0,2.25,-.02)*R(.03,-.2,0),1.22)
	return list
end

function Art.victory()
	local list,put,oval,tier,arc,_,face=sculpt()
	tier(.08,.16,1.72,ink)
	tier(.195,.07,1.62,gold)
	tier(.30,.15,1.46,edge)
	for _,s in {-1,1} do
		oval("Sandal",s*.215,.44,-.17,.32,.18,.56,brass)
		for j=0,5 do
			local x=.46+j*.185
			local y=3.05-j*.215
			arc("Wing",V(s*.26,1.78,.24),V(s*(x+.34),y+.34,.42),.24,if j%2==0 then edge else ivory)
			arc("GiltFeather",V(s*.4,2.08,.14),V(s*(x+.24),y+.22,.28),.07,gold)
		end
	end
	oval("Robe",0,1.22,0,1.06,1.9,0.82,ivory)
	for i=0,11 do
		local a=i*pi/6
		arc("Pleat",V(.54*math.sin(a),.54,.44*math.cos(a)),V(.3*math.sin(a),1.88,.25*math.cos(a)),.185,if i%2==0 then ivory else edge)
	end
	oval("Tunic",0,2.08,-.015,.94,.92,.61,ivory)
	oval("Sash",0,1.85,0,.94,.16,.74,gold)
	arc("Drape",V(-.33,2.42,-.15),V(.35,1.9,-.24),.2,edge)
	oval("Neck",0,2.5,0,.31,.46,.33,edge)
	face(F(0,2.87,0)*R(.12,.2,0),.64)
	arc("Sleeve",V(-.37,2.31,0),V(-.63,1.93,-.07),.33,edge)
	arc("Arm",V(-.63,1.96,-.07),V(-.42,1.82,-.45),.21,ivory)
	oval("Hand",-.4,1.83,-.47,.23,.25,.18,ivory)
	arc("Sleeve",V(.34,2.37,-.03),V(.69,2.16,-.19),.32,edge)
	arc("Arm",V(.68,2.14,-.19),V(.83,2.52,-.48),.2,ivory)
	oval("Palm",.83,2.53,-.48,.3,.14,.25,ivory)
	oval("Sun",.83,2.78,-.48,.43,.43,.43,gold)
	put("Star",F(.83,2.78,-.68)*R(0,0,pi/4),V(.16,.16,.06),green)
	return list
end

function Art.lion()
	local list,_,oval,_,arc,base=sculpt()
	base(2.26,2.46)
	oval("Body",0,1.05,.36,1.48,1.46,1.52,edge)
	oval("Chest",0,1.45,-.14,1.32,1.72,1.14,ivory)
	for _,s in {-1,1} do
		oval("Haunch",.56*s,.88,.48,.76,1.08,1.12,edge)
		oval("Foreleg",.42*s,.99,-.46,.43,1.28,.5,ivory,-s*.085)
		oval("Paw",s*.46,.52,-.72,.58,.36,.74,edge)
		for t=-1,1 do oval("Toe",s*.46+t*.157,.48,-.98,.18,.23,.26,ivory) end
	end
	for i=0,15 do
		local a=i*pi/8
		oval("Mane",.63*math.sin(a),2.07+.63*math.cos(a),-.38,.44,.72,.68,if i%2==0 then brass else gold,-a)
	end
	oval("Face",0,2.11,-.66,1.22,1.28,1.04,ivory)
	oval("Chin",0,1.74,-1.05,.6,.39,.46,edge)
	for _,s in {-1,1} do
		oval("Ear",s*.52,2.64,-.56,.34,.42,.25,edge,s*.25)
		oval("Eye",s*.245,2.19,-1.135,.124,.106,.095,green)
		oval("Brow",s*.29,2.31,-1.085,.43,.14,.16,edge,s*.33)
		oval("Muzzle",s*.168,1.94,-1.12,.44,.36,.4,ivory)
	end
	oval("Nose",0,2.03,-1.29,.28,.17,.16,ink)
	arc("Tail",V(.26,.7,.92),V(.98,.62,.82),.16,edge)
	arc("Tail",V(.94,.62,.82),V(1.02,1.34,.52),.14,edge)
	oval("Tuft",1.0,1.38,.5,.26,.46,.28,gold)
	return list
end

-- GoldVase (royal = true): broad burnished-gold ceremonial urn with embossed dark-lapis relief band and high S-scroll handles.
-- Amphora (royal = false): taller, slimmer classical Greek terracotta amphora with obsidian black-figure frieze & vertical loop handles.
function Art.vase(royal)
	local list,put,oval,tier,arc=sculpt()
	if royal then
		local goldBright="F6CC5B"
		tier(.075,.15,1.28,ink)
		tier(.195,.1,1.08,brass)
		tier(.34,.2,.72,gold)
		-- Fluted golden chalice belly
		oval("GoldBelly",0,1.22,0,1.68,1.88,1.68,gold)
		for i=0,11 do
			local a=i*pi/6
			arc("Flute",V(.62*math.sin(a),.62,.62*math.cos(a)),V(.82*math.sin(a),1.1,.82*math.cos(a)),.14,if i%2==0 then brass else goldBright)
		end
		-- Embossed contrasting relief frieze band around the belly
		tier(1.28,.46,1.71,ink)
		for _,y in {1.03,1.53} do tier(y,.065,1.75,goldBright) end
		for j=0,11 do
			local cf=R(0,j*pi/6,0)*F(0,1.28,-.855)
			put("ReliefMedallion",cf*R(0,0,pi/4),V(.27,.27,.06),goldBright)
			put("ReliefBead",cf*F(0,0,-.035),V(.13,.13,.07),green,"oval")
		end
		-- Narrowed neck, double collar and wide flared ceremonial rim
		tier(2.14,.48,.68,gold)
		tier(1.94,.1,1.04,brass)
		tier(2.38,.1,.82,goldBright)
		tier(2.5,.14,1.08,gold)
		tier(2.58,.04,.86,ink)
		-- Ornate S-scroll twin handles with shoulder bosses
		for _,s in {-1,1} do
			oval("HandleBoss",s*.72,1.64,0,.26,.26,.22,brass)
			oval("HandleCurl",s*.42,2.42,0,.22,.22,.18,goldBright)
			local pts={
				V(s*.72,1.64,0),
				V(s*1.04,1.86,0),
				V(s*1.12,2.24,0),
				V(s*.94,2.56,0),
				V(s*.56,2.56,0),
				V(s*.42,2.42,0),
			}
			for k=1,#pts-1 do
				arc("Scroll",pts[k],pts[k+1],.145,if k%2==0 then goldBright else gold)
			end
		end
		return list
	end

	-- Classical Greek terracotta Amphora: taller tapered silhouette, dark neck-ring, angular loop handles
	local clay,clayLight,obsidian,ochre="C45C36","DA754A","1E1B20","EBB46B"
	tier(.07,.14,.92,obsidian)
	tier(.18,.1,.78,ochre)
	tier(.32,.2,.54,clay)
	oval("AmphoraBody",0,1.2,0,1.32,2.04,1.32,clay)
	oval("ShoulderCap",0,1.76,0,1.22,.72,1.22,clayLight)
	-- Black-figure Greek key frieze band around shoulder
	tier(1.66,.34,1.28,obsidian)
	for _,y in {1.48,1.84} do tier(y,.045,1.30,ochre) end
	for j=0,11 do
		local cf=R(0,j*pi/6,0)*F(0,1.66,-.64)
		put("GreekMeander",cf,V(.16,.18,.04),clayLight)
	end
	-- Tall slender neck + flat echinos lip
	tier(2.38,.78,.46,clay)
	tier(2.04,.08,.68,obsidian)
	tier(2.78,.14,.74,obsidian)
	tier(2.86,.04,.58,ochre)
	-- Tall vertical angular loop handles from shoulder to upper neck
	for _,s in {-1,1} do
		local p0=V(s*.56,1.82,0)
		local p1=V(s*.88,2.14,0)
		local p2=V(s*.86,2.62,0)
		local p3=V(s*.26,2.68,0)
		arc("AmphoraHandle",p0,p1,.12,clayLight)
		arc("AmphoraHandle",p1,p2,.12,clay)
		arc("AmphoraHandle",p2,p3,.11,ochre)
	end
	return list
end
return Art
