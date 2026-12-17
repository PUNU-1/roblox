-- Пиксельные иконки, нарисованные кодом (этап 5, блок A, решение 75). Общий модуль: хаб, обучение в музее (блок C),
-- кнопки музея — в блоке D.
--
-- Иконка — строки-картинка и палитра: каждая буква — клетка своего цвета, точка — пусто.
--   { rows = { "..KK..", ".KooK.", ... }, palette = { K = "1E1E2E", o = "F2C14E" } }
-- Модуль строит Frame из квадратиков без сглаживания (BorderSizePixel = 0). Соседние клетки одного цвета в строке
-- склеиваются в одну полоску — так Frame в несколько раз меньше. Клетки ставятся долями размера (Scale), поэтому
-- иконка занимает весь Frame, который ей дали: дай ему размер «число клеток × целое число пикселей» —
-- и клетки будут ровными (PixelIcon.size). Тень — та же иконка чёрным на 1 клетку вниз-вправо.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Theme = require(script.Parent:WaitForChild("Theme"))

-- Музей — реалистичный стиль (иконки-картинки, скруглённые рамки), хаб — пиксельный (Theme.Realistic)
local Realistic: boolean = Theme.Realistic
local Real = Config.PixelUI.Real
local TicketArt = require(script.Parent:WaitForChild("TicketArt"))
local realImage: (name: string) -> (string?, number)
local imageLayer: (root: Frame, name: string, image: string, rotation: number, zIndex: number) -> ImageLabel
local realDot: (root: Frame, zIndex: number) -> ()

local PixelIcon = {}
PixelIcon.Realistic = Realistic

export type Icon = {
	rows: { string },
	palette: { [string]: string }, -- буква -> цвет в hex
}

-- Общие цвета
local OUTLINE = "0C152D"
local WHITE = "FFFFFF"
local GOLD = "F2C14E"
local GOLD_LIGHT = "FFE08A"
local GOLD_DARK = "B8862B"

local Icons: { [string]: Icon } = {}

-- Магазин: сумка с ручкой и белым ярлыком
Icons.Shop = {
	rows = {
		"................",
		".....KKKKKK.....",
		"....KK....KK....",
		"....K......K....",
		"....K......K....",
		"..KKKKKKKKKKKK..",
		"..KhhhhhhhhhhK..",
		"..KhoooooooodK..",
		"..KhoowwwwoodK..",
		"..KhoowwwwoodK..",
		"..KhoooooooodK..",
		"..KhoooooooodK..",
		"..KddddddddddK..",
		"..KKKKKKKKKKKK..",
		"................",
		"................",
	},
	palette = { K = OUTLINE, h = GOLD_LIGHT, o = GOLD, d = GOLD_DARK, w = WHITE },
}

-- Классы: щит со звездой
Icons.Classes = {
	rows = {
		"................",
		"..KKKKKKKKKKKK..",
		"..KlbbbbbbbbbK..",
		"..KlbbbYYbbbbK..",
		"..KlbbbYYbbbbK..",
		"..KlYYYYYYYYbK..",
		"..KlbYYYYYYbbK..",
		"..KlbbYYYYbbbK..",
		"..KlbYYbbYYbbK..",
		"..KlYYbbbbYYbK..",
		"...KlbbbbbbbK...",
		"....KlbbbbbK....",
		".....KlbbbK.....",
		"......KlbK......",
		".......KK.......",
		"................",
	},
	palette = { K = OUTLINE, b = "3B6FD8", l = "6E9BF0", Y = GOLD },
}

-- Как играть: книжка со знаком «?»
Icons.HowToPlay = {
	rows = {
		"................",
		"..KKKKKKKKKKKKK.",
		"..KdggggggggggK.",
		"..KdgggwwwwgggK.",
		"..KdggwwggwwggK.",
		"..KdggggggwwggK.",
		"..KdgggggwwgggK.",
		"..KdggggwwggggK.",
		"..KdggggwwggggK.",
		"..KdggggggggggK.",
		"..KdggggwwggggK.",
		"..KdggggggggggK.",
		"..KKKKKKKKKKKKK.",
		"..KpppppppppppK.",
		"..KKKKKKKKKKKKK.",
		"................",
	},
	palette = { K = OUTLINE, g = "2FA39E", d = "1E7471", w = WHITE, p = "F1E6CC" },
}

-- Подарок: коробка с бантом
Icons.Gift = {
	rows = {
		"................",
		"....KK....KK....",
		"...KrrK..KrrK...",
		"...KrrrKKrrrK...",
		".KKKKKKKKKKKKKK.",
		".KbbbbbrrbbbbbK.",
		".KKKKKKKKKKKKKK.",
		"..KbbbbrrbbbbK..",
		"..KbbbbrrbbbbK..",
		"..KbbbbrrbbbbK..",
		"..KbbbbrrbbbbK..",
		"..KbbbbrrbbbbK..",
		"..KddddrrddddK..",
		"..KKKKKKKKKKKK..",
		"................",
		"................",
	},
	palette = { K = OUTLINE, b = "D8434A", d = "A02C33", r = GOLD },
}

-- Группа: три человечка
Icons.Group = {
	rows = {
		"................",
		"................",
		"......KKKK......",
		".....KssssK.....",
		"..KK.KssssK.KK..",
		".KssKKssssKKssK.",
		".KssK.KKKK.KssK.",
		"..KK.KbbbbK.KK..",
		".KccKbbbbbbKccK.",
		"KccKbbbbbbbbKccK",
		"KccKbbbbbbbbKccK",
		"KccKbbbbbbbbKccK",
		"KKKKKKKKKKKKKKKK",
		"................",
		"................",
		"................",
	},
	palette = { K = OUTLINE, s = "F5C9A0", b = "3BC6C1", c = "8E5BC2" },
}

-- Избранное: звезда
Icons.Favorite = {
	rows = {
		"................",
		".......KK.......",
		"......KhYK......",
		"......KhYK......",
		".....KhYYYK.....",
		"KKKKKKhYYYKKKKKK",
		"KhhhhhhYYYYYYYYK",
		".KhYYYYYYYYYYYK.",
		"..KYYYYYYYYYdK..",
		"...KYYYYYYYdK...",
		"...KYYYYYYYdK...",
		"..KYYYYKKYYYdK..",
		"..KYYYK..KYYdK..",
		".KYYK......KdYK.",
		".KKK........KKK.",
		"................",
	},
	palette = { K = OUTLINE, Y = GOLD, h = GOLD_LIGHT, d = GOLD_DARK },
}

-- Алмаз
Icons.Diamond = {
	rows = {
		"................",
		"................",
		"....KKKKKKKK....",
		"...KhhwhhhhcK...",
		"..KhhwhhhhcccK..",
		".KKKKKKKKKKKKKK.",
		".KhhhhhcccccddK.",
		"..KhhhhcccccdK..",
		"...KhhhccccdK...",
		"....KhhcccdK....",
		".....KhccdK.....",
		"......KcdK......",
		".......KK.......",
		"................",
		"................",
		"................",
	},
	palette = { K = OUTLINE, h = "BDF4FF", c = "6FE3FF", d = "2FA8D0", w = WHITE },
}

