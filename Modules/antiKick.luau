local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")
local GuiService = game:GetService("GuiService")

local config = loadstring(readfile("LuauMCP/config.lua"))()

local AntiKick = {}
AntiKick.enabled = config.AutoRejoin ~= false

function AntiKick.init(ws)
	if not AntiKick.enabled then
		return
	end

	AntiKick.rejoining = false

	local function rejoin()
		if AntiKick.rejoining then
			return
		end
		AntiKick.rejoining = true

		local placeId = game.PlaceId
		local jobId = game.JobId
		local player = Players.LocalPlayer

		-- queue the main loader so the client reconnects on the next server
		local ok, mainSrc = pcall(function()
			return readfile("LuauMCP/main.luau")
		end)
		if ok and mainSrc and #mainSrc > 0 then
			pcall(function()
				queue_on_teleport(mainSrc)
			end)
		end

		-- try the same server first, then any server of this place
		pcall(function()
			TeleportService:TeleportToPlaceInstance(placeId, jobId, player)
		end)
		pcall(function()
			TeleportService:Teleport(placeId, player)
		end)
	end

	local conn
	conn = GuiService.ErrorMessageChanged:Connect(function()
		if AntiKick.rejoining then
			return
		end

		local reason = ""
		pcall(function()
			reason = GuiService:GetErrorMessage() or ""
		end)
		if reason == "" or reason == nil then
			reason = "Disconnected"
		end

		-- tell the AI / MCP server we got kicked
		pcall(function()
			ws:send(HttpService:JSONEncode({
				type = "kicked",
				requestId = "kick",
				success = false,
				error = "Kicked: " .. reason,
				reason = reason,
			}))
		end)

		rejoin()
	end)
end

return AntiKick
