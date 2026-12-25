--!strict
--[[
	Recepção + `Frame`, o sistema de eixos que os kits Entrada, Laboratorio, Enfermaria, Observacao e Contencao dividem.

	Frame descreve a sala a partir da parede de DESTAQUE: `u` corre ao longo dela, `v` mede a distância até ela.
	Um arranjo escrito uma vez serve para as quatro orientações e para o espelhado, sem conta de ângulo em cada kit.
	turn = 0: de costas para a parede de destaque, frente para o meio da sala (+v); turn = 90: frente para +u.
]]
local KitModule = require(script.Parent.Parent.Kit)
local Shared = script.Parent.Parent.Parent
local Balance = require(Shared.Config.Balance)
local Types = require(Shared.Types)

type Kit = KitModule.Kit
type Options = KitModule.PlaceOptions
export type Item = {
	kind: string,
	on: { Rel }?, -- paredes aceitas
	t: number?,
	at: { number }?, -- ou lugar solto (u, v)
	turn: number?,
	reach: number?,
	options: Options?,
}

export type Rel = string -- "back" (destaque) | "front" (oposta) | "left" (u = 0) | "right" (u = L)
export type Frame = {
	k: Kit,
	side: string,
	L: number, -- comprimento da parede de destaque
	P: number, -- profundidade
	xy: (self: Frame, u: number, v: number) -> (number, number),
	uv: (self: Frame, x: number, z: number) -> (number, number),
	at: (self: Frame, prop: Types.Prop) -> (number, number),
	turned: (self: Frame, turn: number?) -> number,
	place: (self: Frame, kind: string, u: number, v: number, turn: number?, options: Options?) -> Types.Prop?,
	near: (self: Frame, kind: string, u: number, v: number, turn: number?, reach: number?, options: Options?) -> Types.Prop?,
	wall: (self: Frame, kind: string, rel: Rel, t: number, options: Options?) -> Types.Prop?,
	wallAt: (self: Frame, kind: string, rel: Rel, at: number, options: Options?) -> Types.Prop?,
	span: (self: Frame, rel: Rel) -> number,
	relOf: (self: Frame, side: string) -> Rel,
	occupancy: (self: Frame) -> number,
	furnish: (self: Frame, target: number, list: { Item }) -> (),
	reserve: (self: Frame, u: number, v: number, along: number, across: number) -> (),
	any: (self: Frame, kind: string, rels: { Rel }, t: number, options: Options?) -> Types.Prop?,
	hang: (self: Frame, kind: string, rels: { Rel }, t: number, y: number, options: Options?) -> Types.Prop?,
	free: (self: Frame, u: number, v: number, along: number, across: number, gap: number?) -> boolean,
	spot: (self: Frame, kind: string, u: number, y: number, v: number, turn: number?, options: KitModule.SpotOptions?) -> Types.Spot,
	light: (self: Frame, fixture: string, u: number, v: number, options: KitModule.LightOptions?) -> Types.LightDef,
	corner: (self: Frame) -> Types.Spot,
	poster: (self: Frame, rels: { Rel }, t: number) -> Types.Spot?,
	gauge: (self: Frame, rels: { Rel }, t: number) -> Types.Spot?,
	hide: (self: Frame, rels: { Rel }, t: number) -> Types.Spot?,
	label: (self: Frame, prop: Types.Prop?, name: string, dx: number, dz: number, dy: number?) -> Types.Spot?,
}

local FACING: { [string]: number } = { n = 180, s = 0, w = 270, e = 90 }
local ALONGS = { 0.5, 0.12, 0.88, 0.3, 0.7 } -- pontos tentados quando o pedido não coube
local HANG_Y, GAUGE_Y = 3.4, 4.2
local WALK_GAP = 3.6 -- passagem em volta de móvel solto: um jogador mais a folga da malha de navegação
local GATE_REACH = 4.5 -- a porta precisa de chão livre a esta distância
local MAX_POCKET = 0.04 -- fração tolerada de chão sem acesso
local ARM = 2.4 -- distância máxima entre o móvel e o chão de onde se mexe nele
local DOOR_CLEARANCE = 5.2 -- um canto de verdade fica longe de qualquer porta

