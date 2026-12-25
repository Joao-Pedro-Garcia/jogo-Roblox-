--!strict
--[[
	Detail — o que é miúdo só existe de perto. Frascos, parafusos, puxadores e papéis somem além de um raio que depende da qualidade;
	a essa distância, com esta luz, a peça teria um ou dois pontos na tela.
	Mobília inteira some quando está a HOPS portas ou mais de quem olha: há paredes no meio. Paredes, portas e luzes nunca somem.
	Trabalha em fatias: nunca mais que SLICE móveis por quadro.
]]
local Workspace = game:GetService("Workspace")
local Client = script.Parent.Parent
local Quality = require(Client.Senses.Quality)

local RADIUS = { low = 32, medium = 56, high = 110 } :: { [string]: number }
local SLACK = 6 -- some um pouco depois de onde reaparece: não pisca na borda
local SLICE = 60
local SETTLE = 0.6 -- segundos para o móvel terminar de chegar pela rede
local LONG, BULK = 1.5, 0.5 -- maior lado e volume de uma miudeza

local HOPS = { low = 3, medium = 3, high = 4 } :: { [string]: number }
local NEVER_NEAR = 26 -- studs: mais perto que isto a mobília nunca some, seja qual for a planta

-- level: 0 = inteiro, 1 = sem miudezas, 2 = sumido
type Entry = { model: Model, parts: { BasePart }, rest: { BasePart }, room: number, at: Vector3, level: number }

local Detail: any = {
	_entries = {} :: { Entry },
	_index = {} :: { [Model]: Entry },
	_next = 1,
	_wait = {} :: { { model: Model, at: number } },
	_rooms = {} :: { [number]: any },
	_hops = {} :: { [number]: number },
	_here = -1,
}

local function small(part: BasePart): boolean
	local size = part.Size
	return math.max(size.X, size.Y, size.Z) < LONG
		and size.X * size.Y * size.Z < BULK
		and part.Transparency < 1
		and #part:GetChildren() == 0
end

function Detail:_register(model: Model)
	if self._index[model] or not model.Parent then
		return
	end
	local parts, rest = {}, {}
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			if small(item) then
				table.insert(parts, item)
				item.CastShadow = false -- sombra de parafuso custa igual à de um armário
			elseif item.Transparency < 1 then
				table.insert(rest, item)
			end
		end
	end
	local folder = model.Parent :: Instance
	local id = folder:GetAttribute("RoomId")
	local entry: Entry = {
		model = model,
		parts = parts,
		rest = rest,
		room = if type(id) == "number" then id else 0,
		at = model:GetPivot().Position,
		level = 0,
	}
	self._index[model] = entry
	table.insert(self._entries, entry)
end

local function show(entry: Entry, level: number)
	local before = entry.level
	entry.level = level
	if (before >= 1) ~= (level >= 1) then
		for _, part in entry.parts do
			part.LocalTransparencyModifier = if level >= 1 then 1 else 0
		end
	end
	if (before >= 2) ~= (level >= 2) then
		for _, part in entry.rest do
			part.LocalTransparencyModifier = if level >= 2 then 1 else 0
		end
	end
end

-- portas de distância entre a sala da câmera e todas as outras
function Detail:_survey(eye: Vector3)
	local here = 0
	for id, room in self._rooms do
		local d = eye - room.center
		if math.abs(d.X) <= room.half.X + 0.5 and math.abs(d.Z) <= room.half.Z + 0.5 and d.Y > -3 and d.Y < room.half.Y * 2 + 3 then
			here = id
			break
		end
	end
	if here == self._here then
		return
	end
	self._here = here
	table.clear(self._hops)
	if here == 0 then
		return
	end
	self._hops[here] = 0
	local queue, head = { here }, 1
	while queue[head] do
		local at = queue[head]
		head += 1
		local room = self._rooms[at]
		if room then
			for _, other in room.links do
				if not self._hops[other] then
					self._hops[other] = self._hops[at] + 1
					table.insert(queue, other)
				end
			end
		end
	end
end

function Detail:_watchRoom(folder: Instance)
	local id, center, size, links =
		folder:GetAttribute("RoomId"), folder:GetAttribute("Center"), folder:GetAttribute("Size"), folder:GetAttribute("Links")
	if type(id) == "number" and typeof(center) == "Vector3" and typeof(size) == "Vector3" and type(links) == "string" then
		local list = {}
		for other in string.gmatch(links, "%d+") do
			table.insert(list, tonumber(other) :: number)
		end
		self._rooms[id] = { center = center, half = size / 2, links = list }
	end
	local function add(item: Instance)
		if item:IsA("Model") and item:GetAttribute("Kind") ~= nil then
			table.insert(self._wait, { model = item, at = os.clock() + SETTLE })
		end
	end
	folder.ChildAdded:Connect(add)
	folder.ChildRemoved:Connect(function(item: Instance)
		local entry = self._index[item :: any]
		if entry then
			self._index[item :: any] = nil
			local at = table.find(self._entries, entry)
			if at then
				self._entries[at] = self._entries[#self._entries]
				self._entries[#self._entries] = nil
			end
			if entry.level > 0 then
				show(entry, 0) -- volta inteiro se o motor o trouxer de novo
			end
		end
	end)
	for _, item in folder:GetChildren() do
		add(item)
	end
end

function Detail:_watchMap(map: Instance)
	table.clear(self._entries)
	table.clear(self._index)
	table.clear(self._wait)
	table.clear(self._rooms)
	table.clear(self._hops)
	self._next, self._here = 1, -1
	local function room(item: Instance)
		if string.sub(item.Name, 1, 5) == "Sala_" then
			self:_watchRoom(item)
		end
	end
	map.ChildAdded:Connect(room)
	for _, item in map:GetChildren() do
		room(item)
	end
end

function Detail:render(_dt: number)
	local clock = os.clock()
	for _ = 1, 12 do
		local first = self._wait[1]
		if not first or first.at > clock then
			break
		end
		table.remove(self._wait, 1)
		self:_register(first.model)
	end
	local total = #self._entries
	if total == 0 then
		return
	end
	local eye = Workspace.CurrentCamera.CFrame.Position
	local quality = Quality.level()
	local radius, hops = RADIUS[quality] or RADIUS.medium, HOPS[quality] or HOPS.medium
	self:_survey(eye)
	for _ = 1, math.min(SLICE, total) do
		if self._next > total then
			self._next = 1
		end
		local entry = self._entries[self._next]
		self._next += 1
		local distance = (entry.at - eye).Magnitude
		local away = self._hops[entry.room]
		local level = if distance > radius + (if entry.level == 0 then SLACK else 0) then 1 else 0
		if away and away >= hops and distance > NEVER_NEAR then
			level = 2
		end
		if level ~= entry.level then
			show(entry, level)
		end
	end
end

function Detail:start()
	local map = Workspace:FindFirstChild("Expedicao")
	if map then
		self:_watchMap(map)
	end
	Workspace.ChildAdded:Connect(function(item: Instance)
		if item.Name == "Expedicao" then
			self:_watchMap(item)
		end
	end)
end

return Detail
