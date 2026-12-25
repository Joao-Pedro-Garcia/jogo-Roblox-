--!strict
--[[
	Escritórios (datilografia, sala, telefonia) + `Compose`, as regras de composição que os kits Maquinas, Subsolo, Arquivo,
	Administracao e Manutencao dividem: apoiar sem sobrepor, encostar cadeira, reservar passagem, completar densidade e pontos.
	A orientação vem de `Entrada.Frame` (u ao longo da parede de destaque, v até ela).
]]
local KitModule = require(script.Parent.Parent.Kit)
local Types = require(script.Parent.Parent.Parent.Types)
local RoomTypes = require(script.Parent.Parent.Parent.Config.RoomTypes)
local Entrada = require(script.Parent.Entrada)

type Kit = KitModule.Kit
type Frame = Entrada.Frame
type Prop = Types.Prop
type Spot = Types.Spot
type Options = KitModule.PlaceOptions
local Frame = Entrada.Frame
local rotate, extent = (KitModule :: any).rotate, (KitModule :: any).extent

export type Each = (prop: Prop) -> ()
export type Compose = {
	density: (k: Kit) -> number,
	clearFront: (k: Kit, prop: Prop, depth: number) -> (),
	beside: (k: Kit, prop: Prop?, kind: string, dx: number, dz: number, turn: number?, options: Options?) -> Prop?,
	sit: (k: Kit, prop: Prop?, kind: string, dx: number, behind: boolean?, pull: number?, options: Options?) -> Prop?,
	set: (k: Kit, prop: Prop?, kind: string, dx: number, dz: number, turn: number?, options: Options?) -> Prop?,
	drop: (k: Kit, prop: Prop?, kind: string, dx: number?, dz: number?) -> Spot?,
	hang: (f: Frame, kind: string, rels: { string }, t: number, y: number, options: Options?) -> Prop?,
	station: (f: Frame, kind: string, rels: { string }, t: number, y: number, role: string, options: Options?) -> Prop?,
	standing: (f: Frame, kind: string, rels: { string }, t: number, role: string, dy: number, options: Options?) -> Prop?,
	cabinet: (k: Kit, prop: Prop?) -> Prop?,
	hide: (k: Kit, prop: Prop?) -> Prop?,
	row: (f: Frame, kind: string, rel: string, from: number, count: number, each: Each?, options: Options?) -> { Prop },
	fill: (f: Frame, rels: { string }, kinds: { string }, target: number, each: Each?) -> (),
	scatter: (f: Frame, kinds: { string }, target: number, each: Each?) -> (),
	bigloot: (f: Frame, u: number, v: number) -> Spot?,
	vantage: (f: Frame, u: number, v: number) -> Spot?,
	poster: (f: Frame, rels: { string }, t: number) -> Spot?,
	lights: (f: Frame, options: { [string]: any }?) -> (),
	fan: (f: Frame, on: boolean?) -> Prop?,
	finish: (f: Frame) -> (),
}

local EYE = 6.4 -- acima disto um móvel tapa o que está pendurado atrás
local PASSAGE = 2.7 -- largura mínima para uma pessoa atravessar com folga
local SURFACE_EPSILON = 0.35
local TARGET = 0.21 -- ocupação de chão buscada (o aceito é 18% a 45%)
local SPARSE = 0.15 -- abaixo disto a sala parece vazia
local FILLERS: { [string]: { string } } = {
	maquinas = { "bobina_cabo", "tambor_oleo", "caixa_papelao" },
	subsolo = { "engradado", "tambor_oleo", "entulho" },
	arquivo = { "carrinho_livros", "caixa_papelao", "fichario_madeira" },
	escritorio = { "caixa_papelao", "banco_madeira", "arquivo_aco" },
	administracao = { "poltrona", "aparador", "caixa_papelao" },
	manutencao = { "tambor_oleo", "caixa_papelao", "banco_madeira" },
}
local LIGHT_SPACING = 13
local POSTER_Y = 3.4
local BIGLOOT_SIZE = 3.2
local ALONG = { 0.5, 0.2, 0.8, 0.35, 0.65, 0.05, 0.95 }

-- meio-lado que cada ponto precisa livre em cima do móvel
local SPOT_HALF: { [string]: number } = { paper = 0.45, supply = 0.45, loot = 0.65, artifact = 0.8, task = 0.3 }

