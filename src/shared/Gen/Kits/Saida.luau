--!strict
--[[
	As quatro saídas. Todas repetem o mesmo rito: ver o caminho de fora, cumprir a condição, passar pela catraca
	"MOSTRE AS MÃOS" e esperar na área de embarque com os outros.

	`Site` descreve a sala a partir da parede do transporte: `u` corre ao longo dela (0 = meio) e `v` é a distância até ela.
	Assim cada saída é desenhada uma vez e serve para as quatro orientações.
]]
local KitModule = require(script.Parent.Parent.Kit)
local Types = require(script.Parent.Parent.Parent.Types)

type Kit = KitModule.Kit
type Options = KitModule.PlaceOptions
export type Rect = { u0: number, u1: number, v0: number, v1: number }
export type Site = {
	k: Kit,
	side: string,
	rot: number,
	L: number, -- comprimento da parede do transporte
	P: number, -- profundidade da sala
	mirror: number, -- 1 ou -1: para que lado (u) o arranjo se inclina
	xz: (self: Site, u: number, v: number) -> (number, number),
	free: (self: Site, rect: Rect, gap: number?) -> boolean,
	put: (self: Site, kind: string, u: number, v: number, turn: number?, options: Options?) -> Types.Prop?,
	row: (self: Site, prefix: string, from: number, to: number, fixed: number, across: boolean?) -> (),
	spot: (self: Site, kind: string, u: number, y: number, v: number, turn: number?, options: KitModule.SpotOptions?) -> Types.Spot,
	light: (self: Site, fixture: string, u: number, v: number, options: KitModule.LightOptions?) -> Types.LightDef,
	doorOn: (self: Site, direction: number) -> boolean,
	hang: (self: Site, kind: string, sides: { string }, y: number, options: Options?) -> Types.Prop?,
	named: (self: Site, relative: string) -> string,
}

local FACING: { [string]: number } = { n = 180, s = 0, w = 270, e = 90 }
local CLEAR = 5 -- vão da catraca entre os gabinetes
local CABINET = 1.2 -- largura do gabinete da catraca
local GATE_HALF = CLEAR / 2 + CABINET -- do meio da catraca até a borda de fora
local DOOR_ZONE = 5.2 -- chão que a porta da sala precisa livre
local POSTER_Y = 3.4
local PANEL_Y = 3 -- base dos painéis de parede: botão na altura do peito

local Site = {} :: any
Site.__index = Site

function Site.new(k: Kit, side: string, mirror: number?): Site
	local along = side == "n" or side == "s"
	return setmetatable({
		k = k,
		side = side,
		rot = FACING[side],
		L = if along then k.W else k.D,
		P = if along then k.D else k.W,
		mirror = mirror or 1,
	}, Site) :: any
end

--[[
	Escolhe parede e lado do transporte. `rects(site)` diz o que precisa ficar longe de portas; ganha quem tem menos conflitos,
	com preferência pela parede em frente à porta principal (o jogador entra e vê a saída).
]]
function Site.pick(k: Kit, mirrors: { number }, rects: (site: Site) -> { Rect }): Site
	local far = k:farSide()
	local order = { far }
	for _, side in { "n", "s", "w", "e" } do
		if side ~= far then
			table.insert(order, side)
		end
	end
	local best: Site?, bestScore = nil, math.huge
	for index, side in order do
		for turn, mirror in mirrors do
			local site = Site.new(k, side, mirror)
			local score = index * 0.1 + turn * 0.01
			for _, rect in rects(site) do
				if not site:free(rect) then
					score += 1
				end
			end
			if score < bestScore then
				best, bestScore = site, score
			end
		end
	end
	return best :: Site
end

function Site:xz(u, v)
	local k = self.k
	local mx = if self.side == "w" then 0 elseif self.side == "e" then k.W else k.W / 2
	local mz = if self.side == "n" then 0 elseif self.side == "s" then k.D else k.D / 2
	local dx, dz = (KitModule :: any).rotate(u, -v, self.rot)
	return mx + dx, mz + dz
