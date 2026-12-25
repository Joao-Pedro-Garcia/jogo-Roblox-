--!strict
--[[
	Nav — malha de navegação do mapa (tipo Nav de Server/Api.luau, coordenadas LOCAIS em studs).
	Cada sala tem sua máscara de células de Balance.NAV_CELL: 0 = bloqueada, 1 = apertada (só o jogador passa bem), 2 = folgada.
	Entre salas só se passa por porta, então o caminho é: grafo de portas (Dijkstra) + campos de distância pré-calculados porta → célula
	dentro de cada sala. Descer um campo é barato; os trechos porta → porta ficam guardados já alisados.
]]
local Shared = script.Parent.Parent
local Balance = require(Shared.Config.Balance)
local PropDefs = require(script.Parent.PropDefs)
local Types = require(Shared.Types)
local Rng = require(Shared.Util.Rng)

local Nav = {} :: any
Nav.__index = Nav

local CELL, TILE, WALL = Balance.NAV_CELL, Balance.TILE, Balance.WALL
local PER_TILE = math.floor(TILE / CELL + 0.5)
local AGENT = Balance.AGENT_RADIUS
local COMFORT = 1.85 -- raio da maior criatura que anda: caminhos preferem ter essa folga
local TIGHT_COST = 3.2 -- quanto custa a mais espremer-se por célula apertada
local DIAGONAL = math.sqrt(2)
local STEP_OVER = 0.6 -- objeto mais baixo que isto não atrapalha a passagem
local HEAD_ROOM = 6 -- objeto apoiado acima disto passa por cima da cabeça
local DOOR_MARGIN = 1.6 -- pontos do caminho antes e depois do vão, para cruzar a porta de frente
local DEFAULT_SEARCH = 12

export type Mask = {
	roomId: number,
	x0: number, -- canto da sala em studs
	z0: number,
	cols: number, -- células em X
	rows: number, -- células em Z
	cell: { number }, -- [cx * rows + cz + 1], cx/cz a partir de 0
}
export type Nav = {
	roomAt: (self: Nav, x: number, z: number) -> number,
	floorAt: (self: Nav, x: number, z: number) -> number,
	walkable: (self: Nav, x: number, z: number) -> boolean,
	nearestWalkable: (self: Nav, x: number, z: number, maxRadius: number?) -> (number?, number?),
	path: (self: Nav, fromX: number, fromZ: number, toX: number, toZ: number, blocked: ((doorId: number) -> boolean)?) -> { Vector3 }?,
	distance: (self: Nav, fromX: number, fromZ: number, toX: number, toZ: number, blocked: ((doorId: number) -> boolean)?) -> number,
	randomPoint: (self: Nav, roomId: number, rng: Rng.Rng) -> (number, number),
	roomPath: (self: Nav, fromRoom: number, toRoom: number, blocked: ((doorId: number) -> boolean)?) -> { number }?,
	doorsOf: (self: Nav, roomId: number) -> { number },
	sees: (self: Nav, fromX: number, fromZ: number, toX: number, toZ: number, closed: ((doorId: number) -> boolean)?) -> boolean,
	-- extras para o gerador e para quem quiser se antecipar
	warm: (self: Nav) -> (), -- calcula já todos os campos e trechos (evita custo na primeira busca)
	masks: { [number]: Mask },
	layout: Types.Layout,
}

local NEIGHBORS = {
	{ 1, 0, 1 },
	{ -1, 0, 1 },
	{ 0, 1, 1 },
	{ 0, -1, 1 },
	{ 1, 1, DIAGONAL },
	{ 1, -1, DIAGONAL },
	{ -1, 1, DIAGONAL },
	{ -1, -1, DIAGONAL },
}

-- vão por onde se passa de fato, descontado o batente
function Nav.clearWidth(door: Types.Door): number
	if door.kind == "open" then
		return door.width
	end
	return door.width - (TILE - Balance.DOOR_CLEAR)
end

