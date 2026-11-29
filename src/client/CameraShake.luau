--!strict
-- Модуль тряски камеры (этап 7, L5):
--   • CameraShake.shake(strength, seconds) — запускает затухающую тряску.
--   • Сдвигает камеру после её обновления (RenderPriority.Camera.Value + 1) и перед следующим кадром
--     камеры (Camera.Value - 1) снимает свой угол поворота, чтобы прицел и LockFirstPerson не уезжали.
--   • При SettingLowGraphics = true тряска в 2 раза слабее (Config.Shake.LowGraphicsScale).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))

local ShakeCfg = Config.Shake
local PlayerAttr = GameState.PlayerAttr

local RESTORE_BIND = "CameraShakeRestore"
local APPLY_BIND = "CameraShake"

type ShakeEntry = {
	strength: number,
	duration: number,
	elapsed: number,
	seedX: number,
	seedY: number,
	seedR: number,
}

local CameraShake = {}

local localPlayer = Players.LocalPlayer
local active: { ShakeEntry } = {}
local appliedRot: CFrame? = nil
local destroyed = false

local function lowGraphics(): boolean
	return localPlayer ~= nil and localPlayer:GetAttribute(PlayerAttr.SettingLowGraphics) == true
end

local function restoreCamera()
	local rot = appliedRot
	if not rot then
		return
	end
	appliedRot = nil
	local camera = Workspace.CurrentCamera
	if not camera or camera.CameraType == Enum.CameraType.Scriptable then
		return
	end
	camera.CFrame = camera.CFrame * rot:Inverse()
end

local function applyShake(dt: number)
	if destroyed or #active == 0 then
		return
	end
	local camera = Workspace.CurrentCamera
	if not camera or camera.CameraType == Enum.CameraType.Scriptable then
		for index = #active, 1, -1 do
			local entry = active[index]
			entry.elapsed += dt
			if entry.elapsed >= entry.duration then
				table.remove(active, index)
			end
		end
		return
	end

	local sumX, sumY = 0, 0
	local sumPitch, sumYaw, sumRoll = 0, 0, 0
	local now = os.clock()
	local freq = ShakeCfg.Frequency
	local gfxScale = if lowGraphics() then ShakeCfg.LowGraphicsScale else 1

	for index = #active, 1, -1 do
		local entry = active[index]
		entry.elapsed += dt
		if entry.elapsed >= entry.duration then
			table.remove(active, index)
		else
			local left = 1 - entry.elapsed / entry.duration
			local amp = entry.strength * left * left * gfxScale
			local t = now * freq
			local nx = math.noise(t, entry.seedX, 0.37) * 2
			local ny = math.noise(t, entry.seedY, 1.91) * 2
			local np = math.noise(t, entry.seedR, 3.13) * 2
			local nw = math.noise(t, entry.seedX + 7.1, 4.77) * 2
			local nr = math.noise(t, entry.seedY + 11.3, 6.41) * 2

			sumX += nx * amp
			sumY += ny * amp
			sumPitch += np * amp
			sumYaw += nw * amp
			sumRoll += nr * amp
		end
	end

	if #active == 0 then
		return
	end

	local posScale = ShakeCfg.PositionScale
	local angScale = math.rad(ShakeCfg.AngleScaleDeg)
	local ox = math.clamp(sumX, -2, 2) * posScale
	local oy = math.clamp(sumY, -2, 2) * posScale
	local rx = math.clamp(sumPitch, -2, 2) * angScale
	local ry = math.clamp(sumYaw, -2, 2) * angScale
	local rz = math.clamp(sumRoll, -2, 2) * angScale

	local rot = CFrame.Angles(rx, ry, rz)
	camera.CFrame = camera.CFrame * CFrame.new(ox, oy, 0) * rot
	appliedRot = rot
end

function CameraShake.shake(strength: number, seconds: number)
	if destroyed or strength <= 0 or seconds <= 0 then
		return
	end
	table.insert(active, {
		strength = strength,
		duration = seconds,
		elapsed = 0,
		seedX = math.random() * 1000,
		seedY = math.random() * 1000,
		seedR = math.random() * 1000,
	})
end

function CameraShake.clear()
	table.clear(active)
	restoreCamera()
end

RunService:BindToRenderStep(RESTORE_BIND, Enum.RenderPriority.Camera.Value - 1, restoreCamera)
RunService:BindToRenderStep(APPLY_BIND, Enum.RenderPriority.Camera.Value + 1, applyShake)

local charConn = if localPlayer
	then localPlayer.CharacterAdded:Connect(function()
		CameraShake.clear()
	end)
	else nil

script.Destroying:Connect(function()
	if destroyed then
		return
	end
	destroyed = true
	CameraShake.clear()
	pcall(function()
		RunService:UnbindFromRenderStep(RESTORE_BIND)
	end)
	pcall(function()
		RunService:UnbindFromRenderStep(APPLY_BIND)
	end)
	if charConn then
		charConn:Disconnect()
		charConn = nil
	end
end)

return CameraShake
