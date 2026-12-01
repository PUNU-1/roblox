--!strict
-- Админка владельца (01.12, решение 130). Панель AdminPanel.client шлёт имя команды, а сервер выполняет её,
-- только если UserId игрока есть в Config.Admin.UserIds. Другим игрокам команды недоступны, даже если
-- они пошлют этот Remote сами: клиенту не доверяем.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Server = script.Parent
local ProfileStore = require(Server:WaitForChild("ProfileStore"))
local RoleService = require(Server:WaitForChild("RoleService"))
local ThiefService = require(Server:WaitForChild("ThiefService"))
local RobberService = require(Server:WaitForChild("RobberService"))
local WaveService = require(Server:WaitForChild("WaveService"))
local HealthService = require(Server:WaitForChild("HealthService"))

local Settings = Config.Admin
local Attr = GameState.Attr
local PlayerAttr = GameState.PlayerAttr
local Phase = GameState.Phase

local AdminService = {}

local bannerRemote = Remotes.get(Remotes.Names.Banner)
local lastUse: { [Player]: number } = {}

function AdminService.isAdmin(player: Player): boolean
	return table.find(Settings.UserIds, player.UserId) ~= nil
end

local function reply(player: Player, text: string)
	bannerRemote:FireClient(player, "ADMIN: " .. text, "info")
end

local function atNight(player: Player): boolean
	if GameState.phase() ~= Phase.Night then
		reply(player, "only at night")
		return false
	end
	return true
end

local commands: { [string]: (Player) -> () } = {
	Money = function(player)
		if player:GetAttribute(PlayerAttr.InRound) ~= true then
			reply(player, "start a shift first")
			return
		end
		local money = math.floor(tonumber(player:GetAttribute(PlayerAttr.Money)) or 0)
		player:SetAttribute(PlayerAttr.Money, money + Settings.Money)
		reply(player, ("+$%d"):format(Settings.Money))
	end,
	Diamonds = function(player)
		ProfileStore.addDiamonds(player, Settings.Diamonds, "Admin")
		reply(player, ("+%d diamonds"):format(Settings.Diamonds))
	end,
	SkipPhase = function(player)
		local phase = GameState.phase()
		if phase ~= Phase.Day and phase ~= Phase.Night then
			reply(player, "no day or night right now")
			return
		end
		GameState.set(Attr.PhaseEndsAt, Workspace:GetServerTimeNow() + 0.5) -- игровой цикл сам закончит фазу
		reply(player, "skipping the " .. string.lower(phase))
	end,
	Thief = function(player)
		if atNight(player) then
			ThiefService.spawnSpecial({})
			reply(player, "thief spawned")
		end
	end,
	Golden = function(player)
		if atNight(player) then
			WaveService.spawnGoldenThief()
			reply(player, "golden thief spawned")
		end
	end,
	Boss = function(player)
		if atNight(player) then
			ThiefService.spawnSpecial({ kind = "Mastermind" })
			reply(player, "Mastermind spawned")
		end
	end,
	Raid = function(player)
		if not atNight(player) then
			return
		end
		if RobberService.raidActive() then
			reply(player, "a raid is already on")
			return
		end
		RobberService.startRaid(math.max(1, #RoleService.participants()))
	end,
	Clear = function(player)
		local folder = Workspace:FindFirstChild(MapSchema.Thieves) -- воры и грабители (ThiefService)
		local removed = 0
		if folder then
			for _, model in folder:GetChildren() do
				if model:IsA("Model") then
					if ThiefService.isThief(model) then
						ThiefService.remove(model)
						removed += 1
					elseif RobberService.isRobber(model) then
						RobberService.remove(model)
						removed += 1
					end
				end
			end
		end
		reply(player, ("removed %d"):format(removed))
	end,
	God = function(player)
		local on = player:GetAttribute(PlayerAttr.AdminGod) ~= true
		player:SetAttribute(PlayerAttr.AdminGod, on)
		if on then
			HealthService.heal(player, HealthService.maxHealth(player))
		end
		reply(player, if on then "god mode ON" else "god mode OFF")
	end,
}

function AdminService.init()
	Remotes.get(Remotes.Names.AdminCommand).OnServerEvent:Connect(function(player: Player, command: any)
		if not AdminService.isAdmin(player) or typeof(command) ~= "string" then
			return
		end
		local run = commands[command]
		if not run then
			return
		end
		local now = os.clock()
		if now - (lastUse[player] or 0) < Settings.CooldownSeconds then
			return
		end
		lastUse[player] = now
		local ok = xpcall(run, function(err)
			warn("[AdminService] " .. command .. ": " .. tostring(err))
		end, player)
		if not ok then
			reply(player, command .. " failed")
		end
	end)
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		lastUse[player] = nil
	end)
end

return AdminService
