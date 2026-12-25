--!nocheck
-- Tabela da API do Roblox (api.json, gerado por make_api.py) e valores padrão das propriedades (base de reflexão do Lune).
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Load = require("./Load")

local Api = {}

local raw = serde.decode("json", fs.readFile(Load.root .. "/tools/sim/api.json")).classes
local database = roblox.getReflectionDatabase()

local infos = {}

-- Descritor de membro: { kind = "p"|"m"|"e"|"c", name, cat, type, r, w, x, n, y, params }
local function propertyDescriptor(name, text, class)
	local kind, flags = text:match("^(.-)|(.*)$")
	local cat, typeName = kind:match("^(%a):(.+)$")
	return {
		kind = "p",
		name = name,
		class = class,
		cat = cat,
		type = typeName,
		r = flags:find("r") ~= nil,
		w = flags:find("w") ~= nil,
		x = flags:find("x") ~= nil,
		n = flags:find("n") ~= nil,
	}
end

local function methodDescriptor(name, text, class)
	local flags, list = text:match("^(.-)|(.*)$")
	local params = {}
	if list ~= "" then
		for _, item in list:split(",") do
			local cat, typeName, optional = item:match("^(%a):([^?]+)(%??)$")
			table.insert(params, { cat = cat, type = typeName, optional = optional == "?" or cat == "G" })
		end
	end
	return { kind = "m", name = name, class = class, x = flags:find("x") ~= nil, y = flags:find("y") ~= nil, params = params }
end

-- Informação de uma classe com membros herdados já resolvidos.
function Api.class(name)
	local info = infos[name]
	if info then
		return info
	end
	local entry = raw[name]
	if not entry then
		return nil
	end
	local parent = if entry.s and raw[entry.s] then Api.class(entry.s) else nil
	local flags = entry.f or ""
	info = {
		name = name,
		parent = parent,
		notCreatable = flags:find("N") ~= nil,
		service = flags:find("S") ~= nil,
		members = if parent then table.clone(parent.members) else {},
		is = if parent then table.clone(parent.is) else {},
		chain = {},
	}
	info.is[name] = true
	for member, text in entry.p or {} do
		info.members[member] = propertyDescriptor(member, text, name)
	end
	for member, text in entry.m or {} do
		info.members[member] = methodDescriptor(member, text, name)
	end
	for member, text in entry.e or {} do
		info.members[member] = { kind = "e", name = member, class = name, x = text == "x" }
	end
	for member, text in entry.c or {} do
		info.members[member] = { kind = "c", name = member, class = name, x = text == "x" }
	end
	local current = info
	while current do
		table.insert(info.chain, current.name)
		current = current.parent
	end
	infos[name] = info
	return info
end

local function zero(descriptor)
	local cat, typeName = descriptor.cat, descriptor.type
	if cat == "P" then
		if typeName == "bool" then
			return false
		elseif typeName == "string" then
			return ""
		end
		return 0
	elseif cat == "E" then
		-- o padrão do motor é o item de menor valor; a ordem de GetEnumItems não é garantida
		local best
		for _, item in roblox.Enum[typeName]:GetEnumItems() do
			if not best or item.Value < best.Value then best = item end
		end
		return best
	elseif cat == "C" then
		return nil
	end
	local simple = {
		Vector3 = function()
			return roblox.Vector3.zero
		end,
		Vector2 = function()
			return roblox.Vector2.zero
		end,
		CFrame = function()
			return roblox.CFrame.identity
		end,
		Color3 = function()
			return roblox.Color3.new()
		end,
		UDim2 = function()
			return roblox.UDim2.new()
		end,
		UDim = function()
			return roblox.UDim.new()
		end,
		Content = function()
			return roblox.Content.none
		end,
		ContentId = function()
			return ""
		end,
		NumberRange = function()
			return roblox.NumberRange.new(0)
		end,
		Rect = function()
			return roblox.Rect.new(0, 0, 0, 0)
		end,
	}
	local make = simple[typeName]
	return if make then make() else nil
end

-- Diferenças conhecidas entre a base de reflexão e o que Instance.new devolve no motor.
local OVERRIDES = {
	UIListLayout = { VerticalAlignment = roblox.Enum.VerticalAlignment.Top, HorizontalAlignment = roblox.Enum.HorizontalAlignment.Left, FillDirection = roblox.Enum.FillDirection.Vertical },
	UIGridLayout = { VerticalAlignment = roblox.Enum.VerticalAlignment.Top, HorizontalAlignment = roblox.Enum.HorizontalAlignment.Left },
	TextLabel = { TextXAlignment = roblox.Enum.TextXAlignment.Center, TextYAlignment = roblox.Enum.TextYAlignment.Center },
	TextButton = { TextXAlignment = roblox.Enum.TextXAlignment.Center, TextYAlignment = roblox.Enum.TextYAlignment.Center },
	Sound = { TimeLength = 1.5, IsLoaded = true },
	Humanoid = { Health = 100, FloorMaterial = roblox.Enum.Material.Air },
	Camera = { ViewportSize = roblox.Vector2.new(1280, 720) },
	Workspace = { Gravity = 196.2, DistributedGameTime = 0 },
}

local NONE = {}
local defaults = {}
function Api.default(className, descriptor)
	local cache = defaults[className]
	if not cache then
		cache = {}
		defaults[className] = cache
	end
	local key = descriptor.name
	local value = cache[key]
	if value == nil then
		local over = OVERRIDES[className]
		if over and over[key] ~= nil then
			value = over[key]
		else
			local ok, class = pcall(function()
				return database:GetClass(className)
			end)
			if not cache["\0"] then
				cache["\0"] = if ok and class then class.DefaultProperties else {}
			end
			value = cache["\0"][key]
			if value == nil then
				value = zero(descriptor)
			elseif descriptor.type == "ContentId" and type(value) ~= "string" then
				value = value.Uri or ""
			end
		end
		if value == nil then
			value = NONE
		end
		cache[key] = value
	end
	if value == NONE then
		return nil
	end
	return value
end

function Api.exists(className)
	return raw[className] ~= nil
end

return Api