-- Закрыть: крестик
Icons.Close = {
	rows = {
		"................",
		".KKK........KKK.",
		".KrrK......KrrK.",
		".KrrrK....KrrrK.",
		"..KrrrK..KrrrK..",
		"...KrrrKKrrrK...",
		"....KrrrrrrK....",
		".....KrrrrK.....",
		".....KrrrrK.....",
		"....KrrrrrrK....",
		"...KrrrKKrrrK...",
		"..KrrrK..KrrrK..",
		".KrrrK....KrrrK.",
		".KrrK......KrrK.",
		".KKK........KKK.",
		"................",
	},
	palette = { K = OUTLINE, r = "F05A5A" },
}

-- Галочка (забранный подарок)
Icons.Check = {
	rows = {
		"................",
		"................",
		"................",
		"............KKK.",
		"...........KggK.",
		"..........KggK..",
		".KKK.....KggK...",
		".KggK...KggK....",
		"..KggK.KggK.....",
		"...KggKggK......",
		"....KgggK.......",
		".....KgK........",
		"......K.........",
		"................",
		"................",
		"................",
	},
	palette = { K = OUTLINE, g = "5BE07D" },
}

-- Стрелка вправо (страницы «Как играть»); влево — она же отражённая
Icons.ArrowRight = {
	rows = {
		"................",
		"................",
		".....KK.........",
		".....KwK........",
		".....KwwK.......",
		".....KwwwK......",
		".....KwwwwK.....",
		".....KwwwwwK....",
		".....KwwwwwK....",
		".....KwwwwK.....",
		".....KwwwK......",
		".....KwwK.......",
		".....KwK........",
		".....KK.........",
		"................",
		"................",
	},
	palette = { K = OUTLINE, w = WHITE },
}

-- Красная точка-уведомление 8 × 8
Icons.Dot = {
	rows = {
		"..KKKK..",
		".KrrrrK.",
		"KrwrrrrK",
		"KrrrrrrK",
		"KrrrrrrK",
		"KrrrrrrK",
		".KrrrrK.",
		"..KKKK..",
	},
	palette = { K = OUTLINE, r = "F03C3C", w = "FFB0B0" },
}

-- Для картинок «Как играть»: солнце, луна, картина, вор, клавиша F
Icons.Sun = {
	rows = {
		".......YY.......",
		"..Y....YY....Y..",
		"...Y........Y...",
		"......KKKK......",
		".....KhoooK.....",
		"....KhoooooK....",
		"YY..KooooooK..YY",
		"YY..KooooooK..YY",
		"....KoooooodK...",
		".....KoooodK....",
		"......KKKK......",
		"...Y........Y...",
		"..Y....YY....Y..",
		".......YY.......",
		"................",
		"................",
	},
	palette = { K = OUTLINE, Y = GOLD, o = "FFD23F", h = "FFF2A8", d = "E0A020" },
}

Icons.Moon = {
	rows = {
		"................",
		".....KKKK....w..",
		"...KKmmK........",
		"..KmmmK.........",
		".KmmmK......w...",
		".KmmK...........",
		"KmmmK...........",
		"KmmmK...........",
		"KmmmK.........K.",
		"KmmmmK.......KK.",
		".KmmmmKK...KKmK.",
		".KmmmmmmKKKmmK..",
		"..KKmmmmmmmmK...",
		"....KKKKKKKK....",
		"................",
		"................",
	},
	palette = { K = OUTLINE, m = "E8E2C8", w = WHITE },
}

Icons.Painting = {
	rows = {
		"................",
		".KKKKKKKKKKKKKK.",
		".KYYYYYYYYYYYYK.",
		".KYKKKKKKKKKKYK.",
		".KYKggggggggKYK.",
		".KYKgggKKgggKYK.",
		".KYKggKssKggKYK.",
		".KYKggKssKggKYK.",
		".KYKgggKKgggKYK.",
		".KYKggKbbKggKYK.",
		".KYKgKbbbbKgKYK.",
		".KYKKbbbbbbKKYK.",
		".KYKKKKKKKKKKYK.",
		".KYYYYYYYYYYYYK.",
		".KKKKKKKKKKKKKK.",
		"................",
	},
	palette = { K = OUTLINE, Y = GOLD, g = "6E8C5A", s = "E8B888", b = "4A3A2A" },
}

Icons.Thief = {
	rows = {
		"................",
		".....KKKKKK.....",
		"....KddddddK....",
		"...KddddddddK...",
		"...KKKKKKKKKK...",
		"...KssssssssK...",
		"...KKKKKKKKKK...",
		"...KKwKKKKwKK...",
		"...KKKKKKKKKK...",
		"...KssssssssK...",
		"....KssKKssK....",
		".....KssssK.....",
		"......KKKK......",
		"...KccccccccK...",
		"..KccccccccccK..",
		"..KKKKKKKKKKKK..",
	},
	palette = { K = OUTLINE, d = "3A3A4A", s = "E0A878", w = WHITE, c = "5A5A6E" },
}

Icons.KeyF = {
	rows = {
		"................",
		".KKKKKKKKKKKKKK.",
		".KwwwwwwwwwwwwK.",
		".KwwwKKKKKKwwwK.",
		".KwwwKKKKKKwwwK.",
		".KwwwKKwwwwwwwK.",
		".KwwwKKwwwwwwwK.",
		".KwwwKKKKKwwwwK.",
		".KwwwKKKKKwwwwK.",
		".KwwwKKwwwwwwwK.",
		".KwwwKKwwwwwwwK.",
		".KwwwKKwwwwwwwK.",
		".KggggggggggggK.",
		".KKKKKKKKKKKKKK.",
		"................",
		"................",
	},
	palette = { K = OUTLINE, w = "F1E6CC", g = "A89C84" },
}

-- Отражённая по горизонтали иконка
local function mirror(icon: Icon): Icon
	local rows = {}
	for index, row in icon.rows do
		rows[index] = string.reverse(row)
	end
	return { rows = rows, palette = icon.palette }
end

Icons.ArrowLeft = mirror(Icons.ArrowRight)

-- Этап 5, блок C (обучение): большая стрелка вниз над целью, телефон оператора, датчик техника
Icons.ArrowDown = {
	rows = {
		".....KKKKKK.....",
		".....KyyyyK.....",
		".....KyyyyK.....",
		".....KyyyyK.....",
		".....KyyyyK.....",
		".....KyyyyK.....",
		".....KyyyyK.....",
		"KKKKKKyyyyKKKKKK",
		"KyyyyyyyyyyyyyyK",
		".KyyyyyyyyyyyyK.",
		"..KyyyyyyyyyyK..",
		"...KyyyyyyyyK...",
		"....KyyyyyyK....",
		".....KyyyyK.....",
		"......KyyK......",
		".......KK.......",
	},
	palette = { K = OUTLINE, y = "FFD23F" },
}

