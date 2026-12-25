--!nocheck
-- Tipos de valor que o Lune não traz (TweenInfo, RaycastParams, Random...) e o ambiente global dos scripts.
local datetime = require("@lune/datetime")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Kernel = require("./Kernel")

local Values = {}
local names = Kernel.TYPE_NAMES
local typeof = Kernel.typeof
local Enum, Vector3 = roblox.Enum, roblox.Vector3

local function expect(value, kind, index, level)
	if typeof(value) ~= kind then
		error("invalid argument #" .. index .. " (" .. kind .. " expected, got " .. typeof(value) .. ")", level + 1)
	end
end

-- Objeto imutável com campos fixos
local function readonly(typeName, fields)
	local meta = { __tostring = function()
		return typeName
	end }
	names[meta] = typeName
	meta.__index = function(self, key)
		local value = self.__fields[key]
		if value == nil and not fields[key] then
			error(tostring(key) .. " is not a valid member of " .. typeName, 2)
		end
		return value
	end
	meta.__newindex = function(_, key)
		error(tostring(key) .. " cannot be assigned to", 2)
	end
	return function(data)
		return setmetatable({ __fields = data }, meta)
	end
end

local makeTweenInfo = readonly("TweenInfo", { Time = true, EasingStyle = true, EasingDirection = true, RepeatCount = true, Reverses = true, DelayTime = true })
Values.TweenInfo = {
	new = function(time, style, direction, repeatCount, reverses, delayTime)
		if time ~= nil then
			expect(time, "number", 1, 2)
		end
		if style ~= nil and (typeof(style) ~= "EnumItem" or not tostring(style):find("^Enum%.EasingStyle%.")) then
			error("Unable to cast " .. tostring(style) .. " to EasingStyle", 2)
		end
		if direction ~= nil and (typeof(direction) ~= "EnumItem" or not tostring(direction):find("^Enum%.EasingDirection%.")) then
			error("Unable to cast " .. tostring(direction) .. " to EasingDirection", 2)
		end
		return makeTweenInfo({
			Time = time or 1,
			EasingStyle = style or Enum.EasingStyle.Quad,
			EasingDirection = direction or Enum.EasingDirection.Out,
			RepeatCount = repeatCount or 0,
			Reverses = reverses == true,
			DelayTime = delayTime or 0,
		})
	end,
}

Values.RaycastResult = readonly("RaycastResult", { Instance = true, Position = true, Normal = true, Distance = true, Material = true })

-- Objeto com propriedades conferidas (RaycastParams, OverlapParams)
local function paramsType(typeName, defaults, methods)
	local meta = {}
	names[meta] = typeName
	meta.__index = function(self, key)
		if methods[key] then
			return methods[key]
		end
		local value = self.__fields[key]
		if value == nil then
			error(tostring(key) .. " is not a valid member of " .. typeName, 2)
		end
		return value
	end
	meta.__newindex = function(self, key, value)
		local default = defaults[key]
		if default == nil then
			error(tostring(key) .. " is not a valid member of " .. typeName, 2)
		end
		if typeof(value) ~= typeof(default) then
			error("Unable to assign property " .. key .. ". " .. typeof(default) .. " expected, got " .. typeof(value), 2)
		end
		if key == "FilterDescendantsInstances" then
			for _, item in value do
				if typeof(item) ~= "Instance" then
					error("Unable to cast value to Object", 2)
				end
			end
			value = table.clone(value)
			self.__fields.version += 1
		end
		self.__fields[key] = value
	end
	return {
		new = function()
			local fields = table.clone(defaults)
			fields.version = 0
			return setmetatable({ __fields = fields }, meta)
		end,
	}
end
local filterMethods = {
	AddToFilter = function(self, items)
		local list = table.clone(self.__fields.FilterDescendantsInstances)
		for _, item in if typeof(items) == "Instance" then { items } else items do
			table.insert(list, item)
		end
		self.FilterDescendantsInstances = list
	end,
}
Values.RaycastParams = paramsType("RaycastParams", {
	FilterDescendantsInstances = {},
	FilterType = Enum.RaycastFilterType.Exclude,
	IgnoreWater = false,
	CollisionGroup = "Default",
	RespectCanCollide = false,
	BruteForceAllSlow = false,
}, filterMethods)
Values.OverlapParams = paramsType("OverlapParams", {
	FilterDescendantsInstances = {},
	FilterType = Enum.RaycastFilterType.Exclude,
	MaxParts = 0,
	CollisionGroup = "Default",
	RespectCanCollide = false,
	BruteForceAllSlow = false,
}, filterMethods)

