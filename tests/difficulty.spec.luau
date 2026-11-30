--!strict
-- Тесты shared/Difficulty.luau: множители, допуск canPick и подсчёт голосования.

local env = require("./env")
local t = require("./runner")

local Difficulty = env.loadShared("Difficulty")

t.suite("Difficulty", function()
	t.test("levels and isValid match Easy/Normal/Hardcore", function()
		local levels = Difficulty.levels()
		t.equal(#levels, 3)
		t.equal(levels[1], "Easy")
		t.equal(levels[2], "Normal")
		t.equal(levels[3], "Hardcore")

		t.truthy(Difficulty.isValid("Easy"))
		t.truthy(Difficulty.isValid("Normal"))
		t.truthy(Difficulty.isValid("Hardcore"))
		t.falsy(Difficulty.isValid("Impossible"))
		t.falsy(Difficulty.isValid(nil))
		t.falsy(Difficulty.isValid(123))
	end)

	t.test("multiplier returns configured values and safe defaults", function()
		t.near(Difficulty.multiplier("Easy", "thieves"), 0.75)
		t.near(Difficulty.multiplier("Easy", "reward"), 0.75)
		t.near(Difficulty.multiplier("Normal", "thieves"), 1.0)
		t.near(Difficulty.multiplier("Normal", "reward"), 1.0)
		t.near(Difficulty.multiplier("Hardcore", "thieves"), 1.4)
		t.near(Difficulty.multiplier("Hardcore", "reward"), 1.75)

		t.near(Difficulty.multiplier("Hardcore", "THIEVES"), 1.4)
		t.near(Difficulty.multiplier("Unknown", "reward"), 1.0)
		t.near(Difficulty.multiplier("Hardcore", "unknown"), 1.0)
	end)

	t.test("scaleThieves, scaleReward and countsForRecords", function()
		t.equal(Difficulty.scaleThieves(4, "Easy"), 3)
		t.equal(Difficulty.scaleThieves(4, "Normal"), 4)
		t.equal(Difficulty.scaleThieves(4, "Hardcore"), 6)
		t.equal(Difficulty.scaleThieves(1, "Easy"), 1)

		t.equal(Difficulty.scaleReward(0, "Hardcore"), 0)
		t.equal(Difficulty.scaleReward(10, "Easy"), 8)
		t.equal(Difficulty.scaleReward(10, "Hardcore"), 18)

		t.falsy(Difficulty.countsForRecords("Easy"))
		t.truthy(Difficulty.countsForRecords("Normal"))
		t.truthy(Difficulty.countsForRecords("Hardcore"))
	end)

	t.test("canPick enforces UnlockBestRun for Hardcore", function()
		t.truthy(Difficulty.canPick("Easy", nil))
		t.truthy(Difficulty.canPick("Easy", 0))
		t.truthy(Difficulty.canPick("Normal", nil))
		t.truthy(Difficulty.canPick("Normal", 0))

		t.falsy(Difficulty.canPick("Hardcore", nil))
		t.falsy(Difficulty.canPick("Hardcore", 4))
		t.truthy(Difficulty.canPick("Hardcore", 5))
		t.truthy(Difficulty.canPick("Hardcore", 12))
		t.falsy(Difficulty.canPick("Invalid", 100))
	end)

	t.test("pickWinner handles empty, clear majority, invalid votes and ties", function()
		t.equal(Difficulty.pickWinner(nil), "Normal")
		t.equal(Difficulty.pickWinner({}), "Normal")
		t.equal(Difficulty.pickWinner({ a = "Invalid", b = 123 }), "Normal")

		t.equal(Difficulty.pickWinner({ p1 = "Hardcore", p2 = "Hardcore", p3 = "Normal" }), "Hardcore")
		t.equal(Difficulty.pickWinner({ p1 = "Easy", p2 = "Invalid", p3 = "Fake" }), "Easy")

		-- Ничья: побеждает более лёгкий уровень
		t.equal(Difficulty.pickWinner({ p1 = "Easy", p2 = "Hardcore" }), "Easy")
		t.equal(Difficulty.pickWinner({ p1 = "Normal", p2 = "Hardcore" }), "Normal")
		t.equal(Difficulty.pickWinner({ p1 = "Easy", p2 = "Normal" }), "Easy")
		t.equal(Difficulty.pickWinner({ p1 = "Hardcore", p2 = "Normal", p3 = "Easy" }), "Easy")
	end)
end)
