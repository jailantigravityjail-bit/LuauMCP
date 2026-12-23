local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")
local GuiService = game:GetService("GuiService")

local config = loadstring(readfile("LuauMCP/config.lua"))()

local AntiKick = {}
AntiKick.enabled = config.AutoRejoin ~= false
AntiKick.rejoining = false
AntiKick.ws = nil
AntiKick._conn = nil
AntiKick.pendingKick = nil

function AntiKick.sendKicked(reason)
	local payload = HttpService:JSONEncode({
		type = "kicked",
		requestId = "kick",
		success = false,
		error = "Kicked: " .. reason,
		reason = reason,
	})

	AntiKick.pendingKick = payload

	if AntiKick.ws then
		local ok = pcall(function()
			AntiKick.ws:send(payload)
		end)
		if ok then
			AntiKick.pendingKick = nil
			return
		end
	end
end

function AntiKick.sendPendingKick()
	if AntiKick.pendingKick and AntiKick.ws then
		local ok = pcall(function()
			AntiKick.ws:send(AntiKick.pendingKick)
		end)
		if ok then
			AntiKick.pendingKick = nil
		end
	end
end

function AntiKick.init(ws)
	AntiKick.ws = ws

	if not AntiKick.enabled then
		return
	end

	if AntiKick._conn then
		pcall(function()
			AntiKick._conn:Disconnect()
		end)
		AntiKick._conn = nil
	end

	-- Send any pending kick from a previous disconnect
	AntiKick.sendPendingKick()

	local conn = GuiService.ErrorMessageChanged:Connect(function()
		if AntiKick.rejoining then
			return
		end
		AntiKick.rejoining = true

		local reason = "Disconnected"
		pcall(function()
			local msg = GuiService:GetErrorMessage()
			if msg and msg ~= "" then
				reason = msg
			end
		end)

		AntiKick.sendKicked(reason)

		local placeId = game.PlaceId
		local jobId = game.JobId
		local player = Players.LocalPlayer

		local ok, mainSrc = pcall(function()
			return readfile("LuauMCP/main.luau")
		end)
		if ok and mainSrc and #mainSrc > 0 then
			pcall(function()
				queue_on_teleport(mainSrc)
			end)
		end

		local rejoined = false
		pcall(function()
			TeleportService:TeleportToPlaceInstance(placeId, jobId, player)
			rejoined = true
		end)
		if not rejoined then
			pcall(function()
				TeleportService:Teleport(placeId, player)
				rejoined = true
			end)
		end

		if not rejoined then
			AntiKick.rejoining = false
		end
	end)

	AntiKick._conn = conn
end

return AntiKick