-- lugares bons de cada tampo, já desviando do que o construtor deixa em cima dele
local SLOTS: { [string]: { { number } } } = {
	mesa_escritorio = { { -1.7, 0.1 }, { 1.7, 0.1 }, { 0.2, -0.6 }, { -0.5, 0.6 }, { 0.9, 0.6 } },
	mesa_diretoria = { { -2.4, -0.6 }, { 2.4, -0.6 }, { 0, 0.6 }, { -1.1, -0.8 }, { 1.1, -0.8 }, { 2.4, 0.8 }, { -2.4, 0.8 } },
	mesa_reuniao = { { -3.4, -1 }, { 3.4, 1 }, { 1, -1.1 }, { -1, 1.1 }, { 0, 0 }, { -3, 1 }, { 3, -1 } },
	mesa_reuniao_curta = { { -2, -1 }, { 2, 1 }, { 0, 0.4 }, { -2, 1 }, { 2, -1 } },
	mesa_leitura = { { -2.4, -0.9 }, { 2.4, 0.9 }, { 0.6, -0.9 }, { -0.6, 0.9 }, { 2.4, -0.9 }, { -2.4, 0.9 } },
	mesa_centro = { { -0.9, 0 }, { 0, 0.3 } },
	mesa_formica = { { 1.1, 0.5 }, { -0.9, 0.6 }, { 0.9, -0.7 } },
	mesa_dobrar = { { -1.8, -0.6 }, { 0, -0.6 }, { 1.8, -0.6 } },
	mesa_pabx = { { -1.4, -0.65 }, { 1.5, -0.65 }, { 0, -0.75 } },
	bancada_morsa = { { -2.4, 0 }, { -0.9, -0.5 }, { 0.6, -0.5 }, { -0.8, 0.6 } },
	console_transmissao = { { 0.2, -0.75 }, { -1.1, -0.8 }, { 2.6, -0.8 } },
	aparador = { { -1.6, 0 }, { 0, 0 }, { 1.6, 0 } },
	estante_metal = { { -1.1, -0.1 }, { 0.3, -0.1 }, { 1.3, -0.1 } },
	estante_arquivo = { { -2.1, -0.1 }, { -0.7, -0.1 }, { 0.7, -0.1 } },
	fichario_madeira = { { -1, 0 }, { 0.6, 0 } },
	arquivo_aco = { { 0, -0.2 } },
	arquivo_aberto = { { 0, 0.8 } },
	balcao_consulta = { { -2, 0 }, { -0.3, 0 }, { 1.2, 0.1 } },
	escaninho = { { -1.4, -0.4 }, { 0.2, -0.4 }, { 1.5, -0.4 } },
	pia_copa = { { 0.4, 0 }, { 1.8, 0 }, { -0.7, 0.1 } },
	fogao = { { 0, 0.2 } },
	banco_madeira = { { -1.7, 0 }, { 0, 0 }, { 1.7, 0 } },
	engradado = { { 0, 0 }, { -0.9, 0.4 } },
	caixa_papelao = { { 0, 0 } },
	tambor_oleo = { { -0.2, -0.1 } },
	cofre = { { 0, 0 } },
	lavatorio = { { 0.75, -0.3 } },
	cadeira = { { 0, -0.1 } },
	cavalete_tabuas = { { -1.4, 0 } },
	carrinho_livros = { { 0, 0 } },
	sofa_couro = { { -1.6, -0.2 }, { 1.6, -0.2 } },
}

local Compose = {} :: Compose

-- móveis e pontos desta sala: o kit escreve em sequência, então basta ler o fim da lista
local function own(list: { any }, roomId: number): { any }
	local out = {}
	for index = #list, 1, -1 do
		if list[index].roomId ~= roomId then
			break
		end
		table.insert(out, list[index])
	end
	return out
end

local function origin(k: Kit): (number, number)
	return (k :: any)._ox, (k :: any)._oz
end

function Compose.density(k)
	local area = 0
	for _, prop in own(k.layout.props, k.room.id) do
		local def = k:def(prop.kind)
		if def.solid then
			area += def.w * def.d
		end
	end
	return area / (k.W * k.D)
end

-- há móvel no retângulo? (zonas de porta não contam)
local function solidAt(k: Kit, x0: number, z0: number, x1: number, z1: number): boolean
	for _, box in (k :: any)._boxes do
		if box.solid and x0 < box.x1 and x1 > box.x0 and z0 < box.z1 and z1 > box.z0 then
			return true
		end
	end
	return false
end

local function frontBox(k: Kit, prop: Prop, depth: number): (number, number, number, number)
	local def = k:def(prop.kind)
	local ox, oz = origin(k)
	local dx, dz = rotate(0, -(def.d / 2 + depth / 2 + 0.05), prop.rot)
	local w, d = extent(def.w - 0.2, depth, prop.rot)
	local x, z = prop.x - ox + dx, prop.z - oz + dz
	return x - w / 2, z - d / 2, x + w / 2, z + d / 2