-- ===== máscara de uma sala =====
function Nav.maskOf(layout: Types.Layout, room: Types.Room, props: { Types.Prop }): Mask
	local rect = room.rect
	local cols, rows = (rect.x1 - rect.x0 + 1) * PER_TILE, (rect.z1 - rect.z0 + 1) * PER_TILE
	local x0, z0 = (rect.x0 - 1) * TILE, (rect.z0 - 1) * TILE
	local W, D = cols * CELL, rows * CELL
	local cell = table.create(cols * rows, 2)

	-- paredes: faixa junto às quatro bordas
	local half = WALL / 2
	for cx = 0, cols - 1 do
		local x = (cx + 0.5) * CELL
		local gapX = math.min(x, W - x) - half
		for cz = 0, rows - 1 do
			local z = (cz + 0.5) * CELL
			local gap = math.min(gapX, math.min(z, D - z) - half)
			if gap < COMFORT then
				cell[cx * rows + cz + 1] = if gap < AGENT then 0 else 1
			end
		end
	end
	-- vãos: abre a faixa da parede na largura livre da porta
	for _, id in room.doors do
		local door = layout.doors[id]
		local clear = Nav.clearWidth(door) / 2
		local at = if door.axis == "x" then door.x - x0 else door.z - z0
		local line = if door.axis == "x" then door.z - z0 else door.x - x0
		local across, along = if door.axis == "x" then rows else cols, if door.axis == "x" then cols else rows
		local low = line < across * CELL / 2 -- parede do lado menor?
		for a = math.max(0, math.floor((at - clear) / CELL)), math.min(along - 1, math.floor((at + clear) / CELL)) do
			local gap = clear - math.abs((a + 0.5) * CELL - at)
			if gap >= AGENT then
				local value = if gap >= COMFORT then 2 else 1
				for depth = 0, 1 do
					local b = if low then depth else across - 1 - depth
					local index = if door.axis == "x" then a * rows + b + 1 else b * rows + a + 1
					-- não abre por cima de outra parede (porta junto ao canto)
					local side = (a + 0.5) * CELL
					if math.min(side, along * CELL - side) - half >= AGENT then
						cell[index] = math.max(cell[index], value)
					end
				end
			end
		end
	end
	-- objetos sólidos, inflados pelo raio
	for _, prop in props do
		if prop.roomId ~= room.id then
			continue
		end
		local def = (PropDefs :: any)[prop.kind]
		if not def or not def.solid or def.h < STEP_OVER or prop.y - room.floorY >= HEAD_ROOM then
			continue
		end
		local rad = math.rad(prop.rot)
		local c, s = math.cos(rad), math.sin(rad)
		-- objeto de medida variável (o abismo do Vão) traz o tamanho em data
		local own: any = if type(prop.data) == "table" and prop.data.w then prop.data else def
		local hw, hd = own.w / 2, own.d / 2
		local reachX = math.abs(c) * hw + math.abs(s) * hd + COMFORT
		local reachZ = math.abs(s) * hw + math.abs(c) * hd + COMFORT
		local px, pz = prop.x - x0, prop.z - z0
		for cx = math.max(0, math.floor((px - reachX) / CELL)), math.min(cols - 1, math.floor((px + reachX) / CELL)) do
			for cz = math.max(0, math.floor((pz - reachZ) / CELL)), math.min(rows - 1, math.floor((pz + reachZ) / CELL)) do
				local index = cx * rows + cz + 1
				local value = cell[index]
				if value > 0 then
					local dx, dz = (cx + 0.5) * CELL - px, (cz + 0.5) * CELL - pz
					-- para o espaço do objeto (inverso de CFrame.Angles(0, rot, 0))
					local lx, lz = dx * c - dz * s, dx * s + dz * c
					local ox, oz = math.max(0, math.abs(lx) - hw), math.max(0, math.abs(lz) - hd)
					local gap = math.sqrt(ox * ox + oz * oz)
					if gap < AGENT then
						cell[index] = 0
					elseif gap < COMFORT then
						cell[index] = 1
					end
				end
			end
		end
	end
	return { roomId = room.id, x0 = x0, z0 = z0, cols = cols, rows = rows, cell = cell }
end

-- células da sala junto ao vão de uma porta
function Nav.doorCells(mask: Mask, door: Types.Door): { number }
	local list = {}
	local clear = Nav.clearWidth(door) / 2
	local alongX = door.axis == "x"
	local at = if alongX then door.x - mask.x0 else door.z - mask.z0
	local line = if alongX then door.z - mask.z0 else door.x - mask.x0
	local across, along = if alongX then mask.rows else mask.cols, if alongX then mask.cols else mask.rows
	local b = if line < across * CELL / 2 then 0 else across - 1
	for a = math.max(0, math.floor((at - clear) / CELL)), math.min(along - 1, math.floor((at + clear) / CELL)) do
		local index = if alongX then a * mask.rows + b + 1 else b * mask.rows + a + 1
		if mask.cell[index] > 0 and math.abs((a + 0.5) * CELL - at) <= clear - AGENT + 1e-6 then
			table.insert(list, index)
		end
	end
	return list