Icons.Phone = {
	rows = {
		"................",
		"....KKKKKKKK....",
		"...KddddddddK...",
		"...KdKKKKKKdK...",
		"...KdKbbbbKdK...",
		"...KdKbrbbKdK...",
		"...KdKbbbbKdK...",
		"...KdKbbbbKdK...",
		"...KdKKKKKKdK...",
		"...KddddddddK...",
		"...KdwdwdwddK...",
		"...KddddddddK...",
		"...KdwdwdwddK...",
		"...KddddddddK...",
		"....KKKKKKKK....",
		"................",
	},
	palette = { K = OUTLINE, d = "3A3A4A", b = "3BC6C1", r = "E04040", w = "C8C8D0" },
}

Icons.Sensor = {
	rows = {
		"................",
		"......KKKK......",
		"....KK....KK....",
		"...K..KKKK..K...",
		"..K..K....K..K..",
		".....K.KK.K.....",
		"......KrrK......",
		".....KKrrKK.....",
		".....KggggK.....",
		".....KggggK.....",
		".....KggggK.....",
		"....KggggggK....",
		"...KggggggggK...",
		"...KKKKKKKKKK...",
		"................",
		"................",
	},
	palette = { K = OUTLINE, r = "E04040", g = "8A93A6" },
}

-- Этап 5, блок D (кнопки музея): фразы, рывок, оружие, аптечка, патроны (перезарядка), присед, огонь.
-- Наклон — ArrowLeft / ArrowRight, телефон и датчик — выше.
Icons.Chat = {
	rows = {
		"................",
		"................",
		".KKKKKKKKKKKKKK.",
		"KwwwwwwwwwwwwwwK",
		"KwwwwwwwwwwwwwwK",
		"KwwbbwwbbwwbbwwK",
		"KwwbbwwbbwwbbwwK",
		"KwwwwwwwwwwwwwwK",
		"KggggggggggggggK",
		".KKKKKggKKKKKKK.",
		".....KgK........",
		"....KgK.........",
		"....KK..........",
		"................",
		"................",
		"................",
	},
	palette = { K = OUTLINE, w = WHITE, g = "C8C8D0", b = "3BC6C1" },
}

Icons.Dash = {
	rows = {
		"................",
		"........KKKK....",
		".......KyyyK....",
		"......KyyyK.....",
		".....KyyyK......",
		"....KyyyKKKKK...",
		"...KyyyyyyyyK...",
		"...KKKKKyyyK....",
		".......KyyK.....",
		"......KyyK......",
		".....KyyK.......",
		"....KyyK........",
		"....KyK.........",
		"....KK..........",
		"................",
		"................",
	},
	palette = { K = OUTLINE, y = "FFD23F" },
}

Icons.Pistol = {
	rows = {
		"................",
		"................",
		"................",
		"..KKKKKKKKKKKKK.",
		"..KllllllllllllK",
		"..KddddddddddddK",
		"..KddddKKKKKKKK.",
		"..KddddKbK......",
		"..KddddKKK......",
		"..KbbbbK........",
		"..KbbbbK........",
		"..KbbbbK........",
		"..KKKKKK........",
		"................",
		"................",
		"................",
	},
	palette = { K = OUTLINE, l = "B8BCC8", d = "6A6E7A", b = "6B4A2E" },
}

Icons.Rifle = {
	rows = {
		"................",
		"................",
		"................",
		"....KKKKKKKK....",
		"KKKKKddddddKKKKK",
		"KbbbKddddddddddK",
		"KbbbKddddddKKKKK",
		"KbbKKdKKdKKK....",
		"KKK.KdK.KdK.....",
		"....KdK.KdK.....",
		"....KKK.KdK.....",
		"........KKK.....",
		"................",
		"................",
		"................",
		"................",
	},
	palette = { K = OUTLINE, d = "3A3E48", b = "6B4A2E" },
}

Icons.Shotgun = {
	rows = {
		"................",
		"................",
		"................",
		"................",
		"................",
		"KKKKKKKKKKKKKKKK",
		"KbbbbbKggggggggK",
		"KbbbbbKKKKKKKKKK",
		"KbbKKKKbbbbK....",
		"KbbK...KKKKK....",
		"KKKK............",
		"................",
		"................",
		"................",
		"................",
		"................",
	},
	palette = { K = OUTLINE, b = "8B5A2B", g = "7A7E88" },
}

Icons.Taser = {
	rows = {
		"................",
		"................",
		"................",
		"..KKKKKKKKK.....",
		"..KyyyyyyyyKKK..",
		"..KyyyyyyyyKbK..",
		"..KyyyyyyyyKKK..",
		"..KyyyKKKKKK....",
		"..KdddK.........",
		"..KdddK.........",
		"..KdddK.........",
		"..KKKKK.........",
		"................",
		"................",
		"................",
		"................",
	},
	palette = { K = OUTLINE, y = GOLD, d = "3A3A4A", b = "6FD3FF" },
}

Icons.Medkit = {
	rows = {
		"................",
		".....KKKKKK.....",
		"..KKKKKKKKKKKK..",
		"..KwwwwwwwwwwK..",
		"..KwwwwrrwwwwK..",
		"..KwwwwrrwwwwK..",
		"..KwwrrrrrrwwK..",
		"..KwwrrrrrrwwK..",
		"..KwwwwrrwwwwK..",
		"..KwwwwrrwwwwK..",
		"..KwwwwwwwwwwK..",
		"..KggggggggggK..",
		"..KKKKKKKKKKKK..",
		"................",
		"................",
		"................",
	},
	palette = { K = OUTLINE, w = WHITE, r = "E04040", g = "C8C8D0" },
}

Icons.Reload = {
	rows = {
		"................",
		"................",
		"...KK...KK...KK.",
		"..KyyK.KyyK.KyyK",
		"..KyyK.KyyK.KyyK",
		"..KKKK.KKKK.KKKK",
		"..KooK.KooK.KooK",
		"..KooK.KooK.KooK",
		"..KooK.KooK.KooK",
		"..KooK.KooK.KooK",
		"..KooK.KooK.KooK",
		"..KddK.KddK.KddK",
		"..KKKK.KKKK.KKKK",
		"................",
		"................",
		"................",
	},
	palette = { K = OUTLINE, y = "C87533", o = GOLD, d = GOLD_DARK },
}

Icons.Crouch = {
	rows = {
		"................",
		"..KK........KK..",
		"..KwK......KwK..",
		"...KwK....KwK...",
		"....KwK..KwK....",
		".....KwKKwK.....",
		"......KwwK......",
		".......KK.......",
		"..KK........KK..",
		"..KwK......KwK..",
		"...KwK....KwK...",
		"....KwK..KwK....",
		".....KwKKwK.....",
		"......KwwK......",
		".......KK.......",
		"................",
	},
	palette = { K = OUTLINE, w = WHITE },
}

Icons.Fire = {
	rows = {
		"................",
		"......KKKK......",
		"....KKrrrrKK....",
		"...KrrKKKKrrK...",
		"..KrrK....KrrK..",
		"..KrK..KK..KrK..",
		".KrrK.KrrK.KrrK.",
		".KrrK.KrrK.KrrK.",
		"..KrK..KK..KrK..",
		"..KrrK....KrrK..",
		"...KrrKKKKrrK...",
		"....KKrrrrKK....",
		"......KKKK......",
		"................",
		"................",
		"................",
	},
	palette = { K = OUTLINE, r = "FF4040" },
}