-- Random: mesma interface; a sequência não é a do motor (nada no jogo pode depender dela).
local RandomMeta = {}
names[RandomMeta] = "Random"
local randomMethods = {}
RandomMeta.__index = function(_, key)
	return randomMethods[key] or error(tostring(key) .. " is not a valid member of Random", 2)
end
local function nextState(self)
	-- Park–Miller: cabe em double sem perder precisão
	self.__seed = (self.__seed * 48271) % 2147483647
	return (self.__seed - 1) / 2147483646
end
function randomMethods.NextNumber(self, min, max)
	local value = nextState(self)
	return if min then min + value * (max - min) else value
end
function randomMethods.NextInteger(self, min, max)
	expect(min, "number", 1, 2)
	expect(max, "number", 2, 2)
	if min > max then
		error("invalid argument #2 to 'NextInteger' (interval is empty)", 2)
	end
	return min + math.min(math.floor(nextState(self) * (max - min + 1)), max - min)
end
function randomMethods.NextUnitVector(self)
	local z = nextState(self) * 2 - 1
	local angle = nextState(self) * 2 * math.pi
	local radius = math.sqrt(1 - z * z)
	return Vector3.new(radius * math.cos(angle), radius * math.sin(angle), z)
end
function randomMethods.Shuffle(self, list)
	for index = #list, 2, -1 do
		local other = randomMethods.NextInteger(self, 1, index)
		list[index], list[other] = list[other], list[index]
	end
end
function randomMethods.Clone(self)
	return setmetatable({ __seed = self.__seed }, RandomMeta)
end

-- ===== JSON =====
local function encodable(value, K)
	local kind = typeof(value)
	if kind == "table" then
		local count = 0
		for _ in value do
			count += 1
		end
		local out = {}
		if count == #value then
			for index, item in value do
				out[index] = encodable(item, K)
			end
		else
			for key, item in value do
				out[tostring(key)] = encodable(item, K)
			end
		end
		return out
	elseif kind == "string" or kind == "boolean" then
		return value
	elseif kind == "number" then
		return if value ~= value or value == math.huge or value == -math.huge then 0 else value
	end
	-- o motor troca o que não sabe codificar por null, com aviso
	K.record("warn", "JSONEncode: " .. kind .. " vira null")
	return nil
end
function Values.jsonEncode(value, K)
	return serde.encode("json", encodable(value, K))
end
function Values.jsonDecode(text)
	local ok, value = pcall(serde.decode, "json", text)
	if not ok then
		error("Can't parse JSON", 3)
	end
	return value
end

-- ===== ambiente dos scripts =====
local PASS = {
	"Vector3",
	"Vector2",
	"CFrame",
	"Color3",
	"UDim",
	"UDim2",
	"Rect",
	"NumberRange",
	"NumberSequence",
	"NumberSequenceKeypoint",
	"ColorSequence",
	"ColorSequenceKeypoint",
	"BrickColor",
	"Font",
	"Ray",
	"Region3",
	"Region3int16",
	"Vector3int16",
	"Vector2int16",
	"PhysicalProperties",
	"Axes",
	"Faces",
	"Enum",
}
local LUA = {
	"assert",
	"error",
	"getmetatable",
	"setmetatable",
	"ipairs",
	"pairs",
	"next",
	"pcall",
	"xpcall",
	"rawequal",
	"rawget",
	"rawlen",
	"rawset",
	"select",
	"tonumber",
	"tostring",
	"unpack",
	"newproxy",
	"string",
	"table",
	"bit32",
	"utf8",
	"coroutine",
	"buffer",
	"debug",
	"gcinfo",
	"vector",
}