local Frame = {} :: any
Frame.__index = Frame

-- Parede sem porta, de preferência a que se vê ao entrar.
function Frame.focal(k: Kit): string
	local used: { [string]: number } = {}
	for _, door in k.doors do
		used[door.side] = (used[door.side] or 0) + 1
	end
	local far = k:farSide()
	if not used[far] then
		return far
	end
	local best, bestScore = far, math.huge
	for _, side in k.rng:shuffle({ "n", "s", "w", "e" }) do
		local score = used[side] or 0
		if score < bestScore then
			best, bestScore = side, score
		end
	end
	return best
end

function Frame.new(k: Kit, side: string?, mirror: boolean?): Frame
	local s = side or Frame.focal(k)
	local along = s == "n" or s == "s"
	local flip = if mirror ~= nil then mirror else k.rng:chance(0.5)
	return setmetatable({
		k = k,
		side = s,
		L = if along then k.W else k.D,
		P = if along then k.D else k.W,
		_flip = flip,
	}, Frame) :: any
end

function Frame:xy(u: number, v: number): (number, number)
	local k, side = self.k, self.side
	local a = if self._flip then self.L - u else u
	if side == "n" then
		return k.W - a, v
	elseif side == "s" then
		return a, k.D - v
	elseif side == "w" then
		return v, a
	end
	return k.W - v, k.D - a
end

function Frame:uv(x: number, z: number): (number, number)
	local k, side = self.k, self.side
	local a, v
	if side == "n" then
		a, v = k.W - x, z
	elseif side == "s" then
		a, v = x, k.D - z
	elseif side == "w" then
		a, v = z, x
	else
		a, v = k.D - z, k.W - x
	end
	return if self._flip then self.L - a else a, v
end

function Frame:turned(turn: number?): number
	local t = turn or 0
	return (FACING[self.side] + (if self._flip then t else -t)) % 360
end

-- posição (u, v) de um objeto já posto
function Frame:at(prop: Types.Prop)
	return self:uv(prop.x - self.k._ox, prop.z - self.k._oz)
end