end

function Site:free(rect, gap)
	local x, z = self:xz((rect.u0 + rect.u1) / 2, (rect.v0 + rect.v1) / 2)
	local w, d = (KitModule :: any).extent(rect.u1 - rect.u0, rect.v1 - rect.v0, self.rot)
	return self.k:free(x, z, w, d, gap)
end

-- Põe sem checar vizinhos: o arranjo já foi escolhido inteiro. Porta da sala continua sendo intocável.
function Site:put(kind, u, v, turn, options)
	local x, z = self:xz(u, v)
	local o: any = if options then table.clone(options) else {}
	o.force = true
	return self.k:place(kind, x, z, self.rot + (turn or 0), o)
end

-- Emenda módulos de 4, 2 e 1 stud entre dois pontos. across = a fileira anda em v, com u fixo.
function Site:row(prefix, from, to, fixed, across)
	local at = from
	while to - at >= 1 do
		local left = to - at
		local size = if left >= 4 then 4 elseif left >= 2 then 2 else 1
		local middle = at + size / 2
		if across then
			self:put(prefix .. size, fixed, middle, 90)
		else
			self:put(prefix .. size, middle, fixed, 0)
		end
		at += size
	end
end

function Site:spot(kind, u, y, v, turn, options)
	local x, z = self:xz(u, v)
	return self.k:spot(kind, x, y, z, self.rot + (turn or 0), options)
end

function Site:light(fixture, u, v, options)
	local x, z = self:xz(u, v)
	local o: any = if options then table.clone(options) else {}
	o.rot = self.rot + (o.rot or 0)
	return self.k:light(fixture, x, z, o)
end

-- "back" (transporte) | "front" (oposta) | "right" (+u) | "left" (-u) -> letra da parede
function Site:named(relative)
	if relative == "back" then
		return self.side
	elseif relative == "front" then
		return self.k:opposite(self.side)
	end
	local x, z = self:xz(if relative == "right" then self.L / 2 else -self.L / 2, self.P / 2)
	if x < 0.1 then
		return "w"
	elseif x > self.k.W - 0.1 then
		return "e"
	end
	return if z < 0.1 then "n" else "s"
end

function Site:doorOn(direction)
	local wall = self:named(if direction > 0 then "right" else "left")
	for _, door in self.k.doors do
		if door.side == wall then
			return true
		end
	end
	return false
end

function Site:hang(kind, sides, y, options)
	for _, relative in sides do
		for _, along in { 0.5, 0.15, 0.85, 0.3, 0.7 } do
			local prop = self.k:hang(kind, self:named(relative), along, y, options)
			if prop then
				return prop
			end
		end
	end
	return nil
end

-- ===== Peças comuns às quatro =====

local function facing(site: Site, prop: Types.Prop?, tag: string, u: number, y: number, v: number)
	site:spot("exit", u, y, v, 0, { prop = prop, tag = tag })
end

-- Catraca com os dois gabinetes. O ponto fica no chão, no meio da passagem.
local function turnstile(site: Site, u: number, v: number)
	for _, direction in { -1, 1 } do
		site:put("catraca_gabinete", u + direction * (CLEAR + CABINET) / 2, v)
	end
	local gate = site:put("catraca_saida", u, v)
	facing(site, gate, "turnstile", u, 0, v)
end

-- Cerca de parede a parede em `v`, com a catraca em `u`: não há outro jeito de chegar ao embarque.
local function barrier(site: Site, u: number, v: number)
	turnstile(site, u, v)
	local half = site.L / 2
	-- emendada de fora para dentro: a sobra (< 1 stud, ninguém passa) fica junto ao gabinete
	site:row("grade_saida_", u + GATE_HALF, half, v)
	site:row("grade_saida_", -half, u - GATE_HALF, v)
end

