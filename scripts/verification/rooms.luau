local r,fs,l=require("@lune/roblox"),require("@lune/fs"),require("@lune/luau")
local globals=table.clone(r)
globals.CFrame=table.clone(r.CFrame)
globals.CFrame.lookAt=function(pos,target,up)
 local z=(pos-target).Unit
 local x=(up or r.Vector3.yAxis):Cross(z)
 if x.Magnitude<.0001 then x=r.Vector3.xAxis end
 return r.CFrame.fromMatrix(pos,x.Unit,z:Cross(x.Unit),z)
end
local ws=r.Instance.new('Folder')
local stub={WaitForChild=function(self,k) return if k=="Shared" then self else k end, FindFirstChild=function()return nil end,IsServer=function()return false end}
globals.game={GetService=function(_,name)return if name=="Workspace" then ws else stub end}
globals.script={Parent=stub}
globals.Random=l.load((fs.readFile("tests/env.luau"):gsub('return env\n$','return makeRandom()')))()
local cache={}
local function loadmod(name)
 if cache[name] then return cache[name] end
 local path="src/"..(if name=="HubBuilder" then "hub/server/" elseif fs.isFile("src/server/"..name..".luau") then "server/" else "shared/")..name..".luau"
 local src=fs.readFile(path)
 if name=="MapBuilder" then src=src:gsub("child%.Position","child.CFrame.Position") end
 cache[name]=l.load(src,{environment=globals,debugName=name})()
 return cache[name]
end
globals.require=loadmod
local cfg=loadmod("Config")
local state=loadmod("GameState")
local clock=123
local sent={}
local pending={}
local function flush()
 while #pending>0 do table.remove(pending,1)() end
end
globals.task={spawn=function(f) table.insert(pending,f) end, delay=function(_,f)table.insert(pending,f) end}
globals.game={GetService=function(_,name)return if name=="Workspace" then {GetServerTimeNow=function()return clock end} else stub end}
cache.Teleporter={}
cache.AnalyticsService={funnelStep=function()end,custom=function()end}
cache.RunSave={summary=function()return {night=3,difficulty="Normal"} end}
cache.Remotes={Names={VanOpen="open",Banner="banner"},get=function(name)return {FireClient=function(_,p,...)table.insert(sent,{name,p,...})end} end}
local src=fs.readFile("src/hub/server/PadService.luau"):gsub("return PadService%s*$","return {select=selectVan,commit=onConfigure,update=update,leave=onLeave,pads=pads,join=tryJoin}")
local service=l.load(src,{environment=globals,debugName="PadService"})()
local function attrs(t)
 function t:GetAttribute(k)return self[k] end
 function t:SetAttribute(k,v)self[k]=v end
 return t
end
local function person(id)
 local h={Health=100}
 local char={FindFirstChildOfClass=function()return h end,FindFirstChild=function()return {IsA=function()return true end} end,PivotTo=function(self,cf)self.cf=cf end}
 return attrs({Parent=true,UserId=id,DisplayName="P"..id,Character=char,IsFriendsWithAsync=function(_,other)return other==3 end})
end
local function seat()
 return {CFrame=r.CFrame.identity,Sit=function(self,h)self.Occupant=h end,FindFirstChild=function(self)self.Occupant=nil end}
end
local a,b,c=person(1),person(2),person(3)
local van={index=1,state="Open",draft=0,members={},model=attrs({}),message="",createdAt=0,joinedAt={},seatOf={},savedJump={},seats={seat(),seat(),seat()},teamAt=0,fullAt=0,endsAt=0,startAt=0,seatsWanted=3,access="Everyone"}
service.pads[1]=van
service.select(a,van,nil)
assert(van.state=="Creating" and a.Character.cf and van.seats[1].Occupant)
service.select(b,van,nil)
service.join(van,b)
service.commit(b,1,3,"Everyone","Normal","New",1)
assert(#van.members==1 and van.members[1]==a and van.state=="Creating")
clock+=40
service.update(van)
assert(van.endsAt==0 and van.model.State=="Creating")
service.leave(a)
service.select(a,van,nil)
flush()
local opens=0
for _,v in sent do if v[1]=="open" then opens+=1;assert(v[5]==2) end end
assert(opens==1)
service.commit(a,1,3,"Everyone","Normal","New",1)
assert(van.state=="Creating")
service.commit(a,1,2,"Friends","Normal","Continue",2)
assert(van.state=="Open" and van.saveNight==3 and van.endsAt>clock)
service.join(van,b)
flush()
assert(#van.members==1)
service.join(van,c)
flush()
assert(#van.members==2)
service.join(van,b)
assert(#van.members==2)
service.leave(c);service.leave(a)
service.select(b,van,nil)
flush()
clock+=91
service.update(van)
assert(van.state=="Open" and #van.members==0)
service.select(a,van,nil);flush()
service.commit(a,1,3,"Everyone","Normal","New",4)
service.join(van,b)
assert(#van.members==2)
print("PASS reserve, seat, contention, ownership, cancel, stale save, countdown, friends, capacity, timeout, public join")

service.leave(b)
service.leave(a)
cache.RunSave.summary=function(_,fresh)
 assert(fresh)
 return nil,false
end
service.select(a,van,nil,true)
flush()
assert(#van.members==0 and van.state=="Open")
cache.RunSave.summary=function(_,fresh)
 assert(fresh)
 return {night=7,difficulty="Hard"},true
end
service.select(a,van,nil,true)
flush()
local event=sent[#sent]
assert(event[1]=="open" and event[4].night==7 and event[8]==true and van.state=="Creating")
service.leave(a)
cache.RunSave.summary=function(_,fresh)
 assert(fresh)
 return nil,true
end
service.select(a,van,nil,true)
flush()
event=sent[#sent]
assert(event[1]=="open" and event[4]==nil and event[8]==true and event[5]==van.draft)
print("PASS solo lookup error, existing save, empty slot")