-- Этап 6, блок H1: задания (планшет со списком — две галочки и одно незаконченное) и достижение (медаль на ленте)
Icons.Quests = {
	rows = {
		"................",
		".....KKKKKK.....",
		"..KKKKyyyyKKKK..",
		"..KbbKKKKKKbbK..",
		"..KbwwwwwwwwbK..",
		"..KbwGGwkkkkbK..",
		"..KbwGGwwwwwbK..",
		"..KbwwwwwwwwbK..",
		"..KbwGGwkkkkbK..",
		"..KbwGGwwwwwbK..",
		"..KbwwwwwwwwbK..",
		"..KbwrrwkkkkbK..",
		"..KbwrrwwwwwbK..",
		"..KbwwwwwwwwbK..",
		"..KbbbbbbbbbbK..",
		"..KKKKKKKKKKKK..",
	},
	palette = { K = OUTLINE, y = GOLD, b = "8B5A2B", w = "F1E6CC", G = "3FB56B", k = "6B6255", r = "E0575B" },
}

Icons.Medal = {
	rows = {
		"................",
		"..KKK......KKK..",
		"..KrrK....KbbK..",
		"...KrrK..KbbK...",
		"....KrrKKbbK....",
		".....KrrbbK.....",
		".....KKKKKK.....",
		"....KyyyyyyK....",
		"...KyYYYYYYyK...",
		"...KyYyyyyYyK...",
		"...KyYyddyYyK...",
		"...KyYyddyYyK...",
		"...KyYyyyyYyK...",
		"...KyYYYYYYyK...",
		"....KyyyyyyK....",
		".....KKKKKK.....",
	},
	palette = { K = OUTLINE, r = "E0575B", b = "6FA8FF", y = GOLD, Y = GOLD_LIGHT, d = GOLD_DARK },
}

-- Этап 6, блок H2: коллекция (альбом с карточками: две открыты, одна закрыта) и экспонат на постаменте
-- (v — цвет экспоната, его перекрашивает окно COLLECTION)
Icons.Collection = {
	rows = {
		"................",
		".KKKKKKKKKKKKKK.",
		".KwwwwwKKwwwwwK.",
		".KwKKKwKKwKKKwK.",
		".KwKrKwKKwKyKwK.",
		".KwKrKwKKwKyKwK.",
		".KwKKKwKKwKKKwK.",
		".KwwwwwKKwwwwwK.",
		".KwKKKwKKwKKKwK.",
		".KwKgKwKKwKqKwK.",
		".KwKgKwKKwKqKwK.",
		".KwKKKwKKwKKKwK.",
		".KwwwwwKKwwwwwK.",
		".KbbbbbKKbbbbbK.",
		".KKKKKKKKKKKKKK.",
		"................",
	},
	palette = { K = OUTLINE, w = "F1E6CC", r = "E0575B", y = GOLD, g = "3FB56B", q = "566078", b = "8B5A2B" },
}

Icons.Exhibit = {
	rows = {
		"................",
		"......KKKK......",
		".....KvvvvK.....",
		"......KvvK......",
		".....KvvvvK.....",
		"....KvvhvvvK....",
		"....KvvhvvvK....",
		"....KvvvvvvK....",
		".....KvvvvK.....",
		"......KKKK......",
		"...KKKKKKKKKK...",
		"...KmmmmmmmmK...",
		"....KmmmmmmK....",
		"....KmmmmmmK....",
		"...KKKKKKKKKK...",
		"................",
	},
	palette = { K = OUTLINE, v = GOLD, h = WHITE, m = "E8DCC4" },
}

-- Сундук после ночи (этап 6, блок H2): деревянный, золотые полосы и замок; золотой — перекраской палитры
Icons.Chest = {
	rows = {
		"................",
		"................",
		"...KKKKKKKKKK...",
		"..KbbbbbbbbbbK..",
		"..KbhhhhhhhhbK..",
		"..KbbbbbbbbbbK..",
		"..KyyyyyyyyyyK..",
		"..KKKKKyyKKKKK..",
		"..KbbbKyyKbbbK..",
		"..KbbbKddKbbbK..",
		"..KbbbbKKbbbbK..",
		"..KbbbbbbbbbbK..",
		"..KyyyyyyyyyyK..",
		"..KbbbbbbbbbbK..",
		"..KKKKKKKKKKKK..",
		"................",
	},
	palette = { K = OUTLINE, b = "8B5A2B", h = "A8743F", y = GOLD, d = "3A2A1A" },
}

-- Этап 6, блок I1: глаз (вернуться в режим зрителя)
Icons.Eye = {
	rows = {
		"................",
		"................",
		"................",
		"....KKKKKKKK....",
		"..KKwwwwwwwwKK..",
		".KwwwwwbbwwwwwK.",
		"KwwwwbKKKKbwwwwK",
		"KwwwwbKhhKbwwwwK",
		"KwwwwbKKKKbwwwwK",
		".KwwwwwbbwwwwwK.",
		"..KKwwwwwwwwKK..",
		"....KKKKKKKK....",
		"................",
		"................",
		"................",
		"................",
	},
	palette = { K = OUTLINE, w = WHITE, b = "3BC6C1", h = "BDF4FF" },
}

-- Этап 6, блок I2: таблица статистики команды
Icons.Stats = {
	rows = {
		"................",
		".KKKKKKKKKKKKKK.",
		".KnnnnnnnnnnnnK.",
		".KnwwwwwwwwwwnK.",
		".KnnnnnnnnnnnnK.",
		".KnnnnKKKKnnnnK.",
		".KnnnnKYYKnnnnK.",
		".KnKKKKYYKnnnnK.",
		".KnKggKYYKKKKnK.",
		".KnKggKYYKbbKnK.",
		".KnKggKYYKbbKnK.",
		".KnKggKYYKbbKnK.",
		".KnKKKKKKKKKKnK.",
		".KnnnnnnnnnnnnK.",
		".KKKKKKKKKKKKKK.",
		"................",
	},
	palette = { K = OUTLINE, n = "2E4170", w = "E8DCC4", g = "3FB56B", Y = GOLD, b = "3BC6C1" },
}

-- Этап 6, блок J1: настройки (шестерёнка)
Icons.Settings = {
	rows = {
		"................",
		"......KKKK......",
		"..KK..KhhK..KK..",
		".KhhKKKhhKKKhhK.",
		".KhggghhhhggghK.",
		"..KggKKKKKKggK..",
		".KKgKK....KKgKK.",
		"KhggK......KggdK",
		"KhggK......KggdK",
		".KKgKK....KKgKK.",
		"..KggKKKKKKggK..",
		".KdgggddddgggdK.",
		".KddKKKddKKKddK.",
		"..KK..KddK..KK..",
		"......KKKK......",
		"................",
	},
	palette = { K = OUTLINE, h = "E8ECF4", g = "A9B4C6", d = "6E788C" },
}