--[[
	Todo móvel novo precisa deixar as portas ligadas entre si, na mesma resolução da malha de navegação.
	Se fechou a passagem (ou criou um bolsão inacessível), ele sai e quem chamou tenta outro lugar.
]]
function Frame:_passable(): boolean
	local k = self.k
	local cell, radius = Balance.NAV_CELL, Balance.AGENT_RADIUS
	local cols, rows = math.floor((k.W + Balance.WALL) / cell), math.floor((k.D + Balance.WALL) / cell)
	local shift = Balance.WALL / 2 -- a malha é alinhada ao ladrilho, não à face da parede
	local state = table.create(cols * rows, 0) -- 0 livre, 1 bloqueado, 2 alcançado
	for index = 1, cols * rows do
		local x, z = ((index - 1) % cols + 0.5) * cell - shift, (math.floor((index - 1) / cols) + 0.5) * cell - shift
		if x < radius or z < radius or x > k.W - radius or z > k.D - radius then
			state[index] = 1
		end
	end
	for _, box in k._boxes do
		if box.solid then
			local x0, x1, z0, z1 = box.x0 - radius + shift, box.x1 + radius + shift, box.z0 - radius + shift, box.z1 + radius + shift
			for c = math.max(0, math.ceil(x0 / cell - 0.5)), math.min(cols - 1, math.floor(x1 / cell - 0.5)) do
				for r = math.max(0, math.ceil(z0 / cell - 0.5)), math.min(rows - 1, math.floor(z1 / cell - 0.5)) do
					state[r * cols + c + 1] = 1
				end
			end
		end
	end
	local gates, free = {}, 0
	for _, door in k.doors do
		local best, bestDistance = nil, math.huge
		for index, value in state do
			if value == 0 then
				local x, z = ((index - 1) % cols + 0.5) * cell - shift, (math.floor((index - 1) / cols) + 0.5) * cell - shift
				local dx = if door.side == "w" then x elseif door.side == "e" then k.W - x else x - door.along
				local dz = if door.side == "n" then z elseif door.side == "s" then k.D - z else z - door.along
				local distance = dx * dx + dz * dz
				if distance < bestDistance then
					best, bestDistance = index, distance
				end
			end
		end
		if not best or bestDistance > GATE_REACH * GATE_REACH then
			return false
		end
		table.insert(gates, best)
	end
	if #gates == 0 then
		return true
	end
	local queue, head = { gates[1] }, 1
	state[gates[1]] = 2
	while queue[head] do
		local at = queue[head]
		head += 1
		local c = (at - 1) % cols
		for _, step in { if c > 0 then -1 else 0, if c < cols - 1 then 1 else 0, -cols, cols } do
			if state[at + step] == 0 then
				state[at + step] = 2
				table.insert(queue, at + step)
			end
		end
	end
	for _, gate in gates do
		if state[gate] ~= 2 then
			return false
		end
	end
	for _, value in state do
		if value == 0 then
			free += 1
		end
	end
	if free > #queue * MAX_POCKET then
		return false
	end
	-- e todo móvel precisa ter chão alcançável ao lado: ninguém perde um papel atrás de um armário
	for _, box in k._boxes do
		if box.solid then
			local touched = false
			for c = math.max(0, math.ceil((box.x0 - ARM + shift) / cell - 0.5)), math.min(cols - 1, math.floor((box.x1 + ARM + shift) / cell - 0.5)) do
				for r = math.max(0, math.ceil((box.z0 - ARM + shift) / cell - 0.5)), math.min(rows - 1, math.floor((box.z1 + ARM + shift) / cell - 0.5)) do
					if state[r * cols + c + 1] == 2 then
						touched = true
						break
					end
				end
				if touched then
					break
				end
			end
			if not touched then
				return false
			end
		end
	end
	self._state, self._cols = state, cols
	return true
end

function Frame:_reached(x: number, z: number): boolean
	if not self._state then
		return true
	end
	local cell, shift = Balance.NAV_CELL, Balance.WALL / 2
	return self._state[math.floor((z + shift) / cell) * self._cols + math.floor((x + shift) / cell) + 1] == 2
end

function Frame:_keep(prop: Types.Prop?, options: any?): Types.Prop?
	if not prop then
		return nil
	end
	local def = self.k:def(prop.kind)
	if def.solid and ((options and options.y) or 0) < 6 and not self:_passable() then
		table.remove(self.k.layout.props)
		table.remove(self.k._boxes)
		return nil
	end
	return prop
end

function Frame:place(kind, u, v, turn, options)
	local x, z = self:xy(u, v)
	local o: any = if options then table.clone(options) else {}
	o.gap = o.gap or WALK_GAP
	return self:_keep(self.k:place(kind, x, z, self:turned(turn), o), o)
end

-- Fração do piso ocupada por móveis.
function Frame:occupancy(): number
	local total = 0
	for _, box in self.k._boxes do
		if box.solid then
			total += (box.x1 - box.x0) * (box.z1 - box.z0)
		end
	end
	return total / (self.L * self.P)
end

--[[
	Mobiliário secundário, em ordem de importância: a sala recebe os itens até parecer usada (nem vazia, nem entulhada).
	Assim a lista de uma sala grande é a continuação natural da pequena, sem limiares de área em cada kit.
]]
function Frame:furnish(target, list)
	for _ = 1, 3 do
		for _, item in list do
			if self:occupancy() >= target then
				return
			end
			if item.at then
				self:near(item.kind, item.at[1], item.at[2], item.turn, item.reach or 6, item.options)
			else
				self:any(item.kind, item.on, item.t or 0.5, item.options)
			end
		end
	end
end

