--!strict
-- Presentation rules only. PadService validates membership and starts the run.
local Config = require(script.Parent:WaitForChild("Config"))
local Difficulty = require(script.Parent:WaitForChild("Difficulty"))
local VanOptions = {}

function VanOptions.seats(count: number, access: string): (number, string)
	if count == 1 then return 1, "OnlyMe" end
	return count, if access == "OnlyMe" then "Everyone" else access
end

function VanOptions.access(count: number, access: string): (number, string)
	if access == "OnlyMe" then return 1, access end
	return if count == 1 then Config.Hub.DefaultSeats else count, access
end

function VanOptions.status(open: boolean, count: number, seats: number, access: string?, friend: boolean?): (boolean, string)
	if not open then return false, "DEPARTING" end
	if count == 0 then return true, "EMPTY" end
	if access == "OnlyMe" then return false, "SOLO" end
	if count >= seats then return false, "FULL" end
	if access == "Friends" then
		if friend == nil then return false, "CHECKING..." end
		return friend, "FRIENDS ONLY"
	end
	return true, "OPEN"
end

function VanOptions.details(level: string): string
	local pace = Difficulty.multiplier(level, "speed")
	local speed = if pace < 1 then "Slower thieves" elseif pace > 1 then "Faster thieves" else "Standard pace"
	return ("%s • %d%% rewards • %s"):format(speed, math.round(100 * Difficulty.multiplier(level, "reward")),
		if Difficulty.countsForRecords(level) then "Records count" else "No records")
end

return VanOptions
