--!strict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Difficulty = require(Shared:WaitForChild("Difficulty"))
local State = require(Shared:WaitForChild("GameState"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Exhibits = require(script.Parent:WaitForChild("ExhibitService"))
local Roles = require(script.Parent:WaitForChild("RoleService"))
local Score = require(script.Parent:WaitForChild("ScoreService"))
local Progress = require(script.Parent:WaitForChild("ProgressService"))
local remote = Remotes.get(Remotes.Names.Contract)
local banner = Remotes.get(Remotes.Names.Banner)
local Contracts = {}
local active = false
local accepted = false
local night = 0
local revision = 0
local reward = 0
local step = 1
local tries = 2
local hall = ""
local target: Exhibits.Exhibit? = nil
local skull: Exhibits.Exhibit? = nil
local sequence: {number} = {}
local choices = {"I", "II", "III"}
local random = Random.new()
local actions = {
	Sculptures = "Match the catalog",
	Dinosaurs = "Tour the egg and skull",
	Jewelry = "Guard until dawn",
	Space = "Trace the star pattern",
}

local function send(text: string, buttons: {string})
	revision += 1
	for _, p in Roles.participants() do
		remote:FireClient(p, revision, text, buttons)
	end
end

local function close()
	active = false
	target = nil
	send("", {})
end

local function finish()
	close()
	Score.addIncome(reward, true)
	banner:FireAllClients(("CONTRACT COMPLETE  /  TEAM +$%d  /  +15 XP"):format(reward), "info")
	for _, p in Roles.participants() do Progress.contract(p) end
end

local function show()
	local item = target
	if not item then return end
	if not accepted then
		send(("%s  /  $%d + 15 XP\n%s • %s"):format(string.upper(hall), reward, (actions :: any)[hall], item.title), {"ACCEPT"})
	elseif hall == "Jewelry" then
		send("PROTECT UNTIL DAWN\n" .. item.title, {})
	elseif hall == "Dinosaurs" then
		send(("TOUR   %d / 2\nVisit %s"):format(step, item.title), {"CHECK IN"})
	elseif hall == "Sculptures" then
		send(("AT %s • %d TRIES\nMatch the original   %s"):format(item.title, tries, choices[sequence[1]]), {"II", "III", "I"})
	else
		send(("AT %s • STAR %d / 3\n%s   >   %s   >   %s"):format(item.title, step, choices[sequence[1]], choices[sequence[2]], choices[sequence[3]]), choices)
	end
end

function Contracts.beginDay(number: number)
	close()
	night = number
	accepted, step, tries = false, 1, 2
	skull = nil
	reward = 2 * Difficulty.scaleReward(Config.Money.TicketPrice, State.get(State.Attr.Difficulty))
	sequence = {random:NextInteger(1,3), random:NextInteger(1,3), random:NextInteger(1,3)}
	active = true
end

function Contracts.offer()
	if not active or target or State.secondsLeft() < 12 then return end
	local candidates: { [string]: Exhibits.Exhibit } = {}
	for _, item in Exhibits.list() do
		if item.isMain or not State.isHallOpen(item.hall) then continue end
		if item.id == "TRexSkull" then skull = item end
		if item.hall ~= "Dinosaurs" or item.id == "DinoEgg" then
			candidates[item.hall] = item
		end
	end
	for i = 0, #State.PaidHalls - 1 do
		hall = State.PaidHalls[(night - 1 + i) % #State.PaidHalls + 1]
		if hall == "Dinosaurs" and not skull then continue end
		target = candidates[hall]
		if target then show()
   return end
	end
end

local last: { [Player]: number } = setmetatable({}, {__mode="k"}) :: any
remote.OnServerEvent:Connect(function(player: Player, token: any, index: any)
	local item = target
	if not active or not item or token ~= revision or State.phase() ~= State.Phase.Day or State.secondsLeft() <= 0 then return end
	if typeof(index) ~= "number" or not table.find({1,2,3}, index) or not Roles.canAct(player) then return end
	if os.clock() - (last[player] or -1) < 0.25 then return end
	last[player] = os.clock()
	if not accepted then
		if index ~= 1 then return end
		accepted = true
		show()
		return
	end
	if hall == "Jewelry" then return end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") or (root.Position - item.stand).Magnitude > 13 then
		banner:FireClient(player, "MOVE CLOSER TO " .. string.upper(item.title), "info")
		return
	end
	if hall == "Dinosaurs" then
		if index ~= 1 then return end
		if step == 2 then finish()
   return end
		step, target = 2, skull
	elseif hall == "Sculptures" then
		if index % 3 + 1 == sequence[1] then finish()
   return end
		tries -= 1
		if tries == 0 then close()
   return end
	else
		if index == sequence[step] then step += 1 else step = 1 end
		if step > 3 then finish()
   return end
	end
	show()
end)

function Contracts.dusk()
	if active and (not accepted or hall ~= "Jewelry") then close() end
end

function Contracts.dawn(survived: boolean)
	if active and accepted and hall == "Jewelry" and survived and target and table.find(Exhibits.list(), target) then
		finish()
	else
		close()
	end
end
return Contracts
