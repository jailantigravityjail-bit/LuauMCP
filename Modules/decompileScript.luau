local HttpService = game:GetService("HttpService")

local DecompileScript = {}

local ALLOWED_METHODS = {
	GetService = true,
	FindFirstChild = true,
	FindFirstChildOfClass = true,
	FindFirstChildWhichIsA = true,
	GetChildren = true,
	GetDescendants = true,
}

local function findByPath(path: string): (Instance?, string?)
	local normalized = path:gsub(":%s*WaitForChild%s*%(", ":FindFirstChild(")

	for method in normalized:gmatch(":%s*([%w_]+)%s*%(") do
		if not ALLOWED_METHODS[method] then
			return nil, "Method not allowed: " .. method
		end
	end

	local env = {
		game = game,
		workspace = game:GetService("Workspace"),
	}
	for _, service in ipairs(game:GetChildren()) do
		env[service.Name] = service
	end

	local chunk = loadstring("return " .. normalized)
	if not chunk then
		return nil, "Could not parse path"
	end

	setfenv(chunk, env)

	local ok, result = pcall(chunk)
	if not ok then
		return nil, tostring(result)
	end

	if typeof(result) ~= "Instance" then
		return nil, "Path did not resolve to an Instance"
	end

	return result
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

	local script, err = findByPath(path)

	if not script then
		ws:send(HttpService:JSONEncode({
			type = "decompile_result",
			requestId = data.requestId,
			error = "Script not found: " .. path .. (err and (" (" .. err .. ")") or "")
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