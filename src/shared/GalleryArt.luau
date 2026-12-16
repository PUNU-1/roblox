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
		carve("Face",0,0,0,.92,1.13,.91,ivory)
		carve("Jaw",0,-.26,-.11,.72,.62,.68,ivory)
		carve("Chin",0,-.45,-.28,.4,.22,.32,ivory)
		carve("Bridge",0,-.055,-.45,.132,.36,.19,ivory)
		carve("Lip",0,-.295,-.448,.25,.045,.048,shadow)
		carve("Hair",0,.31,.08,1.03,.73,1.01,edge)
		for _,s in {-1,1} do
			carve("Ear",s*.45,-.04,.01,.16,.29,.15,edge)
			carve("Brow",s*.186,.098,-.411,.32,.082,.095,edge,s*.15)
			carve("Lid",s*.179,.005,-.421,.177,.048,.043,shadow,s*.13)
			for j=0,4 do
				local a=j*.49+.19
				carve("Curl",s*.42*math.sin(a),.35-.15*math.sin(a),-.405*math.cos(a),.24,.26,.224,edge,s*.3)
				carve("Laurel",s*.492*math.sin(a),.49-.19*math.sin(a),-.479*math.cos(a),.145,.29,.105,gold,-s*.68)
			end
		end
	end
	return parts,put,oval,tier,arc,pedestal,face
end

function Art.bust()
	local list,_,oval,tier,arc,base,face=sculpt()
	base(1.8,1.3)
	tier(.41,.14,1.16,brass)
	tier(.58,.25,.82,edge)
	tier(.74,.1,1.16,gold)
	oval("Mantle",0,1.15,0,2.22,.88,1.12,edge)
	oval("Neck",0,1.62,0,.71,.94,.68,ivory)
	for i=0,3 do
		arc("Toga",V(-.94+.11*i,1.17+.095*i,-.25),V(.58, .82+.13*i,-.42),.18,if i%2==0 then ivory else edge)
	end
	oval("Fibula",.65,1.23,-.42,.39,.39,.16,gold)
	oval("Jade",.65,1.23,-.5,.24,.24,.12,green)
	face(F(0,2.22,-.02)*R(.03,-.22,0),1.21)
	return list
end

function Art.victory()
	local list,put,oval,tier,arc,_,face=sculpt()
	tier(.08,.16,1.64,ink)
	tier(.19,.065,1.55,gold)
	tier(.295,.15,1.41,edge)
	for _,s in {-1,1} do
		oval("Sandal",s*.215,.44,-.17,.32,.18,.56,brass)
		for j=0,4 do
			local x=.44+j*.171
			local y=2.91-j*.212
			arc("Wing",V(s*.27,1.72,.24),V(s*(x+.29),y+.31,.38),.245,if j%2==0 then edge else ivory)
			arc("GiltFeather",V(s*.42,2.03,.13),V(s*(x+.22),y+.21,.265),.073,gold)
		end
	end
	oval("Robe",0,1.2,0,1.03,1.87,.81,ivory)
	for i=0,11 do
		local a=i*pi/6
		arc("Pleat",V(.54*math.sin(a),.52,.44*math.cos(a)),V(.3*math.sin(a),1.84,.25*math.cos(a)),.19,if i%2==0 then ivory else edge)
	end
	oval("Tunic",0,2.06,-.015,.94,.92,.61,ivory)
	oval("Sash",0,1.83,0,.93,.16,.74,gold)
	arc("Drape",V(-.33,2.4,-.15),V(.35,1.89,-.24),.2,edge)
	oval("Neck",0,2.48,0,.31,.46,.33,edge)
	face(F(0,2.85,0)*R(.12,.22,0),.64)
	arc("Sleeve",V(-.37,2.29,0),V(-.63,1.91,-.07),.34,edge)
	arc("Arm",V(-.63,1.94,-.07),V(-.42,1.8,-.45),.21,ivory)
	oval("Hand",-.4,1.81,-.47,.23,.25,.18,ivory)
	arc("Sleeve",V(.34,2.35,-.03),V(.69,2.14,-.19),.32,edge)
	arc("Arm",V(.68,2.12,-.19),V(.82,2.49,-.48),.204,ivory)
	oval("Palm",.82,2.5,-.48,.3,.14,.25,ivory)
	oval("Sun",.82,2.76,-.48,.43,.43,.43,gold)
	put("Star",F(.82,2.76,-.68)*R(0,0,pi/4),V(.16,.16,.06),green)
	return list
