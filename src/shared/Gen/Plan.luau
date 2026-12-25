--!strict
--[[
	Plan — planta baixa. Primeiro a circulação, depois as salas, como num projeto de verdade:
	  1. pegada retangular; corredor principal; cada metade recebe um esquema (fileira simples, corredor paralelo, miolo duplo ou pente);
	     as cabeceiras podem ganhar um corredor transversal com uma coluna de salas;
	  2. o que sobra entre corredores vira FAIXAS de salas, sempre com uma face para a circulação;
	  3. recepção e saídas ocupam lugares de fachada, longe umas das outras;
	  4. as demais salas são distribuídas por recozimento: respeita tamanho, setor, ala e o que as tarefas exigem;
	  5. subsolo (escadas + túnel) e sala secreta são anexos fora da pegada.
	Tudo é desenhado num sistema próprio (x ao longo do corredor principal) e só no fim girado/espelhado.
]]
local Shared = script.Parent.Parent
local Balance = require(Shared.Config.Balance)
local Exits = require(Shared.Config.Exits)
local Facilities = require(Shared.Config.Facilities)
local RoomTypes = require(Shared.Config.RoomTypes)
local Secrets = require(Shared.Config.Secrets)
local Tasks = require(Shared.Config.Tasks)
local Types = require(Shared.Types)
local Rng = require(Shared.Util.Rng)

local Plan = {}

type Rect = Types.Rect
type Range = { lo: number, hi: number, use: number }
type Corridor = { rect: Rect, main: boolean, axis: string }
type Strip = { rect: Rect, axis: string, front: string, outer: string?, main: boolean }
type Stub = { x0: number, x1: number, side: string } -- corredor que termina na fachada: boca de escada
type Slot = { strip: number, typeId: string, x: number, z: number, depth: number }
type Segment = { strip: Strip, a0: number, a1: number, slots: { string }, cx: number, cz: number, first: number }

export type Request = {
	tasks: { string },
	basementRooms: number,
	official: string,
	emergency: string,
	secret: string?,
	secretRequired: boolean,
}
export type Result = {
	width: number,
	depth: number,
	grid: { number },
	rooms: { Types.Room },
	doors: { Types.Door },
	secret: { id: string, roomId: number, hostRoomId: number, doorId: number }?,
	entranceRoomId: number,
	officialRoomId: number,
	emergencyRoomId: number,
}

local TILE, WALL = Balance.TILE, Balance.WALL
Plan.BASEMENT_Y = -14
local HALL = 2 -- largura dos corredores secundários, em ladrilhos
local ROOMS_MIN, ROOMS_MAX = 24, 36 -- salas mobiliadas por mapa (sem corredores e escadas)
Plan.ROOMS_MIN, Plan.ROOMS_MAX = ROOMS_MIN, ROOMS_MAX
local SPECIAL_ROOMS = 3 -- recepção + duas saídas
local OPPOSITE = { n = "s", s = "n", w = "e", e = "w" }

local DOUBLE_DOOR = { -- salas de porta dupla: passa maca, carga ou plateia
	recepcao = true,
	enf_leitos = true,
	enf_cirurgia = true,
	maq_gerador = true,
	saida_elevador = true,
	saida_doca = true,
	saida_trilhos = true,
	obs_projecao = true,
	man_oficina = true,
	esc_datilografia = true,
	arq_estantes = true,
	adm_reuniao = true,
}
local DOOR_KIND = { -- portas técnicas
	cont_celas = "gate",
	cont_camara = "sliding",
	cont_triagem = "sliding",
	maq_eletrica = "sliding",
	maq_radio = "sliding",
	lab_acustica = "sliding",
	sub_galeria = "gate",
	sub_deposito = "gate",
	sub_cisterna = "gate",
}
local CHILD_OF_NEIGHBOR = { -- salas que fazem sentido atrás de outra (a "sala-mãe")
	enf_farmacia = true,
	arq_microfilme = true,
	banheiro = true,
	maq_eletrica = true,
	lab_acustica = true,
	man_copa = true,
}

local function rect(x0: number, z0: number, x1: number, z1: number): Rect
	return { x0 = x0, z0 = z0, x1 = x1, z1 = z1 }
end

local function sortedKeys(map: { [string]: any }): { string }
	local keys = {}
	for key in map do
		table.insert(keys, key)
	end
	table.sort(keys)
	return keys
end
Plan.sortedKeys = sortedKeys