end

-- inunda a máscara a partir de algumas células; devolve conjunto e quantidade
function Nav.flood(mask: Mask, from: { number }): ({ [number]: boolean }, number)
	local seen: { [number]: boolean } = {}
	local queue, head = {}, 1
	for _, index in from do
		if mask.cell[index] > 0 and not seen[index] then
			seen[index] = true
			table.insert(queue, index)
		end
	end
	local cols, rows, cell = mask.cols, mask.rows, mask.cell
	while queue[head] do
		local index = queue[head]
		head += 1
		local cx, cz = (index - 1) // rows, (index - 1) % rows
		if cx > 0 and cell[index - rows] > 0 and not seen[index - rows] then
			seen[index - rows] = true
			queue[#queue + 1] = index - rows
		end
		if cx < cols - 1 and cell[index + rows] > 0 and not seen[index + rows] then
			seen[index + rows] = true
			queue[#queue + 1] = index + rows
		end
		if cz > 0 and cell[index - 1] > 0 and not seen[index - 1] then
			seen[index - 1] = true
			queue[#queue + 1] = index - 1
		end
		if cz < rows - 1 and cell[index + 1] > 0 and not seen[index + 1] then
			seen[index + 1] = true
			queue[#queue + 1] = index + 1
		end
	end
	return seen, #queue
end

-- centro da célula em studs locais
function Nav.cellCenter(mask: Mask, index: number): (number, number)
	return mask.x0 + ((index - 1) // mask.rows + 0.5) * CELL, mask.z0 + ((index - 1) % mask.rows + 0.5) * CELL
end

function Nav.indexAt(mask: Mask, x: number, z: number): number?
	local cx, cz = math.floor((x - mask.x0) / CELL), math.floor((z - mask.z0) / CELL)
	if cx < 0 or cz < 0 or cx >= mask.cols or cz >= mask.rows then
		return nil
	end
	return cx * mask.rows + cz + 1
end

-- ===== heap binário (chave numérica, valor inteiro) =====
local heapKey: { number }, heapValue: { number }, heapSize = {}, {}, 0
local function push(k: number, value: number)
	heapSize += 1
	local at = heapSize
	while at > 1 do
		local up = at // 2
		if heapKey[up] <= k then
			break
		end
		heapKey[at], heapValue[at] = heapKey[up], heapValue[up]
		at = up
	end
	heapKey[at], heapValue[at] = k, value
end
local function pop(): (number, number)
	local topKey, topValue = heapKey[1], heapValue[1]
	local k, value = heapKey[heapSize], heapValue[heapSize]
	heapSize -= 1
	local at = 1
	while true do
		local child = at * 2
		if child > heapSize then
			break
		end
		if child < heapSize and heapKey[child + 1] < heapKey[child] then
			child += 1
		end
		if heapKey[child] >= k then
			break
		end
		heapKey[at], heapValue[at] = heapKey[child], heapValue[child]
		at = child
	end
	heapKey[at], heapValue[at] = k, value
	return topKey, topValue
end

-- distância (em studs, com multa de aperto) de um conjunto de células a todas as da sala; para cedo ao fechar `target`
local function field(mask: Mask, from: { number }, target: number?): { number }
	local cols, rows, cell = mask.cols, mask.rows, mask.cell
	local dist = table.create(cols * rows, math.huge)
	heapSize = 0
	for _, index in from do
		dist[index] = 0
		push(0, index)
	end
	while heapSize > 0 do
		local d, index = pop()
		if index == target then
			break
		end
		if d <= dist[index] then
			local cx, cz = (index - 1) // rows, (index - 1) % rows
			for step = 1, 8 do
				local n = NEIGHBORS[step]
				local nx, nz = cx + n[1], cz + n[2]
				if nx >= 0 and nz >= 0 and nx < cols and nz < rows then
					local to = nx * rows + nz + 1
					local value = cell[to]
					if value > 0 then
						-- diagonal não corta quina
						if step <= 4 or (cell[cx * rows + nz + 1] > 0 and cell[nx * rows + cz + 1] > 0) then
							local nd = d + n[3] * CELL * (if value == 1 then TIGHT_COST else 1)
							if nd < dist[to] - 1e-9 then
								dist[to] = nd
								push(nd, to)
							end
						end
					end
				end
			end
		end
	end
	return dist
end

-- desce um campo da célula `from` até a origem dele
local function descend(mask: Mask, dist: { number }, from: number): { number }
	local cols, rows, cell = mask.cols, mask.rows, mask.cell
	local list, at = { from }, from
	while dist[at] > 0 do
		local cx, cz = (at - 1) // rows, (at - 1) % rows
		local best, bestDist = 0, dist[at]
		for step = 1, 8 do
			local n = NEIGHBORS[step]
			local nx, nz = cx + n[1], cz + n[2]
			if nx >= 0 and nz >= 0 and nx < cols and nz < rows then
				local to = nx * rows + nz + 1
				if dist[to] < bestDist and (step <= 4 or (cell[cx * rows + nz + 1] > 0 and cell[nx * rows + cz + 1] > 0)) then
					best, bestDist = to, dist[to]
				end
			end
		end
		if best == 0 then
			break
		end
		table.insert(list, best)
		at = best
	end
	return list
end

-- a reta entre dois pontos só passa por células com pelo menos `want` de folga?
local function clearLine(mask: Mask, ax: number, az: number, bx: number, bz: number, want: number): boolean
	local dx, dz = bx - ax, bz - az
	local steps = math.ceil(math.max(math.abs(dx), math.abs(dz)) / (CELL * 0.5))
	local cols, rows, cell = mask.cols, mask.rows, mask.cell
	for step = 1, steps - 1 do
		local t = step / steps
		local cx, cz = (ax + dx * t - mask.x0) // CELL, (az + dz * t - mask.z0) // CELL
		if cx < 0 or cz < 0 or cx >= cols or cz >= rows or cell[cx * rows + cz + 1] < want then
			return false
		end
	end
	return true
end

-- "barbante esticado": tira os pontos intermediários que a linha reta dispensa, sem raspar parede quando há espaço
local function straighten(mask: Mask, cells: { number }): { { number } }
	local points = {}
	local count = #cells
	local at = 1
	local x, z = Nav.cellCenter(mask, cells[1])
	table.insert(points, { x, z })
	while at < count do
		local reach, want = at + 1, mask.cell[cells[at]]
		local rx, rz = Nav.cellCenter(mask, cells[reach])
		want = math.min(want, mask.cell[cells[reach]])
		local probe = reach + 1
		while probe <= count do
			local px, pz = Nav.cellCenter(mask, cells[probe])
			want = math.min(want, mask.cell[cells[probe]])
			if not clearLine(mask, x, z, px, pz, want) then
				break
			end
			reach, rx, rz = probe, px, pz
			probe += 1
		end
		table.insert(points, { rx, rz })
		x, z, at = rx, rz, reach
	end
	return points
end

-- ===== objeto =====
function Nav.new(layout: Types.Layout): Nav
	local self: any = setmetatable({
		layout = layout,
		masks = {},
		_fields = {}, -- [porta * 2 + lado] = campo
		_legs = {}, -- [sala][portaA][portaB] = pontos já alisados
		_open = {}, -- [sala] = células para randomPoint
	}, Nav)
	local byRoom: { [number]: { Types.Prop } } = {}
	for _, prop in layout.props do
		byRoom[prop.roomId] = byRoom[prop.roomId] or {}
		table.insert(byRoom[prop.roomId], prop)
	end
	for id, room in layout.rooms do
		self.masks[id] = Nav.maskOf(layout, room, byRoom[id] or {})
	end
	self:_seal()
	return self :: Nav
end

-- Apaga bolsões fechados por móveis: o que não se alcança a pé a partir da entrada não é chão.
function Nav:_seal()
	local layout: Types.Layout = self.layout
	local reached: { [number]: { [number]: boolean } } = {}
	local start = self.masks[layout.entranceRoomId]
	local from = {}
	for _, id in layout.rooms[layout.entranceRoomId].doors do
		for _, index in Nav.doorCells(start, layout.doors[id]) do
			table.insert(from, index)
		end
	end
	local pendingRooms: { [number]: { number } } = { [layout.entranceRoomId] = from }
	local queue, head = { layout.entranceRoomId }, 1
	while queue[head] do
		local id = queue[head]
		head += 1
		local mask: Mask = self.masks[id]
		local seen = Nav.flood(mask, pendingRooms[id])
		local known = reached[id]
		if known then
			for index in seen do
				known[index] = true
			end
		else
			known = seen
			reached[id] = seen
		end
		for _, doorId in layout.rooms[id].doors do
			local door = layout.doors[doorId]
			local other = if door.a == id then door.b else door.a
			local open = false
			for _, index in Nav.doorCells(mask, door) do
				if known[index] then
					open = true
					break
				end
			end
			if open then
				local entry = {}
				for _, index in Nav.doorCells(self.masks[other], door) do
					if not reached[other] or not reached[other][index] then
						table.insert(entry, index)
					end
				end
				if #entry > 0 then
					pendingRooms[other] = entry
					table.insert(queue, other)
				end
			end
		end
	end
	self.reach = {} -- fração do chão livre que se alcança, por sala (Validate usa)
	for id, mask: Mask in self.masks do
		local known = reached[id] or {}
		local free, ok = 0, 0
		for index, value in mask.cell do
			if value > 0 then
				free += 1
				if known[index] then
					ok += 1
				else
					mask.cell[index] = 0
				end
			end
		end
		self.reach[id] = { free = free, reached = ok }
	end
end

function Nav:roomAt(x: number, z: number): number
	local layout: Types.Layout = self.layout
	local tx, tz = x // TILE + 1, z // TILE + 1
	if tx < 1 or tz < 1 or tx > layout.width or tz > layout.depth then
		return 0
	end
	return layout.grid[(tx - 1) * layout.depth + tz]
end

local function floorOf(room: Types.Room, x: number, z: number): number
	local other = room.floorY2
	if not other then
		return room.floorY
	end
	local r = room.rect
	local t = if room.stairsAxis == "x"
		then (x - (r.x0 - 1) * TILE) / ((r.x1 - r.x0 + 1) * TILE)
		else (z - (r.z0 - 1) * TILE) / ((r.z1 - r.z0 + 1) * TILE)
	return room.floorY + (other - room.floorY) * math.clamp(t, 0, 1)
end

function Nav:floorAt(x: number, z: number): number
	local id = self:roomAt(x, z)
	return if id == 0 then 0 else floorOf(self.layout.rooms[id], x, z)
end

function Nav:walkable(x: number, z: number): boolean
	local mask = self.masks[self:roomAt(x, z)]
	if not mask then
		return false
	end
	local index = Nav.indexAt(mask, x, z)
	return index ~= nil and mask.cell[index] > 0
end

function Nav:nearestWalkable(x: number, z: number, maxRadius: number?): (number?, number?)
	if self:walkable(x, z) then
		return x, z
	end
	local limit = maxRadius or DEFAULT_SEARCH
	local cx, cz = x // CELL, z // CELL
	local bestX, bestZ, best = nil :: number?, nil :: number?, limit * limit
	for ring = 1, math.ceil(limit / CELL) + 1 do
		-- anéis quadrados; o anel seguinte já não melhora se ficar além do melhor achado
		if (ring - 1) * CELL > math.sqrt(best) then
			break
		end
		for offset = -ring, ring do
			for side = 1, 4 do
				local gx = if side == 1 then cx - ring elseif side == 2 then cx + ring else cx + offset
				local gz = if side == 3 then cz - ring elseif side == 4 then cz + ring else cz + offset
				local px, pz = (gx + 0.5) * CELL, (gz + 0.5) * CELL
				local d = (px - x) ^ 2 + (pz - z) ^ 2
				if d < best and self:walkable(px, pz) then
					bestX, bestZ, best = px, pz, d
				end
			end
		end
	end
	return bestX, bestZ
end

function Nav:doorsOf(roomId: number): { number }
	local room = self.layout.rooms[roomId]
	return if room then room.doors else {}
end

function Nav:_field(doorId: number, roomId: number): { number }
	local door = self.layout.doors[doorId]
	local key = doorId * 2 + (if door.a == roomId then 0 else 1)
	local dist = self._fields[key]
	if not dist then
		local mask = self.masks[roomId]
		dist = field(mask, Nav.doorCells(mask, door))
		self._fields[key] = dist
	end
	return dist
end

-- custo de ir de uma porta a outra por dentro da sala
function Nav:_between(roomId: number, fromDoor: number, toDoor: number): number
	local cache = self._cost
	if not cache then
		cache = {}
		self._cost = cache
	end
	local key = (roomId * 1024 + fromDoor) * 1024 + toDoor
	local cost = cache[key]
	if not cost then
		local dist = self:_field(toDoor, roomId)
		cost = math.huge
		for _, index in Nav.doorCells(self.masks[roomId], self.layout.doors[fromDoor]) do
			cost = math.min(cost, dist[index])
		end
		cache[key] = cost
	end
	return cost
end

-- Dijkstra nas portas. `starts` = porta -> custo inicial na sala `fromRoom`; `ends` = porta -> custo final em `toRoom`.
function Nav:_route(
	fromRoom: number,
	toRoom: number,
	starts: { [number]: number },
	ends: { [number]: number },
	blocked: ((number) -> boolean)?
): ({ number }?, number)
	local layout: Types.Layout = self.layout
	-- estado = porta * 2 + lado para onde ela dá (0 = a, 1 = b)
	local dist: { [number]: number }, back: { [number]: number }, done: { [number]: boolean } = {}, {}, {}
	heapSize = 0
	local allowed: { [number]: boolean } = {}
	local function passes(doorId: number): boolean
		local answer = allowed[doorId]
		if answer == nil then
			answer = not blocked or not blocked(doorId)
			allowed[doorId] = answer
		end
		return answer
	end
	local function relax(doorId: number, inRoom: number, cost: number, previous: number)
		if cost == math.huge or not passes(doorId) then
			return
		end
		local door = layout.doors[doorId]
		local state = doorId * 2 + (if door.a == inRoom then 1 else 0)
		if cost < (dist[state] or math.huge) then
			dist[state], back[state] = cost, previous
			push(cost, state)
		end
	end
	-- `blocked` e `_between` podem usar o heap: calcula custos antes de empilhar
	local first = {}
	for _, doorId in layout.rooms[fromRoom].doors do
		if starts[doorId] and passes(doorId) then
			table.insert(first, doorId)
		end
	end
	heapSize = 0
	for _, doorId in first do
		relax(doorId, fromRoom, starts[doorId], 0)
	end
	local best, bestState = math.huge, 0
	while heapSize > 0 do
		local cost, state = pop()
		if cost >= best then
			break
		end
		if done[state] then
			continue
		end
		done[state] = true
		local doorId = state // 2
		local door = layout.doors[doorId]
		local room = if state % 2 == 1 then door.b else door.a
		if room == toRoom and ends[doorId] and cost + ends[doorId] < best then
			best, bestState = cost + ends[doorId], state
		end
		for _, nextId in layout.rooms[room].doors do
			if nextId ~= doorId then
				local key = (room * 1024 + doorId) * 1024 + nextId
				local between = self._cost and self._cost[key]
				if not between then
					-- o cálculo do campo usa o mesmo heap: guarda e devolve
					local savedKeys, savedValues, savedSize = table.clone(heapKey), table.clone(heapValue), heapSize
					between = self:_between(room, doorId, nextId)
					heapKey, heapValue, heapSize = savedKeys, savedValues, savedSize
				end
				relax(nextId, room, cost + between, state)
			end
		end
	end
	if bestState == 0 then
		return nil, math.huge
	end
	local list, state = {}, bestState
	while state ~= 0 do
		table.insert(list, 1, state // 2)
		state = back[state]
	end
	return list, best
end

function Nav:_snap(x: number, z: number): (number?, number?, number)
	local nx, nz = self:nearestWalkable(x, z)
	if not nx or not nz then
		return nil, nil, 0
	end
	return nx, nz, self:roomAt(nx, nz)
end

-- custo de um ponto até cada porta da sala
function Nav:_toDoors(roomId: number, x: number, z: number): { [number]: number }
	local mask = self.masks[roomId]
	local index = Nav.indexAt(mask, x, z) :: number
	local list = {}
	for _, doorId in self.layout.rooms[roomId].doors do
		list[doorId] = self:_field(doorId, roomId)[index]
	end
	return list
end

function Nav:roomPath(fromRoom: number, toRoom: number, blocked: ((number) -> boolean)?): { number }?
	if fromRoom == toRoom then
		return {}
	end
	local rooms = self.layout.rooms
	if not rooms[fromRoom] or not rooms[toRoom] then
		return nil
	end
	local starts, ends = {}, {}
	for _, id in rooms[fromRoom].doors do
		starts[id] = 0
	end
	for _, id in rooms[toRoom].doors do
		ends[id] = 0
	end
	local list = self:_route(fromRoom, toRoom, starts, ends, blocked)
	return list
end

function Nav:distance(fromX: number, fromZ: number, toX: number, toZ: number, blocked: ((number) -> boolean)?): number
	local ax, az, roomA = self:_snap(fromX, fromZ)
	local bx, bz, roomB = self:_snap(toX, toZ)
	if not ax or not bx then
		return math.huge
	end
	if roomA == roomB then
		return math.sqrt((ax - bx) ^ 2 + (az - bz) ^ 2)
	end
	local _, cost = self:_route(roomA, roomB, self:_toDoors(roomA, ax, az), self:_toDoors(roomB, bx, bz), blocked)
	return cost
end

-- pontos alisados da porta A à porta B por dentro da sala (sem as próprias portas)
function Nav:_leg(roomId: number, fromDoor: number, toDoor: number): { { number } }
	local key = (roomId * 1024 + fromDoor) * 1024 + toDoor
	local leg = self._legs[key]
	if leg then
		return leg
	end
	local mask: Mask = self.masks[roomId]
	local dist = self:_field(toDoor, roomId)
	local best, bestCost = 0, math.huge
	local a: Types.Door = self.layout.doors[fromDoor]
	for _, index in Nav.doorCells(mask, a) do
		local x, z = Nav.cellCenter(mask, index)
		-- prefere sair pelo meio do vão
		local cost = dist[index] + 1.5 * math.sqrt((x - a.x) ^ 2 + (z - a.z) ^ 2)
		if cost < bestCost then
			best, bestCost = index, cost
		end
	end
	leg = if best == 0 then {} else straighten(mask, descend(mask, dist, best))
	self._legs[key] = leg
	return leg
end

function Nav:path(fromX: number, fromZ: number, toX: number, toZ: number, blocked: ((number) -> boolean)?): { Vector3 }?
	local ax, az, roomA = self:_snap(fromX, fromZ)
	local bx, bz, roomB = self:_snap(toX, toZ)
	if not ax or not bx then
		return nil
	end
	local layout: Types.Layout = self.layout
	local flat: { { number } } = {}
	local function add(x: number, z: number)
		local last = flat[#flat]
		if not last or (last[1] - x) ^ 2 + (last[2] - z) ^ 2 > 0.36 then
			table.insert(flat, { x, z })
		end
	end
	local function cross(doorId: number, into: number)
		-- entra e sai da porta de frente, pelo centro
		local door = layout.doors[doorId]
		local mask: Mask = self.masks[into]
		local sign = if door.axis == "x"
			then (if mask.z0 + mask.rows * CELL / 2 > door.z then 1 else -1)
			else (if mask.x0 + mask.cols * CELL / 2 > door.x then 1 else -1)
		if door.kind == "open" then
			return
		end
		for _, offset in { -DOOR_MARGIN * sign, DOOR_MARGIN * sign } do
			if door.axis == "x" then
				add(door.x, door.z + offset)
			else
				add(door.x + offset, door.z)
			end
		end
	end
	local function append(points: { { number } }, skipDoors: { number })
		for _, point in points do
			local keep = true
			for _, doorId in skipDoors do -- os pontos do vão já são postos por cross()
				local door = layout.doors[doorId]
				if door.kind ~= "open" and math.abs((if door.axis == "x" then point[2] - door.z else point[1] - door.x)) < DOOR_MARGIN then
					keep = false
				end
			end
			if keep then
				add(point[1], point[2])
			end
		end
	end

	table.insert(flat, { ax, az })
	if roomA == roomB then
		local mask: Mask = self.masks[roomA]
		local from, to = Nav.indexAt(mask, ax, az) :: number, Nav.indexAt(mask, bx, bz) :: number
		local want = math.min(mask.cell[from], mask.cell[to])
		if from ~= to and not clearLine(mask, ax, az, bx, bz, want) then
			local dist = field(mask, { to }, from)
			if dist[from] == math.huge then
				return nil
			end
			local points = straighten(mask, descend(mask, dist, from))
			for index = 2, #points - 1 do
				add(points[index][1], points[index][2])
			end
		end
	else
		local doors = self:_route(roomA, roomB, self:_toDoors(roomA, ax, az), self:_toDoors(roomB, bx, bz), blocked)
		if not doors then
			return nil
		end
		local room = roomA
		local mask: Mask = self.masks[roomA]
		local lead = straighten(mask, descend(mask, self:_field(doors[1], roomA), Nav.indexAt(mask, ax, az) :: number))
		table.remove(lead, 1)
		append(lead, { doors[1] })
		for index, doorId in doors do
			local door = layout.doors[doorId]
			room = if door.a == room then door.b else door.a
			cross(doorId, room)
			local nextDoor = doors[index + 1]
			if nextDoor then
				append(self:_leg(room, doorId, nextDoor), { doorId, nextDoor })
			else
				mask = self.masks[room]
				local tail = straighten(mask, descend(mask, self:_field(doorId, room), Nav.indexAt(mask, bx, bz) :: number))
				table.remove(tail, 1)
				local reversed = {}
				for at = #tail, 1, -1 do
					table.insert(reversed, tail[at])
				end
				append(reversed, { doorId })
			end
		end
	end
	add(bx, bz)
	local last = flat[#flat]
	last[1], last[2] = bx, bz

	local points = {}
	for index, point in flat do
		points[index] = Vector3.new(point[1], self:floorAt(point[1], point[2]), point[2])
	end
	return points
end

function Nav:_cells(roomId: number): { number }
	local list = self._open[roomId]
	if not list then
		list = {}
		local mask: Mask = self.masks[roomId]
		for want = 2, 1, -1 do -- só usa célula apertada se a sala não tiver folgada
			if mask and #list == 0 then
				for index, value in mask.cell do
					if value == want then
						table.insert(list, index)
					end
				end
			end
		end
		self._open[roomId] = list
	end
	return list
end

function Nav:randomPoint(roomId: number, rng: Rng.Rng): (number, number)
	local cells = self:_cells(roomId)
	if #cells == 0 then
		local r = self.layout.rooms[roomId].rect
		return (r.x0 + r.x1 - 1) / 2 * TILE, (r.z0 + r.z1 - 1) / 2 * TILE
	end
	return Nav.cellCenter(self.masks[roomId], cells[rng:int(1, #cells)])
end

-- Atravessa a grade de ladrilhos: dentro da sala nada tapa; entre salas só se enxerga por porta aberta.
function Nav:sees(fromX: number, fromZ: number, toX: number, toZ: number, closed: ((number) -> boolean)?): boolean
	local layout: Types.Layout = self.layout
	local dx, dz = toX - fromX, toZ - fromZ
	local tx, tz = fromX // TILE, fromZ // TILE
	local ex, ez = toX // TILE, toZ // TILE
	local sx, sz = if dx > 0 then 1 else -1, if dz > 0 then 1 else -1
	local stepX = if dx == 0 then math.huge else TILE / math.abs(dx)
	local stepZ = if dz == 0 then math.huge else TILE / math.abs(dz)
	local nextX = if dx == 0 then math.huge else ((tx + (if sx > 0 then 1 else 0)) * TILE - fromX) / dx
	local nextZ = if dz == 0 then math.huge else ((tz + (if sz > 0 then 1 else 0)) * TILE - fromZ) / dz
	local current = self:roomAt(fromX, fromZ)
	if current == 0 then
		return false
	end
	for _ = 1, layout.width + layout.depth + 4 do
		if tx == ex and tz == ez then
			return true
		end
		local t, crossX = nextX, true
		if nextZ < nextX then
			t, crossX = nextZ, false
		end
		if t > 1 then
			return true
		end
		if crossX then
			tx += sx
			nextX += stepX
		else
			tz += sz
			nextZ += stepZ
		end
		if tx < 0 or tz < 0 or tx >= layout.width or tz >= layout.depth then
			return false
		end
		local into = layout.grid[tx * layout.depth + tz + 1]
		if into ~= current then
			if into == 0 then
				return false
			end
			local px, pz = fromX + dx * t, fromZ + dz * t
			local open = false
			for _, doorId in layout.rooms[current].doors do
				local door = layout.doors[doorId]
				if (door.a == into or door.b == into) and (door.axis == "z") == crossX then
					local off = if crossX then math.abs(pz - door.z) else math.abs(px - door.x)
					if off <= Nav.clearWidth(door) / 2 and (door.kind == "open" or not closed or not closed(doorId)) then
						open = true
						break
					end
				end
			end
			if not open then
				return false
			end
			current = into
		end
	end
	return false
end

function Nav:warm()
	if self._warm then
		return
	end
	self._warm = true
	local layout: Types.Layout = self.layout
	for id, room in layout.rooms do
		for _, from in room.doors do
			for _, to in room.doors do
				if from ~= to then
					self:_between(id, from, to)
					self:_leg(id, from, to)
				end
			end
			self:_field(from, id)
		end
	end
end

return Nav
