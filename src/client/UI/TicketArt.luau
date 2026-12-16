-- One shared 460 x 460 RGBA texture. Bounds refer to the original 1254px artwork.
-- EditableImage can be unavailable due to permissions or the device memory budget.
-- In that case PixelIcon uses the existing Roblox art / local drawings.
local TicketArt = {}
local side = 460
local rects = {
	Shield = { 28, 27, 277, 266 }, Classes = { 277, 39, 504, 257 },
	Van = { 503, 77, 755, 260 }, Shop = { 756, 60, 983, 263 }, Quests = { 993, 39, 1226, 278 },
	Gift = { 39, 281, 266, 504 }, Collection = { 273, 271, 511, 515 },
	Settings = { 514, 281, 739, 503 }, Diamond = { 745, 280, 970, 501 }, Coins = { 979, 278, 1229, 490 },
	Sun = { 36, 512, 275, 749 }, Moon = { 279, 524, 510, 745 }, Clock = { 512, 506, 748, 749 },
	Heart = { 749, 536, 970, 739 }, Invite = { 970, 496, 1234, 730 },
	Painting = { 40, 750, 265, 971 }, Exhibit = { 279, 747, 502, 981 },
	Medal = { 506, 750, 740, 974 }, Medkit = { 744, 750, 978, 965 }, Dog = { 984, 748, 1228, 970 },
	Flashlight = { 23, 979, 282, 1213 }, ArrowRight = { 283, 1007, 505, 1201 },
	Check = { 509, 1001, 747, 1209 }, Close = { 752, 992, 970, 1209 }, Guard = { 979, 971, 1236, 1228 },
}
local aliases = { ArrowDown = "ArrowRight", ArrowLeft = "ArrowRight", Friends = "Invite", Seats = "Invite", Play = "ArrowRight" }
local rotations = { ArrowDown = 90, ArrowLeft = 180 }

local function loadSheet(): Content
	local encoding = game:GetService("EncodingService")
	local chunks = {}
	for index = 0, 2 do
		local chunk = script.Parent:WaitForChild("TicketPixels" .. index, 5)
		assert(chunk and chunk:IsA("StringValue"))
		table.insert(chunks, chunk.Value)
	end
	local encoded = encoding:Base64Decode(buffer.fromstring(table.concat(chunks)))
	local pixels = encoding:DecompressBuffer(encoded, Enum.CompressionAlgorithm.Zstd)
	assert(buffer.len(pixels) == side * side * 4)
	local size = Vector2.new(side, side)
	local image = game:GetService("AssetService"):CreateEditableImage({ Size = size })
	assert(image)
	image:WritePixelsBuffer(Vector2.zero, size, pixels)
	return Content.fromObject(image)
end

local ok, sheet = pcall(loadSheet)
function TicketArt.draw(root: Frame, name: string, z: number): boolean
	local bounds = rects[aliases[name] or name]
	if not ok or not bounds then
		return false
	end
	local function texel(n: number)
		return math.round(n * side / 1254)
	end
	local label = Instance.new("ImageLabel")
	label.Name = "Art"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.ScaleType = Enum.ScaleType.Fit
	label.ImageContent = sheet
	local start = Vector2.new(texel(bounds[1]), texel(bounds[2]))
	label.ImageRectOffset = start
	label.ImageRectSize = Vector2.new(texel(bounds[3]), texel(bounds[4])) - start
	label.Rotation = rotations[name] or 0
	label.ZIndex = z
	label.Parent = root
	return true
end

return TicketArt