function Values.environment(K, options)
	local startWall = options.startTime or datetime.now().unixTimestamp
	local env = {}
	for _, name in PASS do
		env[name] = roblox[name]
	end
	local globals = getfenv(1)
	for _, name in LUA do
		env[name] = globals[name]
	end
	env.vector = vector
	env.buffer = buffer

	-- atalhos que o Lune não tem
	env.Vector3 = setmetatable({
		FromNormalId = function(normal)
			local item = K.coerce(normal, "E", "NormalId")
			local axis = { Right = { 1, 0, 0 }, Left = { -1, 0, 0 }, Top = { 0, 1, 0 }, Bottom = { 0, -1, 0 }, Back = { 0, 0, 1 }, Front = { 0, 0, -1 } }
			return Vector3.new(table.unpack(axis[item.Name]))
		end,
		FromAxis = function(value)
			return if value.Name == "X" then Vector3.xAxis elseif value.Name == "Y" then Vector3.yAxis else Vector3.zAxis
		end,
	}, { __index = roblox.Vector3 })
	env.Color3 = setmetatable({
		toHSV = function(color)
			return color:ToHSV()
		end,
	}, { __index = roblox.Color3 })

	local contentMeta = {}
	names[contentMeta] = "Content"
	contentMeta.__index = function(self, key)
		local fields = { Uri = false, Object = self.__object, SourceType = Enum.ContentSourceType.Object }
		if fields[key] == nil then
			error(tostring(key) .. " is not a valid member of Content", 2)
		end
		return fields[key] or nil
	end
	contentMeta.__eq = function(a, b)
		return a.__object == b.__object
	end
	env.Content = {
		none = roblox.Content.none,
		fromUri = function(uri)
			expect(uri, "string", 1, 2)
			return roblox.Content.fromUri(uri)
		end,
		fromAssetId = function(id)
			expect(id, "number", 1, 2)
			return roblox.Content.fromUri("rbxassetid://" .. string.format("%d", id))
		end,
		fromObject = function(object)
			if typeof(object) ~= "Instance" or not object.__object then
				error("Content.fromObject: esperado EditableMesh/EditableImage", 2)
			end
			return setmetatable({ __object = object }, contentMeta)
		end,
	}

	env.TweenInfo = Values.TweenInfo
	env.RaycastParams = Values.RaycastParams
	env.OverlapParams = Values.OverlapParams
	env.Random = {
		new = function(seed)
			seed = seed or math.random(1, 2 ^ 31 - 2)
			return setmetatable({ __seed = math.floor(math.abs(seed)) % 2147483645 + 1 }, RandomMeta)
		end,
	}
	env.DateTime = {
		now = function()
			return datetime.fromUnixTimestamp(startWall + K.now)
		end,
		fromUnixTimestamp = datetime.fromUnixTimestamp,
		fromUnixTimestampMillis = function(millis)
			return datetime.fromUnixTimestamp(millis / 1000)
		end,
		fromIsoDate = datetime.fromIsoDate,
		fromUniversalTime = function(year, month, day, hour, minute, second)
			return datetime.fromUniversalTime({ year = year, month = month or 1, day = day or 1, hour = hour or 0, minute = minute or 0, second = second or 0 })
		end,
		fromLocalTime = function(year, month, day, hour, minute, second)
			return datetime.fromLocalTime({ year = year, month = month or 1, day = day or 1, hour = hour or 0, minute = minute or 0, second = second or 0 })
		end,
	}

	env.typeof = typeof
	env.type = function(value)
		local kind = type(value)
		if kind == "table" then
			local meta = getmetatable(value)
			return if meta and names[meta] then "userdata" else "table"
		elseif kind == "userdata" and typeof(value) == "Vector3" then
			return "vector"
		end
		return kind
	end

	-- math.random com semente própria: a mesma simulação repete os mesmos números
	local stream = setmetatable({ __seed = (options.seed or 1) % 2147483645 + 1 }, RandomMeta)
	local simMath = table.clone(math)
	simMath.random = function(min, max)
		if min == nil then
			return stream:NextNumber()
		elseif max == nil then
			return stream:NextInteger(1, min)
		end
		return stream:NextInteger(min, max)
	end
	simMath.randomseed = function(seed)
		stream.__seed = math.floor(math.abs(seed)) % 2147483645 + 1
	end
	env.math = simMath
	K.random = stream

	local CLOCK_BASE = 1000 -- os.clock nunca começa em zero no motor
	env.os = {
		clock = function()
			return CLOCK_BASE + K.now
		end,
		time = function(parts)
			return if parts then os.time(parts) else math.floor(startWall + K.now)
		end,
		date = os.date,
		difftime = os.difftime,
	}
	K.wallTime = function()
		return startWall + K.now
	end
	env.time = function()
		return K.now
	end
	env.tick = function()
		return startWall + K.now
	end
	env.elapsedTime = env.time

	local task = K.task
	env.task = task
	env.wait = function(seconds)
		return task.wait(math.max(seconds or 0, 1 / 30)), K.now
	end
	env.spawn = function(fn)
		task.delay(0, fn)
	end
	env.delay = function(seconds, fn)
		task.delay(seconds, fn)
	end

	local function join(...)
		local parts = table.pack(...)
		for index = 1, parts.n do
			parts[index] = tostring(parts[index])
		end
		return table.concat(parts, " ")
	end
	env.print = function(...)
		K.record("print", join(...))
	end
	env.warn = function(...)
		K.record("warn", join(...))
	end
	env.Instance = K.Instance
	env.shared = {}
	env._VERSION = "Luau"
	env.settings = nil
	return env
end

return Values