-- Tenta no lugar pedido e, em anéis, cada vez mais longe dele.
function Frame:near(kind, u, v, turn, reach, options)
	local limit = reach or 5
	for radius = 0, limit do
		local steps = if radius == 0 then 1 else 8
		for step = 1, steps do
			local angle = step / steps * math.pi * 2
			local prop = self:place(kind, u + math.cos(angle) * radius, v + math.sin(angle) * radius, turn, options)
			if prop then
				return prop
			end
		end
	end
	return nil
end

function Frame:_side(rel: Rel): string
	local k, side = self.k, self.side
	if rel == "back" then
		return side
	elseif rel == "front" then
		return k:opposite(side)
	end
	local first = if side == "s" or side == "n" then (if side == "s" then "w" else "e") else (if side == "w" then "n" else "s")
	return if (rel == "left") ~= self._flip then first else k:opposite(first)
end

-- `at` studs ao longo da parede `rel` (sentido de u ou de v) -> parede e posição no eixo da sala
function Frame:_studs(rel: Rel, at: number): (string, number)
	local side = self:_side(rel)
	local x, z
	if rel == "back" or rel == "front" then
		x, z = self:xy(at, 0)
	else
		x, z = self:xy(0, at)
	end
	return side, if side == "n" or side == "s" then x else z
end

function Frame:_along(rel: Rel, t: number, width: number): (string, number)
	local margin = width / 2 + 0.05
	return self:_studs(rel, margin + (self:span(rel) - margin * 2) * t)
end

function Frame:span(rel: Rel): number
	return if rel == "back" or rel == "front" then self.L else self.P
end

local function withStuds(options: any): any
	local merged = if options then table.clone(options) else {}
	merged.studs = true
	return merged
end

function Frame:wall(kind, rel, t, options)
	local side, along = self:_along(rel, t, self.k:def(kind).w)
	return self:_keep(self.k:wall(kind, side, along, withStuds(options)))
end

-- Posição exata em studs, sem escorregar: fileiras e painéis modulares.
function Frame:wallAt(kind, rel, at, options)
	local side, along = self:_studs(rel, at)
	local merged = withStuds(options)
	merged.exact = true
	return self:_keep(self.k:wall(kind, side, along, merged))
end

function Frame:any(kind, rels, t, options)
	for _, rel in rels do
		local prop = self:wall(kind, rel, t, options)
		if prop then
			return prop
		end
	end
	for _, other in ALONGS do
		for _, rel in rels do
			local prop = self:wall(kind, rel, other, options)
			if prop then
				return prop
			end
		end
	end
	return nil
end

function Frame:hang(kind, rels, t, y, options)
	for _, at in { t, table.unpack(ALONGS) } do
		for _, rel in rels do
			local side, along = self:_along(rel, at, self.k:def(kind).w)
			local prop = self.k:hang(kind, side, along, y, withStuds(options))
			if prop then
				return prop
			end
		end
	end
	return nil
end

function Frame:free(u, v, along, across, gap)
	local x, z = self:xy(u, v)
	local sideways = self.side == "w" or self.side == "e"
	return self.k:free(x, z, if sideways then across else along, if sideways then along else across, gap)
end

function Frame:relOf(side: string): Rel
	for _, rel in { "back", "front", "left" } do
		if self:_side(rel) == side then
			return rel
		end
	end
	return "right"
end

-- Chão que precisa continuar vazio (pedal, ponto de aparição): vale como zona de porta para os móveis seguintes.
function Frame:reserve(u, v, along, across)
	local x, z = self:xy(u, v)
	local sideways = self.side == "w" or self.side == "e"
	local w, d = if sideways then across else along, if sideways then along else across
	table.insert(self.k._boxes, { x0 = x - w / 2, x1 = x + w / 2, z0 = z - d / 2, z1 = z + d / 2, solid = false })
end

function Frame:spot(kind, u, y, v, turn, options)
	local x, z = self:xy(u, v)
	return self.k:spot(kind, x, y, z, self:turned(turn), options)
end

function Frame:light(fixture, u, v, options)
	local x, z = self:xy(u, v)
	local o: any = if options then table.clone(options) else {}
	o.rot = o.rot or self:turned(0)
	return self.k:light(fixture, x, z, o)
