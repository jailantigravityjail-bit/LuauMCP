local LWebSocket = {}
LWebSocket.__index = LWebSocket

function LWebSocket.new(url: string)
	local self = setmetatable({}, LWebSocket)
	self.ws = WebSocket.new(url)
	self.callbacks = {}
	return self
end

function LWebSocket:connect()
	WebSocket.connect(self.ws)
	if self.callbacks.onOpen then
		task.spawn(self.callbacks.onOpen)
	end
end

function LWebSocket:send(data: string)
	self.ws:Send(data)
end

function LWebSocket:close(code: number?, reason: string?)
	self.ws:Close(code or 1000, reason or "Normal closure")
end

function LWebSocket:onOpen(fn: () -> ())
	self.callbacks.onOpen = fn
end

function LWebSocket:onMessage(fn: (string) -> ())
	self.ws.OnMessage:Connect(fn)
end

function LWebSocket:onClose(fn: (number, string) -> ())
	self.ws.OnClose:Connect(fn)
end

function LWebSocket:onError(fn: (string) -> ())
	self.ws.OnError:Connect(fn)
end

return LWebSocket