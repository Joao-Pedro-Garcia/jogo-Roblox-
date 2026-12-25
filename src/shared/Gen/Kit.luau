--!strict
--[[
	Kit — a "mão" que mobilia uma sala. Coordenadas da SALA: X 0..W, Z 0..D (já descontada a parede), Y 0 = piso.
	Garante sozinho: nada em cima de nada, nada na frente de porta, corredor de passagem em volta dos móveis soltos.
	Todas as funções de colocação devolvem nil quando não cabe. Kit bom tenta outra coisa; não força.
]]
local Shared = script.Parent.Parent
local Balance = require(Shared.Config.Balance)
local Sectors = require(Shared.Config.Sectors)
local PropDefs = require(script.Parent.PropDefs)
local Rng = require(Shared.Util.Rng)
local Types = require(Shared.Types)

export type Side = string -- "n" (z = 0) | "s" (z = D) | "w" (x = 0) | "e" (x = W)
export type Box = { x0: number, z0: number, x1: number, z1: number, solid: boolean }
export type PlaceOptions = {
	y: number?,
	data: any?,
	text: string?,
	studs: boolean?, -- `along` em studs em vez de fração
	exact: boolean?, -- não escorregar pela parede procurando vaga
	gap: number?, -- folga de passagem para móveis soltos (padrão 3)
	force: boolean?, -- ignora colisão com objetos (nunca com porta)
	variant: number?,
}
export type SpotOptions = { prop: Types.Prop?, tag: string?, dy: number? }
export type LightOptions = {
	y: number?,
	mode: string?,
	brightness: number?,
	range: number?,
	color: { number }?,
	circuit: string?,
	rot: number?,
}

local Kit = {} :: any
Kit.__index = Kit

export type Kit = {
	W: number,
	D: number,
	H: number,
	rng: Rng.Rng,
	room: Types.Room,
	layout: Types.Layout,
	facility: any,
	players: number,
	sector: Sectors.Sector,
	doors: { { side: Side, along: number, width: number, id: number, kind: string } }, -- along em studs
	wall: (self: Kit, kind: string, side: Side, along: number, options: PlaceOptions?) -> Types.Prop?,
	place: (self: Kit, kind: string, x: number, z: number, rot: number, options: PlaceOptions?) -> Types.Prop?,
	on: (self: Kit, prop: Types.Prop?, kind: string, dx: number, dz: number, rot: number?, options: PlaceOptions?) -> Types.Prop?,
	hang: (self: Kit, kind: string, side: Side, along: number, y: number, options: PlaceOptions?) -> Types.Prop?,
	spot: (self: Kit, kind: string, x: number, y: number, z: number, rot: number, options: SpotOptions?) -> Types.Spot,
	spotOn: (self: Kit, prop: Types.Prop?, kind: string, dx: number, dz: number, options: SpotOptions?) -> Types.Spot?,
	light: (self: Kit, fixture: string, x: number, z: number, options: LightOptions?) -> Types.LightDef,
	free: (self: Kit, x: number, z: number, w: number, d: number, gap: number?) -> boolean,
	sideOfDoor: (self: Kit, index: number?) -> (Side, number),
	farSide: (self: Kit) -> Side,
	opposite: (self: Kit, side: Side) -> Side,
	length: (self: Kit, side: Side) -> number, -- comprimento da parede
	def: (self: Kit, kind: string) -> any,
	count: (self: Kit, spotKind: string) -> number, -- pontos já criados nesta sala ("task:clock" aceita tag)
}

local FACING = { n = 180, s = 0, w = 270, e = 90 } -- frente voltada para dentro da sala
local OPPOSITE = { n = "s", s = "n", w = "e", e = "w" }

-- extensão (x, z) de um objeto girado
local function extent(w: number, d: number, rot: number): (number, number)
	local r = math.rad(rot)
	local c, s = math.abs(math.cos(r)), math.abs(math.sin(r))
	return w * c + d * s, w * s + d * c
end
Kit.extent = extent

-- gira um deslocamento local do objeto para a sala (mesma convenção de CFrame.Angles(0, rot, 0))
local function rotate(dx: number, dz: number, rot: number): (number, number)
	local r = math.rad(rot)
	local c, s = math.cos(r), math.sin(r)
	return dx * c + dz * s, -dx * s + dz * c
end
Kit.rotate = rotate

