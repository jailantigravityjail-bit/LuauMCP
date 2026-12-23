local LWebSocket = require(script.Connection.WebSocket)
local config = require(script.config)

local ws = LWebSocket.new(config.WebSocketURI)

ws:onOpen(function()
	print("[LWebSocket] Connected to", config.WebSocketURI)
	ws:send('{"type":"hello","payload":"LuauMCP connected"}')
end)

ws:onMessage(function(message: string)
	print("[LWebSocket] Received:", message)
end)

ws:onClose(function(code: number, reason: string)
	print("[LWebSocket] Disconnected:", code, reason)
end)

ws:onError(function(err: string)
	warn("[LWebSocket] Error:", err)
end)

ws:connect()

print("[LuauMCP] Initialized")

return ws