end

-- Frente que precisa continuar livre: gaveta, alavanca, porta de armário.
function Compose.clearFront(k, prop, depth)
	local x0, z0, x1, z1 = frontBox(k, prop, depth)
	table.insert((k :: any)._boxes, { x0 = x0, z0 = z0, x1 = x1, z1 = z1, solid = false })
end

function Compose.beside(k, prop, kind, dx, dz, turn, options)
	if not prop then
		return nil
	end
	local ox, oz = origin(k)
	local rx, rz = rotate(dx, dz, prop.rot)
	return k:place(kind, prop.x - ox + rx, prop.z - oz + rz, (prop.rot + (turn or 0)) % 360, options)
end

-- Cadeira encostada num móvel, virada para ele. `behind`: no lado de trás (+Z) em vez da frente.
function Compose.sit(k, prop, kind, dx, behind, pull, options)
	if not prop then
		return nil
	end
	local base, seat = k:def(prop.kind), k:def(kind)
	local slack = k.rng:range(-9, 9)
	local _, depth = extent(seat.w, seat.d, slack)
	local dz = base.d / 2 + depth / 2 + 0.03 + (pull or 0)
	local merged: any = if options then table.clone(options) else {}
	merged.gap = merged.gap or 0.02
	return Compose.beside(k, prop, kind, dx, if behind then dz else -dz, (if behind then 0 else 180) + slack, merged)
end

-- lugar livre em cima do móvel? compara com objetos apoiados e pontos já criados
local function surfaceFree(k: Kit, x: number, y: number, z: number, halfW: number, halfD: number): boolean
	for _, other in own(k.layout.props, k.room.id) do
		if other.y > k.room.floorY + 0.4 and math.abs(other.y - y) < SURFACE_EPSILON then
			local def = k:def(other.kind)
			local w, d = extent(def.w, def.d, other.rot)
			if math.abs(other.x - x) < w / 2 + halfW and math.abs(other.z - z) < d / 2 + halfD then
				return false
			end
		end
	end
	for _, spot in own(k.layout.spots, k.room.id) do
		local half = SPOT_HALF[spot.kind]
		if
			half
			and math.abs(spot.y - y) < SURFACE_EPSILON
			and math.abs(spot.x - x) < half + halfW
			and math.abs(spot.z - z) < half + halfD
		then
			return false
		end
	end
	return true
end

local function overlapsEdge(def: any, dx: number, dz: number, w: number, d: number): boolean
	return math.abs(dx) + w / 2 > def.w / 2 + 0.2 or math.abs(dz) + d / 2 > def.d / 2 + 0.2
end

-- Objeto em cima de móvel; nil se o lugar já tem dono ou se ficaria pendurado para fora.
function Compose.set(k, prop, kind, dx, dz, turn, options)
	if not prop then
		return nil
	end
	local base, def = k:def(prop.kind), k:def(kind)
	local w, d = extent(def.w, def.d, turn or 0)
	if overlapsEdge(base, dx, dz, w, d) then
		return nil
	end
	local rx, rz = rotate(dx, dz, prop.rot)
	local ew, ed = extent(def.w, def.d, prop.rot + (turn or 0))
	if not surfaceFree(k, prop.x + rx, prop.y + base.top, prop.z + rz, ew / 2 - 0.05, ed / 2 - 0.05) then
		return nil
	end
	return k:on(prop, kind, dx, dz, turn, options)
end

-- Ponto em cima do móvel: tenta o lugar pedido e depois os lugares bons daquele tampo.
function Compose.drop(k, prop, kind, dx, dz)
	if not prop then
		return nil
	end
	local base, half = k:def(prop.kind), SPOT_HALF[kind] or 0.4
	local tries: { { number } } = {}
	if dx and dz then
		table.insert(tries, { dx, dz })
	end
	for _, slot in SLOTS[prop.kind] or {} do
		table.insert(tries, slot)
	end
	for _, slot in tries do
		local rx, rz = rotate(slot[1], slot[2], prop.rot)
		if surfaceFree(k, prop.x + rx, prop.y + base.top, prop.z + rz, half, half) then
			return k:spotOn(prop, kind, slot[1], slot[2])
		end
	end
	return nil
end

