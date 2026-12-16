-- Prices remain unchanged. Each price band determines placement and interaction time.
local Rules = {}
local minimum = {35,45,60,75,90}
local windows = {25,20,17,15}
function Rules.tier(price: number): number
	return if price<=150 then 1 elseif price<=200 then 2 elseif price<=250 then 3 elseif price<=350 then 4 else 5
end
function Rules.minimumDistance(price: number): number
	return minimum[Rules.tier(price)]
end
function Rules.duration(price: number, team: number): number
	return (2+Rules.tier(price))*(if team<=1 then 1.3 else 1)
end
function Rules.window(team: number): number
	return windows[math.clamp(team,1,4)]
end
function Rules.waveTime(index: number, count: number, first: number, length: number, team: number): number
 local span = math.max(0, length - Rules.window(team) - 10 - first)
 return first + span * (index - 1) / math.max(1, count - 1)
end
function Rules.linkOpen(first: boolean, second: boolean): boolean
	return first and second
end
return Rules
