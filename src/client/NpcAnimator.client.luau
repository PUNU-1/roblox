-- Анимации NPC кодом: воры и туристы. Каждый клиент сам двигает суставы R15 (Transform) по состоянию,
-- которое сервер пишет в атрибут модели (AnimState). Воры: крадётся, бежит, снимает экспонат, несёт,
-- арест, пинает витрину, ждёт присев; Громила (вразвалку, удар, бьёт витрину), Тень (на полусогнутых),
-- Шахтёр и Стекольщик лезут вверх, Стекольщик режет стекло и спускается на верёвке, Светорез у щитка — блок 3. Туристы: гуляет, смотрит на экспонат, фотографирует.
-- В Roblox ничего загружать не нужно, а сеть не нагружается: Transform видит только этот клиент.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GameState = require(Shared:WaitForChild("GameState"))
local MapSchema = require(Shared:WaitForChild("MapSchema"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Anim = GameState.ThiefAnim
local TouristAnim = GameState.TouristAnim
local NpcAttr = GameState.NpcAttr
local Settings = Config.Animations

local JOINTS = {
	"Root",
	"Waist",
	"Neck",
	"LeftShoulder",
	"RightShoulder",
	"LeftElbow",
	"RightElbow",
	"LeftWrist",
	"RightWrist",
	"LeftHip",
	"RightHip",
	"LeftKnee",
	"RightKnee",
	"LeftAnkle",
	"RightAnkle",
}

type Pose = { [string]: CFrame }

-- Сустав: у старых персонажей Motor6D, у новых (CreateHumanoidModelFromDescription) — AnimationConstraint.
-- У обоих есть Transform.
type Joint = Motor6D | AnimationConstraint

type Rig = {
	root: BasePart,
	motors: { [string]: Joint },
	jointCount: number,
	current: Pose,
	phase: number,
	speed: number,
	lastYaw: number,
	turnLead: number,
	breathOffset: number,
	lastUpdate: number,
}

local rigs: { [Model]: Rig } = {}
local nextBreathSeed = 0

---------------------------------------------------------------- помощники

-- Поворот сустава в радианах. У суставов R15 ось X — вправо: +X машет рукой или ногой вперёд.
local function R(x: number, y: number?, z: number?): CFrame
	return CFrame.Angles(x, y or 0, z or 0)
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * math.clamp(t, 0, 1)
end

-- Плавно от 0 до 1 (медленно в начале и в конце).
local function smooth(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Ноги. move: 0 — стоит, 1 — полный шаг. crouch — насколько согнуты колени, toe < 0 — на цыпочках.
local function legs(pose: Pose, phase: number, move: number, swing: number, lift: number, crouch: number, toe: number)
	local s = math.sin(phase)
	local c = math.cos(phase)
	pose.LeftHip = R(crouch + swing * s * move)
	pose.RightHip = R(crouch - swing * s * move)
	pose.LeftKnee = R(-2 * crouch - lift * math.max(0, c) * move)
	pose.RightKnee = R(-2 * crouch - lift * math.max(0, -c) * move)
	pose.LeftAnkle = R(crouch + toe)
	pose.RightAnkle = R(crouch + toe)
end

-- Руки «лапками» перед грудью, как у мультяшного вора.
local function pawArms(pose: Pose, sway: number)
	pose.LeftShoulder = R(1.0 - sway, 0, 0.2)
	pose.RightShoulder = R(1.0 + sway, 0, -0.2)
	pose.LeftElbow = R(1.4)
	pose.RightElbow = R(1.4)
	pose.LeftWrist = R(-0.8)
	pose.RightWrist = R(-0.8)
end

---------------------------------------------------------------- позы

-- Стоит и оглядывается (Idle): голова и плечи поворачиваются влево-вправо.
local function idlePose(clock: number): Pose
	local pose: Pose = {}
	local look = math.sin(clock * 1.4)
	pose.Root = CFrame.new(0, -0.06, 0)
	pose.Waist = R(-0.1, 0.32 * look, 0)
	pose.Neck = R(0.08, 0.55 * look, 0)
	pawArms(pose, 0.08 * look)
	legs(pose, 0, 0, 0, 0, 0.08, 0)
	return pose
end

-- Крадётся на цыпочках: сгорбился, голова вперёд и вертится, большие плавные шаги.
local function sneakPose(clock: number, phase: number, move: number): Pose
	local pose: Pose = {}
	local s = math.sin(phase)
	local idle = 1 - move
	local look = math.sin(clock * 1.6)
	pose.Root = CFrame.new(0, -0.18 + 0.1 * math.abs(s) * move, 0)
	pose.Waist = R(-0.35, 0.12 * s * move + 0.26 * idle * look, 0)
	pose.Neck = R(0.3, 0.45 * look, 0)
	pawArms(pose, 0.15 * s * move)
	legs(pose, phase, move, 0.65, 0.7, 0.25, -0.4)
	return pose
end

-- Бежит: наклон вперёд, руки машут навстречу ногам; стоит — оглядывается.
local function runPose(clock: number, phase: number, move: number): Pose
	local pose: Pose = {}
	local s = math.sin(phase)
	local idle = 1 - move
	local look = math.sin(clock * 1.4)
	pose.Root = CFrame.new(0, -0.1 + 0.18 * math.abs(s) * move, 0)
	pose.Waist = R(-0.25, 0.1 * s * move + 0.25 * idle * look, 0)
	pose.Neck = R(0.15, 0.45 * idle * look, 0)
	pose.LeftShoulder = R(-0.9 * s * move, 0, 0.1)
	pose.RightShoulder = R(0.9 * s * move, 0, -0.1)
	pose.LeftElbow = R(1.3)
	pose.RightElbow = R(1.3)
	legs(pose, phase, move, 0.9, 1.1, 0.1, 0)
	return pose
end

-- Несёт большой экспонат двумя руками над головой: руки вверх и чуть покачиваются, ноги бегут.
local function carryPose(phase: number, move: number): Pose
	local pose: Pose = {}
	local s = math.sin(phase)
	local wobble = 0.08 * s * move
	pose.Root = CFrame.new(0, -0.1 + 0.15 * math.abs(s) * move, 0)
	pose.Waist = R(-0.1)
	pose.Neck = R(-0.05)
	pose.LeftShoulder = R(2.9 + wobble, 0, -0.15)
	pose.RightShoulder = R(2.9 - wobble, 0, 0.15)
	pose.LeftElbow = R(0.35)
	pose.RightElbow = R(0.35)
	legs(pose, phase, move, 0.8, 1.0, 0.1, 0)
	return pose
end

-- Несёт маленький экспонат под правой мышкой: правая рука прижимает добычу к боку, левая помогает при беге.
local function carrySmallPose(phase: number, move: number): Pose
	local pose: Pose = {}
	local s = math.sin(phase)
	pose.Root = CFrame.new(0, -0.1 + 0.15 * math.abs(s) * move, 0)
	pose.Waist = R(-0.15, 0.08 * s * move, -0.06)
	pose.Neck = R(0.1, -0.1 * s * move, 0)
	pose.RightShoulder = R(0.38, 0, 0.32)
	pose.RightElbow = R(1.38)
	pose.RightWrist = R(0, 0, -0.25)
	pose.LeftShoulder = R(-0.85 * s * move, 0, -0.08)
	pose.LeftElbow = R(1.25)
	legs(pose, phase, move, 0.85, 1.0, 0.12, 0)
	return pose
end

-- Задел лазерную сетку: 0.6 сек спотыкается вперёд, взмахивая руками для равновесия.
local function tripPose(tripT: number, carry: boolean, carrySmall: boolean): Pose
	local pose: Pose = {}
	local p = math.clamp(tripT / Settings.LaserTripSeconds, 0, 1)
	local bump = if p < 0.35 then smooth(p / 0.35) else 1 - smooth((p - 0.35) / 0.65)
	pose.Root = CFrame.new(0, -0.35 * bump, -0.22 * bump) * R(0, 0, 0.1 * math.sin(p * math.pi * 2) * bump)
	pose.Waist = R(-0.65 * bump, 0.22 * bump, 0)
	pose.Neck = R(-0.3 * bump, -0.15 * bump, 0)
	pose.LeftHip = R(0.75 * bump)
	pose.LeftKnee = R(-1.05 * bump)
	pose.LeftAnkle = R(0.25 * bump)
	pose.RightHip = R(-0.45 * bump)
	pose.RightKnee = R(-0.35 * bump)
	if carry and carrySmall then
		pose.RightShoulder = R(0.38, 0, 0.32)
		pose.RightElbow = R(1.38)
		pose.RightWrist = R(0, 0, -0.25)
		pose.LeftShoulder = R(1.1 * bump, 0, -0.65 * bump)
		pose.LeftElbow = R(0.7)
	elseif carry then
		pose.LeftShoulder = R(2.9, 0, -0.15)
		pose.RightShoulder = R(2.9, 0, 0.15)
		pose.LeftElbow = R(0.35)
		pose.RightElbow = R(0.35)
	else
		pose.LeftShoulder = R(1.15 * bump, 0, -0.65 * bump)
		pose.RightShoulder = R(0.95 * bump, 0, 0.65 * bump)
		pose.LeftElbow = R(0.75)
		pose.RightElbow = R(0.75)
	end
	return pose
end

-- Снимает экспонат: оглядывается влево-вправо, потом тянется вверх на цыпочках и снимает.
local function stealPose(t: number): Pose
	local pose: Pose = {}
	local look = Settings.StealLookSeconds
	local reach = Settings.StealReachSeconds
	pose.Root = CFrame.new(0, -0.1, 0)
	if t < look then
		local side = math.sin(t / look * math.pi * 2)
		pose.Neck = R(0.1, 0.8 * side, 0)
		pose.Waist = R(-0.15, 0.25 * side, 0)
		pawArms(pose, 0)
		legs(pose, 0, 0, 0, 0, 0.1, 0)
		return pose
	end
	local k = smooth((t - look) / reach)
	local tug = if t > look + reach then 0.08 * math.sin((t - look - reach) * 9) else 0
	local up = lerp(1.0, 2.8, k) + tug
	pose.Neck = R(lerp(0.1, 0.5, k))
	pose.Waist = R(lerp(-0.15, 0.1, k))
	pose.LeftShoulder = R(up, 0, lerp(0.2, -0.15, k))
	pose.RightShoulder = R(up, 0, lerp(-0.2, 0.15, k))
	pose.LeftElbow = R(lerp(1.4, 0.3, k))
	pose.RightElbow = R(lerp(1.4, 0.3, k))
	pose.LeftWrist = R(lerp(-0.8, 0, k))
	pose.RightWrist = R(lerp(-0.8, 0, k))
	legs(pose, 0, 0, 0, 0, 0.1, -0.5 * k)
	return pose
end

-- Арест: сначала 0.4 сек дёргается плечами (вырывается), потом руки вверх, потом руки вперёд в наручники.
local function arrestPose(t: number): Pose
	local pose: Pose = {}
	local upTime = Settings.ArrestHandsUpSeconds
	local struggleTime = math.min(Settings.ArrestStruggleSeconds, upTime * 0.7)
	local cuffTime = Settings.ArrestCuffSeconds
	legs(pose, 0, 0, 0, 0, 0.05, 0)
	if t < struggleTime then
		local shake = math.sin(t * 28)
		local sway = math.sin(t * 16)
		pose.Root = CFrame.new(0, -0.08, 0) * R(0, 0, 0.08 * sway)
		pose.Waist = R(-0.1 + 0.08 * math.abs(shake), 0.3 * sway, 0.12 * shake)
		pose.Neck = R(0.15, -0.35 * sway, 0.1 * shake)
		pose.LeftShoulder = R(0.6 + 0.45 * shake, 0, -0.35 + 0.25 * shake)
		pose.RightShoulder = R(0.6 - 0.45 * shake, 0, 0.35 + 0.25 * shake)
		pose.LeftElbow = R(1.25 + 0.3 * shake)
		pose.RightElbow = R(1.25 - 0.3 * shake)
		return pose
	end
	if t < upTime then
		local k = smooth((t - struggleTime) / math.max(0.05, upTime - struggleTime))
		pose.LeftShoulder = R(lerp(0.6, 3.0, k), 0, lerp(-0.35, -0.3, k))
		pose.RightShoulder = R(lerp(0.6, 3.0, k), 0, lerp(0.35, 0.3, k))
		pose.LeftElbow = R(lerp(1.25, 0.2, k))
		pose.RightElbow = R(lerp(1.25, 0.2, k))
		pose.Neck = R(0.2 * k)
		return pose
	end
	local k = smooth((t - upTime) / cuffTime)
	pose.Root = CFrame.new(0, -0.1 * k, 0)
	pose.Waist = R(lerp(0, -0.2, k))
	pose.Neck = R(lerp(0.2, -0.55, k))
	pose.LeftShoulder = R(lerp(3.0, 0.55, k), 0, lerp(-0.3, 0.68, k))
	pose.RightShoulder = R(lerp(3.0, 0.55, k), 0, lerp(0.3, -0.68, k))
	pose.LeftElbow = R(lerp(0.2, 0.9, k))
	pose.RightElbow = R(lerp(0.2, 0.9, k))
	return pose
end

-- Пинает витрину (шумит, чтобы выманить охрану): правая нога бьёт вперёд, руки в стороны для равновесия.
local function kickPose(t: number): Pose
	local pose: Pose = {}
	local p = (t % Settings.KickPeriod) / Settings.KickPeriod
	-- Замах назад, резкий удар вперёд, нога возвращается
	local swing
	if p < 0.35 then
		swing = lerp(0, -0.5, smooth(p / 0.35))
	elseif p < 0.5 then
		swing = lerp(-0.5, 1.35, smooth((p - 0.35) / 0.15))
	else
		swing = lerp(1.35, 0, smooth((p - 0.5) / 0.5))
	end
	local hit = math.max(0, swing)
	pose.Root = CFrame.new(0, -0.08, 0)
	pose.Waist = R(0.12 + 0.18 * hit, 0.1, 0)
	pose.Neck = R(-0.15)
	pose.LeftShoulder = R(0.3, 0, -0.7 - 0.3 * hit)
	pose.RightShoulder = R(-0.2 - 0.3 * hit, 0, 0.7 + 0.2 * hit)
	pose.LeftElbow = R(0.6)
	pose.RightElbow = R(0.5)
	pose.LeftHip = R(0.1)
	pose.LeftKnee = R(-0.25)
	pose.LeftAnkle = R(0.15)
	pose.RightHip = R(swing)
	pose.RightKnee = R(-math.max(0.1, 1.1 - hit * 0.8))
	pose.RightAnkle = R(-0.3 * hit)
	return pose
end

-- Присел во входном холле и ждёт: рука на колене, голова медленно выглядывает влево-вправо.
local function holdPose(clock: number): Pose
	local pose: Pose = {}
	pose.Root = CFrame.new(0, -0.75, 0)
	legs(pose, 0, 0, 0, 0, 0.9, 0)
	pose.Waist = R(-0.4, 0.25 * math.sin(clock * 0.6), 0)
	pose.Neck = R(0.4, 0.6 * math.sin(clock * 0.9), 0)
	pose.LeftShoulder = R(0.55, 0, 0.1)
	pose.LeftElbow = R(1.1)
	pose.RightShoulder = R(0.95, 0, -0.25)
	pose.RightElbow = R(1.5)
	pose.RightWrist = R(-0.5)
	return pose
end

-- Громила идёт вразвалку: широкая стойка, плечи качаются, кулаки вперёд и в стороны, тяжёлые шаги.
local function stompPose(clock: number, phase: number, move: number): Pose
	local pose: Pose = {}
	local s = math.sin(phase)
	local idle = 1 - move
	local look = math.sin(clock * 1.1)
	pose.Root = CFrame.new(0, -0.08 + 0.14 * math.abs(s) * move, 0) * R(0, 0, 0.07 * s * move)
	pose.Waist = R(-0.12, 0.22 * s * move + 0.2 * idle * look, 0)
	pose.Neck = R(0.12, -0.15 * s * move + 0.4 * idle * look, 0)
	pose.LeftShoulder = R(0.2 - 0.55 * s * move, 0, -0.38)
	pose.RightShoulder = R(0.2 + 0.55 * s * move, 0, 0.38)
	pose.LeftElbow = R(0.95 + 0.1 * idle * math.sin(clock * 2))
	pose.RightElbow = R(0.95 - 0.1 * idle * math.sin(clock * 2))
	legs(pose, phase, move, 0.55, 0.6, 0.14, 0)
	pose.LeftHip = (pose.LeftHip :: CFrame) * R(0, 0, -0.12)
	pose.RightHip = (pose.RightHip :: CFrame) * R(0, 0, 0.12)
	return pose
end

-- Громила бьёт: замах правой назад с разворотом корпуса, удар с выпадом вперёд, возврат в стойку.
local function punchPose(t: number): Pose
	local pose: Pose = {}
	local brute = Config.ThiefTypes.Brute
	local windup = brute.PunchWindup
	local strike = Settings.PunchStrikeSeconds
	local recover = math.max(0.1, brute.PunchSeconds - windup - strike)
	-- Стойка: левая нога впереди, колени чуть согнуты
	pose.LeftHip = R(0.4, 0, -0.1)
	pose.LeftKnee = R(-0.45)
	pose.LeftAnkle = R(0.1)
	pose.RightHip = R(-0.15, 0, 0.12)
	pose.RightKnee = R(-0.3)
	pose.RightAnkle = R(0.2)
	pose.LeftShoulder = R(1.3, 0, 0.35) -- левая прикрывает лицо
	pose.LeftElbow = R(1.7)
	local twist, arm, elbow, lunge, spread
	if t < windup then
		local k = smooth(t / windup)
		twist, arm, elbow, lunge, spread = lerp(0, -0.65, k), lerp(0.3, -0.45, k), lerp(0.95, 2.0, k), 0, lerp(0.38, 0.6, k)
	elseif t < windup + strike then
		local k = smooth((t - windup) / strike)
		twist, arm, elbow, lunge, spread = lerp(-0.65, 0.5, k), lerp(-0.45, 1.6, k), lerp(2.0, 0.05, k), lerp(0, 0.5, k), lerp(0.6, -0.1, k)
	else
		local k = smooth((t - windup - strike) / recover)
		twist, arm, elbow, lunge, spread = lerp(0.5, 0, k), lerp(1.6, 0.3, k), lerp(0.05, 0.95, k), lerp(0.5, 0, k), lerp(-0.1, 0.38, k)
	end
	pose.Root = CFrame.new(0, -0.15, -lunge)
	pose.Waist = R(-0.15 - 0.15 * lunge, twist, 0)
	pose.Neck = R(0.1, -twist * 0.6, 0)
	pose.RightShoulder = R(arm, 0, spread)
	pose.RightElbow = R(elbow)
	return pose
end

-- Громила бьёт витрину: обе руки вверх в замок, корпус назад, потом резко вниз с наклоном и приседом.
local function smashPose(t: number): Pose
	local pose: Pose = {}
	local p = (t % Settings.SmashPeriod) / Settings.SmashPeriod
	local up, bend, drop
	if p < 0.55 then
		local k = smooth(p / 0.55)
		up, bend, drop = lerp(0.5, 3.0, k), lerp(-0.1, 0.25, k), 0
	elseif p < 0.7 then
		local k = smooth((p - 0.55) / 0.15)
		up, bend, drop = lerp(3.0, 0.9, k), lerp(0.25, -0.6, k), lerp(0, 0.3, k)
	else
		local k = smooth((p - 0.7) / 0.3)
		up, bend, drop = lerp(0.9, 0.5, k), lerp(-0.6, -0.1, k), lerp(0.3, 0, k)
	end
	pose.Root = CFrame.new(0, -0.1 - drop, 0)
	pose.Waist = R(bend)
	pose.Neck = R(-0.1 - bend * 0.3)
	pose.LeftShoulder = R(up, 0, 0.4)
	pose.RightShoulder = R(up, 0, -0.4)
	pose.LeftElbow = R(0.5)
	pose.RightElbow = R(0.5)
	legs(pose, 0, 0, 0, 0, 0.15 + drop * 0.6, 0)
	pose.LeftHip = (pose.LeftHip :: CFrame) * R(0, 0, -0.15)
	pose.RightHip = (pose.RightHip :: CFrame) * R(0, 0, 0.15)
	return pose
end

-- Тень крадётся на полусогнутых: низко присел, корпус вперёд, голова поднята, руки прижаты, мягкие короткие шаги.
local function prowlPose(clock: number, phase: number, move: number): Pose
	local pose: Pose = {}
	local s = math.sin(phase)
	local idle = 1 - move
	local look = math.sin(clock * 1.4)
	pose.Root = CFrame.new(0, -0.42 + 0.05 * math.abs(s) * move, 0)
	pose.Waist = R(-0.6, 0.08 * s * move + 0.24 * idle * look, 0)
	pose.Neck = R(0.55, 0.35 * math.sin(clock * 1.2) + 0.2 * idle * look, 0)
	pose.LeftShoulder = R(0.65 - 0.12 * s * move, 0, 0.35)
	pose.RightShoulder = R(0.65 + 0.12 * s * move, 0, -0.35)
	pose.LeftElbow = R(1.9)
	pose.RightElbow = R(1.9)
	pose.LeftWrist = R(-0.4)
	pose.RightWrist = R(-0.4)
	legs(pose, phase, move, 0.45, 0.5, 0.6, -0.15)
	return pose
end

-- Лезет вверх: перехват руками над головой, ноги по очереди подтягиваются (Шахтёр из дыры, Стекольщик по верёвке).
local function climbPose(clock: number): Pose
	local pose: Pose = {}
	local c = math.sin(clock * math.pi * 2 / Settings.ClimbPeriod)
	pose.Waist = R(-0.15)
	pose.Neck = R(0.45)
	pose.LeftShoulder = R(2.6 + 0.35 * c, 0, 0.05)
	pose.RightShoulder = R(2.6 - 0.35 * c, 0, -0.05)
	pose.LeftElbow = R(0.7 - 0.55 * c)
	pose.RightElbow = R(0.7 + 0.55 * c)
	pose.LeftHip = R(0.55 + 0.45 * c)
	pose.RightHip = R(0.55 - 0.45 * c)
	pose.LeftKnee = R(-0.9 - 0.4 * c)
	pose.RightKnee = R(-0.9 + 0.4 * c)
	return pose
end

-- Спускается на верёвке: обе руки над головой держат верёвку, ноги вместе, чуть согнуты, медленно качается,
-- смотрит вниз.
local function rappelPose(clock: number): Pose
	local pose: Pose = {}
	local sway = math.sin(clock * 1.3)
	pose.Root = R(0.06 * sway, 0, 0.05 * math.cos(clock * 1.1))
	pose.Waist = R(0.05)
	pose.Neck = R(-0.4, 0.2 * math.sin(clock * 0.7), 0)
	pose.LeftShoulder = R(2.9, 0, 0.18)
	pose.RightShoulder = R(2.75, 0, -0.18)
	pose.LeftElbow = R(0.3)
	pose.RightElbow = R(0.5)
	pose.LeftHip = R(0.35, 0, -0.05)
	pose.RightHip = R(0.35, 0, 0.05)
	pose.LeftKnee = R(-0.5)
	pose.RightKnee = R(-0.5)
	pose.LeftAnkle = R(0.2)
	pose.RightAnkle = R(0.2)
	return pose
end

-- Режет стекло: стоит на правом колене, наклонился, правая рука ведёт стеклорез по кругу, левая на колене.
local function cutPose(clock: number): Pose
	local pose: Pose = {}
	local w = clock * math.pi * 2 / Settings.CutPeriod
	pose.Root = CFrame.new(0, -1.15, 0)
	pose.RightHip = R(0.1)
	pose.RightKnee = R(-1.55)
	pose.RightAnkle = R(0.6)
	pose.LeftHip = R(1.5)
	pose.LeftKnee = R(-1.5)
	pose.LeftAnkle = R(0.1)
	pose.Waist = R(-0.55)
	pose.Neck = R(-0.1)
	pose.RightShoulder = R(1.15 + 0.3 * math.sin(w), 0, -0.15 + 0.3 * math.cos(w))
	pose.RightElbow = R(0.5)
	pose.RightWrist = R(-0.3)
	pose.LeftShoulder = R(0.6, 0, 0.2)
	pose.LeftElbow = R(1.3)
	return pose
end

-- Возится у щитка: присел, руки у проводов, правая щёлкает кусачками; время от времени отдёргивается от искр.
local function workPose(clock: number): Pose
	local pose: Pose = {}
	local snip = math.sin(clock * Settings.WorkSnipSpeed)
	local flinch = math.max(0, 1 - (clock % 1.3) / 0.2) -- резкий рывок назад раз в 1,3 сек
	pose.Root = CFrame.new(0, -0.35, 0)
	legs(pose, 0, 0, 0, 0, 0.35, 0)
	pose.Waist = R(-0.25 + 0.25 * flinch, 0.1 * math.sin(clock * 0.8), 0)
	pose.Neck = R(-0.05 + 0.2 * flinch)
	pose.LeftShoulder = R(1.35, 0, 0.25)
	pose.LeftElbow = R(1.0)
	pose.RightShoulder = R(1.25 + 0.08 * snip, 0, -0.1)
	pose.RightElbow = R(1.1 + 0.25 * snip)
	pose.RightWrist = R(0.2 * snip)
	return pose
end

-- Фальшивый охранник: идёт спокойно и прямо, руки качаются, голова поворачивается по сторонам;
-- стоит — руки за спиной, «патрулирует» взглядом.
local function patrolPose(clock: number, phase: number, move: number): Pose
	local pose: Pose = {}
	local s = math.sin(phase)
	local idle = 1 - move
	pose.Root = CFrame.new(0, 0.05 * math.abs(s) * move, 0)
	pose.Neck = R(0.02, 0.35 * math.sin(clock * 0.6) * (0.4 + idle), 0)
	pose.Waist = R(0, 0.05 * s * move, 0)
	pose.LeftShoulder = R(-0.45 * s * move - 0.45 * idle, 0, 0.25 * idle - 0.06 * move)
	pose.RightShoulder = R(0.45 * s * move - 0.45 * idle, 0, -0.25 * idle + 0.06 * move)
	pose.LeftElbow = R(0.25 + 0.85 * idle)
	pose.RightElbow = R(0.25 + 0.85 * idle)
	legs(pose, phase, move, 0.55, 0.6, 0.02, 0)
	return pose
end

-- Турист гуляет: спокойный шаг, руки слегка покачиваются, головой вертит по сторонам.
local function strollPose(clock: number, phase: number, move: number): Pose
	local pose: Pose = {}
	local s = math.sin(phase)
	pose.Root = CFrame.new(0, 0.06 * math.abs(s) * move, 0)
	pose.Neck = R(0.05, 0.25 * math.sin(clock * 0.7), 0)
	pose.LeftShoulder = R(-0.4 * s * move, 0, -0.08)
	pose.RightShoulder = R(0.4 * s * move, 0, 0.08)
	pose.LeftElbow = R(0.3)
	pose.RightElbow = R(0.3)
	legs(pose, phase, move, 0.55, 0.6, 0.03, 0)
	return pose
end

-- Турист смотрит на экспонат: руки за спиной, голова чуть вверх и покачивается.
local function admirePose(clock: number): Pose
	local pose: Pose = {}
	pose.Neck = R(0.18, 0.15 * math.sin(clock * 0.5), 0)
	pose.Waist = R(0.05, 0.08 * math.sin(clock * 0.4), 0)
	pose.LeftShoulder = R(-0.45, 0, 0.25)
	pose.RightShoulder = R(-0.45, 0, -0.25)
	pose.LeftElbow = R(1.1)
	pose.RightElbow = R(1.1)
	legs(pose, 0, 0, 0, 0, 0, 0)
	return pose
end

-- Турист фотографирует: руки с телефоном перед лицом, лёгкий наклон назад.
local function photoPose(clock: number): Pose
	local pose: Pose = {}
	pose.Neck = R(0.05)
	pose.Waist = R(0.08 + 0.02 * math.sin(clock * 2), 0, 0)
	pose.LeftShoulder = R(1.25, 0, 0.6)
	pose.RightShoulder = R(1.25, 0, -0.6)
	pose.LeftElbow = R(1.1)
	pose.RightElbow = R(1.1)
	legs(pose, 0, 0, 0, 0, 0, 0)
	return pose
end

-- Турист сидит на скамейке: колени согнуты, руки расслаблены, головой оглядывается по залу.
local function sitPose(clock: number): Pose
	local pose: Pose = {}
	pose.Root = CFrame.new(0, 0.02 * math.sin(clock * 1.2), 0)
	pose.Waist = R(0.08, 0.08 * math.sin(clock * 0.45), 0)
	pose.Neck = R(0.05, 0.25 * math.sin(clock * 0.65), 0)
	pose.LeftShoulder = R(0.25, 0, -0.1)
	pose.RightShoulder = R(0.25, 0, 0.1)
	pose.LeftElbow = R(0.95)
	pose.RightElbow = R(0.95)
	pose.LeftHip = R(1.45, 0, -0.05)
	pose.RightHip = R(1.45, 0, 0.05)
	pose.LeftKnee = R(-1.55)
	pose.RightKnee = R(-1.55)
	pose.LeftAnkle = R(0.1)
	pose.RightAnkle = R(0.1)
	return pose
end

-- Турист показывает пальцем на экспонат: правая рука вытянута к экспонату, голова туда же.
local function pointPose(clock: number): Pose
	local pose: Pose = {}
	local bob = math.sin(clock * 2.2)
	pose.Waist = R(-0.1, -0.18, 0)
	pose.Neck = R(0.22, 0.08 + 0.06 * bob, 0)
	pose.RightShoulder = R(1.75 + 0.05 * bob, 0, 0.08)
	pose.RightElbow = R(0.12)
	pose.LeftShoulder = R(-0.15, 0, -0.1)
	pose.LeftElbow = R(0.35)
	legs(pose, 0, 0, 0, 0, 0.03, 0)
	return pose
end

-- Ребёнок-турист идёт вприпрыжку (или бегает вокруг взрослого): бодрые подскоки и взмахи руками.
local function skipPose(clock: number, phase: number, move: number): Pose
	local pose: Pose = {}
	local s = math.sin(phase)
	local hop = math.abs(math.sin(phase * 1.5))
	pose.Root = CFrame.new(0, 0.35 * hop * move, 0)
	pose.Waist = R(-0.12, 0.14 * s * move, 0.06 * s * move)
	pose.Neck = R(0.08, 0.2 * math.sin(clock * 1.4), -0.05 * s * move)
	pose.LeftShoulder = R(-0.85 * s * move + 0.2 * hop * move, 0, -0.18)
	pose.RightShoulder = R(0.85 * s * move + 0.2 * hop * move, 0, 0.18)
	pose.LeftElbow = R(0.85)
	pose.RightElbow = R(0.85)
	legs(pose, phase, move, 0.8, 1.15, 0.08, -0.1)
	return pose
end

-- Шокер (блок 4): падает на спину, руки и ноги дёргаются от разряда, потом лежит и слабо подрагивает.
-- height — от корня до пола (чтобы лечь на пол, а не в пол).
local function stunnedPose(t: number, clock: number, height: number): Pose
	local pose: Pose = {}
	local k = smooth(t / Settings.StunFallSeconds)
	local twitch = if t < Settings.StunTwitchSeconds then 1 - 0.7 * t / Settings.StunTwitchSeconds else 0.12
	local j = twitch * math.sin(clock * 37)
	local j2 = twitch * math.sin(clock * 29 + 1.3)
	pose.Root = CFrame.new(0, -(height - 0.8) * k, (height - 1) * 0.8 * k) * R(1.45 * k, 0, 0.05 * j2)
	pose.Waist = R(0.1 * k + 0.06 * j)
	pose.Neck = R(0.3 * k + 0.12 * j2, 0.15 * j, 0)
	pose.LeftShoulder = R(2.0 * k + 0.25 * j, 0, -0.6 * k)
	pose.RightShoulder = R(1.8 * k - 0.25 * j2, 0, 0.7 * k)
	pose.LeftElbow = R(0.8 * k + 0.35 * j2)
	pose.RightElbow = R(0.7 * k - 0.35 * j)
	pose.LeftWrist = R(0.3 * j)
	pose.RightWrist = R(-0.3 * j2)
	pose.LeftHip = R(0.3 * k + 0.12 * j, 0, -0.15 * k)
	pose.RightHip = R(0.1 * k - 0.12 * j2, 0, 0.2 * k)
	pose.LeftKnee = R(-0.5 * k - 0.15 * math.abs(j))
	pose.RightKnee = R(-0.35 * k - 0.15 * math.abs(j2))
	return pose
end

-- Прячется за укрытием (блок R3): на корточках, спина сгорблена, руки у колен; изредка коротко выглядывает вбок.
local function hidePose(clock: number): Pose
	local pose: Pose = {}
	local peek = math.max(0, math.sin(clock * 0.9)) ^ 3
	pose.Root = CFrame.new(0, -1.2, 0)
	legs(pose, 0, 0, 0, 0, 1.05, 0)
	pose.Waist = R(-0.6 + 0.3 * peek, 0.35 * peek, 0)
	pose.Neck = R(0.35 + 0.2 * peek, 0.7 * peek, 0)
	pose.LeftShoulder = R(0.85, 0, 0.3)
	pose.RightShoulder = R(0.85, 0, -0.3)
	pose.LeftElbow = R(1.45)
	pose.RightElbow = R(1.45)
	return pose
end

-- Фонарик в лицо (блок R3): подпрыгнул и отшатнулся, руки к лицу, дрожит.
local function startledPose(t: number, clock: number): Pose
	local pose: Pose = {}
	local jump = math.sin(math.clamp(t / 0.25, 0, 1) * math.pi) -- короткий подскок в начале
	local shake = math.sin(clock * 40) * 0.05
	pose.Root = CFrame.new(0, 0.35 * jump, 0) * R(0.18 + shake, 0, 0)
	pose.Waist = R(0.25)
	pose.Neck = R(0.2 + shake, 0, 0)
	pose.LeftShoulder = R(2.3, 0, -0.5 + shake)
	pose.RightShoulder = R(2.3, 0, 0.5 - shake)
	pose.LeftElbow = R(1.5)
	pose.RightElbow = R(1.5)
	legs(pose, 0, 0, 0, 0, 0.25, 0)
	return pose
end

-- Сбит подкатом (блок R): падает лицом вниз и барахтается — руки упираются в пол, ноги дёргаются.
-- cuffed (0..1) — сколько нажатий наручников уже было: руки всё дальше за спиной.
local function tackledPose(t: number, clock: number, height: number, cuffed: number): Pose
	local pose: Pose = {}
	local k = smooth(t / Settings.TackleFallSeconds)
	local behind = smooth(cuffed)
	local kick = math.sin(clock * 11)
	local kick2 = math.sin(clock * 9 + 1.7)
	local push = math.sin(clock * 6) * (1 - behind)
	pose.Root = CFrame.new(0, -(height - 0.75) * k, 0) * R(-1.5 * k, 0, 0.05 * push * k)
	pose.Waist = R((0.15 + 0.06 * push) * k)
	pose.Neck = R(0.9 * k, 0.4 * math.sin(clock * 3) * k, 0)
	pose.LeftShoulder = R(lerp(2.4 + 0.25 * push, -0.5, behind) * k, 0, lerp(-0.3, 0.5, behind) * k)
	pose.RightShoulder = R(lerp(2.4 - 0.25 * push, -0.5, behind) * k, 0, lerp(0.3, -0.5, behind) * k)
	pose.LeftElbow = R(lerp(0.6, 1.2, behind) * k)
	pose.RightElbow = R(lerp(0.6, 1.2, behind) * k)
	pose.LeftHip = R((0.1 + 0.25 * kick) * k)
	pose.RightHip = R((0.1 - 0.25 * kick2) * k)
	pose.LeftKnee = R((-0.3 - 0.5 * math.max(0, kick)) * k)
	pose.RightKnee = R((-0.3 - 0.5 * math.max(0, -kick2)) * k)
	pose.LeftAnkle = R(0.5 * k)
	pose.RightAnkle = R(0.5 * k)
	return pose
end

---------------------------------------------------------------- грабители налёта (блок 4)

local Robber = Config.Robber
local shotAt: { [Model]: number } = {} -- когда грабитель выстрелил (руки дёргаются отдачей)

local function bump(t: number, a: number, b: number): number
	if t <= a or t >= b then
		return 0
	end
	return math.sin((t - a) / (b - a) * math.pi)
end

-- Руки, когда целится: автомат — правая у рукояти, левая под цевьём, корпус боком; пистолет — обе вперёд.
local function aimArms(pose: Pose, gun: string, kick: number)
	if gun == "Rifle" then
		pose.Waist = R(0, 0.28, 0)
		pose.Neck = R(0.05, -0.24, 0)
		pose.RightShoulder = R(0.62 + 0.15 * kick, 0.1, 0.42)
		pose.RightElbow = R(1.0 + 0.1 * kick)
		pose.LeftShoulder = R(1.42 + 0.12 * kick, 0, 0.55)
		pose.LeftElbow = R(0.35)
	else
		pose.RightShoulder = R(1.5 + 0.22 * kick, 0, -0.22)
		pose.RightElbow = R(0.08 + 0.2 * kick)
		pose.LeftShoulder = R(1.45 + 0.22 * kick, 0, 0.38)
		pose.LeftElbow = R(0.22)
	end
end

-- Целится и стреляет: боевая стойка, колени чуть согнуты; может идти.
local function aimPose(phase: number, move: number, gun: string, kick: number): Pose
	local pose: Pose = {}
	pose.Root = CFrame.new(0, -0.12, 0)
	legs(pose, phase, move, 0.5, 0.55, 0.14, 0)
	aimArms(pose, gun, kick)
	return pose
end

-- Бежит к укрытию: наклон вперёд, оружие у груди стволом вниз; хватальщик — дубинка в руке.
local function advancePose(phase: number, move: number, gun: string): Pose
	local pose: Pose = {}
	local s = math.sin(phase)
	pose.Root = CFrame.new(0, -0.12 + 0.15 * math.abs(s) * move, 0)
	pose.Waist = R(-0.22, 0.1 * s * move, 0)
	pose.Neck = R(0.18)
	if gun == "Rifle" then
		pose.RightShoulder = R(0.4, 0.1, 0.35)
		pose.RightElbow = R(1.1)
		pose.LeftShoulder = R(1.0, 0, 0.6)
		pose.LeftElbow = R(0.9)
	else
		pose.RightShoulder = R(0.6 + 0.3 * s * move, 0, -0.12)
		pose.RightElbow = R(0.75)
		pose.LeftShoulder = R(-0.7 * s * move, 0, 0.1)
		pose.LeftElbow = R(1.2)
	end
	legs(pose, phase, move, 0.85, 1.0, 0.12, 0)
	return pose
end

-- За укрытием: присел, оружие стволом вверх у груди, голова поворачивается — выглядывает.
local function coverPose(clock: number, gun: string): Pose
	local pose: Pose = {}
	pose.Root = CFrame.new(0, -1.0, 0)
	pose.LeftHip = R(1.2, 0, -0.1)
	pose.RightHip = R(0.85, 0, 0.12)
	pose.LeftKnee = R(-2.1)
	pose.RightKnee = R(-1.75)
	pose.LeftAnkle = R(0.9)
	pose.RightAnkle = R(0.85)
	pose.Waist = R(-0.35, 0.15 * math.sin(clock * 0.7), 0)
	pose.Neck = R(0.35, 0.5 * math.sin(clock * 1.1), 0)
	if gun == "Rifle" then
		pose.RightShoulder = R(0.35, 0, 0.3)
		pose.RightElbow = R(1.7)
		pose.LeftShoulder = R(0.9, 0, 0.5)
		pose.LeftElbow = R(1.4)
	else
		pose.RightShoulder = R(0.45, 0, 0.1)
		pose.RightElbow = R(1.85)
		pose.LeftShoulder = R(0.6, 0, 0.3)
		pose.LeftElbow = R(1.5)
	end
	return pose
end

-- Бросок шашки: замах правой рукой назад и вверх с поворотом корпуса, бросок вперёд, рука по инерции вниз.
local function throwPose(t: number): Pose
	local pose: Pose = {}
	local p = t / Robber.SmokeThrowSeconds
	local shoulder, spread, elbow, twist, bend
	if p < 0.55 then
		local k = smooth(p / 0.55)
		shoulder, spread, elbow, twist, bend = lerp(0.3, 2.7, k), lerp(0, 0.45, k), lerp(0.5, 1.6, k), lerp(0, -0.5, k), lerp(0, 0.1, k)
	else
		local k = smooth((p - 0.55) / 0.2)
		shoulder, spread, elbow, twist, bend = lerp(2.7, 0.9, k), lerp(0.45, -0.2, k), lerp(1.6, 0.2, k), lerp(-0.5, 0.4, k), lerp(0.1, -0.35, k)
	end
	pose.Root = CFrame.new(0, -0.1, 0)
	pose.Waist = R(bend, twist, 0)
	pose.Neck = R(0.1, -twist * 0.5, 0)
	pose.RightShoulder = R(shoulder, 0, spread)
	pose.RightElbow = R(elbow)
	pose.LeftShoulder = R(1.2, 0, 0.25)
	pose.LeftElbow = R(0.5)
	pose.LeftHip = R(0.35)
	pose.LeftKnee = R(-0.35)
	pose.RightHip = R(-0.2)
	pose.RightKnee = R(-0.3)
	return pose
end

-- Удар: хватальщик — дубинкой сверху наискосок; стрелок — прикладом вперёд с выпадом.
local function strikePose(t: number, gun: string): Pose
	local pose: Pose = {}
	local windup = Robber.BatonWindup
	local strike = 0.15
	local recover = math.max(0.1, Robber.BatonSeconds - windup - strike)
	local k1 = smooth(t / windup)
	local k2 = smooth((t - windup) / strike)
	local k3 = smooth((t - windup - strike) / recover)
	pose.LeftHip = R(0.4, 0, -0.1)
	pose.LeftKnee = R(-0.45)
	pose.RightHip = R(-0.15, 0, 0.12)
	pose.RightKnee = R(-0.3)
	if gun == "" then
		local arm, elbow, twist
		if t < windup then
			arm, elbow, twist = lerp(0.5, 2.9, k1), lerp(0.9, 1.2, k1), lerp(0, -0.4, k1)
		elseif t < windup + strike then
			arm, elbow, twist = lerp(2.9, 0.8, k2), lerp(1.2, 0.15, k2), lerp(-0.4, 0.35, k2)
		else
			arm, elbow, twist = lerp(0.8, 0.5, k3), lerp(0.15, 0.9, k3), lerp(0.35, 0, k3)
		end
		pose.Root = CFrame.new(0, -0.15, 0)
		pose.Waist = R(-0.1, twist, 0)
		pose.Neck = R(0.05, -twist * 0.5, 0)
		pose.RightShoulder = R(arm, 0, 0.4)
		pose.RightElbow = R(elbow)
		pose.LeftShoulder = R(0.8, 0, 0.3)
		pose.LeftElbow = R(1.2)
		return pose
	end
	local thrust
	if t < windup then
		thrust = -k1
	elseif t < windup + strike then
		thrust = lerp(-1, 1, k2)
	else
		thrust = lerp(1, 0, k3)
	end
	local forward = math.max(0, thrust)
	pose.Root = CFrame.new(0, -0.15, -0.4 * forward)
	pose.Waist = R(-0.15 - 0.15 * forward, -0.35 * thrust, 0)
	pose.RightShoulder = R(0.9 + 0.5 * thrust, 0, 0.3)
	pose.RightElbow = R(1.2 - 0.8 * forward)
	pose.LeftShoulder = R(1.1 + 0.4 * thrust, 0, 0.5)
	pose.LeftElbow = R(1.0 - 0.6 * forward)
	return pose
end

-- Сдался: руки высоко вверх, голова опущена, слегка покачивается.
local function surrenderPose(clock: number): Pose
	local pose: Pose = {}
	local sway = math.sin(clock * 1.2)
	pose.Root = R(0, 0, 0.03 * sway)
	pose.Waist = R(0.03)
	pose.Neck = R(-0.3, 0.2 * math.sin(clock * 0.8), 0)
	pose.LeftShoulder = R(2.95, 0, -0.3 - 0.03 * sway)
	pose.RightShoulder = R(2.95, 0, 0.3 + 0.03 * sway)
	pose.LeftElbow = R(0.55)
	pose.RightElbow = R(0.55)
	legs(pose, 0, 0, 0, 0, 0.05, 0)
	return pose
end

-- «Убит»: падает на спину, руки и ноги раскинуты, голова набок (звёздочки — от сервера).
local function knockoutPose(t: number, height: number): Pose
	local pose: Pose = {}
	local k = smooth(t / 0.4)
	pose.Root = CFrame.new(0, -(height - 0.8) * k, (height - 1) * 0.8 * k) * R(1.45 * k, 0, 0.1 * k)
	pose.Waist = R(0.1 * k)
	pose.Neck = R(0.35 * k, 0, 0.45 * k)
	pose.LeftShoulder = R(2.4 * k, 0, -0.9 * k)
	pose.RightShoulder = R(2.2 * k, 0, 0.9 * k)
	pose.LeftElbow = R(0.4 * k)
	pose.RightElbow = R(0.5 * k)
	pose.LeftHip = R(0.4 * k, 0, -0.3 * k)
	pose.RightHip = R(0.2 * k, 0, 0.35 * k)
	pose.LeftKnee = R(-0.4 * k)
	pose.RightKnee = R(-0.3 * k)
	return pose
end

Remotes.get(Remotes.Names.ShotFx).OnClientEvent:Connect(function(shooter)
	if typeof(shooter) == "Instance" and shooter:IsA("Model") then
		shotAt[shooter] = Workspace:GetServerTimeNow()
	end
end)

local NO_TRIP_STATES = {
	[Anim.Arrest] = true,
	[Anim.Tackled] = true,
	[Anim.Hide] = true,
	[Anim.Startled] = true,
	[Anim.Stunned] = true,
	[Anim.Surrender] = true,
	[Anim.Knockout] = true,
	[Anim.Climb] = true,
	[Anim.Rappel] = true,
	[Anim.Cut] = true,
	[Anim.Hold] = true,
	[Anim.Cover] = true,
	[Anim.Throw] = true,
	[Anim.Strike] = true,
	[Anim.Punch] = true,
}

local function poseFor(state: any, t: number, clock: number, phase: number, move: number, height: number, model: Model): Pose
	-- Задел лазерную сетку — 0.6 сек поза «споткнулся» (только вид; скорость/время не меняются)
	if not NO_TRIP_STATES[state] then
		local slowedUntil = model:GetAttribute("SlowedUntil")
		if typeof(slowedUntil) == "number" then
			local trippedAt = slowedUntil - Config.Traps.LaserGrid.SlowSeconds
			local tripT = clock - trippedAt
			if tripT >= 0 and tripT < Settings.LaserTripSeconds then
				return tripPose(tripT, state == Anim.Carry, model:GetAttribute(GameState.ThiefAttr.CarrySmall) == true)
			end
		end
	end

	local gunValue = model:GetAttribute("RobberGun")
	local gun = if typeof(gunValue) == "string" then gunValue else ""
	if state == Anim.Stunned then
		return stunnedPose(t, clock, height)
	elseif state == Anim.Hide then
		return hidePose(clock)
	elseif state == Anim.Startled then
		return startledPose(t, clock)
	elseif state == Anim.Tackled then
		local taps = tonumber(model:GetAttribute(GameState.ThiefAttr.CuffTaps)) or 0
		return tackledPose(t, clock, height, math.clamp(taps / Config.Catch.CuffTaps, 0, 1))
	elseif state == Anim.Aim then
		return aimPose(phase, move, gun, bump(clock - (shotAt[model] or 0), 0, 0.12))
	elseif state == Anim.Advance then
		return advancePose(phase, move, gun)
	elseif state == Anim.Cover then
		return coverPose(clock, gun)
	elseif state == Anim.Throw then
		return throwPose(t)
	elseif state == Anim.Strike then
		return strikePose(t, gun)
	elseif state == Anim.Surrender then
		return surrenderPose(clock)
	elseif state == Anim.Knockout then
		return knockoutPose(t, height)
	elseif state == TouristAnim.Stroll then
		return strollPose(clock, phase, move)
	elseif state == TouristAnim.Admire then
		return admirePose(clock)
	elseif state == TouristAnim.Photo then
		return photoPose(clock)
	elseif state == TouristAnim.Sit then
		return sitPose(clock)
	elseif state == TouristAnim.Point then
		return pointPose(clock)
	elseif state == TouristAnim.Skip then
		return skipPose(clock, phase, move)
	elseif state == Anim.Idle then
		return idlePose(clock)
	elseif state == Anim.Run then
		return runPose(clock, phase, move)
	elseif state == Anim.Carry then
		if model:GetAttribute(GameState.ThiefAttr.CarrySmall) == true then
			return carrySmallPose(phase, move)
		end
		return carryPose(phase, move)
	elseif state == Anim.Steal then
		return stealPose(t)
	elseif state == Anim.Arrest then
		return arrestPose(t)
	elseif state == Anim.Kick then
		return kickPose(t)
	elseif state == Anim.Hold then
		return holdPose(clock)
	elseif state == Anim.Stomp then
		return stompPose(clock, phase, move)
	elseif state == Anim.Punch then
		return punchPose(t)
	elseif state == Anim.Smash then
		return smashPose(t)
	elseif state == Anim.Prowl then
		return prowlPose(clock, phase, move)
	elseif state == Anim.Climb then
		return climbPose(clock)
	elseif state == Anim.Rappel then
		return rappelPose(clock)
	elseif state == Anim.Cut then
		return cutPose(clock)
	elseif state == Anim.Work then
		return workPose(clock)
	elseif state == Anim.Patrol then
		return patrolPose(clock, phase, move)
	end
	return sneakPose(clock, phase, move)
end

local NO_BREATH_STATES: { [string]: boolean } = {
	[Anim.Stunned] = true,
	[Anim.Tackled] = true,
	[Anim.Startled] = true,
	[Anim.Knockout] = true,
	[Anim.Arrest] = true,
	[Anim.Punch] = true,
	[Anim.Strike] = true,
	[Anim.Throw] = true,
	[Anim.Kick] = true,
	[Anim.Smash] = true,
	[Anim.Climb] = true,
	[Anim.Rappel] = true,
	[Anim.Cut] = true,
	[Anim.Work] = true,
}

local STATIONARY_BREATH_STATES: { [string]: boolean } = {
	[Anim.Idle] = true,
	[Anim.Hold] = true,
	[Anim.Cover] = true,
	[Anim.Surrender] = true,
	[Anim.Steal] = true,
	[TouristAnim.Admire] = true,
	[TouristAnim.Photo] = true,
	[TouristAnim.Sit] = true,
	[TouristAnim.Point] = true,
}

local NO_TURN_LEAD_STATES: { [string]: boolean } = {
	[Anim.Aim] = true,
	[Anim.Stunned] = true,
	[Anim.Tackled] = true,
	[Anim.Hide] = true,
	[Anim.Startled] = true,
	[Anim.Knockout] = true,
	[Anim.Arrest] = true,
	[Anim.Punch] = true,
	[Anim.Strike] = true,
	[Anim.Throw] = true,
	[Anim.Kick] = true,
	[Anim.Smash] = true,
	[Anim.Climb] = true,
	[Anim.Rappel] = true,
	[Anim.Cut] = true,
	[Anim.Work] = true,
	[Anim.Hold] = true,
	[Anim.Cover] = true,
	[Anim.Surrender] = true,
	[Anim.Steal] = true,
	[TouristAnim.Sit] = true,
}

local function yawOf(cf: CFrame): number
	local look = cf.LookVector
	return math.atan2(-look.X, -look.Z)
end

local function applyBreathing(pose: Pose, state: any, move: number, clock: number, offset: number)
	if typeof(state) == "string" and NO_BREATH_STATES[state] then
		return
	end
	local weight = if typeof(state) == "string" and STATIONARY_BREATH_STATES[state] then 1 else 1 - move
	if weight <= 0.01 then
		return
	end
	local b = math.sin(clock * Settings.BreathSpeed + offset) * weight
	local chest = Settings.BreathChest * b
	local arm = Settings.BreathArm * b
	pose.Waist = (pose.Waist or CFrame.identity) * R(chest)
	pose.LeftShoulder = (pose.LeftShoulder or CFrame.identity) * R(arm, 0, -arm * 0.5)
	pose.RightShoulder = (pose.RightShoulder or CFrame.identity) * R(arm, 0, arm * 0.5)
end

local function applyTurnLead(pose: Pose, state: any, lead: number)
	if math.abs(lead) < 0.002 or (typeof(state) == "string" and NO_TURN_LEAD_STATES[state]) then
		return
	end
	-- Голова и плечи поворачиваются к цели/направлению движения чуть раньше таза и ног
	pose.Root = (pose.Root or CFrame.identity) * R(0, -lead * 0.22, 0)
	pose.Waist = (pose.Waist or CFrame.identity) * R(0, lead * 0.52, 0)
	pose.Neck = (pose.Neck or CFrame.identity) * R(0, lead * 0.55, 0)
end

---------------------------------------------------------------- воры в мире

local function findJoints(model: Model): ({ [string]: Joint }, number)
	local motors: { [string]: Joint } = {}
	local count = 0
	for _, descendant in model:GetDescendants() do
		if (descendant:IsA("Motor6D") or descendant:IsA("AnimationConstraint")) and table.find(JOINTS, descendant.Name) then
			if not motors[descendant.Name] then
				count += 1
			end
			motors[descendant.Name] = descendant :: any
		end
	end
	return motors, count
end

local function register(model: Instance)
	if not model:IsA("Model") or rigs[model] then
		return
	end
	local root = model:WaitForChild("HumanoidRootPart", 10)
	if not (root and root:IsA("BasePart")) or not model.Parent then
		return
	end
	local motors, count = findJoints(model)
	nextBreathSeed += 1
	rigs[model] = {
		root = root,
		motors = motors,
		jointCount = count,
		current = {},
		phase = 0,
		speed = 0,
		lastYaw = yawOf(root.CFrame),
		turnLead = 0,
		breathOffset = (nextBreathSeed * 1.618) % (math.pi * 2),
		lastUpdate = Workspace:GetServerTimeNow(),
	}
end

local function step(dt: number)
	local camera = Workspace.CurrentCamera
	local cameraPosition = if camera then camera.CFrame.Position else Vector3.zero
	local clock = Workspace:GetServerTimeNow()
	local clampedDt = math.min(dt, 0.1)
	for model, rig in rigs do
		if not model.Parent then
			rigs[model] = nil
			shotAt[model] = nil
			continue
		end
		local position = rig.root.Position
		local dist = (position - cameraPosition).Magnitude
		if dist > Settings.CullDistance then
			rig.lastUpdate = clock
			continue
		end

		local stepDt = clampedDt
		if dist > Settings.LodDistance then
			local elapsed = clock - rig.lastUpdate
			if elapsed < Settings.LodInterval then
				-- На пропущенных кадрах держим последнюю позу, чтобы встроенный Animator не сбросил Transform
				for name, motor in rig.motors do
					if motor.Parent then
						local cached = rig.current[name]
						if cached then
							motor.Transform = cached
						end
					end
				end
				continue
			end
			stepDt = math.clamp(elapsed, 0.001, 0.25)
		end
		rig.lastUpdate = clock

		-- Фаза шага растёт от реальной горизонтальной скорости AssemblyLinearVelocity
		local vel = rig.root.AssemblyLinearVelocity
		local horizVel = Vector3.new(vel.X, 0, vel.Z)
		local horizSpeed = horizVel.Magnitude
		if horizSpeed < 0.15 then
			horizSpeed = 0
		end
		rig.speed += (horizSpeed - rig.speed) * math.min(1, stepDt * 8)

		local state = model:GetAttribute(NpcAttr.AnimState)
		local startedAt = model:GetAttribute(NpcAttr.AnimStateAt)
		local t = if typeof(startedAt) == "number" then math.max(0, clock - startedAt) else 0
		local stride = if state == Anim.Sneak then Settings.SneakStride
			elseif state == TouristAnim.Stroll then Settings.StrollStride
			elseif state == TouristAnim.Skip then Settings.SkipStride
			elseif state == Anim.Stomp then Settings.StompStride
			elseif state == Anim.Prowl then Settings.ProwlStride
			elseif state == Anim.Patrol then Settings.PatrolStride
			else Settings.RunStride
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		local height = (if humanoid then humanoid.HipHeight else 2) + rig.root.Size.Y / 2
		local scaleFactor = 3.0 / math.max(1.2, height)
		rig.phase = (rig.phase + horizSpeed * stepDt * stride * scaleFactor) % (math.pi * 2)
		local move = math.clamp(rig.speed / 6, 0, 1)

		local currentYaw = yawOf(rig.root.CFrame)
		local deltaYaw = (currentYaw - rig.lastYaw + math.pi) % (2 * math.pi) - math.pi
		rig.lastYaw = currentYaw
		local yawRate = if stepDt > 0.0001 then deltaYaw / stepDt else 0
		local targetLead = 0
		if not (typeof(state) == "string" and NO_TURN_LEAD_STATES[state]) then
			local dirLead = 0
			if horizSpeed > 0.5 then
				local localVel = rig.root.CFrame:VectorToObjectSpace(horizVel)
				local velYawOffset = math.atan2(-localVel.X, -localVel.Z)
				if math.abs(velYawOffset) < 2.4 then
					dirLead = math.clamp(velYawOffset, -Settings.TurnLeadMax, Settings.TurnLeadMax)
				end
			end
			local rateLead = math.clamp(yawRate * Settings.TurnLeadRateScale, -0.55, 0.55)
			targetLead = math.clamp(dirLead * 0.65 + rateLead, -Settings.TurnLeadMax, Settings.TurnLeadMax)
		end
		rig.turnLead += (targetLead - rig.turnLead) * (1 - math.exp(-stepDt * Settings.TurnLeadSpeed))

		local target = poseFor(state, t, clock, rig.phase, move, height, model)
		applyTurnLead(target, state, rig.turnLead)
		applyBreathing(target, state, move, clock, rig.breathOffset)

		-- Суставы догружаются по сети уже после появления вора (а Roblox может их пересобрать) — ищем заново
		local stale = rig.jointCount < #JOINTS
		if not stale then
			for _, motor in rig.motors do
				if not motor.Parent then
					stale = true
					break
				end
			end
		end
		if stale then
			rig.motors, rig.jointCount = findJoints(model)
		end
		local blend = 1 - math.exp(-stepDt * Settings.BlendSpeed)
		for name, motor in rig.motors do
			local current = (rig.current[name] or CFrame.identity):Lerp(target[name] or CFrame.identity, blend)
			rig.current[name] = current
			motor.Transform = current
		end
	end
end

-- Следим за папками с ворами и туристами
for _, folderName in { MapSchema.Thieves, MapSchema.Tourists } do
	local folder = Workspace:WaitForChild(folderName)
	folder.ChildAdded:Connect(function(child)
		task.spawn(register, child)
	end)
	folder.ChildRemoved:Connect(function(child)
		if child:IsA("Model") then
			rigs[child] = nil
			shotAt[child] = nil
		end
	end)
	for _, child in folder:GetChildren() do
		task.spawn(register, child)
	end
end

-- Позу пишем последней перед отрисовкой кадра: иначе встроенный Animator может перезаписать её
-- (порядок обработчиков одного события зависит от того, кто подключился раньше)
RunService:BindToRenderStep("NpcAnimator", Enum.RenderPriority.Last.Value, step)
