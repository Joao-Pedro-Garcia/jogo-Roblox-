--!strict
--[[
	Detail — o que é miúdo só existe de perto. Frascos, parafusos, puxadores e papéis somem além de um raio que depende da qualidade;
	paredes, portas e móveis inteiros nunca somem. É o maior alívio possível para o celular sem mudar o que se vê: a essa distância,
	com esta luz, a peça teria um ou dois pontos na tela.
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

type Entry = { model: Model, parts: { BasePart }, at: Vector3, hidden: boolean }

local Detail: any = { _entries = {} :: { Entry }, _index = {} :: { [Model]: Entry }, _next = 1, _wait = {} :: { { model: Model, at: number } }, hidden = 0 }

local function small(part: BasePart): boolean
	local size = part.Size
	return math.max(size.X, size.Y, size.Z) < LONG and size.X * size.Y * size.Z < BULK and part.Transparency < 1 and #part:GetChildren() == 0
end

function Detail:_register(model: Model)
	if self._index[model] or not model.Parent then
		return
	end
	local parts = {}
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") and small(item) then
			table.insert(parts, item)
			item.CastShadow = false -- sombra de parafuso custa igual à de um armário
		end
	end
	if #parts == 0 then
		return
	end
	local entry: Entry = { model = model, parts = parts, at = model:GetPivot().Position, hidden = false }
	self._index[model] = entry
	table.insert(self._entries, entry)
end

local function show(entry: Entry, visible: boolean)
	entry.hidden = not visible
	for _, part in entry.parts do
		part.LocalTransparencyModifier = if visible then 0 else 1
	end
end

function Detail:_watchRoom(folder: Instance)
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
			if entry.hidden then
				show(entry, true) -- volta inteiro se o motor o trouxer de novo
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
	self._next = 1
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
	local radius = RADIUS[Quality.level()] or RADIUS.medium
	for _ = 1, math.min(SLICE, total) do
		if self._next > total then
			self._next = 1
		end
		local entry = self._entries[self._next]
		self._next += 1
		local distance = (entry.at - eye).Magnitude
		if entry.hidden and distance < radius then
			show(entry, true)
		elseif not entry.hidden and distance > radius + SLACK then
			show(entry, false)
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
