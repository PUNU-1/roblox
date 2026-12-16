-- Load both sides of the records UI in Lune with synthetic players and no Roblox storage access.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")
local r = require("@lune/roblox")
local globals = table.clone(r)
local function signal()
	return {Connect=function(self,cb) self.fire=cb end}
end
local node = {}
function node:WaitForChild(name)
	if name=="Shared" or name=="UI" then return self end
	return name
end
local storage = setmetatable({AttributeChanged=signal()},{__index=node})
function storage:SetAttribute(key,value) self[key]=value end
function storage:GetAttribute(key) return self[key] end
local function member(id,name,level)
	return {UserId=id,DisplayName=name,GetAttribute=function()return level end,GetAttributeChangedSignal=signal}
end
local a,b=member(10,"Iris",7),member(20,"Ben",12)
local players = {LocalPlayer=a,PlayerAdded=signal(),PlayerRemoving=signal(),GetPlayers=function()return {a,b} end}
local services = {
	Players=players, ReplicatedStorage=storage, UserInputService={InputBegan=signal()},
	StarterGui={SetCoreGuiEnabled=function()end},RunService={IsStudio=function()return true end},
	UserService={GetUserInfosByUserIdsAsync=function()return {{Id=10,DisplayName="Iris"},{Id=20,DisplayName="Ben"}} end},
	HttpService={JSONEncode=function(_,d)return serde.encode("json",d)end,JSONDecode=function(_,s)return serde.decode("json",s)end},
}
local cache = {
	Config={Leaderboard={Top=10}},MapSchema={LeaderboardAllTime="A",LeaderboardWeekly="B",LeaderboardArrests="C"},
	GameState={classInfo=function()return {Title="Scout"}end,roleOf=function()return "Scout" end,PlayerAttr={Role="Role",Level="Level"}},
	RecordStore={
		top=function(scope,_,level)
			if scope=="Weekly" then
				if level=="Hard" then return nil,"test failure" end
				return {}
			end
			return {{userIds={10,20},nights=if level=="Normal" then 14 else 5}}
		end,
		topArrests=function()return {{userId=20,arrests=42}}end,
	},
}
globals.script={Parent=node}
globals.require=function(name)return assert(cache[name],name)end
globals.game={GetService=function(_,key)return services[key] end}
globals.task={spawn=function(fn) fn() end,wait=function()coroutine.yield()end}
local function load(path)
	return luau.load(fs.readFile("src/hub/"..path..".luau"),{environment=globals,debugName=path})()
end
local map=r.Instance.new("Folder")
for _,name in {"A","B","C"} do
	local p=r.Instance.new("Part")
	p.Name=name
	p.Parent=map
end
local board=load("server/LeaderboardService")
local ok,err=coroutine.resume(coroutine.create(board.init),map)
assert(ok,err)
assert(map.A.Leaderboard and map.B.Leaderboard and map.C.Leaderboard)
local list
local function create(kind,props)
	local obj=table.clone(props)
	if obj.Parent and obj.Parent.children then table.insert(obj.Parent.children,obj) end
	obj.children={}
	if kind=="ScrollingFrame" then
		list=obj
		function obj:ClearAllChildren() self.children={} end
	end
	return obj
end
local buttons={}
cache.Theme={
	Colors=setmetatable({},{__index=function(_,key)return key end}),new=create,
	label=function(props)return create("Label",props)end,ink=function()return "Ink" end,corner=function()return {}end,stroke=function()return {}end,
}
cache.PixelButton={text=function(p)
	buttons[p.name]=p.onActivated
	return {root={},setColor=function()end,setText=function()end}
end}
local opened=false
cache.PixelWindow={anyOpen=function()return opened end,new=function(p)
	return {content={},isOpen=function()return opened end,open=function()opened=true;p.onOpen()end,close=function()opened=false end}
end}
local records=load("client/Records")
records.toggle()
assert(list.children[1].children[2].Text:find("YOU") and list.children[1].children[3].Text=="14")
buttons.Difficulty()
assert(list.children[1].children[3].Text=="5")
buttons.Weekly()
assert(list.children[1].Text:find("unavailable"))
buttons.Difficulty()
assert(list.children[1].Text:find("No entries"))
buttons.Arrests()
assert(list.children[1].children[3].Text=="42")
buttons.Server()
assert(#list.children==2 and list.children[1].children[2].Text:find("Ben"))
assert(list.children[2].children[2].Text:find("Iris"))
services.UserInputService.InputBegan.fire({KeyCode=r.Enum.KeyCode.Tab},false)
assert(not opened)
services.UserInputService.InputBegan.fire({KeyCode=r.Enum.KeyCode.Tab},false)
assert(opened and #list.children==2)
print("PASS plaza boards, personal highlight, Normal/Hard, empty, unavailable, arrests, sorted roster, Tab")