-- reparte `total` em pedaços dentro de [mins[i], maxs[i]]; nil se não dá
local function partition(rng: Rng.Rng, total: number, mins: { number }, maxs: { number }): { number }?
	local out, sum, top = table.clone(mins), 0, 0
	for index, value in mins do
		sum += value
		top += maxs[index]
	end
	if total < sum or total > top then
		return nil
	end
	while sum < total do
		local index = rng:int(1, #out)
		if out[index] < maxs[index] then
			out[index] += 1
			sum += 1
		end
	end
	return out
end

-- ===== 1. Esqueleto de circulação =====
type Skeleton = { corridors: { Corridor }, strips: { Strip }, stubs: { Stub }, L: number, T: number }

-- posições dos corredores transversais num trecho; `mid`/`stop` = tamanho aceito dos blocos do meio e das pontas livres
local function crossings(
	rng: Rng.Rng,
	x0: number,
	x1: number,
	capW: boolean,
	capE: boolean,
	mid: { number },
	stop: { number }
): ({ { number } }?, { { number } }?)
	local total, options = x1 - x0 + 1, {}
	for count = 1, 4 do
		local blocks = {}
		for index = 1, count + 1 do
			local isEnd = (index == 1 and not capW) or (index == count + 1 and not capE)
			table.insert(blocks, isEnd)
		end
		local mins, maxs, low, high = {}, {}, 0, 0
		for index, isEnd in blocks do
			mins[index], maxs[index] = if isEnd then stop[1] else mid[1], if isEnd then stop[2] else mid[2]
			low += mins[index]
			high += maxs[index]
		end
		local free = total - count * HALL
		if free >= low and free <= high then
			table.insert(options, { count = count, mins = mins, maxs = maxs, free = free })
		end
	end
	if #options == 0 then
		return nil, nil
	end
	local option = rng:pick(options)
	local lengths = partition(rng, option.free, option.mins, option.maxs) :: { number }
	local halls, blocks, at = {}, {}, x0
	for index, length in lengths do
		if length > 0 then
			table.insert(blocks, { at, at + length - 1 })
		end
		at += length
		if index < #lengths then
			table.insert(halls, { at, at + HALL - 1 })
			at += HALL
		end
	end
	return halls, blocks
end

local function skeleton(rng: Rng.Rng, facility: Facilities.Facility, needStub: boolean): Skeleton?
	local L = rng:int(facility.width - 4, facility.width)
	local mainWidth = if rng:chance(0.75) then 3 else 2
	local function deep(): number
		return if rng:chance(0.55) then 5 else 6
	end
	local function facade(): number -- faixa de fachada pode ser mais funda (salas grandes)
		return if rng:chance(0.2) then 7 else deep()
	end
	local modes = rng:pick({
		{ "single", "core" },
		{ "parallel", "parallel" },
		{ "parallel", "comb" },
		{ "single", "core" },
		{ "parallel", "comb" },
	})
	local halves = {}
	local T = mainWidth
	for index, mode in modes do
		local h: any = { mode = mode, side = if index == 1 then "n" else "s" }
		if mode == "single" then
			h.layers = { facade() }
			h.depth = h.layers[1]
		elseif mode == "parallel" then
			h.layers = { deep(), facade() }
			h.depth = h.layers[1] + HALL + h.layers[2]
		elseif mode == "core" then
			h.layers = { deep(), deep(), facade() }
			h.depth = h.layers[1] + h.layers[2] + HALL + h.layers[3]
		else
			h.depth = rng:int(11, 14)
		end
		T += h.depth
		halves[index] = h
	end
	if T < facility.depth - 5 or T > facility.depth then
		return nil
	end

	local out: Skeleton = { corridors = {}, strips = {}, stubs = {}, L = L, T = T }
	local z0 = halves[1].depth + 1 -- corredor principal
	local z1 = z0 + mainWidth - 1
	local capW, capE = rng:chance(0.45), rng:chance(0.45)
	local x0, x1 = 1, L
	if capW then
		local d = deep()
		table.insert(out.strips, { rect = rect(1, 1, d, T), axis = "z", front = "e", outer = "w", main = false })
		table.insert(out.corridors, { rect = rect(d + 1, 1, d + HALL, T), main = false, axis = "z" })
		table.insert(out.stubs, { x0 = d + 1, x1 = d + HALL, side = "n" })
		table.insert(out.stubs, { x0 = d + 1, x1 = d + HALL, side = "s" })
		x0 = d + HALL + 1
	end
	if capE then
		local d = deep()
		table.insert(out.strips, { rect = rect(L - d + 1, 1, L, T), axis = "z", front = "w", outer = "e", main = false })
		table.insert(out.corridors, { rect = rect(L - d - HALL + 1, 1, L - d, T), main = false, axis = "z" })
		table.insert(out.stubs, { x0 = L - d - HALL + 1, x1 = L - d, side = "n" })
		table.insert(out.stubs, { x0 = L - d - HALL + 1, x1 = L - d, side = "s" })
		x1 = L - d - HALL
	end
	table.insert(out.corridors, 1, { rect = rect(x0, z0, x1, z1), main = true, axis = "x" })

	for _, h in halves do
		local north = h.side == "n"
		-- `w` = distância até o corredor principal
		local function band(a0: number, w0: number, a1: number, w1: number): Rect
			return if north then rect(a0, z0 - w1, a1, z0 - w0) else rect(a0, z1 + w0, a1, z1 + w1)
		end
		local toMain, away = if north then "s" else "n", h.side
		if h.mode == "comb" then
			local halls, blocks = crossings(rng, x0, x1, capW, capE, { 10, 12 }, { 5, 6 })
			if not halls or not blocks then
				return nil
			end
			for _, hall in halls do
				table.insert(out.corridors, { rect = band(hall[1], 1, hall[2], h.depth), main = false, axis = "z" })
				table.insert(out.stubs, { x0 = hall[1], x1 = hall[2], side = h.side })
			end
			for _, block in blocks do
				local width = block[2] - block[1] + 1
				if width <= 7 then -- coluna única na ponta do prédio
					local atWest = block[1] == x0
					table.insert(out.strips, {
						rect = band(block[1], 1, block[2], h.depth),
						axis = "z",
						front = if atWest then "e" else "w",
						outer = if atWest then "w" else "e",
						main = true,
					})
				else
					local first = if width == 12 then 6 elseif width == 10 then 5 else rng:int(5, 6)
					table.insert(out.strips, {
						rect = band(block[1], 1, block[1] + first - 1, h.depth),
						axis = "z",
						front = "w",
						main = true,
					})
					table.insert(out.strips, {
						rect = band(block[1] + first, 1, block[2], h.depth),
						axis = "z",
						front = "e",
						main = true,
					})
				end
			end
			continue
		end
		local outerAt, cuts = 1, {} :: { { number } }
		if h.mode ~= "single" then
			local halls, blocks = crossings(rng, x0, x1, capW, capE, { 8, 18 }, { 4, 9 })
			if not halls or not blocks then
				return nil
			end
			local inner = h.depth - HALL - h.layers[#h.layers]
			table.insert(out.corridors, { rect = band(x0, inner + 1, x1, inner + HALL), main = false, axis = "x" })
			for _, hall in halls do
				table.insert(out.corridors, { rect = band(hall[1], 1, hall[2], inner), main = false, axis = "z" })
			end
			for _, block in blocks do
				table.insert(out.strips, { rect = band(block[1], 1, block[2], h.layers[1]), axis = "x", front = toMain, main = true })
				if h.mode == "core" then
					table.insert(out.strips, {
						rect = band(block[1], h.layers[1] + 1, block[2], inner),
						axis = "x",
						front = away,
						main = false,
					})
				end
			end
			outerAt = inner + HALL + 1
			for _, hall in halls do -- alguns transversais atravessam até a fachada
				if rng:chance(0.4) then
					table.insert(cuts, hall)
				end
			end
			if needStub and #cuts == 0 then
				table.insert(cuts, rng:pick(halls))
			end
		elseif rng:chance(0.35) and x1 - x0 > 20 then
			local at = rng:int(x0 + 8, x1 - 9)
			table.insert(cuts, { at, at + HALL - 1 })
		end
		local from = x0
		for _, cut in cuts do
			table.insert(out.corridors, { rect = band(cut[1], outerAt, cut[2], h.depth), main = false, axis = "z" })
			table.insert(out.stubs, { x0 = cut[1], x1 = cut[2], side = h.side })
			table.insert(
				out.strips,
				{ rect = band(from, outerAt, cut[1] - 1, h.depth), axis = "x", front = toMain, outer = away, main = h.mode == "single" }
			)
			from = cut[2] + 1
		end
		table.insert(
			out.strips,
			{ rect = band(from, outerAt, x1, h.depth), axis = "x", front = toMain, outer = away, main = h.mode == "single" }
		)
	end
	return out
end

-- ===== 2. Medidas =====
-- quanto uma sala pode medir AO LONGO da faixa, dado o fundo da faixa; `use` = fundo que ela ocupa de fato
local rangeCache: { [string]: Range | false } = {}
local function rangeOf(typeId: string, depth: number): Range?
	local key = typeId .. ":" .. depth
	local cached = rangeCache[key]
	if cached ~= nil then
		return (cached or nil) :: Range?
	end
	local t = RoomTypes[typeId]
	local best: Range? = nil
	for waste = 0, 2 do
		local d = depth - waste
		local lo, hi = math.huge, -math.huge
		if d >= t.minD and d <= t.maxD then
			lo, hi = t.minW, t.maxW
		end
		if d >= t.minW and d <= t.maxW then
			-- girada 90°; se as duas orientações servem, une os intervalos quando se tocam
			if hi < lo or t.minD <= hi + 1 then
				lo, hi = math.min(lo, t.minD), math.max(hi, t.maxD)
			end
		end
		if hi >= lo then
			best = { lo = lo, hi = hi, use = d }
			break
		end
	end
	rangeCache[key] = best or false
	return best
end

local function center(r: Rect): (number, number)
	return (r.x0 + r.x1) / 2, (r.z0 + r.z1) / 2
end

local function far(ax: number, az: number, bx: number, bz: number): number
	return math.abs(ax - bx) + math.abs(az - bz)
end

-- ===== 3. Programa: quais salas o prédio precisa ter =====
local function capacity(sector: string): number
	local total = 0
	for _, t in RoomTypes :: { [string]: RoomTypes.RoomType } do
		if t.sector == sector and t.weight > 0 then
			total += t.max
		end
	end
	return total
end

local function roleNeeds(tasks: { string }): { [string]: number }
	local needs = {}
	for _, id in tasks do
		for _, role in Tasks[id].roles do
			local key = "task:" .. role.role
			needs[key] = math.max(needs[key] or 0, role.count)
		end
	end
	return needs
end
Plan.roleNeeds = roleNeeds

-- salas do subsolo: só o que existe em Config para o setor
local function basementPool(rng: Rng.Rng, amount: number, needs: { [string]: number }): { string }
	local pool, used = {}, {} :: { [string]: number }
	local valves = needs["task:valve"] or 0
	local ids = {}
	for _, id in sortedKeys(RoomTypes) do
		if RoomTypes[id].sector == "subsolo" and RoomTypes[id].weight > 0 then
			table.insert(ids, id)
		end
	end
	while #pool < amount do
		local weights = {}
		for _, id in ids do
			local t = RoomTypes[id]
			if (used[id] or 0) < t.max then
				local serves = valves > 0 and (t.provides["task:valve"] or 0) > 0
				weights[id] = t.weight * (if serves then 1000 else 1)
			end
		end
		local id = rng:weighted(weights)
		if not id then
			break
		end
		used[id] = (used[id] or 0) + 1
		valves -= RoomTypes[id].provides["task:valve"] or 0
		table.insert(pool, id)
	end
	return pool
end

local function program(rng: Rng.Rng, facility: Facilities.Facility, amount: number, needs: { [string]: number }): { string }?
	local sectors = sortedKeys(facility.sectors)
	local counts, sum, caps = {} :: { [string]: number }, 0, {} :: { [string]: number }
	for _, sector in sectors do
		caps[sector] = math.min(facility.sectors[sector][2], capacity(sector))
		counts[sector] = math.min(facility.sectors[sector][1], caps[sector])
		sum += counts[sector]
	end
	if amount < sum then
		return nil
	end
	local pool: { string } = {}
	local used: { [string]: number } = {}
	local held: { [string]: number } = {}
	local function take(id: string)
		used[id] = (used[id] or 0) + 1
		held[RoomTypes[id].sector] = (held[RoomTypes[id].sector] or 0) + 1
		table.insert(pool, id)
	end
	-- o que as tarefas exigem vem primeiro (papel mais raro antes, para não faltar vaga no setor)
	local roles = {}
	for _, role in sortedKeys(needs) do
		local offers = 0
		for _, t in RoomTypes :: { [string]: RoomTypes.RoomType } do
			if facility.sectors[t.sector] and (t.provides[role] or 0) > 0 then
				offers += t.max
			end
		end
		table.insert(roles, { role = role, offers = offers })
	end
	table.sort(roles, function(a, b)
		return if a.offers == b.offers then a.role < b.role else a.offers < b.offers
	end)
	for _, entry in roles do
		local missing = needs[entry.role]
		for _, id in pool do
			missing -= if (RoomTypes[id].provides[entry.role] or 0) > 0 then 1 else 0
		end
		while missing > 0 do
			local weights = {}
			for _, id in sortedKeys(RoomTypes) do
				local t = RoomTypes[id]
				if
					facility.sectors[t.sector]
					and t.weight > 0
					and (t.provides[entry.role] or 0) > 0
					and (used[id] or 0) < t.max
					and (held[t.sector] or 0) < caps[t.sector]
				then
					weights[id] = t.weight
				end
			end
			local id = rng:weighted(weights)
			if not id then
				return nil
			end
			take(id)
			missing -= 1
		end
	end
	sum = 0
	for _, sector in sectors do
		counts[sector] = math.max(counts[sector], held[sector] or 0)
		sum += counts[sector]
	end
	if amount < sum then
		return nil
	end
	while sum < amount do
		local weights = {}
		for _, sector in sectors do
			if counts[sector] < caps[sector] then
				weights[sector] = facility.sectors[sector][2]
			end
		end
		local sector = rng:weighted(weights)
		if not sector then
			return nil
		end
		counts[sector] += 1
		sum += 1
	end
	for _, sector in sectors do
		while (held[sector] or 0) < counts[sector] do
			local weights = {}
			for _, id in sortedKeys(RoomTypes) do
				local t = RoomTypes[id]
				if t.sector == sector and t.weight > 0 and (used[id] or 0) < t.max then
					weights[id] = t.weight / (1 + 1.5 * (used[id] or 0)) -- variedade antes de repetição
				end
			end
			take(rng:weighted(weights) :: string)
		end
	end
	return pool
end

-- ===== 4. Montagem =====
type Placed = {
	rect: Rect,
	typeId: string,
	kind: string,
	sector: string,
	level: number,
	wing: number,
	order: number,
	stair: { side: string }?, -- lado (no desenho) em que a escada toca o prédio
}

function Plan.make(rng: Rng.Rng, facility: Facilities.Facility, request: Request): (Result?, string?)
	local needs = roleNeeds(request.tasks)
	local basement = basementPool(rng, request.basementRooms, needs)
	for _, id in basement do -- registros do subsolo já atendem a tarefa das válvulas
		if needs["task:valve"] and (RoomTypes[id].provides["task:valve"] or 0) > 0 then
			needs["task:valve"] -= 1
		end
	end
	local minesExit = request.official == "trilhos" and #basement > 0 -- o vagonete sai da galeria

	local plan: Skeleton? = nil
	for _ = 1, 40 do
		plan = skeleton(rng, facility, #basement > 0)
		if plan then
			break
		end
	end
	if not plan then
		return nil, "sem esqueleto"
	end
	local L, T = plan.L, plan.T
	local span = L + T

	local placed: { Placed } = {}
	local taken: { [number]: boolean } = {}
	local function key(x: number, z: number): number
		return (x + 100) * 1000 + (z + 100)
	end
	local function isFree(r: Rect): boolean
		for x = r.x0, r.x1 do
			for z = r.z0, r.z1 do
				if taken[key(x, z)] then
					return false
				end
			end
		end
		return true
	end
	local function put(r: Rect, typeId: string, kind: string, level: number, wing: number): Placed
		for x = r.x0, r.x1 do
			for z = r.z0, r.z1 do
				taken[key(x, z)] = true
			end
		end
		local item: Placed = {
			rect = r,
			typeId = typeId,
			kind = kind,
			sector = RoomTypes[typeId].sector,
			level = level,
			wing = wing,
			order = #placed + 1,
		}
		table.insert(placed, item)
		return item
	end

	-- 4a. recepção e saídas nas fachadas
	type Site = { strip: number, a0: number, a1: number, rect: Rect, x: number, z: number, side: string, middle: boolean }
	local function sites(typeId: string, allowMiddle: boolean): { Site }
		local found: { Site } = {}
		local t = RoomTypes[typeId]
		for index, strip in plan.strips do
			local outer = strip.outer
			if not outer then
				continue
			end
			local r = strip.rect
			local alongX = strip.axis == "x"
			local s0, s1 = if alongX then r.x0 else r.z0, if alongX then r.x1 else r.z1
			local depth = if alongX then r.z1 - r.z0 + 1 else r.x1 - r.x0 + 1
			-- fachada pode avançar (marquise da entrada, baia da doca)
			local range, built = rangeOf(typeId, depth), depth
			while not range and built < math.min(t.minW, t.minD) + 1 do
				built += 1
				range = rangeOf(typeId, built)
			end
			if not range then
				continue
			end
			local length, room = rng:int(range.lo, range.hi), s1 - s0 + 1
			if room < range.lo then
				continue
			end
			length = math.min(length, room)
			if room - length < 4 then -- sobra pequena demais para outra sala: absorve se puder
				if room <= range.hi then
					length = room
				elseif room - range.lo >= 4 then
					length = range.lo
				end
			end
			local starts = { { at = s0, middle = false }, { at = s1 - length + 1, middle = false } }
			if allowMiddle and room - length >= 10 then
				table.insert(starts, { at = rng:int(s0 + 5, s1 - length - 4), middle = true })
				table.insert(starts, { at = rng:int(s0 + 5, s1 - length - 4), middle = true })
			end
			for _, start in starts do
				local a0 = start.at
				local a1 = a0 + length - 1
				local use = range.use
				local spot: Rect
				if alongX then
					-- encosta na circulação e cresce para a fachada
					spot = if strip.front == "s" then rect(a0, r.z1 - use + 1, a1, r.z1) else rect(a0, r.z0, a1, r.z0 + use - 1)
				else
					spot = if strip.front == "e" then rect(r.x1 - use + 1, a0, r.x1, a1) else rect(r.x0, a0, r.x0 + use - 1, a1)
				end
				local cx, cz = center(spot)
				table.insert(found, {
					strip = index,
					a0 = a0,
					a1 = a1,
					rect = spot,
					x = cx,
					z = cz,
					side = outer,
					middle = start.middle,
				})
			end
		end
		return found
	end
	local function clash(a: Site, b: Site): boolean
		if a.strip ~= b.strip then
			return false
		end
		return not (a.a1 + 4 < b.a0 or b.a1 + 4 < a.a0)
	end

	local entrances = sites("recepcao", true)
	if #entrances == 0 then
		return nil, "sem lugar para a recepção"
	end
	local entrance: Site = entrances[1]
	local officialType = Exits[request.official].roomType
	local emergencyType = Exits[request.emergency].roomType
	local officialSites: { Site } = if minesExit then {} else sites(officialType, false)
	local emergencySites = sites(emergencyType, false)
	local bestScore, bestOfficial, bestEmergency = -math.huge, nil :: Site?, nil :: Site?
	for _, candidate in entrances do
		local bias = rng:range(0, 9) + if candidate.middle then 5 else 0
		for _, e in emergencySites do
			local de = far(candidate.x, candidate.z, e.x, e.z)
			if clash(candidate, e) or de < span * 0.36 then
				continue
			end
			local bonus = bias + rng:range(0, 7)
			if minesExit then
				local score = math.min(de, span * 0.6) + bonus
				if score > bestScore then
					bestScore, entrance, bestOfficial, bestEmergency = score, candidate, nil, e
				end
			end
			for _, o in officialSites do
				local distance = far(candidate.x, candidate.z, o.x, o.z)
				local apart = far(o.x, o.z, e.x, e.z)
				if clash(o, e) or clash(candidate, o) or distance < span * 0.36 or apart < span * 0.3 then
					continue
				end
				local score = math.min(de, distance) + 0.6 * math.min(apart, span * 0.6) + bonus
				if score > bestScore then
					bestScore, entrance, bestOfficial, bestEmergency = score, candidate, o, e
				end
			end
		end
	end
	if not bestEmergency or (not minesExit and not bestOfficial) then
		return nil, "saídas perto demais"
	end

	for _, corridor in plan.corridors do
		put(corridor.rect, "corredor", "corridor", 0, 0)
	end
	local specials = { { site = entrance, typeId = "recepcao" }, { site = bestEmergency, typeId = emergencyType } }
	if bestOfficial then
		table.insert(specials, { site = bestOfficial, typeId = officialType })
	end
	for _, special in specials do
		if not isFree(special.site.rect) then
			return nil, "fachadas se cruzam"
		end
		put(special.site.rect, special.typeId, "room", 0, 0)
	end

	-- 4b. segmentos livres das faixas
	local segments: { Segment } = {}
	for index, strip in plan.strips do
		local r = strip.rect
		local s0, s1 = if strip.axis == "x" then r.x0 else r.z0, if strip.axis == "x" then r.x1 else r.z1
		local cuts = {}
		for _, special in specials do
			if special.site.strip == index then
				table.insert(cuts, special.site)
			end
		end
		table.sort(cuts, function(a, b)
			return a.a0 < b.a0
		end)
		local from = s0
		for step = 1, #cuts + 1 do
			local cut = cuts[step]
			local to = if cut then cut.a0 - 1 else s1
			if to - from + 1 >= 3 then
				local cx, cz = center(r)
				if strip.axis == "x" then
					cx = (from + to) / 2
				else
					cz = (from + to) / 2
				end
				table.insert(segments, { strip = strip, a0 = from, a1 = to, slots = {}, cx = cx, cz = cz, first = 0 })
			end
			if cut then
				from = cut.a1 + 1
			end
		end
	end

	-- 4c. quantas salas por segmento
	local low, high = 0, 0
	for sector, bounds in facility.sectors do
		low += math.min(bounds[1], capacity(sector))
		high += math.min(bounds[2], capacity(sector))
	end
	local others = SPECIAL_ROOMS + #basement
	low, high = math.max(low, ROOMS_MIN - others), math.min(high, ROOMS_MAX - 1 - others)
	local amount, counts = 0, {} :: { number }
	for index, segment in segments do
		local length = segment.a1 - segment.a0 + 1
		counts[index] = math.max(1, math.floor(length / 5.5 + 0.5))
		amount += counts[index]
	end
	for _ = 1, 60 do
		if amount >= low and amount <= high then
			break
		end
		-- ajusta onde o desvio da medida média fica menor
		local best, bestCost = 0, math.huge
		local delta = if amount < low then 1 else -1
		for index, segment in segments do
			local length, count = segment.a1 - segment.a0 + 1, counts[index] + delta
			if count >= 1 then
				local each = length / count
				local cost = math.abs(each - 5.5) + rng:range(0, 0.3)
				if each >= 4 and each <= 7.6 and cost < bestCost then
					best, bestCost = index, cost
				end
			end
		end
		if best == 0 then
			break
		end
		counts[best] += delta
		amount += delta
	end
	if amount < low or amount > high then
		return nil, "área não combina com o programa"
	end
	local pool = program(rng, facility, amount, needs)
	if not pool then
		return nil, "programa impossível"
	end

	-- 4d. alas: cada grupo de setores tem uma âncora; administração junto da entrada, contenção/máquinas no fundo
	local wingOf: { [string]: number } = {}
	local deepness: { number } = {}
	local front = 1
	for index, wing in facility.wings do
		deepness[index] = 0
		for _, sector in wing do
			wingOf[sector] = index
			if sector == "administracao" then
				front = index
			elseif sector == "contencao" or sector == "maquinas" then
				deepness[index] += 1
			end
		end
	end
	local anchors: { { number } } = {}
	anchors[front] = { entrance.x, entrance.z }
	local rest = {}
	for index in facility.wings do
		if index ~= front then
			table.insert(rest, index)
		end
	end
	table.sort(rest, function(a, b)
		return if deepness[a] == deepness[b] then a < b else deepness[a] > deepness[b]
	end)
	local chosen = { anchors[front] }
	for _, index in rest do
		local best, bestDistance = nil :: { number }?, -1
		for _, segment in segments do
			local distance = math.huge
			for _, other in chosen do
				distance = math.min(distance, far(segment.cx, segment.cz, other[1], other[2]))
			end
			distance += rng:range(0, 5)
			if distance > bestDistance then
				best, bestDistance = { segment.cx, segment.cz }, distance
			end
		end
		anchors[index] = best :: { number }
		table.insert(chosen, best :: { number })
	end

	-- 4e. recozimento: troca salas de lugar até caber tudo com as alas juntas
	local slots: { Slot } = {}
	for index, segment in segments do
		segment.first = #slots + 1
		local length = segment.a1 - segment.a0 + 1
		local r = segment.strip.rect
		local alongX = segment.strip.axis == "x"
		local depth = if alongX then r.z1 - r.z0 + 1 else r.x1 - r.x0 + 1
		for step = 1, counts[index] do
			local at = segment.a0 + (step - 0.5) * length / counts[index]
			table.insert(slots, {
				strip = index,
				typeId = "",
				x = if alongX then at else segment.cx,
				z = if alongX then segment.cz else at,
				depth = depth,
			})
		end
	end
	-- começo: salas de cada ala nas vagas mais próximas da âncora
	rng:shuffle(pool)
	local free = {}
	for index in slots do
		free[index] = true
	end
	for _, id in pool do
		local anchor = anchors[wingOf[RoomTypes[id].sector] or front]
		local best, bestCost = 0, math.huge
		for index, slot in slots do
			if free[index] then
				local cost = far(slot.x, slot.z, anchor[1], anchor[2]) + (if rangeOf(id, slot.depth) then 0 else 60)
				if cost < bestCost then
					best, bestCost = index, cost
				end
			end
		end
		slots[best].typeId = id
		free[best] = nil :: any
	end

	local function slotCost(slot: Slot): number
		local id = slot.typeId
		local range = rangeOf(id, slot.depth)
		if not range then
			return 90
		end
		local sector = RoomTypes[id].sector
		local wing = wingOf[sector] or front
		local anchor = anchors[wing]
		local cost = far(slot.x, slot.z, anchor[1], anchor[2]) * 0.3 + (slot.depth - range.use) * 2.2
		if sector == "contencao" or sector == "maquinas" then
			cost -= far(slot.x, slot.z, entrance.x, entrance.z) * 0.12
		end
		return cost
	end
	local function segmentCost(index: number): number
		local segment = segments[index]
		local lo, hi, cost = 0, 0, 0
		local previousSector, previousWing = "", 0
		for at = segment.first, segment.first + counts[index] - 1 do
			local slot = slots[at]
			local range = rangeOf(slot.typeId, slot.depth)
			if range then
				lo += range.lo
				hi += range.hi
			else
				lo += 5
				hi += 5
			end
			local sector = RoomTypes[slot.typeId].sector
			local wing = wingOf[sector] or front
			if previousSector ~= "" then
				cost -= if sector == previousSector then 4 elseif wing == previousWing then 2 else 0
			end
			previousSector, previousWing = sector, wing
			cost += slotCost(slot)
		end
		local length = segment.a1 - segment.a0 + 1
		if lo > length then
			cost += 25 * (lo - length)
		elseif hi < length then
			cost += 5 * (length - hi) ^ 1.5
		end
		return cost
	end
	local costs = {}
	for index in segments do
		costs[index] = segmentCost(index)
	end
	local ITERATIONS = 2600
	for step = 1, ITERATIONS do
		local heat = 9 * (1 - step / ITERATIONS) ^ 2 + 0.05
		local a, b = rng:int(1, #slots), rng:int(1, #slots)
		local sa, sb = slots[a], slots[b]
		if sa.typeId == sb.typeId then
			continue
		end
		sa.typeId, sb.typeId = sb.typeId, sa.typeId
		local ca = segmentCost(sa.strip)
		local cb = if sa.strip == sb.strip then 0 else segmentCost(sb.strip)
		local before = costs[sa.strip] + (if sa.strip == sb.strip then 0 else costs[sb.strip])
		local delta = ca + cb - before
		if delta <= 0 or rng:next() < math.exp(-delta / heat) then
			costs[sa.strip] = ca
			if sa.strip ~= sb.strip then
				costs[sb.strip] = cb
			end
		else
			sa.typeId, sb.typeId = sb.typeId, sa.typeId
		end
	end

	-- 4f. larguras finais e colocação
	for index, segment in segments do
		local mins, maxs, sumMax = {}, {}, 0
		for at = 1, counts[index] do
			local slot = slots[segment.first + at - 1]
			local range = rangeOf(slot.typeId, slot.depth)
			if not range then
				return nil, "sala não coube na faixa"
			end
			mins[at], maxs[at] = range.lo, range.hi
			sumMax += range.hi
		end
		local length = segment.a1 - segment.a0 + 1
		local gap = math.max(0, length - sumMax) -- sobra vira parede maciça (shaft)
		if gap > 4 then
			return nil, "sobra grande demais"
		end
		local sizes = partition(rng, length - gap, mins, maxs)
		if not sizes then
			return nil, "salas não cabem na faixa"
		end
		local shaftAfter = if gap > 0 then rng:int(1, #sizes) else 0
		local at = segment.a0
		local r = segment.strip.rect
		for step, size in sizes do
			local slot = slots[segment.first + step - 1]
			local use = (rangeOf(slot.typeId, slot.depth) :: Range).use
			local side = segment.strip.front
			local spot: Rect
			if side == "s" then
				spot = rect(at, r.z1 - use + 1, at + size - 1, r.z1)
			elseif side == "n" then
				spot = rect(at, r.z0, at + size - 1, r.z0 + use - 1)
			elseif side == "e" then
				spot = rect(r.x1 - use + 1, at, r.x1, at + size - 1)
			else
				spot = rect(r.x0, at, r.x0 + use - 1, at + size - 1)
			end
			put(spot, slot.typeId, "room", 0, wingOf[RoomTypes[slot.typeId].sector] or front)
			at += size + if step == shaftAfter then gap else 0
		end
	end

	-- 4g. subsolo: escada(s) para fora da pegada e um túnel com salas dos dois lados
	if #basement > 0 then
		local bySide: { [string]: { Stub } } = { n = {}, s = {} }
		for _, stub in plan.stubs do
			table.insert(bySide[stub.side], stub)
		end
		local options = {}
		for _, side in { "n", "s" } do
			for _, stub in bySide[side] do
				local x, z = (stub.x0 + stub.x1) / 2, if side == "n" then 1 else T
				local distance = far(x, z, entrance.x, entrance.z)
				if distance > span * 0.25 then
					table.insert(options, { stub = stub, score = distance + rng:range(0, 14) + #bySide[side] * 4 })
				end
			end
		end
		table.sort(options, function(a, b)
			return a.score > b.score
		end)
		local built = false
		for _, option in options do
			local side = option.stub.side
			local run = rng:int(6, 7)
			local function outward(a0: number, w0: number, a1: number, w1: number): Rect
				return if side == "n" then rect(a0, 1 - w1, a1, 1 - w0) else rect(a0, T + w0, a1, T + w1)
			end
			local stairs = { option.stub }
			for _, other in bySide[side] do
				local apart = math.abs(other.x0 - option.stub.x0)
				if #stairs < RoomTypes.escada.max and apart >= 9 and apart <= 26 then
					table.insert(stairs, other)
				end
			end
			local x0, x1, fits = math.huge, -math.huge, true
			local pieces: { { any } } = {}
			local mark: { [number]: boolean } = {}
			local function open(r: Rect): boolean
				for x = r.x0, r.x1 do
					for z = r.z0, r.z1 do
						if taken[key(x, z)] or mark[key(x, z)] then
							return false
						end
					end
				end
				return true
			end
			local function reserve(r: Rect, typeId: string, kind: string)
				for x = r.x0, r.x1 do
					for z = r.z0, r.z1 do
						mark[key(x, z)] = true
					end
				end
				table.insert(pieces, { r, typeId, kind } :: { any })
			end
			for index, stub in stairs do
				local r = outward(stub.x0, 1, stub.x1, run)
				if open(r) then
					reserve(r, "escada", "stairs")
					x0, x1 = math.min(x0, stub.x0), math.max(x1, stub.x1)
				elseif index == 1 then
					fits = false
				end
			end
			if not fits then
				continue
			end
			-- faixa do túnel reservada larga; o túnel só é escavado até onde precisa
			local list = table.clone(basement)
			if minesExit then
				table.insert(list, officialType)
			end
			local origin = (x0 + x1) / 2
			for _, id in list do
				local t = RoomTypes[id]
				local best, bestCost = nil :: Rect?, math.huge
				for _, far_ in { true, false } do
					for _ = 1, 2 do
						local w, d = rng:int(t.minW, t.maxW), rng:int(t.minD, t.maxD)
						if d > run and not far_ then
							d = math.max(t.minD, run)
						end
						if not far_ and d > run then
							continue
						end
						for a0 = math.floor(x0 - w - 8), math.ceil(x1 + 8) do
							local r = if far_
								then outward(a0, run + HALL + 1, a0 + w - 1, run + HALL + d)
								else outward(a0, run - d + 1, a0 + w - 1, run)
							local cost = math.max(0, x0 - a0) + math.max(0, a0 + w - 1 - x1) + rng:range(0, 5)
							if id == officialType then -- a plataforma fica na ponta do túnel
								cost = -math.abs(a0 + w / 2 - origin) + rng:range(0, 2)
							end
							if cost < bestCost and open(r) then
								best, bestCost = r, cost
							end
						end
					end
				end
				if not best then
					fits = false
					break
				end
				reserve(best, id, "room")
				x0, x1 = math.min(x0, best.x0), math.max(x1, best.x1)
			end
			local tunnel = outward(x0, run + 1, x1, run + HALL)
			if fits and open(tunnel) then
				for _, piece in pieces do
					local item = put(piece[1] :: any, piece[2], piece[3], if piece[3] == "stairs" then 0 else -1, 0)
					if piece[3] == "stairs" then
						item.stair = { side = OPPOSITE[side] }
					end
				end
				put(tunnel, "tunel", "corridor", -1, 0)
				built = true
				break
			end
		end
		if not built then
			return nil, "subsolo não coube"
		end
	end

	-- 4h. sala secreta: anexo cego encostado na parede externa de uma anfitriã
	local secretItem, hostItem = nil :: Placed?, nil :: Placed?
	if request.secret then
		local secret = Secrets[request.secret]
		local t = RoomTypes[secret.roomType]
		local options = {}
		for _, item in placed do
			if item.kind ~= "room" or item.level ~= 0 or not table.find(secret.hostSectors, item.sector) then
				continue
			end
			for _, side in { "n", "s", "w", "e" } do
				local w, d = rng:int(t.minW, t.maxW), rng:int(t.minD, t.maxD)
				if rng:chance(0.5) then
					w, d = d, w
				end
				local r = item.rect
				local reach = if side == "n" or side == "s" then { r.x0 - w + 3, r.x1 - 2 } else { r.z0 - d + 3, r.z1 - 2 }
				local fit: { Rect } = {}
				for at = reach[1], reach[2] do
					local spot = if side == "n"
						then rect(at, r.z0 - d, at + w - 1, r.z0 - 1)
						elseif side == "s" then rect(at, r.z1 + 1, at + w - 1, r.z1 + d)
						elseif side == "w" then rect(r.x0 - w, at, r.x0 - 1, at + d - 1)
						else rect(r.x1 + 1, at, r.x1 + w, at + d - 1)
					if isFree(spot) then
						table.insert(fit, spot)
					end
				end
				if #fit > 0 then
					table.insert(options, { rect = rng:pick(fit), host = item })
				end
			end
		end
		if #options > 0 then
			local option = rng:pick(options)
			hostItem = option.host
			secretItem = put(option.rect, secret.roomType, "secret", 0, 0)
		elseif request.secretRequired then
			return nil, "sem anfitriã para a sala secreta"
		end
	end

	return Plan._finish(rng, facility, placed, {
		secretId = request.secret,
		secretItem = secretItem,
		hostItem = hostItem,
		officialType = officialType,
		emergencyType = emergencyType,
		wings = #facility.wings,
	})
end

-- ===== 5. Do desenho para salas e portas de verdade =====
function Plan._finish(rng: Rng.Rng, facility: Facilities.Facility, placed: { Placed }, info: any): (Result?, string?)
	-- corredores compridos viram trechos: cada um com seu circuito, sua luz e sua escuridão
	local pieces: { Placed } = {}
	for _, item in placed do
		local r = item.rect
		local alongX = r.x1 - r.x0 >= r.z1 - r.z0
		local s0, s1 = if alongX then r.x0 else r.z0, if alongX then r.x1 else r.z1
		if item.kind ~= "corridor" or s1 - s0 + 1 <= 18 then
			table.insert(pieces, item)
			continue
		end
		-- não cortar no meio da boca de outro corredor
		local banned: { [number]: boolean } = {}
		for _, other in placed do
			if other ~= item and (other.kind == "corridor" or other.kind == "stairs") then
				local o = other.rect
				local touches = if alongX then (o.z1 + 1 == r.z0 or r.z1 + 1 == o.z0) else (o.x1 + 1 == r.x0 or r.x1 + 1 == o.x0)
				if touches then
					for at = if alongX then o.x0 else o.z0, (if alongX then o.x1 else o.z1) - 1 do
						banned[at] = true
					end
				end
			end
		end
		local parts = math.ceil((s1 - s0 + 1) / 18)
		local from = s0
		for index = 1, parts do
			local to = s1
			if index < parts then
				local ideal = math.floor(s0 + (s1 - s0 + 1) * index / parts) - 1
				for shift = 0, 6 do
					if not banned[ideal + shift] and ideal + shift < s1 - 3 then
						to = ideal + shift
						break
					elseif not banned[ideal - shift] and ideal - shift > from + 3 then
						to = ideal - shift
						break
					end
				end
			end
			local copy = table.clone(item)
			copy.rect = if alongX then rect(from, r.z0, to, r.z1) else rect(r.x0, from, r.x1, to)
			table.insert(pieces, copy)
			if to == s1 then
				break
			end
			from = to + 1
		end
	end

	-- gira/espelha o desenho inteiro
	local flipX, flipZ, transpose = rng:chance(0.5), rng:chance(0.5), rng:chance(0.4)
	local x0, z0, x1, z1 = math.huge, math.huge, -math.huge, -math.huge
	local function turn(r: Rect): Rect
		local a0, b0, a1, b1 = r.x0, r.z0, r.x1, r.z1
		if flipX then
			a0, a1 = -a1, -a0
		end
		if flipZ then
			b0, b1 = -b1, -b0
		end
		if transpose then
			a0, b0, a1, b1 = b0, a0, b1, a1
		end
		return rect(a0, b0, a1, b1)
	end
	local function turnSide(side: string): string
		if flipX and (side == "w" or side == "e") or flipZ and (side == "n" or side == "s") then
			side = (OPPOSITE :: any)[side]
		end
		if transpose then
			side = ({ n = "w", w = "n", s = "e", e = "s" } :: any)[side]
		end
		return side
	end
	for _, item in pieces do
		item.rect = turn(item.rect)
		x0, z0 = math.min(x0, item.rect.x0), math.min(z0, item.rect.z0)
		x1, z1 = math.max(x1, item.rect.x1), math.max(z1, item.rect.z1)
	end

	local width, depth = x1 - x0 + 1, z1 - z0 + 1
	local grid = table.create(width * depth, 0)
	local rooms: { Types.Room } = {}
	local doors: { Types.Door } = {}
	local circuits = { "A", "B", "C" }
	local wingSeq = {} :: { [number]: number }
	local secretRoom, hostRoom, entranceId, officialId, emergencyId = 0, 0, 0, 0, 0
	for id, item in pieces do
		local r = item.rect
		r = rect(r.x0 - x0 + 1, r.z0 - z0 + 1, r.x1 - x0 + 1, r.z1 - z0 + 1)
		item.rect = r
		for x = r.x0, r.x1 do
			for z = r.z0, r.z1 do
				grid[(x - 1) * depth + z] = id
			end
		end
		local t = RoomTypes[item.typeId]
		local floorY, floorY2, axis = item.level * -Plan.BASEMENT_Y, nil :: number?, nil :: string?
		if item.stair then
			local side = turnSide(item.stair.side) -- lado de cima
			axis = if side == "n" or side == "s" then "z" else "x"
			if side == "n" or side == "w" then
				floorY, floorY2 = 0, Plan.BASEMENT_Y
			else
				floorY, floorY2 = Plan.BASEMENT_Y, 0
			end
		end
		local number = 0
		if item.kind == "room" then
			local wing = if item.level < 0 then 0 else (if item.wing == 0 then 1 else item.wing)
			wingSeq[wing] = (wingSeq[wing] or 0) + 1
			number = wing * 100 + wingSeq[wing]
		end
		local tags = {}
		for _, tag in (t.tags or {}) :: { string } do
			tags[tag] = true
		end
		if item.level < 0 then
			tags.subsolo = true
		end
		rooms[id] = {
			id = id,
			kind = item.kind :: Types.RoomKind,
			typeId = item.typeId,
			sector = item.sector,
			rect = r,
			floorY = floorY,
			floorY2 = floorY2,
			stairsAxis = axis,
			height = t.height or Balance.CEILING,
			doors = {},
			depth = 0,
			label = t.name,
			number = number,
			circuit = circuits[((item.wing - 1) % #circuits) + 1],
			parent = nil,
			tags = tags,
			seed = rng:int(1, 2 ^ 30),
		}
		if item.typeId == "recepcao" then
			entranceId = id
		elseif item.typeId == info.officialType then
			officialId = id
		elseif item.typeId == info.emergencyType then
			emergencyId = id
		end
		if item == info.secretItem then
			secretRoom = id
		elseif item == info.hostItem then
			hostRoom = id
		end
	end

	-- parede comum entre duas salas, em ladrilhos: eixo, linha, começo, fim
	local function shared(a: Rect, b: Rect): (string?, number, number, number)
		if a.x1 + 1 == b.x0 or b.x1 + 1 == a.x0 then
			local s0, s1 = math.max(a.z0, b.z0), math.min(a.z1, b.z1)
			if s1 >= s0 then
				return "z", if a.x1 + 1 == b.x0 then a.x1 else b.x1, s0, s1
			end
		elseif a.z1 + 1 == b.z0 or b.z1 + 1 == a.z0 then
			local s0, s1 = math.max(a.x0, b.x0), math.min(a.x1, b.x1)
			if s1 >= s0 then
				return "x", if a.z1 + 1 == b.z0 then a.z1 else b.z1, s0, s1
			end
		end
		return nil, 0, 0, 0
	end
	local function neighbors(room: Types.Room): { { any } }
		local list, seen = {}, {} :: { [number]: boolean }
		local r = room.rect
		local function look(x: number, z: number)
			if x >= 1 and z >= 1 and x <= width and z <= depth then
				local id = grid[(x - 1) * depth + z]
				if id ~= 0 and not seen[id] then
					seen[id] = true
					local axis, line, s0, s1 = shared(r, rooms[id].rect)
					if axis and s1 - s0 + 1 >= 2 then
						table.insert(list, { id, axis, line, s0, s1 } :: { any })
					end
				end
			end
		end
		for x = r.x0, r.x1 do
			look(x, r.z0 - 1)
			look(x, r.z1 + 1)
		end
		for z = r.z0, r.z1 do
			look(r.x0 - 1, z)
			look(r.x1 + 1, z)
		end
		return list
	end
	local linked: { [number]: { [number]: boolean } } = {}
	local function join(a: Types.Room, wall: { any }, kind: string, wantWidth: number): Types.Door?
		local b = rooms[wall[1]]
		local axis, line, s0, s1 = wall[2] :: string, wall[3] :: number, wall[4] :: number, wall[5] :: number
		local length = (s1 - s0 + 1) * TILE
		local doorWidth = if kind == "open" then length - WALL else wantWidth
		local at: number
		if kind == "open" then
			at = (s0 - 1) * TILE + length / 2
		else
			-- meio ladrilho de passo (casa com a malha de navegação) e 1 stud livre até o canto
			local choices = {}
			local first = (s0 - 1) * TILE
			for offset = 0, length, TILE / 2 do
				if offset - doorWidth / 2 >= 1 and offset + doorWidth / 2 <= length - 1 then
					table.insert(choices, first + offset)
				end
			end
			if #choices == 0 then
				return nil
			end
			-- perto de um canto sobra mais parede para móveis; no meio só às vezes
			local roll = rng:next()
			at = if roll < 0.38 then choices[1] elseif roll < 0.76 then choices[#choices] else rng:pick(choices)
		end
		local floorY = math.max(a.floorY, b.floorY)
		if a.kind == "stairs" or b.kind == "stairs" then
			local stairs, other = if a.kind == "stairs" then a else b, if a.kind == "stairs" then b else a
			floorY = other.floorY
			if stairs.floorY ~= floorY and stairs.floorY2 ~= floorY then
				return nil
			end
		elseif a.floorY ~= b.floorY then
			return nil
		end
		local limit = math.min(a.height, b.height)
		local door: Types.Door = {
			id = #doors + 1,
			a = a.id,
			b = b.id,
			x = if axis == "x" then at else line * TILE,
			z = if axis == "x" then line * TILE else at,
			axis = axis,
			width = doorWidth,
			height = if kind == "open" then limit else Balance.DOOR_HEIGHT,
			floorY = floorY,
			kind = kind :: Types.DoorKind,
		}
		doors[door.id] = door
		table.insert(a.doors, door.id)
		table.insert(b.doors, door.id)
		linked[a.id] = linked[a.id] or {}
		linked[b.id] = linked[b.id] or {}
		linked[a.id][b.id] = true
		linked[b.id][a.id] = true
		return door
	end
	local function isHall(room: Types.Room): boolean
		return room.kind == "corridor"
	end

	-- 5a. circulação: tudo que se encosta se abre; no corredor largo, às vezes há porta vaivém
	local walls: { [number]: { { any } } } = {}
	for id, room in rooms do
		walls[id] = neighbors(room)
	end
	for id, room in rooms do
		if room.kind ~= "corridor" and room.kind ~= "stairs" then
			continue
		end
		for _, wall in walls[id] do
			local other = rooms[wall[1]]
			if other.id > id and (isHall(other) or other.kind == "stairs") then
				if room.kind == "stairs" or other.kind == "stairs" then
					-- escada só pelas pontas
					local stairs = if room.kind == "stairs" then room else other
					if (stairs.stairsAxis == "z") == (wall[2] == "x") then
						join(room, wall, "open", 0)
					end
				else
					local sameLine = room.typeId == "corredor" and wall[5] - wall[4] + 1 >= 3
					join(room, wall, if sameLine and rng:chance(0.45) then "double" else "open", 10)
				end
			end
		end
	end

	-- 5b. porta principal de cada sala
	local function doorSpec(room: Types.Room, length: number): (string, number)
		if (DOUBLE_DOOR :: any)[room.typeId] and length >= 3 then
			return "double", 10
		end
		return (DOOR_KIND :: any)[room.typeId] or "swing", 5
	end
	local pending: { Types.Room } = {}
	for id, room in rooms do
		if room.kind ~= "room" then
			continue
		end
		if CHILD_OF_NEIGHBOR[room.typeId] and rng:chance(0.4) then
			table.insert(pending, room)
			continue
		end
		local best, bestLength = nil :: { any }?, 0
		for _, wall in walls[id] do
			local length = wall[5] - wall[4] + 1
			if isHall(rooms[wall[1]]) and length + rng:range(0, 2) > bestLength then
				best, bestLength = wall, length
			end
		end
		if best then
			local kind, size = doorSpec(room, best[5] - best[4] + 1)
			join(room, best, kind, size)
		else
			table.insert(pending, room)
		end
	end
	local privateType = { recepcao = true, saida_elevador = true, saida_doca = true, saida_trilhos = true, saida_escada = true }
	for _, room in pending do -- atrás de uma vizinha do mesmo setor; senão, corredor mesmo
		local mothers, halls = {}, {}
		for _, wall in walls[room.id] do
			local other = rooms[wall[1]]
			if isHall(other) then
				table.insert(halls, wall)
			elseif
				other.kind == "room"
				and #other.doors > 0
				and not other.parent
				and other.sector == room.sector
				and not (privateType :: any)[other.typeId]
			then
				table.insert(mothers, wall)
			end
		end
		local wall = if #mothers > 0 then rng:pick(mothers) elseif #halls > 0 then rng:pick(halls) else nil
		if not wall then
			return nil, "sala sem acesso"
		end
		local kind, size = doorSpec(room, 2)
		join(room, wall, kind, size)
		if #mothers > 0 then
			room.parent = wall[1]
		end
	end

	-- 5c. portas extras: atalhos entre corredores e passagens entre vizinhas
	local function limitOf(room: Types.Room): number
		local r = room.rect
		local area = (r.x1 - r.x0 + 1) * (r.z1 - r.z0 + 1)
		return if (privateType :: any)[room.typeId] and room.typeId ~= "recepcao"
			then 1
			elseif area < 20 then 1
			elseif area < 30 then 2
			else 3
	end
	local extras = {}
	for id, room in rooms do
		if room.kind ~= "room" or room.parent then
			continue
		end
		for _, wall in walls[id] do
			local other = rooms[wall[1]]
			if linked[id] and linked[id][other.id] then
				continue
			end
			if isHall(other) then
				table.insert(extras, { room = room, wall = wall, chance = if room.typeId == "recepcao" then 0.9 else 0.42 })
			elseif other.kind == "room" and other.id > id and not other.parent then
				local wingA, wingB = pieces[id].wing, pieces[other.id].wing
				local chance = if room.sector == other.sector then 0.5 elseif wingA == wingB then 0.28 else 0.1
				table.insert(extras, { room = room, wall = wall, chance = chance })
			end
		end
	end
	rng:shuffle(extras)
	for _, extra in extras do
		local a, b = extra.room, rooms[extra.wall[1]]
		if #a.doors < limitOf(a) and (isHall(b) or #b.doors < limitOf(b)) and rng:chance(extra.chance) then
			join(a, extra.wall, if isHall(b) then (doorSpec(a, 2)) else "swing", 5)
		end
	end

	-- 5d. passagem escondida
	local secret = nil
	if secretRoom ~= 0 and hostRoom ~= 0 then
		local room = rooms[secretRoom]
		local door = nil :: Types.Door?
		for _, wall in walls[secretRoom] do
			if wall[1] == hostRoom then
				door = join(room, wall, "hidden", 5)
			end
		end
		if not door then
			return nil, "passagem secreta sem parede"
		end
		room.parent = hostRoom
		room.circuit = rooms[hostRoom].circuit
		secret = { id = info.secretId, roomId = secretRoom, hostRoomId = hostRoom, doorId = door.id }
	end

	-- 5e. profundidade, placas, circuitos dos corredores
	local depthOf, queue, head = { [entranceId] = 0 }, { entranceId }, 1
	while queue[head] do
		local id = queue[head]
		head += 1
		for _, doorId in rooms[id].doors do
			local door = doors[doorId]
			local other = if door.a == id then door.b else door.a
			if not depthOf[other] then
				depthOf[other] = depthOf[id] + 1
				table.insert(queue, other)
			end
		end
	end
	local byLabel: { [string]: { Types.Room } } = {}
	for id, room in rooms do
		room.depth = depthOf[id] or -1
		if room.kind == "room" and room.label ~= "" then
			byLabel[room.label] = byLabel[room.label] or {}
			table.insert(byLabel[room.label], room)
		elseif isHall(room) or room.kind == "stairs" then
			-- o corredor obedece ao circuito da maioria das salas que atende
			local votes, best = {} :: { [string]: number }, "A"
			for _, wall in walls[id] do
				local other = rooms[wall[1]]
				if other.kind == "room" then
					votes[other.circuit] = (votes[other.circuit] or 0) + wall[5] - wall[4] + 1
				end
			end
			for _, circuit in circuits do
				if (votes[circuit] or 0) > (votes[best] or 0) then
					best = circuit
				end
			end
			room.circuit = best
		end
	end
	for _, label in sortedKeys(byLabel) do
		local same = byLabel[label]
		if #same > 1 then
			for index, room in same do
				room.label = `{label} {string.char(64 + index)}`
			end
		end
	end
	if entranceId == 0 or officialId == 0 or emergencyId == 0 then
		return nil, "sala especial ausente"
	end
	return {
		width = width,
		depth = depth,
		grid = grid,
		rooms = rooms,
		doors = doors,
		secret = secret,
		entranceRoomId = entranceId,
		officialRoomId = officialId,
		emergencyRoomId = emergencyId,
	},
		nil
end

return Plan
