--!strict
-- Тесты shared/Config.luau: цены, времена, виды воров, звуки и ежедневные подарки.

local env = require("./env")
local t = require("./runner")

local Config = env.loadShared("Config")

local function isNumericSoundParam(key: string): boolean
	return string.sub(key, -6) == "Volume"
		or string.sub(key, -5) == "Speed"
		or string.sub(key, -7) == "RollOff"
		or string.sub(key, -7) == "Seconds"
		or string.sub(key, -8) == "Distance"
end

t.suite("Config", function()
	t.test("all *Seconds and *Cooldown values are positive numbers", function()
		local visited: { [any]: boolean } = {}
		local function walk(tbl: { [any]: any }, path: string)
			if visited[tbl] then
				return
			end
			visited[tbl] = true
			for k, v in tbl do
				local key = tostring(k)
				local fullPath = path .. "." .. key
				if typeof(v) == "table" then
					walk(v, fullPath)
				elseif key == "Seconds" or string.sub(key, -7) == "Seconds" or string.sub(key, -8) == "Cooldown" then
					t.equal(typeof(v), "number", fullPath .. " must be number")
					t.truthy((v :: number) > 0, fullPath .. " must be > 0")
				end
			end
		end
		walk(Config, "Config")
	end)

	t.test("all prices are valid and paid items have Price > 0", function()
		local visited: { [any]: boolean } = {}
		local function checkAllPricesNonNegative(tbl: { [any]: any }, path: string)
			if visited[tbl] then
				return
			end
			visited[tbl] = true
			for k, v in tbl do
				local key = tostring(k)
				local fullPath = path .. "." .. key
				if typeof(v) == "table" then
					checkAllPricesNonNegative(v, fullPath)
				elseif key == "Price" then
					t.equal(typeof(v), "number", fullPath .. " must be number")
					t.truthy((v :: number) >= 0, fullPath .. " must be >= 0")
				end
			end
		end
		checkAllPricesNonNegative(Config, "Config")

		-- Обязательно > 0: оружейная, залы, экспонаты, камеры, ловушки
		for id, good in Config.Armory.Goods do
			t.truthy(good.Price > 0, "Armory.Goods." .. id .. ".Price > 0")
		end
		for id, hall in Config.Halls do
			if typeof(hall) == "table" and hall.Price ~= nil then
				t.truthy(hall.Price > 0, "Halls." .. id .. ".Price > 0")
			end
		end
		for id, exhibit in Config.Exhibits.Kinds do
			t.truthy(exhibit.Price > 0, "Exhibits.Kinds." .. id .. ".Price > 0")
		end
		t.truthy(Config.Cameras.Price > 0, "Cameras.Price > 0")
		for i, price in Config.Wings.Prices do
			t.truthy(price > 0, "Wings.Prices[" .. i .. "] > 0")
		end
		t.truthy(Config.Traps.LaserGrid.Price > 0, "Traps.LaserGrid.Price > 0")
		t.truthy(Config.Traps.Alarm.Price > 0, "Traps.Alarm.Price > 0")

		-- Классы: Default (Patrol) = 0, остальные > 0
		for _, role in Config.Classes.Order do
			local info = (Config.Classes :: any)[role]
			t.truthy(typeof(info) == "table", "Classes." .. role)
			if role == Config.Classes.Default then
				t.equal(info.Price, 0, "Default class is free")
			else
				t.truthy(info.Price > 0, "Classes." .. role .. ".Price > 0")
			end
		end

		-- Скины: Default (если задан) = 0, остальные > 0
		for _, cat in Config.Skins.CategoryOrder do
			local catCfg = (Config.Skins :: any)[cat]
			for _, id in catCfg.Order do
				local item = catCfg.Items[id]
				if id == catCfg.Default then
					t.equal(item.Price, 0, "Skins." .. cat .. "." .. id .. " default free")
				else
					t.truthy(item.Price > 0, "Skins." .. cat .. "." .. id .. ".Price > 0")
				end
			end
		end
	end)

	t.test("every kind in ThiefOrder exists in ThiefTypes", function()
		t.truthy(#Config.ThiefOrder > 0, "ThiefOrder not empty")
		for _, kind in Config.ThiefOrder do
			local info = (Config.ThiefTypes :: any)[kind]
			t.truthy(typeof(info) == "table", "ThiefTypes missing " .. tostring(kind))
			t.equal(typeof(info.Title), "string", kind .. ".Title is string")
			t.truthy(#info.Title > 0, kind .. ".Title not empty")
			t.truthy(typeof(info.FromNight) == "number" and info.FromNight >= 1, kind .. ".FromNight >= 1")
		end
	end)

	t.test("Config.Sounds sound IDs are strings and numeric params are positive", function()
		for key, value in Config.Sounds do
			if key == "Shots" then
				t.equal(typeof(value), "table", "Sounds.Shots is table")
				for weapon, shot in value do
					t.equal(typeof(shot.Id), "string", "Sounds.Shots." .. weapon .. ".Id is string")
					t.truthy(typeof(shot.Volume) == "number" and shot.Volume > 0, "Shots." .. weapon .. ".Volume > 0")
					t.truthy(typeof(shot.Speed) == "number" and shot.Speed > 0, "Shots." .. weapon .. ".Speed > 0")
				end
			elseif isNumericSoundParam(key) then
				t.equal(typeof(value), "number", "Sounds." .. key .. " is number")
				t.truthy((value :: number) > 0, "Sounds." .. key .. " > 0")
			else
				t.equal(typeof(value), "string", "Sounds." .. key .. " must be string")
			end
		end
	end)

	t.test("DailyGift.Rewards has exactly 7 positive numbers", function()
		local rewards = Config.DailyGift.Rewards
		t.equal(typeof(rewards), "table")
		t.equal(#rewards, 7, "exactly 7 daily gift rewards")
		for i = 1, 7 do
			t.equal(typeof(rewards[i]), "number", "DailyGift.Rewards[" .. i .. "] is number")
			t.truthy(rewards[i] > 0, "DailyGift.Rewards[" .. i .. "] > 0")
		end
	end)
end)
