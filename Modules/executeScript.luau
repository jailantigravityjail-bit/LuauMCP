local HttpService = game:GetService("HttpService")
local config = loadstring(readfile("LuauMCP/config.lua"))()

local ExecuteScript = {}

local function decode(script): string
	if type(script) == "string" then
		return script
	end
	local buf = buffer.create(#script)
	for i = 1, #script do
		buffer.writeu8(buf, i - 1, script[i])
	end
	return buffer.tostring(buf)
end

local function serialize(value)
	local kind = typeof(value)
	if kind == "nil" then
		return "nil"
	end
	if kind == "boolean" or kind == "number" or kind == "string" then
		return value
	end
	if kind == "Instance" then
		return value:GetFullName()
	end
	if kind == "table" then
		local ok, encoded = pcall(function()
			return HttpService:JSONEncode(value)
		end)
		if ok then
			return HttpService:JSONDecode(encoded)
		end
	end
	return tostring(value)
end

local function formatArgs(...)
	local args = table.pack(...)
	local parts = table.create(args.n)
	for i = 1, args.n do
		parts[i] = tostring(args[i])
	end
	return table.concat(parts, " ")
end

function ExecuteScript.handle(ws, data)
	local script = data.script
	if script == nil then
		ws:send(HttpService:JSONEncode({
			type = "execute_script_result",
			requestId = data.requestId,
			success = false,
			error = "Missing script",
			logs = {},
			returns = {}
		}))
		return
	end

	local chunk, compileError = loadstring(decode(script))
	if not chunk then
		ws:send(HttpService:JSONEncode({
			type = "execute_script_result",
			requestId = data.requestId,
			success = false,
			error = "Compile error: " .. tostring(compileError),
			logs = {},
			returns = {}
		}))
		return
	end

	local logs = {}
	local responded = false

	local function respond(payload)
		if responded then
			return
		end
		responded = true
		payload.type = "execute_script_result"
		payload.requestId = data.requestId
		ws:send(HttpService:JSONEncode(payload))
	end

	local function capture(level: string)
		return function(...)
			logs[#logs + 1] = { level = level, message = formatArgs(...) }
		end
	end

	local baseEnv = getfenv(chunk)
	setfenv(chunk, setmetatable({
		print = capture("print"),
		warn = capture("warn"),
	}, {
		__index = baseEnv,
		__newindex = baseEnv,
	}))

	task.delay(config.ExecuteTimeout, function()
		respond({
			success = true,
			yielded = true,
			logs = logs,
			returns = {}
		})
	end)

	task.spawn(function()
		local results = table.pack(pcall(chunk))
		if not results[1] then
			local message = tostring(results[2])
			logs[#logs + 1] = { level = "error", message = message }
			respond({
				success = false,
				error = "Runtime error: " .. message,
				logs = logs,
				returns = {}
			})
			return
		end

		local returns = {}
		for i = 2, results.n do
			returns[#returns + 1] = serialize(results[i])
		end

		respond({
			success = true,
			logs = logs,
			returns = returns
		})
	end)
end

return ExecuteScript
