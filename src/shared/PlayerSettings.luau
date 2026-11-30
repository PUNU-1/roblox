--!strict
-- Очистка настроек игрока (этап 6, блок J1; вынесено в чистый модуль в этапе 7, N2 для автотестов).
-- Только чистые функции, без game: можно проверять в Lune (tests/settings.spec.luau).

local Config = require(script.Parent:WaitForChild("Config"))

local Prefs = Config.Settings

export type PlayerSettings = {
	music: number,
	effects: number,
	sensitivity: number,
	lowGraphics: boolean,
}

local PlayerSettings = {}

-- Округляет и ограничивает одно числовое значение настройки (NaN / Inf / не число -> fallback).
function PlayerSettings.snap(value: any, minVal: number, maxVal: number, step: number, fallback: number): number
	if typeof(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return fallback
	end
	local clamped = math.clamp(value, minVal, maxVal)
	local snapped = math.round(clamped / step) * step
	return math.clamp(math.round(snapped * 100) / 100, minVal, maxVal)
end

-- Настройки по умолчанию из Config.Settings.
function PlayerSettings.defaults(): PlayerSettings
	return {
		music = Prefs.DefaultMusic,
		effects = Prefs.DefaultEffects,
		sensitivity = Prefs.DefaultSensitivity,
		lowGraphics = Prefs.DefaultLowGraphics,
	}
end

-- Приводит произвольное значение из DataStore или Remote к допустимым настройкам.
function PlayerSettings.clean(raw: any): PlayerSettings
	if typeof(raw) ~= "table" then
		return PlayerSettings.defaults()
	end
	return {
		music = PlayerSettings.snap(raw.music, Prefs.MinMusic, Prefs.MaxMusic, Prefs.VolumeStep, Prefs.DefaultMusic),
		effects = PlayerSettings.snap(raw.effects, Prefs.MinEffects, Prefs.MaxEffects, Prefs.VolumeStep, Prefs.DefaultEffects),
		sensitivity = PlayerSettings.snap(
			raw.sensitivity,
			Prefs.MinSensitivity,
			Prefs.MaxSensitivity,
			Prefs.SensitivityStep,
			Prefs.DefaultSensitivity
		),
		lowGraphics = if typeof(raw.lowGraphics) == "boolean" then raw.lowGraphics else Prefs.DefaultLowGraphics,
	}
end

return PlayerSettings