function Kit.new(layout: Types.Layout, room: Types.Room, facility: any, rng: Rng.Rng): Kit
	local tile, wall = Balance.TILE, Balance.WALL
	local rect = room.rect
	local self: any = setmetatable({
		W = (rect.x1 - rect.x0 + 1) * tile - wall,
		D = (rect.z1 - rect.z0 + 1) * tile - wall,
		H = room.height,
		rng = rng,
		room = room,
		layout = layout,
		facility = facility,
		players = layout.players,
		sector = Sectors[room.sector],
		doors = {},
		_boxes = {} :: { Box },
		_ox = (rect.x0 - 1) * tile + wall / 2,
		_oz = (rect.z0 - 1) * tile + wall / 2,
	}, Kit)
	for _, id in room.doors do
		local door = layout.doors[id]
		local x, z = door.x - self._ox, door.z - self._oz
		local side, along
		if door.axis == "x" then -- parede corre em X: porta no norte ou no sul
			side, along = if z < self.D / 2 then "n" else "s", x
		else
			side, along = if x < self.W / 2 then "w" else "e", z
		end
		table.insert(self.doors, { side = side, along = along, width = door.width, id = id, kind = door.kind })
		-- zona livre na frente da porta
		local half, reach = door.width / 2 + 0.7, if door.kind == "open" then 2.5 else 5
		local box: Box
		if side == "n" then
			box = { x0 = along - half, x1 = along + half, z0 = 0, z1 = reach, solid = false }
		elseif side == "s" then
			box = { x0 = along - half, x1 = along + half, z0 = self.D - reach, z1 = self.D, solid = false }
		elseif side == "w" then
			box = { x0 = 0, x1 = reach, z0 = along - half, z1 = along + half, solid = false }
		else
			box = { x0 = self.W - reach, x1 = self.W, z0 = along - half, z1 = along + half, solid = false }
		end
		table.insert(self._boxes, box)
	end
	return self
end

function Kit:def(kind: string): any
	local def = (PropDefs :: any)[kind]
	if not def then
		error(`Kit: objeto sem definição em PropDefs: "{kind}" (sala {self.room.typeId})`, 3)
	end
	return def
end

function Kit:_hits(x0: number, z0: number, x1: number, z1: number, gap: number, ignoreSolid: boolean?): boolean
	for _, box: Box in self._boxes do
		local g = if box.solid then gap else 0
		if (not box.solid or not ignoreSolid) and x0 < box.x1 + g and x1 > box.x0 - g and z0 < box.z1 + g and z1 > box.z0 - g then
			return true
		end
	end
	return false
end

function Kit:free(x: number, z: number, w: number, d: number, gap: number?): boolean
	local x0, x1, z0, z1 = x - w / 2, x + w / 2, z - d / 2, z + d / 2
	return x0 >= 0 and z0 >= 0 and x1 <= self.W and z1 <= self.D and not self:_hits(x0, z0, x1, z1, gap or 0)
end

function Kit:_add(kind: string, x: number, y: number, z: number, rot: number, options: PlaceOptions?): Types.Prop
	local prop: Types.Prop = {
		id = #self.layout.props + 1,
		kind = kind,
		roomId = self.room.id,
		x = self._ox + x,
		y = self.room.floorY + y,
		z = self._oz + z,
		rot = rot % 360,
		variant = (options and options.variant) or self.rng:int(0, 999),
		text = options and options.text,
		data = options and options.data,
	}
	table.insert(self.layout.props, prop)
	return prop
end

function Kit:place(kind: string, x: number, z: number, rot: number, options: PlaceOptions?): Types.Prop?
	local def = self:def(kind)
	local w, d = extent(def.w, def.d, rot)
	local x0, x1, z0, z1 = x - w / 2, x + w / 2, z - d / 2, z + d / 2
	if x0 < -0.01 or z0 < -0.01 or x1 > self.W + 0.01 or z1 > self.D + 0.01 then
		return nil
	end
	local y = (options and options.y) or 0
	if def.solid and y < 6 then
		if self:_hits(x0, z0, x1, z1, (options and options.gap) or 3, options and options.force) then
			return nil
		end
		table.insert(self._boxes, { x0 = x0, z0 = z0, x1 = x1, z1 = z1, solid = true })
	end
	return self:_add(kind, x, y, z, rot, options)
end

function Kit:length(side: Side): number
	return if side == "n" or side == "s" then self.W else self.D
end

function Kit:_wallPoint(side: Side, along: number, depth: number): (number, number)
	if side == "n" then
		return along, depth
	elseif side == "s" then
		return along, self.D - depth
	elseif side == "w" then
		return depth, along
	end
	return self.W - depth, along
end

function Kit:wall(kind: string, side: Side, along: number, options: PlaceOptions?): Types.Prop?
	local def = self:def(kind)
	local length, margin = self:length(side), def.w / 2 + 0.05
	if length < margin * 2 then
		return nil
	end
	local target = if options and options.studs then along else margin + (length - margin * 2) * along
	local rot = FACING[side]
	local w, d = extent(def.w, def.d, rot)
	local tries = if options and options.exact then 0 else 14
	for step = 0, tries do
		-- 0, +1, -1, +2, -2... procurando vaga perto do lugar pedido
		local offset = math.ceil(step / 2) * 1.1 * (if step % 2 == 0 then -1 else 1)
		local at = target + offset
		if at >= margin - 0.01 and at <= length - margin + 0.01 then
			local x, z = self:_wallPoint(side, at, def.d / 2 + 0.05)
			local x0, x1, z0, z1 = x - w / 2, x + w / 2, z - d / 2, z + d / 2
			if not def.solid or not self:_hits(x0, z0, x1, z1, 0.1, options and options.force) then
				if def.solid then
					table.insert(self._boxes, { x0 = x0, z0 = z0, x1 = x1, z1 = z1, solid = true })
				end
				return self:_add(kind, x, (options and options.y) or 0, z, rot, options)
			end
		end
	end
	return nil
