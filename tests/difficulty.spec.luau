--!strict
-- Тесты shared/Difficulty.luau: уровни и множители (этап 11, U2: Easy / Normal / Hard).

local env = require("./env")
local t = require("./runner")

local Difficulty = env.loadShared("Difficulty")

t.suite("Difficulty", function()
	t.test("levels and isValid match Easy/Normal/Hard", function()
		local levels = Difficulty.levels()
		t.equal(#levels, 3)
		t.equal(levels[1], "Easy")
		t.equal(levels[2], "Normal")
		t.equal(levels[3], "Hard")

		t.truthy(Difficulty.isValid("Easy"))
		t.truthy(Difficulty.isValid("Normal"))
		t.truthy(Difficulty.isValid("Hard"))
		t.falsy(Difficulty.isValid("Impossible"))
		t.falsy(Difficulty.isValid(nil))
		t.falsy(Difficulty.isValid(123))
	end)

	t.test("multiplier returns configured values and safe defaults", function()
		t.near(Difficulty.multiplier("Easy", "thieves"), 1.0)
		t.near(Difficulty.multiplier("Easy", "speed"), 0.9)
		t.near(Difficulty.multiplier("Hard", "speed"), 1.1)
		t.near(Difficulty.multiplier("Easy", "reward"), 0.75)
		t.near(Difficulty.multiplier("Normal", "thieves"), 1.0)
		t.near(Difficulty.multiplier("Normal", "reward"), 1.0)
		t.near(Difficulty.multiplier("Hard", "thieves"), 1.25)
		t.near(Difficulty.multiplier("Hard", "reward"), 1.5)

		t.near(Difficulty.multiplier("Hard", "THIEVES"), 1.25)
		t.near(Difficulty.multiplier("Unknown", "reward"), 1.0)
		t.near(Difficulty.multiplier("Hard", "unknown"), 1.0)
	end)

	t.test("scaleThieves, scaleReward and countsForRecords", function()
		t.equal(Difficulty.scaleThieves(4, "Easy"), 4)
		t.equal(Difficulty.scaleThieves(4, "Normal"), 4)
		t.equal(Difficulty.scaleThieves(4, "Hard"), 5)
		t.equal(Difficulty.scaleThieves(1, "Easy"), 1)

		t.equal(Difficulty.scaleReward(0, "Hard"), 0)
		t.equal(Difficulty.scaleReward(10, "Easy"), 8)
		t.equal(Difficulty.scaleReward(10, "Hard"), 15)

		t.falsy(Difficulty.countsForRecords("Easy"))
		t.truthy(Difficulty.countsForRecords("Normal"))
		t.truthy(Difficulty.countsForRecords("Hard"))
	end)
end)
