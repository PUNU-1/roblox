--!strict
-- Простой запуск тестов и проверки (assertions) для Lune.

local runner = {}

local passed = 0
local failed = 0
local currentSuite = ""

function runner.suite(name: string, fn: () -> ())
	currentSuite = name
	print("[SUITE] " .. name)
	fn()
end

function runner.test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		passed += 1
	else
		failed += 1
		print(string.format("  [FAIL] %s :: %s\n    %s", currentSuite, name, tostring(err)))
	end
end

function runner.equal(actual: any, expected: any, label: string?)
	if actual ~= expected then
		local prefix = if label then label .. ": " else ""
		error(string.format("%sexpected %s, got %s", prefix, tostring(expected), tostring(actual)), 2)
	end
end

function runner.near(actual: number, expected: number, eps: number?, label: string?)
	local tol = eps or 1e-6
	if math.abs(actual - expected) > tol then
		local prefix = if label then label .. ": " else ""
		error(string.format("%sexpected ~%s, got %s", prefix, tostring(expected), tostring(actual)), 2)
	end
end

function runner.truthy(value: any, label: string?)
	if not value then
		local prefix = if label then label .. ": " else ""
		error(prefix .. "expected truthy value, got " .. tostring(value), 2)
	end
end

function runner.falsy(value: any, label: string?)
	if value then
		local prefix = if label then label .. ": " else ""
		error(prefix .. "expected falsy value, got " .. tostring(value), 2)
	end
end

function runner.summary(): boolean
	print(string.format("Tests finished: %d passed, %d failed", passed, failed))
	return failed == 0
end

return runner