end

function Art.lion()
	local list,_,oval,_,arc,base=sculpt()
	base(2.18,2.38)
	oval("Body",0,1.05,.36,1.48,1.46,1.47,edge)
	oval("Chest",0,1.42,-.12,1.29,1.68,1.11,ivory)
	for _,s in {-1,1} do
		oval("Haunch",.55*s,.87,.46,.75,1.07,1.09,edge)
		oval("Foreleg",.416*s,.99,-.46,.432,1.28,.49,ivory,-s*.085)
		oval("Paw",s*.46,.52,-.695,.56,.36,.71,edge)
		for t=-1,1 do oval("Toe",s*.46+t*.157,.48,-.954,.18,.23,.26,ivory) end
	end
	for i=0,13 do
		local a=i*pi/7
		oval("Mane",.61*math.sin(a),2.05+.61*math.cos(a),-.38,.425,.71,.66,if i%2==0 then brass else gold,-a)
	end
	oval("Face",0,2.09,-.656,1.21,1.28,1.03,ivory)
	oval("Chin",0,1.72,-1.04,.6,.39,.45,edge)
	for _,s in {-1,1} do
		oval("Ear",s*.51,2.62,-.56,.34,.41,.25,edge,s*.25)
		oval("Eye",s*.243,2.17,-1.128,.124,.106,.095,green)
		oval("Brow",s*.29,2.29,-1.078,.429,.136,.162,edge,s*.33)
		oval("Muzzle",s*.167,1.92,-1.114,.43,.359,.39,ivory)
	end
	oval("Nose",0,2.013,-1.28,.279,.169,.155,ink)
	arc("Tail",V(.26,.7,.9),V(.97,.6,.79),.16,edge)
	arc("Tail",V(.92,.6,.8),V(.99,1.3,.52),.135,edge)
	oval("Tuft",.97,1.34,.5,.25,.45,.28,gold)
	return list
end

function Art.vase(royal)
	local list,put,oval,tier,arc=sculpt()
	local glaze=if royal then green else "B45431"
	local trim=if royal then gold else "FFCB7C"
	tier(.072,.144,1.18,ink)
	tier(.19,.105,1.02,trim)
	tier(.328,.18,.697,glaze)
	oval("Glaze",0,1.21,0,1.575,1.935,1.575,glaze)
	tier(1.235,.53,1.59,ink)
	for _,y in {.96,1.51} do tier(y,.054,1.615,trim) end
	for j=0,11 do
		local cf=R(0,j*pi/6,0)*F(0,1.235,-.793)*R(0,0,pi/4)
		put("Diamond",cf,V(.261,.261,.048),trim)
		put("Inlay",cf*F(0,0,-.026),V(.151,.151,.034),glaze)
	end
	tier(2.235,.695,.607,glaze)
	tier(2.024,.09,.93,trim)
	tier(2.438,.088,.68,ink)
	tier(2.575,.15,.925,trim)
	tier(2.653,.023,.746,ink)
	for _,s in {-1,1} do
		local prev=V(.245*s,2.45,0)
		for j=1,8 do
			local a=pi*j/8
			local pos=V(s*(.245+.202*(1-math.cos(a))+.512*math.sin(a)),2.04+.41*math.cos(a),0)
			arc("Scroll",prev,pos,.149,trim)
			prev=pos
		end
	end
	return list
end
return Art
