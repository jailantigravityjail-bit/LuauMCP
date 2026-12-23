local HttpService = game:GetService("HttpService")
local config = loadstring(readfile("LuauMCP/config.lua"))()

local FindObject = {}

function FindObject.handle(ws, data, InstanceIndex)
	local query = data.name
	if not query or query == "" then
		ws:send(HttpService:JSONEncode({
			type = "find_object_result",
			requestId = data.requestId,
			error = "Missing name"
		}))
		return
	end

	local index = InstanceIndex.get(data.refresh == true)
	local needle = string.lower(query)
	local className = data.className
	local matches = {}
	local count = 0

	for name, entries in pairs(index.byName) do
		if string.find(name, needle, 1, true) then
			for _, entry in ipairs(entries) do
				if not className or entry.className == className then
					count += 1
					if #matches < config.FindMaxResults then
						matches[#matches + 1] = entry
					end
				end
			end
		end
	end

	table.sort(matches, function(a, b)
		local aExact = string.lower(a.name) == needle
		local bExact = string.lower(b.name) == needle
		if aExact ~= bExact then
			return aExact
		end
		return a.path < b.path
	end)

	ws:send(HttpService:JSONEncode({
		type = "find_object_result",
		requestId = data.requestId,
		query = query,
		count = count,
		matches = matches
	}))
end

return FindObject