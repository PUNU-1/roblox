-- Run from repository root with Lune. The optional first argument is the output directory.
local r,fs = require("@lune/roblox"),require("@lune/fs")
local output = (require("@lune/process").args[1] or "scripts/.build").."/"
local lib = require("@lune/luau").load(fs.readFile("src/shared/GuardOutfits.luau"),{
	environment={Instance=r.Instance,Color3=r.Color3,CFrame=r.CFrame,Enum=r.Enum,Vector3=r.Vector3}
})()
local folder = r.Instance.new("Folder")
folder.Name = "Museum Outfits"
local records = {}
for i,id in lib.order do
	local mannequin = lib.build(id)
	local wearable = lib.build(id,mannequin)
	for _,p in wearable:GetChildren() do
		assert(p.Massless and not p.Anchored and not p.CanCollide and not p.CanQuery and not p.CanTouch)
		assert(p.Weld.Part0.Name~="Head" and p.Weld.Part1==p)
		assert((p.CFrame.Position-(p.Weld.Part0.CFrame*p.Weld.C0).Position).Magnitude<.001)
	end
	print(id,#wearable:GetChildren())
	wearable:Destroy()
	local pieces = {}
	for _,p in mannequin:GetChildren() do
		table.insert(pieces,{{p.CFrame:GetComponents()},{p.Size.X,p.Size.Y,p.Size.Z},p.Color:ToHex(),p.Shape.Name,p.Material.Name,p.Transparency})
		p.CFrame += r.Vector3.new(((i-1)%3-1)*6,0,math.floor((i-1)/3)*8)
	end
	table.insert(records,{mannequin.Name,pieces})
	mannequin.Parent=folder
end
local data=r.serializeModel({folder})
assert(#r.deserializeModel(data)[1]:GetChildren()==15)
fs.writeFile(output.."Guard-Outfits.rbxm",data)
fs.writeFile(output.."outfits.json",require("@lune/serde").encode("json",records))
