--!strict
-- Голосование за уровень сложности в круге START SHIFT (этап 7, задание M1, решение 92).
-- Видно только игрокам в круге (InTeam) во время отсчёта в комнате охраны.
-- Три пиксельные кнопки: EASY / NORMAL / HARDCORE; у закрытого Hardcore — замок и «SURVIVE 5 NIGHTS».

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Difficulty = require(Shared:WaitForChild("Difficulty"))
local GameState = require(Shared:WaitForChild("GameState"))
local Progress = require(Shared:WaitForChild("Progress"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local PixelButton = require(script.Parent:WaitForChild("PixelButton"))
local PixelIcon = require(script.Parent:WaitForChild("PixelIcon"))

local Colors = Theme.Colors
local PlayerAttr = GameState.PlayerAttr

local DifficultyVote = {}

export type VoteBar = {
	frame: Frame,
	setVisible: (visible: boolean) -> (),
	refresh: () -> (),
	destroy: () -> (),
}

local BTN_W = 160
local BTN_H = 54
local GAP = 12
local TOTAL_W = 3 * BTN_W + 2 * GAP
local TOTAL_H = 110
local LOCKED_COLOR = Color3.fromHex("3A3F4B")

local BASE_COLORS: { [string]: Color3 } = {
	Easy = Colors.Green,
	Normal = Colors.NavyLight,
	Hardcore = Colors.Red,
}

local function rewardHint(level: string): string
	local mult = Difficulty.multiplier(level, "reward")
	if mult == math.floor(mult) then
		return ("%dx REWARD"):format(mult)
	end
	return ("%.2gx REWARD"):format(mult)
end

local function isHardcoreUnlocked(player: Player): boolean
	if player:GetAttribute(PlayerAttr.ProfileStatus) == GameState.ProfileStatus.Offline then
		return true
	end
	local stats = Progress.decodeStats(player:GetAttribute(PlayerAttr.Stats))
	return Difficulty.canPick("Hardcore", stats.stats.bestRun or 0)
end

function DifficultyVote.new(gui: Instance, touchOnly: boolean, onBanner: (text: string, kind: string?) -> ()): VoteBar
	local localPlayer = Players.LocalPlayer

	local panel = Theme.new("Frame", {
		Name = "DifficultyVote",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, if touchOnly then 54 else 68),
		Size = UDim2.fromOffset(TOTAL_W, TOTAL_H),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 4,
		Parent = gui,
	})
	local scale = Theme.new("UIScale", { Parent = panel })

	local function rescale()
		local camera = Workspace.CurrentCamera
		local viewport = if camera then camera.ViewportSize else Vector2.new(1280, 720)
		local byWidth = (viewport.X - 24) / TOTAL_W
		local byHeight = (viewport.Y * 0.34) / TOTAL_H
		scale.Scale = math.clamp(math.min(byWidth, byHeight), 0.48, 1)
	end

	local viewportConn: RBXScriptConnection? = nil
	local function watchViewport()
		if viewportConn then
			viewportConn:Disconnect()
			viewportConn = nil
		end
		local camera = Workspace.CurrentCamera
		if camera then
			viewportConn = camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
		end
		rescale()
	end
	watchViewport()
	local camConn = Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchViewport)

	Theme.pixelLabel({
		Name = "Header",
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, 0, 0, 20),
		Text = "VOTE DIFFICULTY",
		TextColor3 = Colors.Gold,
		ZIndex = 4,
		Parent = panel,
	}, 14)

	type Entry = {
		level: string,
		button: PixelButton.TextButtonObject,
		subLabel: TextLabel,
		lockIcon: Frame?,
		lockText: TextLabel?,
	}

	local entries: { Entry } = {}
	local lastSentAt = 0

	for index, level in Difficulty.levels() do
		local x = (index - 1) * (BTN_W + GAP)
		local btn = PixelButton.text({
			name = "Vote" .. level,
			text = Difficulty.title(level),
			color = BASE_COLORS[level] or Colors.NavyLight,
			textSize = 13,
			cell = 3,
			position = UDim2.fromOffset(x, 26),
			size = UDim2.fromOffset(BTN_W, BTN_H),
			zIndex = 4,
			parent = panel,
			onActivated = function()
				if level == "Hardcore" and not isHardcoreUnlocked(localPlayer) then
					local need = Config.DifficultyLevels.Hardcore.UnlockBestRun
					onBanner(("Survive %d nights to unlock HARDCORE!"):format(need), "info")
					return
				end
				local t = os.clock()
				if t - lastSentAt < Config.DifficultyLevels.VoteCooldownSeconds then
					return
				end
				lastSentAt = t
				Remotes.get(Remotes.Names.VoteDifficulty):FireServer(level)
			end,
		})
		btn.root.Modal = true -- освобождает курсор в комнатах от первого лица, пока игрок стоит в круге

		local subLabel = Theme.pixelLabel({
			Name = "Sub",
			Position = UDim2.fromOffset(x, 26 + BTN_H + 5),
			Size = UDim2.fromOffset(BTN_W, 22),
			Text = rewardHint(level),
			TextColor3 = Colors.Marble,
			ZIndex = 4,
			Parent = panel,
		}, 8)

		local lockIcon: Frame? = nil
		local lockText: TextLabel? = nil
		if level == "Hardcore" then
			local lock = PixelIcon.new("Lock", true, 6)
			lock.Name = "LockIcon"
			lock.AnchorPoint = Vector2.new(0, 0.5)
			lock.Position = UDim2.new(0, 8, 0.5, -1)
			lock.Size = PixelIcon.size("Lock", 2)
			lock.Visible = false
			lock.Parent = btn.root
			lockIcon = lock

			lockText = Theme.pixelLabel({
				Name = "LockHint",
				Position = UDim2.fromOffset(x, 26 + BTN_H + 5),
				Size = UDim2.fromOffset(BTN_W, 24),
				Text = ("SURVIVE %d NIGHTS"):format(Config.DifficultyLevels.Hardcore.UnlockBestRun),
				TextColor3 = Colors.Red,
				TextWrapped = true,
				Visible = false,
				ZIndex = 4,
				Parent = panel,
			}, 8)
		end

		table.insert(entries, {
			level = level,
			button = btn,
			subLabel = subLabel,
			lockIcon = lockIcon,
			lockText = lockText,
		})
	end

	local function refresh()
		local counts: { [string]: number } = {}
		for _, player in GameState.lobbyTeam() do
			local vote = player:GetAttribute(PlayerAttr.DifficultyVote)
			if typeof(vote) == "string" and Difficulty.isValid(vote) then
				counts[vote] = (counts[vote] or 0) + 1
			end
		end
		local myVote = localPlayer:GetAttribute(PlayerAttr.DifficultyVote)
		local hardcoreOpen = isHardcoreUnlocked(localPlayer)

		for _, entry in entries do
			local locked = entry.level == "Hardcore" and not hardcoreOpen
			local selected = not locked and myVote == entry.level
			local base = BASE_COLORS[entry.level] or Colors.NavyLight
			entry.button.setEnabled(not locked)
			entry.button.setColor(if locked then LOCKED_COLOR elseif selected then Colors.Gold else base)

			if entry.lockIcon and entry.lockText then
				entry.lockIcon.Visible = locked
				entry.lockText.Visible = locked
				entry.subLabel.Visible = not locked
				-- Сдвигаем подпись HARDCORE правее замка, чтобы не наезжала на иконку
				local inset = 6
				if locked then
					entry.button.label.Position = UDim2.fromOffset(inset + 26, inset)
					entry.button.label.Size = UDim2.new(1, -(2 * inset + 26), 1, -(2 * inset + 3))
				else
					entry.button.label.Position = UDim2.fromOffset(inset, inset)
					entry.button.label.Size = UDim2.new(1, -2 * inset, 1, -(2 * inset + 3))
				end
			end

			if not locked then
				local n = counts[entry.level] or 0
				if n > 0 then
					entry.subLabel.Text = ("%d %s"):format(n, if n == 1 then "VOTE" else "VOTES")
					entry.subLabel.TextColor3 = if selected then Colors.Gold else Colors.White
				else
					entry.subLabel.Text = rewardHint(entry.level)
					entry.subLabel.TextColor3 = Colors.Marble
				end
			end
		end
	end

	return {
		frame = panel,
		setVisible = function(visible: boolean)
			panel.Visible = visible
		end,
		refresh = refresh,
		destroy = function()
			if viewportConn then
				viewportConn:Disconnect()
				viewportConn = nil
			end
			camConn:Disconnect()
			panel:Destroy()
		end,
	}
end

return DifficultyVote