-- Этап 7, задание K2: эмоции в хабе (улыбающийся смайлик)
Icons.Emotes = {
	rows = {
		"................",
		"....KKKKKKKK....",
		"..KKhYYYYYYdKK..",
		".KhYYYYYYYYYYdK.",
		".KYKYYYYYYYYKYK.",
		"KYYKYYYYYYYYKYYK",
		"KYYKYYYYYYYYKYYK",
		"KYYYYYYYYYYYYYYK",
		"KYrrYYYYYYYYrrYK",
		"KYYKYYYYYYYYKYYK",
		".KYKwwwwwwwwKYK.",
		".KYYKwwwwwwKYYK.",
		"..KKdKKKKKKdKK..",
		"....KKKKKKKK....",
		"................",
		"................",
	},
	palette = { K = OUTLINE, Y = GOLD, h = GOLD_LIGHT, d = GOLD_DARK, r = "E0575B", w = WHITE },
}

-- Этап 8, блок Q: кнопка «Меню» на телефоне — три полоски
Icons.Menu = {
	rows = {
		"................",
		"................",
		".KKKKKKKKKKKKKK.",
		".KhhhhhhhhhhhhK.",
		".KggggggggggggK.",
		".KKKKKKKKKKKKKK.",
		"................",
		".KKKKKKKKKKKKKK.",
		".KhhhhhhhhhhhhK.",
		".KggggggggggggK.",
		".KKKKKKKKKKKKKK.",
		"................",
		".KKKKKKKKKKKKKK.",
		".KhhhhhhhhhhhhK.",
		".KggggggggggggK.",
		".KKKKKKKKKKKKKK.",
	},
	palette = { K = OUTLINE, h = WHITE, g = "C9CFDB" },
}

-- Этап 9, задание S4: кнопка промокодов — золотой билет с алмазом
Icons.Codes = {
	rows = {
		"................",
		"................",
		".KKKKKKKKKKKKKK.",
		".KhhhhhhhhhhhhK.",
		".KYYYYYYYYYYYYK.",
		"KKYYYYYccYYYYYKK",
		".KYYYYccccYYYYK.",
		".KYYYccccccYYYK.",
		".KYYYYccccYYYYK.",
		"KKYYYYYccYYYYYKK",
		".KYYYYYYYYYYYYK.",
		".KddddddddddddK.",
		".KKKKKKKKKKKKKK.",
		"................",
		"................",
		"................",
	},
	palette = { K = OUTLINE, h = GOLD_LIGHT, Y = GOLD, d = GOLD_DARK, c = "5EE6E2" },
}

-- Этап 9, задание S5: иконки 4 новых классов (Medic, Scout, Detective, Keeper)
Icons.Medic = {
	rows = {
		"................",
		"....KKKKKKKK....",
		"..KKwwwwwwwwKK..",
		".KwwwwrrrrwwwwK.",
		".KwwwwrrrrwwwwK.",
		"KwwwwwrrrrwwwwwK",
		"KwrrrrrrrrrrrrwK",
		"KwrrrrrrrrrrrrwK",
		"KwrrrrrrrrrrrrwK",
		"KwrrrrrrrrrrrrwK",
		"KwwwwwrrrrwwwwwK",
		".KwwwwrrrrwwwwK.",
		".KwwwwrrrrwwwwK.",
		"..KKwwwwwwwwKK..",
		"....KKKKKKKK....",
		"................",
	},
	palette = { K = OUTLINE, w = WHITE, r = "E0575B" },
}

Icons.Scout = {
	rows = {
		"................",
		"........KKKKK...",
		".......KllllK...",
		"......KllllK....",
		".....KllllK.....",
		"....KllllKKKK...",
		"...KllllllllK...",
		"..KllllllllK....",
		"...KKKKlllK.....",
		"......KlllK.....",
		".....KlllK......",
		"....KlllK.......",
		"...KlllK........",
		"...KKKK.........",
		"................",
		"................",
	},
	palette = { K = OUTLINE, l = "A6E22E" },
}

Icons.Detective = {
	rows = {
		"................",
		"....KKKKKK......",
		"..KKppppppKK....",
		".KppwwwwppppK...",
		".KpwwppppppK....",
		"KpwppppppppppK..",
		"KpwppppppppppK..",
		".KppppppppppK...",
		".KppppppppppK...",
		"..KKppppppKKppK.",
		"....KKKKKK.KppK.",
		"............KppK",
		".............KK.",
		"................",
		"................",
		"................",
	},
	palette = { K = OUTLINE, p = "B07CFF", w = WHITE },
}

Icons.Keeper = {
	rows = {
		"................",
		"..KKKKKKKKKKKK..",
		".KddddddddddddK.",
		".KdssssssssssdK.",
		".KdsKKKKKKKssdK.",
		".KdsKYYYYYKssdK.",
		".KdsKYdKdYKssdK.",
		".KdsKYKKKYKssdK.",
		".KdsKYYYYYKssdK.",
		".KdsKKKKKKKssdK.",
		".KdssssssssssdK.",
		".KddddddddddddK.",
		"..KKKKKKKKKKKK..",
		"...KKK....KKK...",
		"................",
		"................",
	},
	palette = { K = OUTLINE, s = "6B7A90", d = "364152", Y = GOLD },
}

-- Этап 9, задание S6: кнопка INVITE — человечек с зелёным плюсом
Icons.Invite = {
	rows = {
		"................",
		"................",
		"...KKKK.........",
		"..KssssK...KKK..",
		"..KssssK...KgK..",
		"..KssssK.KKKgKKK",
		"...KKKK..KgggggK",
		"..KKKKKK.KKKgKKK",
		".KbbbbbbK..KgK..",
		"KbbbbbbbbK.KKK..",
		"KbbbbbbbbK......",
		"KbbbbbbbbK......",
		"KKKKKKKKKK......",
		"................",
		"................",
		"................",
	},
	palette = { K = OUTLINE, s = "F5C9A0", b = "3BC6C1", g = "3FB56B" },
}

-- Этап 9, задание S7: кнопка SKINS — форма охранника с золотым значком и кисточкой
Icons.Skins = {
	rows = {
		"................",
		"....KKK..KKK....",
		"...KbbbKKbbbK...",
		"..KbbbbKKbbbbK..",
		".KbbhbbbbbbhbbK.",
		".KbbKbbYYbbKbbK.",
		"..KKKbbYYbbKKK..",
		"....KbbbbbbK....",
		"....KbKKKKbK....",
		"....KbbbbbbK....",
		"....KbbbbbbK....",
		"....KbbbbbbK....",
		"....KbbbbbbK....",
		"....KKKKKKKK....",
		"................",
		"................",
	},
	palette = { K = OUTLINE, b = "3BC6C1", h = "8DF2EE", Y = GOLD },
}

