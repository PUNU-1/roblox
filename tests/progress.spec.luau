--!strict
-- Тесты shared/Progress.luau: уровни по опыту, престиж и очистка старых/сломанных профилей.

local env = require("./env")
local t = require("./runner")

local Config = env.loadShared("Config")
local Progress = env.loadShared("Progress")

t.suite("Progress", function()
	t.test("xpToNext increases with level", function()
		local xp1 = Progress.xpToNext(1)
		local xp2 = Progress.xpToNext(2)
		local xp10 = Progress.xpToNext(10)
		t.equal(xp1, math.floor(Config.Progress.LevelBase * 1 ^ Config.Progress.LevelPower))
		t.truthy(xp2 > xp1, "xpToNext(2) > xpToNext(1)")
		t.truthy(xp10 > xp2, "xpToNext(10) > xpToNext(2)")
	end)

	t.test("levelOf handles zero, negative, boundaries and MaxLevel", function()
		local lvl0, rest0, need0 = Progress.levelOf(0)
		t.equal(lvl0, 1)
		t.equal(rest0, 0)
		t.equal(need0, Progress.xpToNext(1))

		local lvlNeg, restNeg = Progress.levelOf(-100)
		t.equal(lvlNeg, 1)
		t.equal(restNeg, 0)

		local need1 = Progress.xpToNext(1)
		local lvlBefore, restBefore = Progress.levelOf(need1 - 1)
		t.equal(lvlBefore, 1)
		t.equal(restBefore, need1 - 1)

		local lvl2, rest2, need2 = Progress.levelOf(need1)
		t.equal(lvl2, 2)
		t.equal(rest2, 0)
		t.equal(need2, Progress.xpToNext(2))

		local lvl3, rest3 = Progress.levelOf(need1 + need2 + 5)
		t.equal(lvl3, 3)
		t.equal(rest3, 5)

		local lvlMax, restMax, needMax = Progress.levelOf(1e12)
		t.equal(lvlMax, Config.Progress.MaxLevel)
		t.equal(restMax, 0)
		t.equal(needMax, 0)
	end)

	t.test("rankOf returns expected ranks at milestones", function()
		local r1 = Progress.rankOf(1)
		local r5 = Progress.rankOf(5)
		local r50 = Progress.rankOf(50)
		t.equal(r1.Name, "ROOKIE")
		t.equal(r5.Name, "GUARD")
		t.equal(r50.Name, "LEGEND")
	end)

	t.test("prestigeBonus, scaleXp and canPrestige respect Config.Prestige", function()
		t.equal(Progress.scaleXp(100, 0), 100)
		t.equal(Progress.scaleXp(100, 1), 110)
		t.equal(Progress.scaleXp(100, 10), 150)
		t.equal(Progress.scaleXp(-20, 3), 0)

		local xpFor30 = 0
		for lvl = 1, Config.Prestige.Level - 1 do
			xpFor30 += Progress.xpToNext(lvl)
		end
		t.falsy(Progress.canPrestige(xpFor30 - 1, 0), "below prestige level")
		t.truthy(Progress.canPrestige(xpFor30, 0), "at prestige level with 0 stars")
		t.falsy(Progress.canPrestige(xpFor30, Config.Prestige.Max), "at max prestige")
	end)

	t.test("clean handles non-table inputs", function()
		for _, bad in { nil, "broken", 123, true } do
			local cleaned = Progress.clean(bad)
			t.equal(cleaned.xp, 0)
			t.equal(cleaned.levelPaid, 1)
			t.equal(cleaned.prestige, 0)
			t.equal(cleaned.freeTries, 0)
			t.equal(#cleaned.quests, 0)
		end
	end)

	t.test("clean migrates old profiles without new fields", function()
		local xpForLevel4 = Progress.xpToNext(1) + Progress.xpToNext(2) + Progress.xpToNext(3)
		local old = {
			xp = xpForLevel4 + 10,
			stats = {
				nights = Config.Collection.MonaLisaNights,
				arrests = 12,
			},
		}
		local cleaned = Progress.clean(old)
		t.equal(cleaned.levelPaid, 4, "old profile should not pay level diamonds retroactively")
		t.equal(cleaned.prestige, 0)
		t.equal(cleaned.freeTries, 0)
		t.equal(cleaned.weekly, nil)
		t.equal(cleaned.stats.nights, Config.Collection.MonaLisaNights)
		t.equal(cleaned.stats.arrests, 12)
		t.truthy(cleaned.exhibits[Config.Collection.MonaLisa], "MonaLisa unlocked for veteran nights")
	end)

	t.test("clean strips and clamps corrupted profile fields", function()
		local validQuestKind = Config.Quests.List[1].Kind
		local weeklyWeek = 10
		local expectedEvent = Config.WeeklyEvents.Order[(weeklyWeek % #Config.WeeklyEvents.Order) + 1]
		local expectedInfo = (Config.WeeklyEvents.List :: any)[expectedEvent]

		local broken = {
			xp = -500,
			levelPaid = 9999,
			prestige = 999,
			questDay = -7,
			quests = {
				"not-a-table",
				{ k = "UnknownKind", g = 5, r = 10, p = 2, d = false },
				{ k = validQuestKind, g = 5, r = 2, c = "FakeRole", p = 99, d = true },
				{ k = validQuestKind, g = 3, r = 1, p = 1, d = false },
				{ k = validQuestKind, g = 3, r = 1, p = 1, d = false },
				{ k = validQuestKind, g = 3, r = 1, p = 1, d = false },
			},
			weekly = {
				w = weeklyWeek,
				e = expectedEvent,
				p = 9999,
				d = "yes",
			},
			stats = {
				nights = -10,
				arrests = 7.9,
				unknownStat = 100,
			},
			kinds = {
				Pickpocket = true,
				Breaker = "yes",
				FakeThief = true,
			},
			badges = {
				FirstArrest = true,
				FakeBadge = true,
			},
			freeTries = 500,
		}

		local cleaned = Progress.clean(broken)
		t.equal(cleaned.xp, 0)
		t.equal(cleaned.levelPaid, Config.Progress.MaxLevel)
		t.equal(cleaned.prestige, Config.Prestige.Max)
		t.equal(cleaned.questDay, 0)
		t.equal(#cleaned.quests, Config.Quests.PerDay)
		t.equal(cleaned.quests[1].k, validQuestKind)
		t.equal(cleaned.quests[1].c, nil, "invalid class removed")
		t.equal(cleaned.quests[1].p, 5, "quest progress clamped to goal")
		t.equal(cleaned.quests[1].d, true)

		t.truthy(cleaned.weekly ~= nil, "matching weekly kept")
		if cleaned.weekly then
			t.equal(cleaned.weekly.e, expectedEvent)
			t.equal(cleaned.weekly.p, expectedInfo.QuestGoal, "weekly progress clamped")
			t.equal(cleaned.weekly.d, false, "non-boolean d becomes false")
		end

		t.equal(cleaned.stats.nights, 0)
		t.equal(cleaned.stats.arrests, 7)
		t.equal(cleaned.stats.unknownStat, nil)
		t.equal(cleaned.kinds.Pickpocket, true)
		t.equal(cleaned.kinds.Breaker, nil)
		t.equal(cleaned.kinds.FakeThief, nil)
		t.equal(cleaned.badges.FirstArrest, true)
		t.equal(cleaned.badges.FakeBadge, nil)
		t.equal(cleaned.freeTries, 10)
	end)

	t.test("clean discards mismatched weekly event", function()
		local cleaned = Progress.clean({
			weekly = {
				w = 0,
				e = Config.WeeklyEvents.Order[2],
				p = 1,
				d = false,
			},
		})
		t.equal(cleaned.weekly, nil)
	end)

	t.test("pack and clean roundtrip preserves data", function()
		local data = Progress.newData()
		data.xp = 350
		data.levelPaid = 3
		data.prestige = 2
		data.stats.nights = 8
		data.kinds.Pickpocket = true
		local packed = Progress.pack(data)
		local roundtrip = Progress.clean(packed)
		t.equal(roundtrip.xp, 350)
		t.equal(roundtrip.levelPaid, 3)
		t.equal(roundtrip.prestige, 2)
		t.equal(roundtrip.stats.nights, 8)
		t.equal(roundtrip.kinds.Pickpocket, true)
	end)
end)
