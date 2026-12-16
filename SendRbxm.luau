--!strict
-- Sending half of the bridge (the receiver is ReceiveRbxm.ps1). Not a game script and
-- not a Lune script: run it through the Roblox Studio MCP's execute_luau, in the Edit
-- datamodel, after starting the receiver. Set Target to the instance to save (and Port
-- if the receiver uses another one). It returns a one-line result.

local Target: Instance = game.StarterGui.ScreenGui -- change me
local Port = 34999
local TimeoutSeconds = 15

local HttpService = game:GetService("HttpService")
local SerializationService = game:GetService("SerializationService")

-- An rbxm is binary, and the request body must be text, so it travels as base64.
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

-- The work runs in its own thread with a timeout, so a stuck request can't hang the
-- MCP call (an earlier SerializationService call once stalled for a minute).
local Done, Result = false, nil :: { any }?
local Started = os.clock()
task.spawn(function()
	Result = {
		pcall(function()
			local Data = SerializationService:SerializeInstancesAsync({ Target })
			local Response = HttpService:RequestAsync({
				Url = `http://localhost:{Port}/`,
				Method = "POST",
				Body = ToBase64(Data),
			})
			return buffer.len(Data), Response.StatusCode, Response.Body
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
return `sent {Result[2]} bytes from {Target:GetFullName()}, status {Result[3]}, reply {Result[4]}`