local function poster(site: Site, sides: { string })
	local frame = site:hang("moldura_norma", sides, POSTER_Y)
	if frame then
		site.k:spotOn(frame, "poster", 0, -0.12, { dy = 0.3 })
	else
		-- sem parede livre: a norma vai colada na face da sala do gabinete da catraca nunca; vai no canto mais alto da parede do fundo
		site:spot("poster", 0, POSTER_Y + 6, 0.1)
	end
end

local function emergency(site: Site, u: number, v: number?, turn: number?)
	site:light(
		"emergency",
		u,
		v or 0.3,
		{ y = site.k.H - 3.2, circuit = "E", brightness = 0.8, range = 18, color = { 255, 84, 60 }, rot = turn }
	)
end

local function boarding(site: Site, kind: string, u: number, v: number)
	local paint = site:put(kind, u, v)
	facing(site, paint, "zone", u, 0, v)
end

-- ===== O que ficou para trás =====
-- Diante de toda catraca há o que as pessoas tiveram de largar para mostrar as mãos. O arranjo muda; o motivo, não.
type Piece = { kind: string, sides: { string }, chance: number? }

local function dress(site: Site, pieces: { Piece }, loose: { string }, gate: number)
	local k = site.k
	local rng = k.rng
	for _, piece in pieces do
		if rng:chance(piece.chance or 1) then
			for _, relative in piece.sides do
				if k:wall(piece.kind, site:named(relative) :: any, rng:range(0.08, 0.92)) then
					break
				end
			end
		end
	end
	-- largado no chão, do lado de fora da catraca, longe da passagem dela
	local placed = 0
	for _ = 1, 30 do
		if placed >= #loose then
			break
		end
		local u = rng:pick({ -1, 1 }) * rng:range(GATE_HALF + 1.6, math.max(GATE_HALF + 1.7, site.L / 2 - 1.6))
		local v = rng:range(gate + 1.7, math.max(gate + 1.8, site.P - 1.6))
		local x, z = site:xz(u, v)
		if k:place(loose[placed + 1], x, z, rng:int(0, 3) * 90, { gap = 0.4 }) then
			placed += 1
		end
	end
end

local Saida: { [string]: any } = { Site = Site }

--[[
	ELEVADOR DE CARGA. Cabine de tela e chapa encostada na parede do fundo, porta pantográfica, catraca colada nela por um curral
	de grades. Painel e manivela ficam do lado de fora: chamar é um risco que se corre antes de estar protegido.
]]
function Saida.elevador(k: Kit)
	local HALF, FRONT, GATE_V = 7.4, 13.8, 17
	local function lateral(site: Site): number
		-- cabine solta da parede lateral que tiver porta
		local slack = site.L / 2 - HALF
		if site:doorOn(1) and not site:doorOn(-1) then
			return -slack
		elseif site:doorOn(-1) and not site:doorOn(1) then
			return slack
		end
		return 0
	end
	local site = Site.pick(k, { 1 }, function(s: Site): { Rect }
		local u = lateral(s)
		return { { u0 = u - HALF, u1 = u + HALF, v0 = 0, v1 = GATE_V + 1 } }
	end)
	local u = lateral(site)
	site:put("elev_cabine", u, 0.3 + 6.75)
	site:put("elev_fundo", u, 0.5)
	for _, direction in { -1, 1 } do
		site:put("elev_lateral", u + direction * (HALF - 0.2), 0.7 + 6.55, if direction > 0 then 90 else 270)
		site:put("elev_frente", u + direction * (HALF - 1.95), FRONT - 0.25)
		-- curral: da frente da cabine até o gabinete
		site:row("grade_saida_", FRONT, GATE_V - 0.8, u + direction * 3.3, true)
	end
	site:put("elev_porta", u, FRONT - 0.25)
	turnstile(site, u, GATE_V)
	boarding(site, "zona_embarque", u, 7)

	local panel = site:put("elev_painel", u + 5.5, FRONT + 0.2, 0, { y = PANEL_Y })
	facing(site, panel, "panel", u + 5.5, PANEL_Y + 1.3, FRONT + 0.5)
	local crank = site:put("elev_manivela", u - 5.5, FRONT + 0.5, 0, { y = PANEL_Y - 0.4 })
	facing(site, crank, "crank", u - 5.5, PANEL_Y + 1, FRONT + 0.9)

	-- os bolsões ao lado da cabine guardam carga que nunca subiu
	for _, direction in { -1, 1 } do
		local room = site.L / 2 - HALF + direction * -u
		if room > 3.4 and not site:doorOn(direction) then
			local at = u + direction * (HALF + room / 2)
			site:put("palete_caixas", at, 3)
			if room > 2.8 then
				site:put("tambor_oleo", at, 8.4)
			end
		end
	end
	poster(site, { "front", "left", "right" })
	site:light("cage", u, 7, { y = 10.5, brightness = 1.1, range = 18 })
	site:light("industrial", u, math.min(site.P - 4, 20), { brightness = 1, range = 24 })
	emergency(site, u + 5.5, FRONT + 0.3)
	dress(site, {
		{ kind = "circ_cadeiras", sides = { "left", "right", "front" } },
		{ kind = "palete_caixas", sides = { "right", "left", "front" } },
		{ kind = "estante_metal", sides = { "front", "right", "left" }, chance = 0.8 },
		{ kind = "carrinho_carga", sides = { "left", "right", "front" } },
		{ kind = "malas_empilhadas", sides = { "front", "left", "right" } },
		{ kind = "armario_aco", sides = { "right", "front", "left" }, chance = 0.7 },
	}, { "mala", "engradado", "mala" }, GATE_V)
	site.k:spot("ambush", 2.5, 0, k.D - 2.5, 0)
