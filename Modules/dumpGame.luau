local HttpService = game:GetService("HttpService")
local config = loadstring(readfile("LuauMCP/config.lua"))()

local DumpGame = {}

function DumpGame.handle(ws, data, InstanceIndex)
	local entries = InstanceIndex.get(data.refresh == true).entries
	local total = #entries
	local chunkSize = config.DumpChunkSize
	local totalChunks = math.max(1, math.ceil(total / chunkSize))

	for chunk = 1, totalChunks do
		local objects = {}
		local first = (chunk - 1) * chunkSize + 1
		local last = math.min(chunk * chunkSize, total)

		for i = first, last do
			objects[#objects + 1] = entries[i]
		end

		ws:send(HttpService:JSONEncode({
			type = "dump_game_result",
			requestId = data.requestId,
			chunk = chunk,
			totalChunks = totalChunks,
			total = total,
			objects = objects
		}))
	end
end

return DumpGame