-- parede livre entre as alturas y0 e y1 (portas, pendurados e móveis altos encostados)?
local function wallFree(k: Kit, side: string, at: number, w: number, y0: number, y1: number): boolean
	local length = k:length(side)
	if at - w / 2 < 0.05 or at + w / 2 > length - 0.05 then
		return false
	end
	for _, door in k.doors do
		if door.side == side and math.abs(door.along - at) < door.width / 2 + w / 2 + 0.5 then
			return false
		end
	end
	for _, other in (k :: any)._hung or {} do
		if other.side == side and math.abs(other.at - at) < (other.w + w) / 2 + 0.15 and y0 < other.y + other.h and y1 > other.y then
			return false
		end
	end
	local ox, oz = origin(k)
	for _, prop in own(k.layout.props, k.room.id) do
		local def = k:def(prop.kind)
		if def.solid and prop.y - k.room.floorY + def.h > y0 + 0.1 then
			local ew, ed = extent(def.w, def.d, prop.rot)
			local x, z = prop.x - ox, prop.z - oz
			local along, half, near
			if side == "n" or side == "s" then
				along, half = x, ew / 2
				near = if side == "n" then z - ed / 2 else k.D - z - ed / 2
			else
				along, half = z, ed / 2
				near = if side == "w" then x - ew / 2 else k.W - x - ew / 2
			end
			if near < 0.8 and math.abs(along - at) < half + w / 2 then
				return false
			end
		end
	end
	return true
end

function Compose.hang(f, kind, rels, t, y, options)
	local k = f.k
	local def = k:def(kind)
	local merged: any = if options then table.clone(options) else {}
	merged.studs = true
	for _, fraction in { t, table.unpack(ALONG) } do
		for _, rel in rels do
			local side, along = (f :: any):_along(rel, fraction, def.w)
			if wallFree(k, side, along, def.w, y, y + def.h) then
				local prop = k:hang(kind, side, along, y, merged)
				if prop then
					return prop
				end
			end
		end
	end
	return nil
end

-- Aparelho de parede que faz parte de tarefa: pendura, garante chão livre na frente e cria o ponto.
function Compose.station(f, kind, rels, t, y, role, options)
	local k = f.k
	local everywhere = table.clone(rels)
	for _, rel in { "back", "left", "right", "front" } do
		if not table.find(everywhere, rel) then
			table.insert(everywhere, rel)
		end
	end
	local prop = Compose.hang(f, kind, everywhere, t, y, options)
	if prop then
		Compose.clearFront(k, prop, 3.4)
		k:spotOn(prop, "task", 0, -k:def(kind).d / 2, { tag = role, dy = k:def(kind).h / 2 })
	end
	return prop
end

-- Aparelho de chão que faz parte de tarefa, encostado na parede.
function Compose.standing(f, kind, rels, t, role, dy, options)
	local k = f.k
	local prop = f:any(kind, rels, t, options) or f:any(kind, { "back", "left", "right", "front" }, t, options)
	if prop then
		Compose.clearFront(k, prop, 3)
		k:spotOn(prop, "task", 0, -k:def(kind).d / 2, { tag = role, dy = dy })
	end
	return prop
end

-- Arquivo que a Arquivista usa: ponto no chão, diante das gavetas.
function Compose.cabinet(k, prop)
	if prop then
		Compose.clearFront(k, prop, 2.4)
		k:spotOn(prop, "cabinet", 0, -(k:def(prop.kind).d / 2 + 0.9), { dy = 0 })
	end
	return prop
end

function Compose.hide(k, prop)
	if prop then
		Compose.clearFront(k, prop, 2.4)
		k:spotOn(prop, "hide", 0, 0, { dy = 0 })
	end
	return prop
end

-- Fileira contígua ao longo da parede, a partir de `from` studs.
function Compose.row(f, kind, rel, from, count, each, options)
	local w = f.k:def(kind).w
	local out: { Prop } = {}
	local at = from + w / 2 + 0.06
	while #out < count and at + w / 2 < f:span(rel) do
		local prop = f:wallAt(kind, rel, at, options)
		if prop then
			table.insert(out, prop)
			at += w + 0.12
			if each then
				each(prop)
			end
		else
			at += 0.8
		end
	end
	return out
end

