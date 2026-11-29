--!strict
-- Окно приглашения друзей Roblox (этап 9, S6, решение 109). Общий модуль: хаб (HubHUD) и музей (HUD, SettingsWindow).
-- Проверяет SocialService:CanSendGameInviteAsync в pcall и открывает PromptGameInvite с ExperienceInviteOptions
-- (LaunchData = UserId пригласившего).

local Players = game:GetService("Players")
local SocialService = game:GetService("SocialService")

local InvitePrompt = {}

local busy = false

-- Открывает стандартное окно приглашения друзей Roblox.
-- onFeedback(text, kind) — показать сообщение, если приглашения недоступны.
-- onBeforePrompt() — вызвать перед открытием окна приглашения (например, закрыть окно настроек).
function InvitePrompt.open(onFeedback: ((string, string?) -> ())?, onBeforePrompt: (() -> ())?)
	if busy then
		return
	end
	local localPlayer = Players.LocalPlayer
	if not localPlayer then
		return
	end
	busy = true
	task.spawn(function()
		local ok, canSend = pcall(SocialService.CanSendGameInviteAsync, SocialService, localPlayer)
		if not ok or canSend ~= true then
			busy = false
			if onFeedback then
				onFeedback("INVITES ARE UNAVAILABLE RIGHT NOW", "danger")
			end
			return
		end
		if onBeforePrompt then
			onBeforePrompt()
		end
		local options = Instance.new("ExperienceInviteOptions")
		options.LaunchData = tostring(localPlayer.UserId)
		local promptOk, promptErr = pcall(SocialService.PromptGameInvite, SocialService, localPlayer, options)
		task.delay(10, function()
			options:Destroy()
		end)
		busy = false
		if not promptOk then
			warn(("[InvitePrompt] PromptGameInvite failed: %s"):format(tostring(promptErr)))
			if onFeedback then
				onFeedback("INVITES ARE UNAVAILABLE RIGHT NOW", "danger")
			end
		end
	end)
end

return InvitePrompt
