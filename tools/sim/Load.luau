--!nocheck
--[[
	Load — carrega módulos PUROS (Shared/Gen, Config, Content, Util) direto dos arquivos, sem motor simulado. Rápido.
	Uso:  local Load = require("./Load")            (a partir de tools/sim)
	      local load = require("../tools/sim/Load") (a partir de tests)
	      local Generator = load.shared("Gen/Generator")
	Para código que usa Instance, serviços, eventos etc. use tools/sim/Sim.luau.
]]
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local task = require("@lune/task")

local Load = {}
local ROOT = process.cwd:gsub("[/\\]+$", "")
while not fs.isFile(ROOT .. "/default.project.json") do
	local parent = ROOT:match("^(.*)/[^/]+$")
	assert(parent, "rode a partir do repositório")
	ROOT = parent
end
Load.root = ROOT

local cache = {}
local proxies = {}
local proxyMeta = {}

local function proxy(path)
	local existing = proxies[path]
	if existing then
		return existing
	end
	local node = setmetatable({ __path = path }, proxyMeta)
	proxies[path] = node
	return node
end

local function exists(path)
	return fs.isFile(path .. ".luau") or fs.isDir(path) or fs.isFile(path .. ".server.luau") or fs.isFile(path .. ".client.luau")
end

proxyMeta.__index = function(self, key)
	local path = rawget(self, "__path")
	if key == "Parent" then
		return proxy(path:match("^(.*)/[^/]+$"))
	elseif key == "Name" then
		return path:match("([^/]+)$")
	elseif key == "WaitForChild" then
		return function(_, name)
			return proxy(path .. "/" .. name)
		end
	elseif key == "FindFirstChild" then
		return function(_, name)
			return if exists(path .. "/" .. name) then proxy(path .. "/" .. name) else nil
		end
	elseif key == "GetChildren" then
		return function()
			local out, seen = {}, {}
			local names = fs.readDir(path)
			table.sort(names)
			for _, name in names do
				local base = name:gsub("%.luau$", "")
				if base ~= "init" and not seen[base] and not name:match("^%.") then
					seen[base] = true
					table.insert(out, proxy(path .. "/" .. base))
				end
			end
			return out
		end
	elseif key == "IsA" then
		return function(_, class)
			local isModule = fs.isFile(path .. ".luau") or fs.isFile(path .. "/init.luau")
			return if class == "ModuleScript" then isModule else class == "Folder" and not isModule
		end
	end
	return proxy(path .. "/" .. key)
end

local services = {
	ReplicatedStorage = setmetatable({}, {
		__index = function(_, key)
			if key == "WaitForChild" or key == "FindFirstChild" then
				return function(_, name)
					return if name == "Shared" then proxy(ROOT .. "/src/shared") else nil
				end
			end
			return if key == "Shared" then proxy(ROOT .. "/src/shared") else nil
		end,
	}),
}
local game = {
	GetService = function(_, name)
		local service = services[name]
		if not service then
			error("Load: módulo puro pediu o serviço " .. name .. " (use o motor simulado)", 2)
		end
		return service
	end,
}

local globals = { game = game, task = task, warn = warn, typeof = typeof }
for _, name in { "Vector3", "Vector2", "CFrame", "Color3", "UDim", "UDim2", "Enum", "NumberRange", "NumberSequence", "ColorSequence" } do
	globals[name] = roblox[name]
end

local function requireProxy(node)
	assert(type(node) == "table" and rawget(node, "__path"), "require: esperado um módulo")
	local path = rawget(node, "__path")
	local file = if fs.isFile(path .. ".luau") then path .. ".luau" else path .. "/init.luau"
	local entry = cache[file]
	if entry then
		if entry.loading then
			error("dependência circular em " .. file, 2)
		end
		return entry.value
	end
	assert(fs.isFile(file), "módulo não encontrado: " .. path)
	entry = { loading = true }
	cache[file] = entry
	local env = table.clone(globals)
	env.script = node
	env.require = requireProxy
	local chunk = luau.load(fs.readFile(file), { debugName = file:sub(#ROOT + 2), environment = env, codegenEnabled = true })
	entry.value = chunk()
	entry.loading = false
	return entry.value
end

function Load.shared(path)
	return requireProxy(proxy(ROOT .. "/src/shared/" .. path))
end
function Load.file(path) -- caminho a partir da raiz, sem .luau
	return requireProxy(proxy(ROOT .. "/" .. path))
end
function Load.reset()
	table.clear(cache)
end

return Load