-- Completa as paredes, em grupos do mesmo móvel, até a ocupação pedida. Só encosta onde sobra passagem na frente.
function Compose.fill(f, rels, kinds, target, each)
	local k = f.k
	for _, rel in rels do
		local at, span = 0, f:span(rel)
		local kind, left = k.rng:pick(kinds), k.rng:int(1, 3)
		while at < span - 1 and Compose.density(k) < target do
			local def = k:def(kind)
			local center = at + def.w / 2 + 0.06
			local side, along = (f :: any):_studs(rel, center)
			local probe: any = { kind = kind, rot = ({ n = 180, s = 0, w = 270, e = 90 } :: any)[side] }
			local ox, oz = origin(k)
			local x, z = (k :: any):_wallPoint(side, along, def.d / 2)
			probe.x, probe.z = x + ox, z + oz
			local x0, z0, x1, z1 = frontBox(k, probe, PASSAGE)
			local prop = if not solidAt(k, x0, z0, x1, z1) then f:wallAt(kind, rel, center) else nil
			if prop then
				at += def.w + 0.12
				left -= 1
				if each then
					each(prop)
				end
			else
				at += 0.9
			end
			if left <= 0 or not prop then
				kind, left = k.rng:pick(kinds), k.rng:int(1, 3)
			end
		end
	end
end

-- Móveis soltos no meio da sala, alinhados com ela, sempre com passagem em volta.
function Compose.scatter(f, kinds, target, each)
	local k = f.k
	local places: { { number } } = {}
	for u = 3, f.L - 3, 2 do
		for v = 3, f.P - 3, 2 do
			table.insert(places, { u, v })
		end
	end
	k.rng:shuffle(places)
	for _, at in places do
		if Compose.density(k) >= target then
			return
		end
		local prop = f:place(k.rng:pick(kinds), at[1], at[2], k.rng:pick({ 0, 90, 180 }))
		if prop and each then
			each(prop)
		end
	end
end

-- procura chão livre em anéis a partir de (u, v)
local function openFloor(f: Frame, u: number, v: number, size: number): (number?, number?)
	for radius = 0, 24, 1.5 do
		for step = 0, if radius == 0 then 0 else 11 do
			local angle = step / 12 * math.pi * 2
			local a, b = u + math.cos(angle) * radius, v + math.sin(angle) * radius
			if a > size / 2 and b > size / 2 and a < f.L - size / 2 and b < f.P - size / 2 and f:free(a, b, size, size, 0.2) then
				return a, b
			end
		end
	end
	return nil, nil
end

function Compose.bigloot(f, u, v)
	for _, size in { BIGLOOT_SIZE, 2.4 } do
		local a, b = openFloor(f, u, v, size)
		if a and b then
			f:reserve(a, b, size, size)
			return f:spot("bigloot", a, 0, b, 0)
		end
	end
	return nil
end

-- Lugar onde o Observado aparece: chão livre, de frente para quem entra.
function Compose.vantage(f, u, v)
	local a, b = openFloor(f, u, v, 3)
	if a and b then
		f:reserve(a, b, 3, 3)
		return f:spot("vantage", a, 0, b, 0)
	end
	return nil
end

function Compose.poster(f, rels, t)
	local frame = Compose.hang(f, "moldura_norma", rels, t, POSTER_Y)
	return f.k:spotOn(frame, "poster", 0, -0.1, { dy = f.k:def("moldura_norma").h / 2 })
end

-- Malha de luminárias. options: fixture, dead (chance de queimada), flicker, brightness, range, y
function Compose.lights(f, options)
	local o: any = options or {}
	local k = f.k
	local across, deep = math.max(1, math.round(f.L / LIGHT_SPACING)), math.max(1, math.round(f.P / LIGHT_SPACING))
	local total = across * deep
	-- no máximo uma queimada: a sala continua legível
	local dead = if total > 1 and k.rng:chance(o.dead or 0.4) then k.rng:int(1, total) else 0
	local index = 0
	for column = 1, across do
		for line = 1, deep do
			index += 1
			f:light(o.fixture or k.sector.fixture, f.L * (column - 0.5) / across, f.P * (line - 0.5) / deep, {
				mode = if index == dead then "dead" elseif k.rng:chance(o.flicker or 0.12) then "flicker" else "on",
				brightness = o.brightness,
				range = o.range,
				y = o.y,
			})
		end
	end
end

-- Ventilador no centro do forro.
function Compose.fan(f, on)
	return f:place("ventilador_teto", f.L * 0.5, f.P * 0.5, 0, { y = f.k.H - f.k:def("ventilador_teto").h, data = { ligado = on == true } })
end

