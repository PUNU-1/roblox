--!strict
-- Тесты shared/PlayerSettings.luau: очистка, округление к шагу и значения по умолчанию.

local env = require("./env")
local t = require("./runner")

local Config = env.loadShared("Config")
local PlayerSettings = env.loadShared("PlayerSettings")

local Prefs = Config.Settings

t.suite("PlayerSettings", function()
	t.test("clean returns defaults for non-table inputs", function()
		for _, bad in { nil, "broken", 42, false } do
			local cleaned = PlayerSettings.clean(bad)
			t.near(cleaned.music, Prefs.DefaultMusic)
			t.near(cleaned.effects, Prefs.DefaultEffects)
			t.near(cleaned.sensitivity, Prefs.DefaultSensitivity)
			t.equal(cleaned.lowGraphics, Prefs.DefaultLowGraphics)
		end
	end)

	t.test("clean clamps out-of-range values and snaps to steps", function()
		local cleaned = PlayerSettings.clean({
			music = -5,
			effects = 99,
			sensitivity = 0.01,
			lowGraphics = true,
		})
		t.near(cleaned.music, Prefs.MinMusic)
		t.near(cleaned.effects, Prefs.MaxEffects)
		t.near(cleaned.sensitivity, Prefs.MinSensitivity)
		t.equal(cleaned.lowGraphics, true)

		local snapped = PlayerSettings.clean({
			music = 0.34,
			effects = 0.36,
			sensitivity = 1.14,
			lowGraphics = false,
		})
		t.near(snapped.music, 0.3)
		t.near(snapped.effects, 0.4)
		t.near(snapped.sensitivity, 1.1)
		t.equal(snapped.lowGraphics, false)

		local clampedHigh = PlayerSettings.clean({
			music = 0.5,
			effects = 0.5,
			sensitivity = 10,
			lowGraphics = false,
		})
		t.near(clampedHigh.sensitivity, Prefs.MaxSensitivity)
	end)

	t.test("clean rejects NaN, Inf and wrong types with fallbacks", function()
		local nan = 0 / 0
		local cleaned = PlayerSettings.clean({
			music = nan,
			effects = math.huge,
			sensitivity = -math.huge,
			lowGraphics = "true",
		})
		t.near(cleaned.music, Prefs.DefaultMusic)
		t.near(cleaned.effects, Prefs.DefaultEffects)
		t.near(cleaned.sensitivity, Prefs.DefaultSensitivity)
		t.equal(cleaned.lowGraphics, Prefs.DefaultLowGraphics)
	end)
end)
