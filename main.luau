local HttpService = game:GetService("HttpService")

if getgenv().Loaded then
	return
end
getgenv().Loaded = true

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

local config = loadstring(readfile("LuauMCP/config.lua"))()
local LWebSocket = loadstring(readfile("LuauMCP/Connection/WebSocket.luau"))()
local DecompileScript = loadstring(readfile("LuauMCP/Modules/decompileScript.luau"))()
local ExecuteScript = loadstring(readfile("LuauMCP/Modules/executeScript.luau"))()
local InstanceIndex = loadstring(readfile("LuauMCP/Modules/instanceIndex.luau"))()
local FindObject = loadstring(readfile("LuauMCP/Modules/findObject.luau"))()
local DumpGame = loadstring(readfile("LuauMCP/Modules/dumpGame.luau"))()
local AntiKick = loadstring(readfile("LuauMCP/Modules/antiKick.luau"))()

local function connect()
	local ws = LWebSocket.new(config.WebSocketURI)

	ws:onOpen(function()
		print("[LWebSocket] Connected to", config.WebSocketURI)
		ws:send(HttpService:JSONEncode({type = "hello", payload = "LuauMCP connected"}))
	end)

	ws:onMessage(function(msg)
		local data = HttpService:JSONDecode(msg)
		if data.type == "decompile_script" then
			DecompileScript.handle(ws, data)
		elseif data.type == "execute_script" then
			ExecuteScript.handle(ws, data)
		elseif data.type == "find_object" then
			FindObject.handle(ws, data, InstanceIndex)
		elseif data.type == "dump_game" then
			DumpGame.handle(ws, data, InstanceIndex)
		end
	end)

	ws:onClose(function(code, reason)
		print("[LWebSocket] Disconnected:", code, reason)
		if AntiKick.rejoining then
			return
		end
		task.delay(3, function()
			print("[LWebSocket] Reconnecting...")
			local newWs = connect()
			AntiKick.init(newWs)
		end)
	end)

	ws:onError(function(err)
		print("[LWebSocket] Error:", err)
	end)

	AntiKick.init(ws)

	return ws
end

local ws = connect()

print("[LuauMCP] LWebSocket running final version")
