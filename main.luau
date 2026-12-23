local HttpService = game:GetService("HttpService")

local cache = isfile("LuauMCP/.cache.json") and HttpService:JSONDecode(readfile("LuauMCP/.cache.json")) or {}

local tree = HttpService:JSONDecode(game:HttpGet("https://api.github.com/repos/jailantigravityjail-bit/LuauMCP/git/trees/main?recursive=1")).tree

for _, item in ipairs(tree) do
	if item.type == "blob" then
		local path = "LuauMCP/" .. item.path
		if path:match("%.luau$") or path:match("%.lua$") or path:match("%.json$") then
			if cache[item.path] == item.sha then
				continue
			end
			
			local dir = path:match("^(.+)/[^/]+$")
			if dir then makefolder(dir) end
			
			local content = game:HttpGet("https://raw.githubusercontent.com/jailantigravityjail-bit/LuauMCP/main/" .. item.path)
			writefile(path, content)
			cache[item.path] = item.sha
		end
	end
end

writefile("LuauMCP/.cache.json", HttpService:JSONEncode(cache))
print("[LuauMCP] Synced to LuauMCP/")

local log = {}
local function note(msg)
	table.insert(log, msg)
	writefile("LuauMCP/debug.log", table.concat(log, "\n"))
end

local ok, err = xpcall(function()
	note("start")
	local config = loadstring(readfile("LuauMCP/config.lua"))()
	note("config loaded: " .. tostring(config.WebSocketURI))

	local LWebSocket = loadstring(readfile("LuauMCP/Connection/WebSocket.luau"))()
	note("LWebSocket loaded: " .. tostring(LWebSocket))

	local DecompileScript = loadstring(readfile("LuauMCP/Modules/decompileScript.luau"))()
	note("DecompileScript loaded: " .. tostring(DecompileScript))

	local ws = LWebSocket.new(config.WebSocketURI)
	note("ws created: " .. tostring(ws.ws))

	ws:onOpen(function()
		print("[LWebSocket] Connected to", config.WebSocketURI)
		note("onOpen fired")
		ws:send(HttpService:JSONEncode({type = "hello", payload = "LuauMCP connected"}))
		note("hello sent")
	end)

	ws:onMessage(function(msg)
		note("message received: " .. tostring(msg))
		local data = HttpService:JSONDecode(msg)
		if data.type == "decompile_script" then
			DecompileScript.handle(ws, data)
		end
	end)

	ws:onClose(function()
		note("closed")
	end)

	ws:onError(function(e)
		note("websocket error: " .. tostring(e))
	end)

	ws:connect()
	note("ws:connect() called")

	print("[LuauMCP] LWebSocket running with decompile handler")
end, debug.traceback)

if not ok then
	note("ERROR: " .. tostring(err))
end