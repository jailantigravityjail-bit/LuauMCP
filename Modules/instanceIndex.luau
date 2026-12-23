local HttpService = game:GetService("HttpService")

local InstanceIndex = {}

local KEYWORDS = {
	["and"] = true,
	["break"] = true,
	["do"] = true,
	["else"] = true,
	["elseif"] = true,
	["end"] = true,
	["false"] = true,
	["for"] = true,
	["function"] = true,
	["if"] = true,
	["in"] = true,
	["local"] = true,
	["nil"] = true,
	["not"] = true,
	["or"] = true,
	["repeat"] = true,
	["return"] = true,
	["then"] = true,
	["true"] = true,
	["until"] = true,
	["while"] = true,
	["continue"] = true,
	["export"] = true,
	["type"] = true,
	["typeof"] = true,
}

function InstanceIndex.formatName(name: string): string
	if name:match("^[%a_][%w_]*$") and not KEYWORDS[name] then
		return "." .. name
	end
	return "[" .. HttpService:JSONEncode(name) .. "]"
end

function InstanceIndex.getPath(instance: Instance): string
	local segments = {}
	local current: Instance? = instance

	while current and current ~= game do
		table.insert(segments, 1, current.Name)
		current = current.Parent
	end

	local path = if current == game then "game" else "<nil>"

	for _, name in ipairs(segments) do
		path ..= InstanceIndex.formatName(name)
	end

	return path
end

local function collect()
	local seen = {}
	local all = {}

	local function add(instance: Instance)
		if typeof(instance) == "Instance" and not seen[instance] then
			seen[instance] = true
			all[#all + 1] = instance
		end
	end

	local function addList(list)
		for _, instance in ipairs(list) do
			add(instance)
		end
	end

	addList(game:GetDescendants())

	for _, instance in ipairs(getnilinstances()) do
		if instance ~= game then
			add(instance)
			addList(instance:GetDescendants())
		end
	end

	addList(getinstances())
	addList(getscripts())
	addList(getloadedmodules())

	return all
end

local function build()
	local all = collect()

	local known = { [game] = true }
	for _, instance in ipairs(all) do
		known[instance] = true
	end

	local children = {}
	local roots = {}

	for _, instance in ipairs(all) do
		local parent = instance.Parent
		if parent and known[parent] then
			local list = children[parent]
			if not list then
				list = {}
				children[parent] = list
			end
			list[#list + 1] = instance
		else
			roots[#roots + 1] = instance
		end
	end

	local entries = {}
	local byName = {}

	local function addEntry(instance: Instance, path: string, name: string?)
		local entry = {
			name = name or instance.Name,
			className = instance.ClassName,
			path = path,
		}
		entries[#entries + 1] = entry

		local key = string.lower(entry.name)
		local list = byName[key]
		if not list then
			list = {}
			byName[key] = list
		end
		list[#list + 1] = entry
	end

	local stack = {}
	local stackSize = 0

	local function pushTree(root: Instance, base: string)
		stackSize += 1
		stack[stackSize] = { root, base .. InstanceIndex.formatName(root.Name) }

		while stackSize > 0 do
			local node = stack[stackSize]
			stackSize -= 1
			local instance = node[1]
			local path = node[2]

			addEntry(instance, path)

			local kids = children[instance]
			if kids then
				for i = #kids, 1, -1 do
					local child = kids[i]
					stackSize += 1
					stack[stackSize] = { child, path .. InstanceIndex.formatName(child.Name) }
				end
			end
		end
	end

	addEntry(game, "game", "game")

	local gameKids = children[game]
	if gameKids then
		for _, child in ipairs(gameKids) do
			pushTree(child, "game")
		end
	end

	for _, root in ipairs(roots) do
		pushTree(root, "<nil>")
	end

	return {
		entries = entries,
		byName = byName,
	}
end

local dirty = false
local cache

game.DescendantAdded:Connect(function()
	dirty = true
end)

game.DescendantRemoving:Connect(function()
	dirty = true
end)

function InstanceIndex.get(forceRefresh: boolean?)
	if forceRefresh or dirty or not cache then
		cache = build()
		dirty = false
	end

	return cache
end

return InstanceIndex