end

--[[
	DOCA. A ambulância está de ré para a sala, como quem espera a maca. O portão atrás dela sobe na manivela;
	o claviculário fica do lado de fora da catraca, com um gancho marcado.
]]
function Saida.doca(k: Kit)
	local BODY_W, BODY_D, NOSE = 6.6, 11, 1
	local REAR = NOSE + BODY_D
	local function ambulanceU(site: Site): number
		-- portão de 12 studs centrado nela; espelhado, sobra passagem até a porta do motorista (lado +u)
		return if site.mirror > 0 then -(site.L / 2 - 6.2) else site.L / 2 - 7.9
	end
	local function gateV(site: Site): number
		return math.min(site.P - DOOR_ZONE - 0.8, 24.5)
	end
	local site = Site.pick(k, { 1, -1 }, function(s: Site): { Rect }
		local at = ambulanceU(s)
		return {
			{ u0 = math.max(-s.L / 2, at - 6), u1 = math.min(s.L / 2, at + 7), v0 = 0, v1 = REAR },
			{ u0 = -s.L / 2, u1 = s.L / 2, v0 = gateV(s) - 0.8, v1 = gateV(s) + 0.8 },
			{ u0 = -s.L / 2, u1 = s.L / 2, v0 = 0, v1 = gateV(s) + 0.8 },
		}
	end)
	local at, gate = ambulanceU(site), gateV(site)
	local door = site:put("portao_doca", at, 0.36)
	local vehicle = site:put("ambulancia", at, NOSE + BODY_D / 2)
	facing(site, vehicle, "panel", at + BODY_W / 2 + 0.25, 3.6, NOSE + 3)

	-- área de embarque ao lado da traseira, longe do para-choque e da cerca
	local zoneU = at + site.mirror * (BODY_W / 2 + 6.2)
	local zoneV = gate - 0.8 - 7
	boarding(site, "zona_embarque", zoneU, zoneV)
	barrier(site, zoneU, gate)

	local crankU = at + site.mirror * 7.4
	local crank = site:put("manivela_doca", crankU, 0.62)
	facing(site, crank or door, "crank", crankU, 3.6, 1.3)

	local keys = site:hang("claviculario", { "front", "right", "left" }, PANEL_Y + 0.2)
	if keys then
		k:spotOn(keys, "exit", 0, -0.35, { tag = "key", dy = 1.2 })
	end
	poster(site, { "front", "left", "right" })
	-- canto vazio do pátio: óleo e pneus, sem fechar a passagem até a manivela
	local corner = site.mirror * (site.L / 2 - 1.3)
	if not site:doorOn(site.mirror) then
		site:put("tambor_oleo", corner, 1.4)
		site:put("tambor_oleo", corner, 3.8)
	end
	site:hang("extintor", { "right", "left", "front" }, 3)
	site:light("industrial", zoneU, zoneV, { brightness = 1, range = 26 })
	site:light("industrial", at, REAR + 2.5, { brightness = 0.8, range = 20, mode = "flicker" })
	emergency(site, crankU)
	dress(site, {
		{ kind = "maca_rodas", sides = { "front", "left", "right" } },
		{ kind = "armario_remedios", sides = { "left", "right", "front" } },
		{ kind = "circ_cadeiras", sides = { "front", "right", "left" } },
		{ kind = "estante_metal", sides = { "right", "left", "front" } },
		{ kind = "carrinho_roupa", sides = { "left", "front", "right" }, chance = 0.7 },
		{ kind = "bancada_morsa", sides = { "right", "left" } },
		{ kind = "malas_empilhadas", sides = { "front", "right", "left" } },
	}, { "cadeira_rodas", "mala", "trouxa_lencois" }, gate)
	k:spot("ambush", 2.5, 0, k.D - 2.5, 0)
