--!strict
-- Checks saved files against Studio: run this through execute_luau with the same
-- Targets as SendRbxm.luau, run TreeHashFile.luau on the saved files (same order)
-- with Lune, and compare the counts and hashes line by line.
--
-- The hash covers names, classes, hierarchy and a few layout properties of GUI
-- objects. It is a sanity check that the file holds the right tree, not a full
-- property comparison. Keep TreeHash identical in both files.

local Targets: { Instance } = {
	game.StarterGui.ScreenGui, -- change me
}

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

local Results = {}
for _, Target in Targets do
	local Count, Hash = TreeHash(Target)
	table.insert(Results, `{Count} instances, hash {Hash}  {Target:GetFullName()}`)
end
return table.concat(Results, "\n")
