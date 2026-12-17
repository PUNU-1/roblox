--!strict
-- Единый список всех RemoteEvent.
-- Сервер создаёт их при первом require, клиент ждёт появления.
-- Аргументы от клиента сервер ВСЕГДА проверяет сам: клиенту не доверяем.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "Remotes"

local Remotes = {}

local NAMES: { [string]: string } = {
	-- клиент -> сервер
	SetRole = "SetRole", -- (role: string) выбор класса в лобби (карточки или клавиши 1–9), блок 5, этап 9 S5
	RequestCameras = "RequestCameras", -- (open: boolean) открыть/закрыть телефон или пульт
	MarkThief = "MarkThief", -- (thief: Model) метка оператора на вора
	QuickPhrase = "QuickPhrase", -- (index: number) готовая фраза
	VoteCast = "VoteCast", -- (voteId: number, yes: boolean) голос за опоздавшего
	-- блок 4: оружие (всё проверяет WeaponService)
	Equip = "Equip", -- (slot: number) 1 — основное, 2 — пистолет, 3 — шокер, 4 — аптечка; то же место ещё раз — убрать
	Fire = "Fire", -- (weapon: string, origin: Vector3, direction: Vector3) выстрел: только направление, луч пускает сервер
	Reload = "Reload", -- () перезарядить оружие в руках
	UseMedkit = "UseMedkit", -- () аптечка в руках — лечиться
	SetStance = "SetStance", -- (crouch: boolean, lean: number) присед и наклон
	AdminCommand = "AdminCommand", -- (command: string) админка владельца; сервер проверяет UserId (Config.Admin.UserIds)
	SetAim = "SetAim", -- (pitch: number) наклон взгляда вверх-вниз (радианы) для рук с оружием у других; не чаще Stance.AimSendRate в сек
	-- блок 5, этап 9 S5: умения классов (всё проверяет AbilityService)
	UseAbility = "UseAbility", -- (name: string, arg: any?) "Dash" / "SprintPlus" / "Sensor" / "Mark" (lookDir) / "Safe"
	-- блок 6: хаб и конец забега
	-- Фургоны хаба (этап 11, U3): касание барьера — окно; создатель настраивает, остальные входят
	VanSelect = "VanSelect",
	VanCancel = "VanCancel",
	VanOpen = "VanOpen", -- сервер → клиент: (index: number, save: { night: number, difficulty: string }?) открыть окно фургона
	VanConfigure = "VanConfigure", -- (index: number, seats: number, access: string, difficulty: string, mode: string) создать команду
	VanJoin = "VanJoin", -- (index: number) войти в чужой фургон
	VanLeave = "VanLeave", -- () выйти из своего фургона
	VanStart = "VanStart", -- () создатель: ехать сейчас
	GameOverChoice = "GameOverChoice", -- (choice: string) музей, конец забега: "PlayAgain" | "Lobby"
	RangeShot = "RangeShot", -- (target: number) хаб, тир (этап 8, блок P): попал в мишень с этим номером; сервер проверяет, что стреляешь ты и мишень поднята
	-- этап 4, блок 1: магазин классов в хабе
	BuyClass = "BuyClass", -- (role: string) купить класс за алмазы; сервер проверяет класс, цену и алмазы
	-- этап 4, блок 1b: окно магазина в музее
	ShopBuy = "ShopBuy", -- (category: string, id: string) купить товар из окна; сервер проверяет товар, фазу, деньги, зал
	-- этап 5, блок A: ежедневные подарки в хабе
	ClaimGift = "ClaimGift", -- () забрать подарок дня; сервер сам проверяет день и серию по сохранённым данным
	-- этап 5, блок C: обучение
	SetTutorial = "SetTutorial", -- (on: boolean) включить / выключить обучение навсегда (профиль); хаб и музей
	-- этап 6, блок H2: сундук после ночи
	-- этап 6, блок J1: меню настроек (профиль)
	SaveSettings = "SaveSettings", -- (music: number, effects: number, sensitivity: number, lowGraphics: boolean)
	-- этап 9, S4: промокоды в хабе
	RedeemCode = "RedeemCode", -- (code: string) ввести промокод; сервер проверяет длину, частоту, срок и профиль
	-- этап 9, S7: скины за алмазы в хабе
	BuySkin = "BuySkin", -- (category: string, skinId: string) купить скин за алмазы; сервер проверяет цену, баланс и профиль
	EquipSkin = "EquipSkin", -- (category: string, skinId: string) надеть купленный скин (или "" для снятия значка)
	-- этап 9, S8: покупки за Robux в хабе (STORE)
	RequestRobuxPurchase = "RequestRobuxPurchase", -- (kind: string, id: string) открыть окно покупки Roblox после проверки сервера
	-- этап 7, L1: фонарик (решение 91)
	SetFlashlight = "SetFlashlight", -- (on: boolean) включить или выключить фонарик ночью
	-- этап 7, M1: голосование за сложность в круге START SHIFT (решение 92)
	-- этап 9, S9: престиж в хабе (решение 112)
	RequestPrestige = "RequestPrestige", -- () сбросить уровень/опыт на 30+ уровне ради звезды P1..P10
	-- блок R: поимка (всё проверяет CatchService)
	Catch = "Catch", -- (action: string, target: Model) "Tackle" — подкат к вору, "Cuff" — одно нажатие наручников
	LockGate = "LockGate", -- (gate: string) опустить решётку из вида камер (GateService проверяет фазу, камеры, лимит)
	DayReady = "DayReady", -- () готов к ночи / пропустить ожидание днём

	-- сервер -> клиенты
	PhraseShown = "PhraseShown", -- (userId: number, index: number)
	Contract = "Contract",
	Banner = "Banner", -- (text: string, kind: string) крупная надпись вверху экрана
	NightResults = "NightResults", -- (results: table) экран итога
	VoteRequest = "VoteRequest", -- (voteId: number, name: string, seconds: number) пустить ли опоздавшего
	Hurt = "Hurt", -- (from: Vector3?, amount: number) охранника ранили: с какой стороны вспыхнуть краю экрана
	ShotFx = "ShotFx", -- (shooter: Instance, weapon: string, origin: Vector3, ends: { Vector3 }, hits: { boolean }) выстрел для картинки
	ShopResult = "ShopResult", -- (ok: boolean, role: string, message: string) ответ на BuyClass
	ShopReply = "ShopReply", -- (kind: string, category: string, id: string, text: string) ответ на ShopBuy, kind — GameState.ShopReply
	GiftResult = "GiftResult", -- (ok: boolean, reward: number, day: number, message: string) ответ на ClaimGift
	CodeResult = "CodeResult", -- (ok: boolean, reward: number, message: string) ответ на RedeemCode
	SkinResult = "SkinResult", -- (ok: boolean, action: string, category: string, skinId: string, message: string) ответ на BuySkin / EquipSkin
	StoreResult = "StoreResult", -- (ok: boolean, kind: string, id: string, message: string) ответ на RequestRobuxPurchase / ProcessReceipt
	PrestigeResult = "PrestigeResult", -- (ok: boolean, prestige: number, diamonds: number, message: string) ответ на RequestPrestige
	HitConfirm = "HitConfirm", -- (kind: string) стрелку: попал ("hit"), в голову ("head"), грабитель упал ("ko"), шокер ("stun")
	-- этап 6, блок H1: прогресс (хаб и музей). kind: "LevelUp" (level, rank: string — "" если звание прежнее, diamonds),
	-- "Quest" (text, reward), "Badge" (title);
	-- этап 6, блок H2: "Card" (title, group: "Thief" | "Exhibit") — новая карточка коллекции,
	-- "Collection" (name: "thieves" | "exhibits", diamonds) — собрана вся коллекция;
	-- этап 9, S6: "InviteReward" (diamonds) — приглашённый друг впервые зашёл по ссылке;
	-- этап 9, S9: "Prestige" (prestige, diamonds) — получена новая звезда престижа;
	-- этап 9, S10: "WeeklyQuest" (text, reward) — выполнено задание недели
	ProgressEvent = "ProgressEvent",
	-- блок R: поимка — тому, кто ловил: "Hit" (подкат попал), "Miss" (промах), "Bounce" (Громила оттолкнул),
	-- "Arrest" (value — серия: 1, 2, 3…)
	CatchFx = "CatchFx", -- (kind: string, target: Instance?, value: number?)
}
Remotes.Names = NAMES

local folder: Folder
if RunService:IsServer() then
	local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if existing and existing:IsA("Folder") then
		folder = existing
	else
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = ReplicatedStorage
	end
	for _, name in NAMES do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
	end
else
	folder = ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
end

function Remotes.get(name: string): RemoteEvent
	local remote = folder:WaitForChild(name, 30)
	assert(remote and remote:IsA("RemoteEvent"), "Нет такого RemoteEvent: " .. name)
	return remote
end

return Remotes