end

-- Canto fundo e livre, longe das portas; quem é levado para cá fica de cara para a parede.
function Frame:corner()
	local k: Kit = self.k
	local bestX, bestZ, bestScore = k.W / 2, k.D / 2, -math.huge
	for x = 1.5, k.W - 1.5, 1 do
		for z = 1.5, k.D - 1.5, 1 do
			if k:free(x, z, 2.2, 2.2, 0.1) and self:_reached(x, z) then
				local nearest = math.huge
				for _, door in k.doors do
					local dx = if door.side == "w" then x elseif door.side == "e" then k.W - x else x - door.along
					local dz = if door.side == "n" then z elseif door.side == "s" then k.D - z else z - door.along
					nearest = math.min(nearest, math.sqrt(dx * dx + dz * dz))
				end
				local edge = math.min(x, k.W - x) + math.min(z, k.D - z)
				local score = math.min(nearest, 30) - edge * 1.5 - (if nearest < DOOR_CLEARANCE then 100 else 0)
				if score > bestScore then
					bestX, bestZ, bestScore = x, z, score
				end
			end
		end
	end
	local toX = if bestX < k.W / 2 then bestX else k.W - bestX
	local toZ = if bestZ < k.D / 2 then bestZ else k.D - bestZ
	local rot
	if toX < toZ then
		rot = if bestX < k.W / 2 then 90 else 270
	else
		rot = if bestZ < k.D / 2 then 0 else 180
	end
	return k:spot("corner", bestX, 0, bestZ, rot)
end

-- Moldura própria para a norma: reserva a parede e evita cartaz por cima de quadro.
function Frame:poster(rels, t)
	local frame = self:hang("moldura_norma", rels, t, HANG_Y)
	return self.k:spotOn(frame, "poster", 0, -0.1, { dy = self.k:def("moldura_norma").h / 2 })
end

function Frame:gauge(rels, t)
	local meter = self:hang("medidor_vacancia", rels, t, GAUGE_Y)
	return self.k:spotOn(meter, "gauge", 0, 0, { dy = 0 })
end

function Frame:hide(rels, t)
	local locker = self:any("armario_aco", rels, t)
	return self.k:spotOn(locker, "hide", 0, 0, { dy = 0 })
end

-- Plaquinha de patrimônio sobre o objeto + ponto da tarefa de inventário. `name` é o que consta na lista.
function Frame:label(prop, name, dx, dz, dy)
	local k: Kit = self.k
	local tag = k:on(prop, "etiqueta_patrimonio", dx, dz, 0, { y = dy, data = { name = name } })
	return k:spotOn(tag, "task", 0, 0, { tag = "item", dy = 0.18 })
end

-- ===== RECEPÇÃO =====
local SPAWNS = 6
local SPAWN_SPACING = 3
local SPAWN_ROOM = 2.4 -- área livre por pessoa

-- Pontos de chegada: os seis lugares livres mais próximos de `u, v`, olhando para o balcão.
local function arrivals(f: Frame, u: number, v: number, lookU: number, lookV: number)
	local options: { { u: number, v: number, d: number } } = {}
	for a = 1.5, f.L - 1.5, 1.5 do
		for b = 1.5, f.P - 1.5, 1.5 do
			if f:free(a, b, SPAWN_ROOM, SPAWN_ROOM, 0.2) then
				table.insert(options, { u = a, v = b, d = (a - u) ^ 2 + (b - v) ^ 2 })
			end
		end
	end
	table.sort(options, function(p, q)
		if p.d ~= q.d then
			return p.d < q.d
		end
		return if p.u ~= q.u then p.u < q.u else p.v < q.v
	end)
	local chosen: { { u: number, v: number, d: number } } = {}
	for _, option in options do
		local apart = true
		for _, other in chosen do
			if math.max(math.abs(other.u - option.u), math.abs(other.v - option.v)) < SPAWN_SPACING then
				apart = false
				break
			end
		end
		if apart then
			table.insert(chosen, option)
			f:reserve(option.u, option.v, SPAWN_ROOM, SPAWN_ROOM)
			-- turn = 0 olha para +v; +90 olha para +u
			local turn = math.deg(math.atan2(lookU - option.u, lookV - option.v))
			f:spot("spawn", option.u, 0, option.v, turn)
			if #chosen == SPAWNS then
				return
			end
		end
	end