-- Этап 9, задание S8: кнопка STORE — ларёк с зелёным навесом и алмазом на витрине
Icons.Store = {
	rows = {
		"................",
		"..KKKKKKKKKKKK..",
		".KggggggggggggK.",
		".KgwggwggwggwgK.",
		".KKKKKKKKKKKKKK.",
		"..KddddddddddK..",
		"..KdKKKKKKKKdK..",
		"..KdKhhccchKdK..",
		"..KdKccccccKdK..",
		"..KdKddccddKdK..",
		"..KdKddddddKdK..",
		"..KdKKKKKKKKdK..",
		"..KddddddddddK..",
		".KKKKKKKKKKKKKK.",
		"................",
		"................",
	},
	palette = { K = OUTLINE, g = "3FB56B", w = WHITE, d = "F2C14E", h = "BDF4FF", c = "6FE3FF" },
}

-- Этап 7, задание L1: фонарик с жёлтым лучом
Icons.Flashlight = {
	rows = {
		"................",
		"................",
		"............yy..",
		".......KKKK.....",
		"......KhhwK..yy.",
		".KKKKKKhhwK.....",
		"KddddgKhhwK.yyy.",
		"KddYdgKwwwK.....",
		"KgggggKhhwK.yyy.",
		".KKKKKKhhwK.....",
		"......KhhwK..yy.",
		".......KKKK.....",
		"............yy..",
		"................",
		"................",
		"................",
	},
	palette = { K = OUTLINE, g = "6B7A90", d = "364152", Y = GOLD, h = "FFF2A8", w = WHITE, y = "FFD23F" },
}

-- Замок (этап 7, M1; этап 11 — ONLY ME в окне фургона)
Icons.Lock = {
	rows = {
		"................",
		".....KKKKKK.....",
		"....KssssssK....",
		"...KssKKKKssK...",
		"...KsK....KsK...",
		"...KsK....KsK...",
		"..KKKKKKKKKKKK..",
		"..KhhhhhhhhhhK..",
		"..KhoooooooodK..",
		"..KhoooKKooodK..",
		"..KhoooKKooodK..",
		"..KhooooKooodK..",
		"..KhoooooooddK..",
		"..KddddddddddK..",
		"..KKKKKKKKKKKK..",
		"................",
	},
	palette = { K = OUTLINE, s = "AAB4C8", h = GOLD_LIGHT, o = GOLD, d = GOLD_DARK },
}

PixelIcon.Icons = Icons

-- Иконки этапа 11 (решение 138), у которых есть только картинка Meta AI: пока её номера нет — похожая пиксельная.
local FALLBACK: { [string]: string } = {
	Shield = "Medal", Guard = "Classes", Heart = "Favorite",
	Coins = "Diamond",
	Trophy = "Medal",
	Handcuffs = "Lock",
	Arrow = "ArrowRight",
	Dog = "Eye",
	Assault = "Medal",
	Skull = "Thief",
	Seats = "Group",
	Globe = "Invite",
	Friends = "Group",
	Cassette = "Moon",
	NewGame = "Favorite",
	Play = "ArrowRight",
	Van = "Group",
	Clock = "Moon",
	Tap = "Dot",
	MouseLeft = "Dot",
}

function PixelIcon.has(icon: string): boolean
	if Icons[icon] ~= nil or Icons[FALLBACK[icon] or ""] ~= nil then
		return true
	end
	if Realistic then
		local id = realImage(icon)
		return id ~= nil
	end
	return false
end

local function resolve(icon: Icon | string): Icon
	if typeof(icon) == "string" then
		local found = Icons[icon] or Icons[FALLBACK[icon] or ""]
		assert(found, "Нет такой пиксельной иконки: " .. icon)
		return found
	end
	return icon
end

