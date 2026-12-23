local HttpService = game:GetService("HttpService")

local DecompileScript = {}

local function findScriptByPath(path: string)
	local parts = path:split(".")
	local current = game
	
	for _, part in ipairs(parts) do
		current = current:FindFirstChild(part)
		if not current then
			return nil
		end
	end
	
	return current
end

function DecompileScript.handle(ws, data)
	local path = data.path
	if not path then
		ws:send(HttpService:JSONEncode({
			type = "decompile_result",
			requestId = data.requestId,
			error = "Missing path"
		}))
		return
	end

	local script = findScriptByPath(path)

	if not script then
		ws:send(HttpService:JSONEncode({
			type = "decompile_result",
			requestId = data.requestId,
			error = "Script not found: " .. path
		}))
		return
	end

	if not (script:IsA("LocalScript") or script:IsA("ModuleScript") or script:IsA("CoreScript")) then
		ws:send(HttpService:JSONEncode({
			type = "decompile_result",
			requestId = data.requestId,
			error = "Not a decompilable script type: " .. script.ClassName
		}))
		return
	end

	local success, source = pcall(function()
		return decompile(script)
	end)

	if not success then
		ws:send(HttpService:JSONEncode({
			type = "decompile_result",
			requestId = data.requestId,
			error = "Decompile failed: " .. tostring(source)
		}))
		return
	end

	ws:send(HttpService:JSONEncode({
		type = "decompile_result",
		requestId = data.requestId,
		path = path,
		source = source
	}))
end

return DecompileScript