end

local function waitingGroup(f: Frame, u: number, v: number, turn: number)
	-- dois sofás frente a frente com a mesinha no meio
	local back = f:near("sofa_espera", u, v, turn, 3)
	if not back then
		return
	end
	local bu, bv = f:at(back)
	local fu, fv = math.sin(math.rad(turn)), math.cos(math.rad(turn))
	local center = f:place("mesa_centro", bu + fu * 4, bv + fv * 4, turn, { gap = 1.4 })
	if center then
		f:place("sofa_espera", bu + fu * 8, bv + fv * 8, turn + 180, { gap = 1.4 })
		f.k:on(center, "prontuario", 0.6, 0.1, 24)
	end
end

local ReceptionStories: { (f: Frame, counter: Types.Prop?) -> () } = {
	-- A Desocupação: malas prontas, ninguém veio buscar.
	function(f)
		f:any("malas_empilhadas", { "front", "left", "right" }, 0.2)
		f:near("mala", f.L * 0.5, f.P * 0.55, 35, 6)
		f:near("mala", f.L * 0.56, f.P * 0.6, 80, 6)
	end,
	-- Uma mala só, no meio do saguão, de frente para a porta por onde ninguém voltou.
	function(f)
		f:near("mala", f.L * 0.5, f.P * 0.62, 0, 6)
	end,
	-- O café da última recepcionista: garrafa, dois copos, uma cadeira de visita do lado de dentro.
	function(f, counter)
		f.k:on(counter, "garrafa_cafe", -4.8, -0.4, 10)
		f:near("cadeira", f.L * 0.5, 2.2, 0, 7, { gap = 0.4 })
	end,
	-- Fila de cadeiras de rodas, todas viradas para a saída.
	function(f)
		for index = 0, 2 do
			f:any("cadeira_rodas", { "left", "right" }, 0.5 + index * 0.16)
		end
	end,
}