end

--[[
	TRILHOS. A linha corre pela parede do fundo e some no túnel. A agulha está virada para o desvio morto; o freio segura o vagonete.
	Plataforma larga entre a linha e a catraca.
]]
function Saida.trilhos(k: Kit)
	local RAIL_V, EDGE = 3.9, 6
	local function gateV(site: Site): number
		return math.min(site.P - DOOR_ZONE - 0.8, EDGE + 14.8)
	end
	local site = Site.pick(k, { 1, -1 }, function(s: Site): { Rect }
		local half = s.L / 2
		local tunnel = s.mirror * (half - 3)
		return {
			{ u0 = -half, u1 = half, v0 = 0, v1 = 7.8 },
			{ u0 = tunnel - 3, u1 = tunnel + 3, v0 = 0, v1 = 7.8 },
			{ u0 = -half, u1 = half, v0 = 0, v1 = gateV(s) + 0.8 },
		}
	end)
	local half, toward, gate = site.L / 2, site.mirror, gateV(site)
	site:put("boca_tunel", toward * (half - 0.7), RAIL_V, if toward > 0 then 90 else 270)
	-- trilho da boca do túnel até o batente, em lances de 5 studs; o segundo lance é a agulha
	local length = site.L - 1.4
	local count = math.floor(length / 5)
	local switchAt = 2
	for index = 1, count do
		local u = toward * (half - 1.4 - (index - 0.5) * 5)
		if index == switchAt then
			local points = site:put("agulha_saida", u, RAIL_V, 0, { data = { dir = toward } })
			facing(site, points, "switch", u, 3.2, RAIL_V + 3)
		else
			site:put("trilho_saida", u, RAIL_V)
		end
	end
	local cartU = toward * (half - 1.4 - 3.4 * 5)
	local cart = site:put("vagonete_saida", cartU, RAIL_V, 0, { data = { dir = toward } })
	local brakeU = cartU - toward * 4.2
	local brake = site:put("freio_saida", brakeU, EDGE + 0.8)
	facing(site, brake or cart, "panel", brakeU, 3.4, EDGE + 0.8)

	local zoneU = math.clamp(cartU, -half + 7, half - 7)
	boarding(site, "zona_embarque", zoneU, (EDGE + gate - 0.8) / 2)
	barrier(site, zoneU, gate)
	poster(site, { "front", "left", "right" })
	site:hang("cabide_capacetes", { "front", "left", "right" }, 4)
	site:light("industrial", zoneU, (EDGE + gate) / 2, { brightness = 1, range = 26 })
	site:light("cage", toward * (half - 7), RAIL_V, { brightness = 0.7, range = 16, mode = "flicker" })
	emergency(site, toward * (half - 0.3), RAIL_V, if toward > 0 then 90 else 270)
	dress(site, {
		{ kind = "bancada_morsa", sides = { "front", "left", "right" } },
		{ kind = "cavalete_tabuas", sides = { "left", "right", "front" } },
		{ kind = "banco_madeira", sides = { "front", "right", "left" } },
		{ kind = "bobina_cabo", sides = { "right", "left", "front" } },
		{ kind = "engradado", sides = { "left", "right" } },
		{ kind = "malas_empilhadas", sides = { "front", "left", "right" }, chance = 0.7 },
		{ kind = "tambor_oleo", sides = { "right", "left" } },
	}, { "engradado", "entulho", "mala" }, gate)
	k:spot("ambush", 2.5, 0, k.D - 2.5, 0)
