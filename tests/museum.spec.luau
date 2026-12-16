local t=require("./runner")
local env=require("./env")
local rules=env.loadShared("MuseumRules")
local config=env.loadShared("Config")
t.suite("Museum",function()
	t.test("gallery links require both adjacent halls",function()
		t.equal(rules.linkOpen(false,false),false)
		t.equal(rules.linkOpen(true,false),false)
		t.equal(rules.linkOpen(false,true),false)
		t.equal(rules.linkOpen(true,true),true)
	end)
	t.test("team response windows",function()
		for team,seconds in {25,20,17,15,15,15} do
			t.equal(rules.window(team),seconds)
		end
	end)
	t.test("solo duration and placement tiers",function()
		for index,price in {150,200,250,350,400} do
			t.equal(rules.duration(price,2),index+2)
			t.near(rules.duration(price,1),(index+2)*1.3)
			t.equal(rules.minimumDistance(price),({35,45,60,75,90})[index])
		end
		t.near(rules.duration(math.huge,1),9.1)
	end)
	t.test("all display slots have a price and time",function()
		t.equal(#config.Exhibits.Slots,18)
		for _,id in config.Exhibits.Slots do
			local seconds=rules.duration(config.Exhibits.Kinds[id].Price,3)
			assert(seconds>=3 and seconds<=7)
		end
		t.near(config.Thief.CarrySpeed,11*.8)
	end)
end)

t.suite("Balance",function()
	t.test("ordinary final wave always leaves response time plus 10 seconds",function()
		for team=1,5 do
			for count=2,30 do
				for length=75,165,15 do
					local first = 6
					t.near(rules.waveTime(1,count,first,length,team),first)
					local previous = first
					for i=2,count do
						local at = rules.waveTime(i,count,first,length,team)
						assert(at > previous)
						previous = at
					end
					t.near(length-previous,rules.window(team)+10)
				end
			end
		end
	end)
	t.test("15 distinct selectable classes with prices",function()
		local seen = {}
		t.equal(#config.Classes.Order,15)
		for index,name in config.Classes.Order do
			assert(not seen[name])
			seen[name] = true
			local item = config.Classes[name]
			assert(item.Title and item.AbilityTitle and item.Color)
			t.equal(item.Price,({0,25,35,45,55,75,90,110,125,60,100,140,160,200,250})[index])
		end
	end)
	t.test("weekly trial replenishes once and never removes saved tries",function()
		local progress = env.loadShared("Progress")
		local data = progress.newData()
		progress.rollWeekly(data,90)
		t.equal(data.freeTries,1)
		data.freeTries=0
		progress.rollWeekly(data,90)
		t.equal(data.freeTries,0)
		progress.rollWeekly(data,91)
		t.equal(data.freeTries,1)
		data.freeTries=3
		progress.rollWeekly(data,92)
		t.equal(data.freeTries,3)
	end)
	t.test("save reads old slots, retains deposits and reports failures",function()
		local fs = require("@lune/fs")
		local luau = require("@lune/luau")
		local raw = {version=config.RunSave.Version,night=4,difficulty="Hard",money={["7"]=30}}
		local broken = false
		local mock = {
			GetAsync=function() if broken then error("unavailable") end return raw end,
			UpdateAsync=function(_,_,fn) raw = fn(raw) end,
			IsStudio=function() return false end,
			WaitForChild=function(self,key) return if key=="Shared" then self else key end,
		}
		mock.GetDataStore=function() return mock end
		local save=luau.load(fs.readFile("src/server/RunSave.luau"),{environment={
			game={GetService=function() return mock end}, script={Parent=mock}, warn=function() end,
			require=function(key) return if key=="Config" then config else {call=function(_,_,fn) return pcall(fn) end} end,
		}})()
		local ok,data=save.load(7)
		assert(ok and data and next(data.deposits)==nil)
		t.equal(data.money["7"],30)
		data.deposits={["Wing/North"]=70,["price/North"]=100,["Hall/Space"]=340,["Exhibit/Bust"]=50,Alarm=10}
		data.participation={["7"]=3,["team/7"]=2}
		assert(save.save(7,data))
		local _,restored=save.load(7)
		for key,value in data.deposits do t.equal(restored.deposits[key],value) end
		t.equal(restored.participation["7"],3)
		broken=true
		local summary,readOk=save.summary(7,true)
		assert(summary==nil and readOk==false)
		broken=false
		raw.version=100000
		local compatible=save.load(7)
		assert(not compatible)
	end)
end)

local function loadService(name,modules,extras)
	local stub={WaitForChild=function(self,key) return if key=="Shared" then self else key end}
	local globals=extras or {}
	globals.game={GetService=function() return stub end}
	globals.script={Parent=stub}
	globals.require=function(key) return modules[key] or env.loadShared(key) end
	return require("@lune/luau").load(require("@lune/fs").readFile("src/server/"..name..".luau"),{environment=globals})()
end

t.suite("Team play",function()
	t.test("shared purchase never charges above the selected cap or balance due",function()
		local purchase=loadService("Purchase",{
			RoleService={isParticipant=function() return true end,isDowned=function() return false end},
			Audio={purchase=function() end},GameState={PlayerAttr={Money="Money",RunSpent="Spent"}},
		})
		local player={Money=200,Character={FindFirstChild=function() return {IsA=function() return true end} end},
			GetAttribute=function(self,k) return self[k] end, SetAttribute=function(self,k,v) self[k]=v end}
		local part={}
		purchase.limit(player,25)
		t.equal(purchase.take(player,part,0,100,true),25)
		t.equal(player.Money,175)
		t.equal(purchase.take(player,part,90,100,true),10)
		purchase.limit(player,nil)
		t.equal(purchase.take(player,part,0,500,true),165)
		t.equal(player.Spent,200)
	end)
	t.test("contracts reject stale clicks and pay once for each completed task",function()
		local player={Character={FindFirstChild=function() return {IsA=function() return true end,Position=require("@lune/roblox").Vector3.zero} end}}
		local click,token
		local cash,xp,clock=0,0,0
		local remote={OnServerEvent={Connect=function(_,fn) click=fn end},
			FireClient=function(_,_,id) token=id end,FireAllClients=function() end}
		local items={}
		local state={PaidHalls={"Sculptures","Dinosaurs","Jewelry","Space"},Attr={},Phase={Day="Day"},
			get=function()return "Normal" end,phase=function()return "Day" end,
			secondsLeft=function()return 50 end,isHallOpen=function()return true end}
		local contracts=loadService("Contracts",{
			Remotes={get=function()return remote end,Names={}},
			GameState=state,ExhibitService={list=function()return items end},
			RoleService={participants=function()return {player} end,canAct=function()return true end},
			ScoreService={addIncome=function(value)cash+=value end},
			ProgressService={contract=function() xp+=15 end},
		},{Random={new=function() return {NextInteger=function()return 1 end} end},os={clock=function()clock+=1 return clock end}})
		for i,hall in state.PaidHalls do
			table.insert(items,{id=if i==2 then "DinoEgg" else hall,hall=hall,title=hall,stand=require("@lune/roblox").Vector3.zero})
		end
		table.insert(items,{id="TRexSkull",hall="Dinosaurs",title="Skull",stand=require("@lune/roblox").Vector3.zero})
		for i,actions in {{1,3},{1,1,1},{1},{1,1,1,1}} do
			contracts.beginDay(i)
			contracts.offer()
			for _,value in actions do
				local previous=token
				click(player,previous,value)
				click(player,previous,value)
			end
			contracts.dusk()
			contracts.dawn(true)
			contracts.dawn(true)
			t.equal(xp,15*i)
			t.equal(cash,config.Money.TicketPrice*2*i)
		end
	end)
end)