-- Fecha a sala: cria os pontos prometidos por RoomTypes que a composição ainda não criou.
function Compose.finish(f)
	local k = f.k
	local provides = RoomTypes[k.room.typeId].provides
	for _, kind in { "loot", "supply", "paper" } do
		local surfaces = own(k.layout.props, k.room.id)
		k.rng:shuffle(surfaces)
		-- uma volta por móvel antes de repetir: os pontos se espalham pela sala
		for _ = 1, 4 do
			for _, prop in surfaces do
				if k:count(kind) >= (provides[kind] or 0) then
					break
				end
				if SLOTS[prop.kind] and prop.kind ~= "cadeira" then
					Compose.drop(k, prop, kind)
				end
			end
		end
	end
	if provides.bigloot and k:count("bigloot") < provides.bigloot then
		Compose.bigloot(f, f.L * 0.5, f.P * 0.6)
	end
	if provides.vantage and k:count("vantage") < provides.vantage then
		Compose.vantage(f, f.L * 0.5, 3)
	end
	if provides.poster and k:count("poster") < provides.poster then
		Compose.poster(f, { "front", "left", "right", "back" }, 0.5)
	end
	if provides.corner and k:count("corner") < provides.corner then
		f:corner()
	end
	-- sala grande com muitas portas perde parede: completa pelo meio, sem fechar passagem
	if Compose.density(k) < SPARSE then
		Compose.fill(f, { "back", "left", "right", "front" }, FILLERS[k.room.sector] or { "caixa_papelao" }, SPARSE)
		Compose.scatter(f, FILLERS[k.room.sector] or { "caixa_papelao" }, SPARSE)
	end
end

-- ===== DATILOGRAFIA =====
-- todas as folhas param na mesma letra
local SENTENCE = "não saia com as mãos va"
local DESK_PITCH_U, DESK_PITCH_V = 8.2, 7.4
local MACHINES = 9

local function typingDesk(f: Frame, u: number, v: number, turn: number): Prop?
	local k = f.k
	local desk = f:place("mesa_escritorio", u, v, turn, { gap = 1.4 })
	if not desk then
		return nil
	end
	local machine = k:on(desk, "maquina_escrever", k.rng:range(-0.2, 0.2), -0.15, k.rng:range(-4, 4), { text = SENTENCE })
	Compose.sit(k, desk, "cadeira", 0, false, k.rng:range(0, 0.35))
	return machine
end