end

--[[
	ESCADA DE EMERGÊNCIA. Dá para ver a escada e o luar atrás da gaiola; entre você e ela, uma porta corta-fogo acorrentada.
	A sala é pequena demais (19 studs) para sete de raio: o embarque usa toda a largura entre a gaiola e a catraca.
]]
function Saida.escada(k: Kit)
	local CAGE, DOOR_W = 4.2, 5
	local function gateV(site: Site): number
		return math.min(site.P - DOOR_ZONE - 0.8, CAGE + 11.5)
	end
	local site = Site.pick(k, { 1, -1 }, function(s: Site): { Rect }
		return {
			{ u0 = -s.L / 2, u1 = s.L / 2, v0 = 0, v1 = CAGE + 1 },
			{ u0 = -s.L / 2, u1 = s.L / 2, v0 = 0, v1 = gateV(s) + 0.8 },
		}
	end)
	local half, toward, gate = site.L / 2, site.mirror, gateV(site)
	local doorU = toward * (half - 3)
	local door = site:put("porta_corta_fogo", doorU, CAGE)
	facing(site, door, "panel", doorU, 3.6, CAGE + 0.7)
	-- gaiola dos dois lados da porta
	local inner, outer = doorU - toward * DOOR_W / 2, doorU + toward * DOOR_W / 2
	site:row("gaiola_escada_", math.min(-toward * half, inner), math.max(-toward * half, inner), CAGE)
	site:row("gaiola_escada_", math.min(outer, toward * half), math.max(outer, toward * half), CAGE)
	site:put("escada_ferro", doorU - toward * (DOOR_W / 2 + 6), 1.9, 0, { data = { dir = toward } })

	local zoneV = (CAGE + gate - 0.8) / 2
	local zoneU = toward * math.min(half - 6, 5)
	boarding(site, "zona_embarque_menor", zoneU, zoneV)
	barrier(site, 0, gate)
	poster(site, { "front", "left", "right" })
	site:hang("extintor", { "left", "right", "front" }, 3)
	-- luar pelo alçapão, no alto da escada
	site:light("bulb", doorU - toward * 12, 1.9, { y = k.H - 1, brightness = 0.9, range = 20, color = { 150, 178, 214 }, circuit = "E" })
	site:light("industrial", 0, math.min(gate - 3, zoneV + 1), { brightness = 0.9, range = 22 })
	emergency(site, doorU, CAGE + 0.4)
	dress(site, {
		{ kind = "circ_cadeiras", sides = { "front", "left", "right" } },
		{ kind = "malas_empilhadas", sides = { "left", "right", "front" } },
		{ kind = "armario_aco", sides = { "right", "left", "front" }, chance = 0.6 },
	}, { "mala", "caixa_papelao" }, gate)
	k:spot("ambush", 2.5, 0, k.D - 2.5, 0)
end

return Saida
