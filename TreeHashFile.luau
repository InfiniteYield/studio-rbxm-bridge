--!strict
-- Lune half of the save check: `lune run TreeHashFile.luau path/to/file.rbxm`.
-- Prints the same line TreeHashStudio.luau returns for the instance in Studio; if the
-- two match, the file holds the same tree. Keep TreeHash identical in both files.

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local function Fmt(Value: any): string
	local Type = typeof(Value)
	if Type == "UDim2" then
		return string.format("{%.3g,%d},{%.3g,%d}", Value.X.Scale, Value.X.Offset, Value.Y.Scale, Value.Y.Offset)
	elseif Type == "Vector2" then
		return string.format("(%.3g,%.3g)", Value.X, Value.Y)
	elseif Type == "Color3" then
		return string.format(
			"rgb(%d,%d,%d)",
			math.round(Value.R * 255),
			math.round(Value.G * 255),
			math.round(Value.B * 255)
		)
	end
	return tostring(Value)
end

local function TreeHash(Root: any): (number, number)
	local Lines = {}
	local function Dump(Inst: any, Depth: number)
		local Line = string.rep(" ", Depth) .. Inst.Name .. "[" .. Inst.ClassName .. "]"
		if Inst:IsA("GuiObject") then
			Line ..= Fmt(Inst.Position) .. Fmt(Inst.Size) .. Fmt(Inst.AnchorPoint) .. tostring(Inst.Visible) .. Fmt(
				Inst.BackgroundColor3
			) .. string.format("%.2f", Inst.BackgroundTransparency) .. Inst.ZIndex
		end
		if Inst:IsA("TextLabel") or Inst:IsA("TextButton") or Inst:IsA("TextBox") then
			Line ..= Inst.Text
		end
		table.insert(Lines, Line)
		local Children = Inst:GetChildren()
		table.sort(Children, function(A, B)
			return A.Name .. A.ClassName < B.Name .. B.ClassName
		end)
		for _, Child in Children do
			Dump(Child, Depth + 1)
		end
	end
	Dump(Root, 0)
	local Hash = 0
	local Text = table.concat(Lines, "\n")
	for Index = 1, #Text do
		Hash = (Hash * 31 + string.byte(Text, Index)) % 2147483647
	end
	return #Lines, Hash
end

local Path = process.args[1]
if not Path then
	error("usage: lune run TreeHashFile.luau <file.rbxm>")
end
local Root = roblox.deserializeModel(fs.readFile(Path))[1]
local Count, Hash = TreeHash(Root)
print(`{Count} instances, hash {Hash}`)