end

function Kit:hang(kind: string, side: Side, along: number, y: number, options: PlaceOptions?): Types.Prop?
	local def = self:def(kind)
	local length, margin = self:length(side), def.w / 2 + 0.05
	if length < margin * 2 then
		return nil
	end
	local target = if options and options.studs then along else margin + (length - margin * 2) * along
	for step = 0, 14 do
		local at = target + math.ceil(step / 2) * 1.2 * (if step % 2 == 0 then -1 else 1)
		if at >= margin and at <= length - margin then
			local clear = true
			for _, door in self.doors do
				-- não pendurar por cima do vão da porta
				if door.side == side and math.abs(door.along - at) < door.width / 2 + def.w / 2 + 0.5 and y < Balance.DOOR_HEIGHT + 0.6 then
					clear = false
				end
			end
			for _, other in self._hung or {} do
				if
					other.side == side
					and math.abs(other.at - at) < (other.w + def.w) / 2 + 0.1
					and math.abs(other.y - y) < (other.h + def.h) / 2
				then
					clear = false
				end
			end
			if clear then
				self._hung = self._hung or {}
				table.insert(self._hung, { side = side, at = at, w = def.w, y = y, h = def.h })
				local x, z = self:_wallPoint(side, at, def.d / 2 + 0.02)
				return self:_add(kind, x, y, z, FACING[side], options)
			end
		end
	end
	return nil
end

function Kit:on(prop: Types.Prop?, kind: string, dx: number, dz: number, rot: number?, options: PlaceOptions?): Types.Prop?
	if not prop then
		return nil
	end
	local top = self:def(prop.kind).top
	if not top then
		error(`Kit:on: "{prop.kind}" não tem superfície (top) em PropDefs`, 2)
	end
	local rx, rz = rotate(dx, dz, prop.rot)
	return self:_add(
		kind,
		prop.x - self._ox + rx,
		prop.y - self.room.floorY + top + ((options and options.y) or 0),
		prop.z - self._oz + rz,
		prop.rot + (rot or 0),
		options
	)
end

function Kit:spot(kind: string, x: number, y: number, z: number, rot: number, options: SpotOptions?): Types.Spot
	local spot: any = {
		id = #self.layout.spots + 1,
		kind = kind,
		roomId = self.room.id,
		x = self._ox + x,
		y = self.room.floorY + y,
		z = self._oz + z,
		rot = rot % 360,
		propId = options and options.prop and options.prop.id,
		tag = options and options.tag,
	}
	table.insert(self.layout.spots, spot)
	return spot
end

function Kit:spotOn(prop: Types.Prop?, kind: string, dx: number, dz: number, options: SpotOptions?): Types.Spot?
	if not prop then
		return nil
	end
	local rx, rz = rotate(dx, dz, prop.rot)
	local dy = (options and options.dy) or self:def(prop.kind).top or 0
	return self:spot(kind, prop.x - self._ox + rx, prop.y - self.room.floorY + dy, prop.z - self._oz + rz, prop.rot, {
		prop = prop,
		tag = options and options.tag,
	})
end

function Kit:light(fixture: string, x: number, z: number, options: LightOptions?): Types.LightDef
	local o: any = options or {}
	local tint = self.facility.tint.light
	local base = o.color or self.sector.lightColor
	local light: any = {
		id = #self.layout.lights + 1,
		roomId = self.room.id,
		x = self._ox + x,
		y = self.room.floorY + (o.y or (self.H - 0.15)),
		z = self._oz + z,
		rot = o.rot or 0,
		fixture = fixture,
		color = { math.min(255, base[1] * tint[1]), math.min(255, base[2] * tint[2]), math.min(255, base[3] * tint[3]) },
		brightness = o.brightness or 1,
		range = o.range or 22,
		mode = o.mode or "on",
		circuit = o.circuit or self.room.circuit,
	}
	table.insert(self.layout.lights, light)
	return light
end

function Kit:sideOfDoor(index: number?): (Side, number)
	local door = self.doors[index or 1]
	if not door then
		return "s", self.W / 2
	end
	return door.side, door.along
end

function Kit:opposite(side: Side): Side
	return OPPOSITE[side]
end

function Kit:farSide(): Side
	local side = self:sideOfDoor()
	return OPPOSITE[side]
end

function Kit:count(spotKind: string): number
	local kind, tag = spotKind:match("^(%w+):(%w+)$")
	local total = 0
	for _, spot in self.layout.spots do
		if spot.roomId == self.room.id and spot.kind == (kind or spotKind) and (not tag or spot.tag == tag) then
			total += 1
		end
	end
	return total
end

return Kit