-- Размер иконки в клетках (ширина, высота).
function PixelIcon.cells(icon: Icon | string): (number, number)
	local data = resolve(icon)
	local width = 0
	for _, row in data.rows do
		width = math.max(width, #row)
	end
	return width, #data.rows
end

-- Размер иконки в пикселях при клетке cell (целое число пикселей).
function PixelIcon.size(icon: Icon | string, cell: number): UDim2
	local w, h = PixelIcon.cells(icon)
	return UDim2.fromOffset(w * cell, h * cell)
end

-- Слой иконки: полоски одного цвета; color — если задан, все клетки этим цветом (для тени).
local function layer(data: Icon, name: string, color: Color3?, transparency: number, zIndex: number): Frame
	local w, h = PixelIcon.cells(data)
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Size = UDim2.fromScale(1, 1)
	frame.ZIndex = zIndex
	local colors: { [string]: Color3 } = {}
	for y, row in data.rows do
		local x = 1
		while x <= #row do
			local char = string.sub(row, x, x)
			local hex = data.palette[char]
			if char == "." or not hex then
				x += 1
			else
				-- Тень — одним цветом, поэтому склеиваем все закрашенные клетки подряд
				local run = 1
				while x + run <= #row do
					local nextChar = string.sub(row, x + run, x + run)
					if nextChar == "." or not data.palette[nextChar] or (color == nil and nextChar ~= char) then
						break
					end
					run += 1
				end
				local cellColor = color
				if not cellColor then
					cellColor = colors[char]
					if not cellColor then
						cellColor = Color3.fromHex(hex)
						colors[char] = cellColor
					end
				end
				local pixel = Instance.new("Frame")
				pixel.BorderSizePixel = 0
				pixel.BackgroundColor3 = cellColor :: Color3
				pixel.BackgroundTransparency = transparency
				pixel.Position = UDim2.fromScale((x - 1) / w, (y - 1) / h)
				pixel.Size = UDim2.fromScale(run / w, 1 / h)
				pixel.ZIndex = zIndex
				pixel.Parent = frame
				x += run
			end
		end
	end
	return frame
end

---------------------------------------------------------------- реалистичные иконки в музее (Config.PixelUI.Real)

-- Картинка для иконки: asset id и поворот (стрелки — одна картинка «вправо», повёрнутая). nil — картинки нет.
local ARROWS = { ArrowRight = 0, ArrowDown = 90, ArrowLeft = 180 }
realImage = function(name: string): (string?, number)
	local key, rotation = name, 0
	if ARROWS[name] then
		key, rotation = "Arrow", ARROWS[name]
	end
	local id = Real.Images[key]
	if typeof(id) == "string" and id ~= "" then
		return id, rotation
	end
	return nil, 0
end

function imageLayer(root: Frame, name: string, image: string, rotation: number, zIndex: number): ImageLabel
	local label = Instance.new("ImageLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Size = UDim2.fromScale(1, 1)
	label.Image = image
	label.ScaleType = Enum.ScaleType.Fit
	if Real.Pixelated then
		label.ResampleMode = Enum.ResamplerMode.Pixelated -- пиксельная картинка без размытия (решение 128)
	end
	label.Rotation = rotation
	label.ZIndex = zIndex
	label.Parent = root
	return label
end

-- Красная точка-уведомление без картинки: круг с градиентом, бликом и тёмной обводкой.
function realDot(root: Frame, zIndex: number)
	local dot = Instance.new("Frame")
	dot.Name = "Art"
	dot.BorderSizePixel = 0
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromScale(0.8, 0.8)
	dot.BackgroundColor3 = Color3.fromHex("F03C3C")
	dot.ZIndex = zIndex
	dot.Parent = root
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = dot
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(Color3.fromHex("FF8A8A"), Color3.fromHex("B81E1E"))
	gradient.Rotation = 90
	gradient.Parent = dot
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromHex("5A0A0A")
	stroke.Thickness = 1.5
	stroke.Parent = dot
end

-- Новая иконка: Frame на весь размер, который ему дадут (по умолчанию — 4 пикселя на клетку).
-- В нём слой «Art» и, если shadow ~= false, слой «Shadow» на 1 клетку вниз-вправо (выходит за край Frame).
-- zIndex — ZIndex рисунка (тень на 1 ниже).
-- В музее (Theme.Realistic) иконка с картинкой в Config.PixelUI.Real.Images — реалистичная картинка (ImageLabel).
function PixelIcon.new(icon: Icon | string, shadow: boolean?, zIndex: number?): Frame
	local z = zIndex or 2
	local root = Instance.new("Frame")
	root.Name = if typeof(icon) == "string" then icon .. "Icon" else "PixelIcon"
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.ZIndex = z
	if typeof(icon) == "string" and Realistic then
		if TicketArt.draw(root, icon, z) then
			root.Size = UDim2.fromOffset(64, 64)
			return root
		end
		if icon == "Dot" then
			local w, h = PixelIcon.cells(icon)
			root.Size = UDim2.fromOffset(w * 4, h * 4)
			realDot(root, z)
			return root
		end
		local image, rotation = realImage(icon)
		if image then
			local w, h = 16, 16
			if Icons[icon] ~= nil or Icons[FALLBACK[icon] or ""] ~= nil then
				w, h = PixelIcon.cells(icon)
			end
			root.Size = UDim2.fromOffset(w * 4, h * 4)
			if shadow ~= false then
				local shade = imageLayer(root, "Shadow", image, rotation, z - 1)
				shade.ImageColor3 = Color3.new(0, 0, 0)
				shade.ImageTransparency = Real.ShadowTransparency
				shade.Position = UDim2.fromScale(Real.ShadowOffset, Real.ShadowOffset)
			end
			imageLayer(root, "Art", image, rotation, z)
			return root
		end
	end
	local data = resolve(icon)
	local w, h = PixelIcon.cells(data)
	root.Size = UDim2.fromOffset(w * 4, h * 4)
	if shadow ~= false then
		local shade = layer(data, "Shadow", Color3.new(0, 0, 0), Config.PixelUI.ShadowTransparency, z - 1)
		shade.Position = UDim2.fromScale(1 / w, 1 / h)
		shade.Parent = root
	end
	layer(data, "Art", nil, 0, z).Parent = root
	return root
end

---------------------------------------------------------------- пиксельная рамка (окна, кнопки с текстом)

PixelIcon.Outline = Color3.fromHex(OUTLINE)

-- Прямоугольник со ступенчатыми углами (2 ступеньки по клетке) с отступом inset клеток от краёв parent.
-- Это 3 Frame: широкий, средний и высокий — вместе выглядят как пиксельный прямоугольник без UICorner.
local function stepped(parent: Instance, cell: number, inset: number, color: Color3, transparency: number, zIndex: number, name: string)
	if Realistic then
		-- Музей: один скруглённый прямоугольник вместо трёх ступенчатых
		local part = Instance.new("Frame")
		part.Name = name
		part.BorderSizePixel = 0
		part.BackgroundColor3 = color
		part.BackgroundTransparency = transparency
		part.Position = UDim2.fromOffset(inset * cell, inset * cell)
		part.Size = UDim2.new(1, -2 * inset * cell, 1, -2 * inset * cell)
		part.ZIndex = zIndex
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, math.max(3, (4 - inset) * cell))
		corner.Parent = part
		part.Parent = parent
		return
	end
	for step = 0, 2 do
		local x = (inset + 2 - step) * cell
		local y = (inset + step) * cell
		local part = Instance.new("Frame")
		part.Name = name
		part.BorderSizePixel = 0
		part.BackgroundColor3 = color
		part.BackgroundTransparency = transparency
		part.Position = UDim2.fromOffset(x, y)
		part.Size = UDim2.new(1, -2 * x, 1, -2 * y)
		part.ZIndex = zIndex
		part.Parent = parent
	end
end

export type BoxOptions = {
	layers: { Color3 }, -- цвета слоёв снаружи внутрь, каждый — 1 клетка (последний — заливка)
	shadow: boolean?, -- тень на 1 клетку вниз-вправо
	bevel: boolean?, -- светлая полоска сверху и тёмная снизу внутри заливки (кнопки)
	zIndex: number?, -- ZIndex всей рамки среди соседей (по умолчанию 0 — под содержимым)
	-- Этап 11, U7 (решение 138): рамка картинкой Meta AI, режется на 9 частей. Пусто — рамка кодом, как раньше.
	image: string?,
	slice: Rect?, -- SliceCenter картинки (углы не растягиваются)
	sliceScale: number?, -- SliceScale: углы на экране = пиксели картинки × это
	button: boolean?, -- кнопка: PixelIcon.recolor меняет картинку на кнопку ближайшего цвета
}

---------------------------------------------------------------- картинки Meta AI (этап 11, U7)

local function hasImage(id: any): boolean
	return typeof(id) == "string" and id ~= ""
end

-- Картинка, которая режется на 9 частей, на весь parent.
function PixelIcon.slice(parent: Instance, image: string, slice: Rect, scale: number, zIndex: number?): ImageLabel
	local label = Instance.new("ImageLabel")
	label.Name = "Image"
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Size = UDim2.fromScale(1, 1)
	label.Image = image
	label.ScaleType = Enum.ScaleType.Slice
	label.SliceCenter = slice
	label.SliceScale = scale
	label.ZIndex = zIndex or 1
	label.Parent = parent
	return label
end

-- Кнопка-картинка ближайшего цвета (зелёная, красная, синяя, жёлтая, серая); nil — картинки нет.
local BUTTON_COLORS: { { color: Color3, key: string } } = {
	{ color = Color3.fromHex("3FB56B"), key = "Green" },
	{ color = Color3.fromHex("C8343A"), key = "Red" },
	{ color = Color3.fromHex("2E4170"), key = "Blue" },
	{ color = Color3.fromHex("1E2A44"), key = "Blue" },
	{ color = Color3.fromHex("3BC6C1"), key = "Blue" },
	{ color = Color3.fromHex("8E5BC2"), key = "Blue" },
	{ color = Color3.fromHex("D4A93A"), key = "Yellow" },
	{ color = Color3.fromHex("FFD23F"), key = "Yellow" },
	{ color = Color3.fromHex("8A93A6"), key = "Gray" },
	{ color = Color3.fromHex("4A5266"), key = "Gray" },
}
function PixelIcon.buttonImage(fill: Color3): string?
	local best, bestDistance = "Blue", math.huge
	for _, entry in BUTTON_COLORS do
		local c = entry.color
		local distance = (c.R - fill.R) ^ 2 + (c.G - fill.G) ^ 2 + (c.B - fill.B) ^ 2
		if distance < bestDistance then
			best, bestDistance = entry.key, distance
		end
	end
	local id = (Real.Buttons :: any)[best]
	return if hasImage(id) then id else nil
end

-- Плашка HUD картинкой (Money / Timer / Diamonds) на весь parent; nil — картинки нет (всё как раньше).
function PixelIcon.plate(parent: Instance, kind: string, zIndex: number?): GuiObject?
	local frames = Real.Frames :: any
	local id = frames[kind]
	if not (Realistic and hasImage(id)) then
		return Theme.ticket(parent, Theme.Colors.Navy, zIndex)
	end
	local label = PixelIcon.slice(parent, id, frames.PlateSlice, frames.PlateSliceScale, zIndex)
	label.Name = "Plate"
	return label
end

-- Пиксельная рамка на весь parent: снаружи внутрь слои по клетке, углы ступеньками. Возвращает Frame рамки и
-- отступ заливки от края в пикселях (содержимое ставь внутрь этого отступа).
function PixelIcon.box(parent: Instance, cell: number, options: BoxOptions): (Frame, number)
	local root = Instance.new("Frame")
	root.Name = "PixelBox"
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Size = UDim2.fromScale(1, 1)
	root.ZIndex = options.zIndex or 0
	local image, slice = options.image, options.slice
	if Realistic and image and hasImage(image) and slice then
		-- Этап 11, U7: рамка картинкой Meta AI (9 частей); отступ содержимого — толщина её края на экране
		local scale = options.sliceScale or 0.12
		local label = PixelIcon.slice(root, image, slice, scale, options.zIndex or 0)
		label.ResampleMode = if Real.Pixelated then Enum.ResamplerMode.Pixelated else Enum.ResamplerMode.Default
		root:SetAttribute("SliceButton", options.button == true)
		root.Parent = parent
		return root, math.max(2, math.floor(math.min(slice.Min.X, slice.Min.Y) * scale + 0.5))
	end
	if options.shadow then
		-- Мультяшный стиль: тёмная «подошва» прямо под рамкой (объём), пиксельный — тень вниз-вправо
		local real = Config.PixelUI.Real
		local shade = Instance.new("Frame")
		shade.Name = "Shadow"
		shade.BackgroundTransparency = 1
		shade.Position = if Realistic then UDim2.fromOffset(0, cell + 1) else UDim2.fromOffset(cell, cell)
		shade.Size = UDim2.fromScale(1, 1)
		shade.ZIndex = 1
		shade.Parent = root
		if Realistic then
			stepped(shade, cell, 0, real.SoleColor, real.SoleTransparency, 1, "Shade")
		else
			stepped(shade, cell, 0, Color3.new(0, 0, 0), Config.PixelUI.ShadowTransparency, 1, "Shade")
		end
	end
	for index, color in options.layers do
		stepped(root, cell, index - 1, color, 0, index + 1, "Layer" .. index)
	end
	local inner = #options.layers - 1
	local fill = options.layers[#options.layers]
	if Realistic and fill then
		-- Tactile studio polish: rich top-to-bottom shading, crisp specular top rim, and chunky 3D sole
		for _, part in root:GetChildren() do
			if part:IsA("Frame") and part.Name == "Layer" .. #options.layers then
				local gradient = Instance.new("UIGradient")
				gradient.Rotation = 90
				if options.bevel then
					gradient.Color = ColorSequence.new({
						ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
						ColorSequenceKeypoint.new(0.35, Color3.fromRGB(255, 252, 246)),
						ColorSequenceKeypoint.new(1, Color3.fromRGB(214, 202, 188)),
					})
				else
					gradient.Color = ColorSequence.new({
						ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
						ColorSequenceKeypoint.new(0.6, Color3.fromRGB(246, 244, 240)),
						ColorSequenceKeypoint.new(1, Color3.fromRGB(224, 222, 218)),
					})
				end
				gradient.Parent = part
			end
		end
		if options.button and cell >= 2 then
			Theme.notches(root, #options.layers + 3)
		end
		if options.bevel then
			local gloss = Instance.new("Frame")
			gloss.Name = "Gloss"
			gloss.BorderSizePixel = 0
			gloss.BackgroundColor3 = Color3.new(1, 1, 1)
			gloss.BackgroundTransparency = 0.72
			gloss.Position = UDim2.fromOffset((inner + 1) * cell, (inner + 0.5) * cell)
			gloss.Size = UDim2.new(1, -2 * (inner + 1) * cell, 0.38, 0)
			gloss.ZIndex = #options.layers + 2
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, math.max(3, 2 * cell))
			corner.Parent = gloss
			local fade = Instance.new("UIGradient")
			fade.Rotation = 90
			fade.Transparency = NumberSequence.new(0, 1)
			fade.Parent = gloss
			gloss.Parent = root

			local rim = Instance.new("Frame")
			rim.Name = "TopRim"
			rim.BorderSizePixel = 0
			rim.BackgroundColor3 = Color3.new(1, 1, 1)
			rim.BackgroundTransparency = 0.55
			rim.Position = UDim2.fromOffset((inner + 2) * cell, inner * cell)
			rim.Size = UDim2.new(1, -2 * (inner + 2) * cell, 0, math.max(1, cell // 2))
			rim.ZIndex = #options.layers + 3
			rim.Parent = root
		end
		root.Parent = parent
		return root, (inner + 1) * cell
	end
	if options.bevel and fill then
		local z = #options.layers + 2
		local x = (inner + 2) * cell
		local top = Instance.new("Frame")
		top.Name = "Light"
		top.BorderSizePixel = 0
		top.BackgroundColor3 = fill:Lerp(Color3.new(1, 1, 1), 0.3)
		top.Position = UDim2.fromOffset(x, inner * cell)
		top.Size = UDim2.new(1, -2 * x, 0, cell)
		top.ZIndex = z
		top.Parent = root
		local bottom = Instance.new("Frame")
		bottom.Name = "Dark"
		bottom.BorderSizePixel = 0
		bottom.BackgroundColor3 = fill:Lerp(Color3.new(0, 0, 0), 0.35)
		bottom.Position = UDim2.new(0, x, 1, -(inner + 1) * cell)
		bottom.Size = UDim2.new(1, -2 * x, 0, cell)
		bottom.ZIndex = z
		bottom.Parent = root
	end
	root.Parent = parent
	return root, (inner + 1) * cell
end

-- Перекрасить заливку рамки (кнопка поменяла цвет): последний слой и полоски bevel.
function PixelIcon.recolor(box: Frame, layerCount: number, fill: Color3)
	if box:GetAttribute("SliceButton") == true then
		-- кнопка-картинка: та же кнопка ближайшего цвета (серая — выключена)
		local label = box:FindFirstChild("Image")
		local id = PixelIcon.buttonImage(fill)
		if label and label:IsA("ImageLabel") and id then
			label.Image = id
		end
		return
	end
	for _, part in box:GetChildren() do
		if part:IsA("Frame") then
			if part.Name == "Layer" .. layerCount then
				part.BackgroundColor3 = fill
			elseif part.Name == "Light" then
				part.BackgroundColor3 = fill:Lerp(Color3.new(1, 1, 1), 0.3)
			elseif part.Name == "Dark" then
				part.BackgroundColor3 = fill:Lerp(Color3.new(0, 0, 0), 0.35)
			end
		end
	end
end

return PixelIcon
