--!strict
-- Sending half of the bridge (the receiver is ReceiveRbxm.ps1). Not a game script and
-- not a Lune script: run it through the Roblox Studio MCP's execute_luau, in the Edit
-- datamodel, after starting the receiver. List the instances to save in Targets, in
-- the same order as the receiver's output paths (and change Port if the receiver uses
-- another one). It returns one line per file written.
--
-- Combine = true puts every target into one .rbxm with several top-level instances;
-- start the receiver with -Combine and a single output path. Rojo only reads .rbxm
-- files with one top-level instance, so that's for archives or sharing, not src/.

local Targets: { Instance } = {
	game.StarterGui.ScreenGui, -- change me
}
local Combine = false
local Port = 34999
local TimeoutSeconds = 30

local HttpService = game:GetService("HttpService")
local SerializationService = game:GetService("SerializationService")

-- An rbxm is binary, and the request body must be text, so each file travels as one
-- line of base64.
local Alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function ToBase64(Data: buffer): string
	local Chars = {}
	for Index = 1, 64 do
		Chars[Index - 1] = string.sub(Alphabet, Index, Index)
	end
	local Length = buffer.len(Data)
	local Out = table.create(math.ceil(Length / 3) * 4)
	local Offset = 0
	while Offset < Length do
		local A = buffer.readu8(Data, Offset)
		local B = if Offset + 1 < Length then buffer.readu8(Data, Offset + 1) else 0
		local C = if Offset + 2 < Length then buffer.readu8(Data, Offset + 2) else 0
		local N = A * 65536 + B * 256 + C
		table.insert(Out, Chars[bit32.extract(N, 18, 6)])
		table.insert(Out, Chars[bit32.extract(N, 12, 6)])
		table.insert(Out, if Offset + 1 < Length then Chars[bit32.extract(N, 6, 6)] else "=")
		table.insert(Out, if Offset + 2 < Length then Chars[bit32.extract(N, 0, 6)] else "=")
		Offset += 3
	end
	return table.concat(Out)
end

if #Targets == 0 then
	return "no Targets listed"
end

-- The work runs in its own thread with a timeout, so a stuck request can't hang the
-- MCP call (a SerializationService call once stalled for a minute).
local Done, Result = false, nil :: { any }?
local Started = os.clock()
task.spawn(function()
	Result = {
		pcall(function()
			local Lines = table.create(#Targets)
			local Names = table.create(#Targets)
			if Combine then
				-- One file holding every target as a top-level instance.
				local Data = SerializationService:SerializeInstancesAsync(Targets)
				table.insert(Lines, ToBase64(Data))
				for _, Target in Targets do
					table.insert(Names, Target:GetFullName())
				end
				Names = { `{table.concat(Names, " + ")} combined ({buffer.len(Data)} bytes)` }
			else
				-- Each target becomes its own file, so serialize them one at a time.
				for _, Target in Targets do
					local Data = SerializationService:SerializeInstancesAsync({ Target })
					table.insert(Lines, ToBase64(Data))
					table.insert(Names, `{Target:GetFullName()} ({buffer.len(Data)} bytes)`)
				end
			end
			local Response = HttpService:RequestAsync({
				Url = `http://localhost:{Port}/`,
				Method = "POST",
				Body = table.concat(Lines, "\n"),
			})
			return table.concat(Names, ", "), Response.StatusCode, Response.Body
		end),
	}
	Done = true
end)
while not Done and os.clock() - Started < TimeoutSeconds do
	task.wait(0.1)
end

if not Done or not Result then
	return "timed out"
elseif not Result[1] then
	return `failed: {Result[2]}`
end
return `sent {Result[2]}\nstatus {Result[3]}: {Result[4]}`