local function typingPool(k: Kit)
	local f = Frame.new(k)
	local rng = k.rng
	local L, P = f.L, f.P
	local desks: { Prop } = {}
	local function add(u: number, v: number, turn: number)
		if #desks < MACHINES and typingDesk(f, u, v, turn) then
			-- a mesa é o móvel que o ponto usa; a máquina ficou em cima dela
			local props = own(k.layout.props, k.room.id)
			for _, prop in props do
				if prop.kind == "mesa_escritorio" then
					table.insert(desks, prop)
					break
				end
			end
		end
	end

	-- a encarregada: mesa maior, de costas para a parede, vendo todo mundo
	local variant = rng:int(1, 3)
	local chief
	if variant == 1 then
		chief = f:place("mesa_escritorio", L * 0.5, 4.4, 180)
	elseif variant == 2 then
		chief = f:place("mesa_escritorio", 4.4, 4.4, 180)
	else
		chief = f:near("mesa_escritorio", L * 0.5, P * 0.5, 180, 4)
	end
	Compose.sit(k, chief, "cadeira_giratoria", 0, false, 0.2)
	Compose.set(k, chief, "telefone", 1.8, 0.4, 180)
	Compose.set(k, chief, "luminaria_mesa", -1.9, 0.4, 180)

	Compose.cabinet(k, f:any(if rng:chance(0.5) then "arquivo_aberto" else "arquivo_aco", { "back", "left", "right" }, 0.02))
	Compose.bigloot(f, L - 3, 3)

	if variant == 1 or variant == 2 then
		-- sala de aula: todas viradas para a encarregada; na variante 2 as mesas formam pares colados
		local columns = math.max(2, math.min(4, math.floor((L - 3) / DESK_PITCH_U)))
		local lines = math.max(1, math.floor((P - 9.5) / DESK_PITCH_V))
		local offset = (L - (columns - 1) * DESK_PITCH_U) / 2
		for line = 1, lines do
			for column = 1, columns do
				local stagger = if variant == 2 and line % 2 == 0 then 1.2 else 0
				add(offset + (column - 1) * DESK_PITCH_U + stagger, 10.4 + (line - 1) * DESK_PITCH_V, 180)
			end
		end
	else
		-- ferradura: as máquinas olham para a parede, de costas para quem vigia no centro
		for _, rel in { "left", "right", "back", "front" } do
			local count = math.floor((f:span(rel) - 4) / 6.4)
			for index = 1, count do
				if #desks < MACHINES then
					local desk = f:wallAt("mesa_escritorio", rel, 2 + (index - 0.5) * (f:span(rel) - 4) / count)
					if desk then
						k:on(desk, "maquina_escrever", 0, -0.15, rng:range(-4, 4), { text = SENTENCE })
						Compose.sit(k, desk, "cadeira", 0, false, rng:range(0, 0.3))
						table.insert(desks, desk)
					end
				end
			end
		end
	end

	local target = if #desks > 0 then desks[rng:int(1, #desks)] else chief
	f:label(target, "MÁQUINA DE ESCREVER", 1.9, -0.9, 0)
	Compose.drop(k, chief, "paper", 0, 0.3)
	for index = 1, math.min(3, #desks) do
		Compose.drop(k, desks[index], if index == 1 then "loot" else "paper", -1.8, 0.2)
	end
	Compose.fill(f, { "left", "right", "front" }, { "arquivo_aco", "escaninho", "estante_metal" }, TARGET - 0.01, nil)
	Compose.scatter(f, { "mesa_escritorio", "balcao_consulta" }, TARGET - 0.02, function(prop)
		if prop.kind == "mesa_escritorio" then
			Compose.set(k, prop, "caixa_papelao", 1, 0, 4)
		end
	end)
	Compose.hang(f, "relogio_parede", { "back", "left", "right" }, 0.5, 8, { data = { hora = "03:17" } })
	Compose.hang(f, "quadro_aviso", { "left", "right", "front" }, 0.4, 3.6, {
		text = "PRODUÇÃO DA NOITE\n\n9 DATILÓGRAFAS\n9 FOLHAS\n1 FRASE",
	})
	f:place("lixeira", L * 0.5 + 3.6, 4.2, 0)
	Compose.lights(f, { flicker = 0.2 })
	Compose.finish(f)
end

-- ===== ESCRITÓRIO =====
local NOTES = {
	"RAMAL 44:\nTOCA, ATENDE,\nNINGUÉM PEDIU",
	"FÉRIAS DE\nCELESTE:\n— QUEM?",
	"DEVOLVER A\nCADEIRA QUE\nNÃO É NOSSA",
	"CONTAR OS\nCASACOS\nNO CABIDE",
}

local function office(k: Kit)
	local f = Frame.new(k)
	local rng = k.rng
	local L, P = f.L, f.P
	local variant = rng:int(1, 4)

	-- primeiro o que é obrigatório e precisa de parede
	Compose.hide(k, f:any("armario_aco", { "left", "right", "back" }, rng:pick({ 0.02, 0.98 })))
	Compose.cabinet(k, f:any(if rng:chance(0.35) then "arquivo_aberto" else "arquivo_aco", { "back", "right", "left" }, 0.02))

	local desk: Prop?
	if variant == 1 then
		-- quem trabalha encara a porta; duas cadeiras de visita, uma virada para fora
		desk = f:near("mesa_escritorio", L * 0.5, P * 0.42, 180, 3)
		Compose.sit(k, desk, "cadeira_giratoria", 0, false, 0.2)
		Compose.sit(k, desk, "cadeira", -1.1, true, 0.4)
		Compose.beside(k, desk, "cadeira", 1.3, 2.9, 180, { gap = 0.1 })
	elseif variant == 2 then
		-- mesa contra a parede lateral: quem senta dá as costas para a sala
		desk = f:any("mesa_escritorio", { "left", "right" }, 0.6)
		Compose.sit(k, desk, "cadeira_giratoria", 0, false, 0.6)
		f:any("banco_madeira", { "right", "left", "back" }, 0.5)
	elseif variant == 3 then
		-- duas mesas frente a frente, uma em uso, a outra entulhada de caixas
		desk = f:near("mesa_escritorio", L * 0.5, P * 0.48, 0, 3)
		Compose.sit(k, desk, "cadeira_giratoria", 0, false, 0.1)
		local twin = Compose.beside(k, desk, "mesa_escritorio", 0, 2.64, 180, { gap = 0.02 })
		Compose.set(k, twin, "caixa_papelao", -1.4, 0, 6)
		Compose.set(k, twin, "caixa_papelao", 0.6, 0.2, -8)
		Compose.drop(k, twin, "loot", 1.9, -0.2)
	else
		-- mesa de lado para a porta, canto de espera do outro
		desk = f:near("mesa_escritorio", L * 0.35, P * 0.45, 90, 3)
		Compose.sit(k, desk, "cadeira_giratoria", 0, false, 0.2)
		Compose.sit(k, desk, "cadeira", 0, true, 0.3)
		f:any("cabide_pe", { "right", "front" }, 0.95)
	end
	desk = desk or f:any("mesa_escritorio", { "back", "left", "right", "front" }, 0.5)

	Compose.set(k, desk, "telefone", 1.8, 0.35, 0, { data = { fora = variant == 2 } })
	Compose.set(k, desk, "luminaria_mesa", -1.9, 0.5, 20)
	Compose.drop(k, desk, "paper", -0.4, -0.5)
	Compose.drop(k, desk, "loot", 0.7, 0.5)
	Compose.fill(f, { "back", "left", "right" }, { "estante_metal", "arquivo_aco", "aparador" }, TARGET, function(prop)
		if prop.kind == "aparador" then
			Compose.set(k, prop, "garrafa_cafe", 1.8, 0.2, 0)
		elseif prop.kind == "arquivo_aco" and rng:chance(0.5) then
			Compose.set(k, prop, "pilha_pastas", 0, 0, 8)
		end
	end)
	-- o relógio é tarefa: sempre visível de quem entra
	local clock = Compose.hang(f, "relogio_parede", { "back", "left", "right", "front" }, 0.5, 6.2)
	k:spotOn(clock, "task", 0, -0.2, { tag = "clock", dy = 0.85 })
	Compose.hang(f, "quadro_aviso", { "left", "right", "back", "front" }, 0.5, 3.6, { text = rng:pick(NOTES) })
	f:any("planta_morta", { "back", "front", "left" }, 0.98)
	if desk then
		Compose.beside(k, desk, "lixeira", 3.3, -0.4)
	end
	Compose.fan(f)
	Compose.lights(f)
	Compose.finish(f)
end

-- ===== MESA TELEFÔNICA =====
local function switchboard(k: Kit)
	local f = Frame.new(k)
	local rng = k.rng
	local L, P = f.L, f.P
	local variant = rng:int(1, 3)

	-- o medidor vem primeiro: a transmissão depende dele e ele precisa de parede livre
	Compose.station(f, "medidor_linha", { "left", "right" }, 0.4, 3.4, "meter")

	local boards: { Prop } = {}
	if variant == 1 then
		boards = Compose.row(f, "mesa_pabx", "back", math.max(0.4, (L - 5 * math.floor(L / 5.4)) / 2), math.floor(L / 5.4), nil)
	elseif variant == 2 then
		-- duas bancadas frente a frente nas laterais: as telefonistas ficavam de costas umas para as outras
		for _, rel in { "left", "right" } do
			for _, board in Compose.row(f, "mesa_pabx", rel, 2.5, math.max(1, math.floor((P - 6) / 5)), nil) do
				table.insert(boards, board)
			end
		end
	else
		-- ilha no centro, dois postos costas com costas
		local first = f:near("mesa_pabx", L * 0.5, P * 0.42, 180, 3)
		if first then
			table.insert(boards, first)
			local second = Compose.beside(k, first, "mesa_pabx", 0, 2.44, 180, { gap = 0.02 })
			if second then
				table.insert(boards, second)
			end
		end
	end
	if #boards == 0 then
		table.insert(boards, f:any("mesa_pabx", { "back", "left", "right" }, 0.5) :: any)
	end

	-- todas as cadeiras no lugar, menos a do ramal que ficou ligado
	local fled = rng:int(1, #boards)
	for index, board in boards do
		if index == fled and #boards > 1 then
			Compose.beside(k, board, "cadeira", rng:range(-0.8, 0.8), -3.4, rng:range(40, 120), { gap = 0.2 })
			Compose.set(k, board, "telefone", 1.5, -0.7, 10, { data = { fora = true } })
		else
			Compose.sit(k, board, "cadeira", 0, false, 0.1)
		end
	end
	Compose.drop(k, boards[1], "paper", -1.4, -0.65)
	Compose.drop(k, boards[#boards], "paper", 1.4, -0.65)
	Compose.drop(k, boards[fled], "loot")
	Compose.hang(f, "placar_ramais", { "back", "left", "right", "front" }, 0.3, 5.2)
	Compose.fill(
		f,
		{ "front", "left", "right", "back" },
		{ "escaninho", "estante_metal", "banco_madeira", "aparador" },
		TARGET,
		function(prop)
			if prop.kind == "aparador" then
				Compose.set(k, prop, "garrafa_cafe", -1.8, 0.2, 0)
			end
		end
	)
	Compose.hang(f, "relogio_parede", { "front", "left", "right", "back" }, 0.5, 7.4)
	Compose.lights(f)
	Compose.finish(f)
end

return {
	Compose = Compose,
	datilografia = typingPool,
	sala = office,
	telefonia = switchboard,
}