local function reception(k: Kit)
	local rng = k.rng
	local f: Frame = Frame.new(k)
	local L, P = f.L, f.P
	local arrangement = rng:int(1, 3)
	local story = rng:int(1, #ReceptionStories)

	local counterU, counterV = L / 2, 7
	if arrangement == 2 then
		counterU = L * 0.36
	elseif arrangement == 3 then
		counterV = math.min(P * 0.4, 13)
	end
	local counter = f:near("balcao_recepcao", counterU, counterV, 0, 6)
	f:hang("letreiro_instituto", { "back" }, counterU / L, 9)
	f:hang("quadro_chaves", { "back", "left", "right" }, counterU / L, 4)
	f:hang("relogio_parede", { "back", "left", "right" }, 0.86, 8)
	f:gauge({ "left", "right", "front" }, 0.35)
	f:poster({ "front", "left", "right" }, 0.5)
	if arrangement == 1 then
		f:poster({ "right", "left" }, 0.7)
	end

	-- retaguarda do balcão: chaves, arquivo e a cadeira de quem atendia
	f:any("arquivo_aco", { "back" }, if arrangement == 2 then 0.08 else 0.22)
	f:any("escaninho", { "back" }, if arrangement == 2 then 0.62 else 0.74)
	if counter then
		local cu, cv = f:at(counter)
		f:place("cadeira_giratoria", cu - 2.4, cv - 2.9, rng:int(-30, 30) + 180, { gap = 0.3 })
		k:on(counter, "livro_saida", 0.6, 0.2, rng:int(-8, 8))
		k:on(counter, "telefone", -3.6, 0.3, rng:int(-15, 15))
		k:on(counter, "luminaria_mesa", 4.6, 0.3, 160)
		k:spotOn(counter, "paper", 2.4, -0.3)
		k:spotOn(counter, "paper", -1.6, 0.2)
	end

	-- colunas curvas em par: enquadram o balcão para quem entra
	local pillarV = if arrangement == 3 then counterV + 7 else P * 0.52
	local spread = if arrangement == 3 then 0.36 else 0.3
	f:near("pilar_curvo", L * (0.5 - spread), pillarV, 0, 4)
	f:near("pilar_curvo", L * (0.5 + spread), pillarV, 0, 4)

	-- espera
	if arrangement == 1 then
		f:near("cobogo_biombo", 5.2, P * 0.42, 0, 4)
		waitingGroup(f, 5, P * 0.55, 0)
		f:any("banco_madeira", { "right" }, 0.6)
		f:any("banco_madeira", { "right" }, 0.85)
		f:near("jardineira", L * 0.72, P * 0.72, 90, 6)
	elseif arrangement == 2 then
		f:near("cobogo_biombo", L * 0.76, P * 0.3, 90, 5)
		waitingGroup(f, L - 2, P * 0.4, 270)
		f:any("sofa_espera", { "left" }, 0.7)
		f:near("jardineira", L * 0.4, P * 0.66, 0, 6)
	else
		f:any("sofa_espera", { "left" }, 0.35)
		f:any("sofa_espera", { "left" }, 0.65)
		f:any("sofa_espera", { "right" }, 0.35)
		f:any("sofa_espera", { "right" }, 0.65)
		f:near("jardineira", L * 0.24, P * 0.46, 90, 5)
		f:near("jardineira", L * 0.76, P * 0.46, 90, 5)
		f:any("aparador", { "back" }, 0.5)
	end
	ReceptionStories[story](f, counter)

	f:any("bebedouro", { "left", "right" }, 0.95)
	f:any("planta_morta", { "back", "front" }, 0.98)
	f:hang("extintor", { "left", "right" }, 0.05, 2.6)
	f:near("tapete_norma", L * 0.5, P * 0.82, 0, 6)

	-- os recém-chegados ficam do lado de fora do balcão, de frente para ele
	arrivals(f, L * 0.5, math.min(P - 4, counterV + 13), counterU, counterV)
	f:furnish(rng:range(0.2, 0.24), {
		{ kind = "sofa_espera", on = { "front", "left", "right" }, t = 0.15 },
		{ kind = "jardineira", at = { L * 0.5, P * 0.66 }, reach = 9 },
		{ kind = "sofa_espera", on = { "front", "right", "left" }, t = 0.85 },
		{ kind = "cobogo_biombo", on = { "left", "right", "front" }, t = 0.75 },
		{ kind = "jardineira", at = { L * 0.2, P * 0.7 }, turn = 90, reach = 8 },
		{ kind = "banco_madeira", on = { "front", "left", "right" }, t = 0.4 },
		{ kind = "jardineira", at = { L * 0.8, P * 0.7 }, turn = 90, reach = 8 },
		{ kind = "escaninho", on = { "back", "right" }, t = 0.9 },
		{ kind = "mesa_centro", at = { L * 0.7, P * 0.6 }, reach = 6 },
		{ kind = "sofa_espera", at = { L * 0.3, P * 0.78 }, turn = 180, reach = 8 },
		{ kind = "sofa_espera", on = { "left", "right", "front", "back" }, t = 0.5 },
	})

	for _, u in { 0.25, 0.75 } do
		f:light(k.sector.fixture, L * u, P * 0.3, { range = 26 })
		f:light(k.sector.fixture, L * u, P * 0.72, { range = 26, mode = if u > 0.5 and rng:chance(0.4) then "flicker" else "on" })
	end
	-- a luz quente do balcão é a primeira coisa que se vê
	f:light("bulb", counterU, counterV, { y = k.H - 3, brightness = 1.1, range = 18, color = { 255, 214, 150 } })
end

return {
	Frame = Frame,
	recepcao = reception,
}
