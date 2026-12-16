--!strict
-- Подмена минимального окружения Roblox для запуска чистых shared-модулей игры в Lune.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local env = {}

local function makeColor3(): any
	local rColor3 = roblox.Color3
	if (rColor3 :: any).fromHex ~= nil then
		return rColor3
	end
	return setmetatable({
		fromHex = function(hex: string): any
			local clean = hex:gsub("^#", "")
			local r = tonumber(clean:sub(1, 2), 16) or 0
			local g = tonumber(clean:sub(3, 4), 16) or 0
			local b = tonumber(clean:sub(5, 6), 16) or 0
			return rColor3.fromRGB(r, g, b)
		end,
	}, { __index = rColor3 })
end

local function makeRandom(): any
	return {
		new = function(seed: number?): any
			local state = math.floor(tonumber(seed) or 1) % 2147483647
			if state <= 0 then
				state = 1
			end
			local function nextFloat(): number
				state = (state * 48271) % 2147483647
				return state / 2147483647
			end
			return {
				NextNumber = function(_, minVal: number?, maxVal: number?): number
					local lo = minVal or 0
					local hi = maxVal or 1
					return lo + nextFloat() * (hi - lo)
				end,
				NextInteger = function(_, minVal: number, maxVal: number): number
					local lo = math.floor(minVal)
					local hi = math.floor(maxVal)
					if hi <= lo then
						return lo
					end
					return lo + math.floor(nextFloat() * (hi - lo + 1)) % (hi - lo + 1)
				end,
			}
		end,
	}
end

local httpService = {
	JSONEncode = function(_, value: any): string
		return serde.encode("json", value)
	end,
	JSONDecode = function(_, text: string): any
		return serde.decode("json", text)
	end,
}

local mockGame = {
	GetService = function(_, name: string): any
		if name == "HttpService" then
			return httpService
		end
		return {}
	end,
}

local cache: { [string]: any } = {}
local Shared: any = {}

local function makeNode(name: string): any
	return {
		Name = name,
		Parent = Shared,
	}
end

function Shared:WaitForChild(name: string): any
	return makeNode(name)
end

function Shared:FindFirstChild(name: string): any
	return makeNode(name)
end

local color3Impl = makeColor3()
local randomImpl = makeRandom()
local typeofImpl = (roblox :: any).typeof or typeof

function env.loadShared(name: string): any
	if cache[name] ~= nil then
		return cache[name]
	end
	local path = "src/shared/" .. name .. ".luau"
	local source = fs.readFile(path)
	local bytecode = luau.compile(source)

	local moduleEnv: { [string]: any } = {
		assert = assert,
		error = error,
		getmetatable = getmetatable,
		ipairs = ipairs,
		next = next,
		pairs = pairs,
		pcall = pcall,
		print = print,
		rawequal = rawequal,
		rawget = rawget,
		rawset = rawset,
		select = select,
		setmetatable = setmetatable,
		tonumber = tonumber,
		tostring = tostring,
		type = type,
		xpcall = xpcall,
		math = math,
		string = string,
		table = table,
		os = os,
		bit32 = bit32,
		utf8 = utf8,
		buffer = buffer,
		coroutine = coroutine,
		warn = print,
		Color3 = color3Impl,
		Vector3 = roblox.Vector3,
		Vector2 = roblox.Vector2,
		Rect = roblox.Rect,
		CFrame = roblox.CFrame,
		Enum = roblox.Enum,
		UDim = roblox.UDim,
		UDim2 = roblox.UDim2,
		typeof = typeofImpl,
		Random = randomImpl,
		game = mockGame,
		script = makeNode(name),
		require = function(target: any): any
			if typeofImpl(target) == "table" and target.Name then
				return env.loadShared(target.Name)
			end
			if typeofImpl(target) == "string" then
				return env.loadShared(target)
			end
			error("Unsupported require target in test env: " .. tostring(target))
		end,
	}

	local chunk = luau.load(bytecode, {
		debugName = path,
		environment = moduleEnv,
	})
	local result = chunk()
	cache[name] = result
	return result
end

return env
