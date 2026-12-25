--!strict
-- Floors — piso, forro e escada de cada sala. Juntas e filetes só onde o pano é grande o bastante para parecer vazio.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local PropDefs: any = require(Shared.Gen.PropDefs)
local Sectors = require(Shared.Config.Sectors)
local Rng = require(Shared.Util.Rng)
local Types = require(Shared.Types)
local Grid = require(script.Parent.Grid)
local Make = require(script.Parent.Make)

local FLOOR_THICK, CEILING_THICK = 1, 0.6
local INLAY = 0.05 -- espessura de junta pintada; metade fica embutida
local JOINT_STEP = 10
local STEP_RISE = 0.7
local RAMP_THICK = 1
local GRID_STEP = 5
local BLACK = Color3.fromRGB(0, 0, 0)
local PLENUM = Color3.fromRGB(16, 15, 14)
local RAIL_HEIGHT = 3

local Floors = {}

local function lightNear(make: Make.Make, room: Types.Room, x: number?, z: number?, reach: number): boolean
	for _, light in make.layout.lights do
		if light.roomId == room.id and light.y > room.floorY + room.height - 3 then
			if (not x or math.abs(light.x - x) < reach) and (not z or math.abs(light.z - z) < reach) then
				return true
			end
		end
	end
	return false
end

local function flat(
	make: Make.Make,
	room: Types.Room,
	rect: Grid.Rect,
	y: number,
	thick: number,
	material: string,
	color: Color3,
	extra: any
)
	return make:box(
		make.folders[room.id],
		Vector3.new(rect.x1 - rect.x0, thick, rect.z1 - rect.z0),
		CFrame.new((rect.x0 + rect.x1) / 2, y, (rect.z0 + rect.z1) / 2),
		material,
		color,
		extra
	)
end

local function floorDetail(make: Make.Make, room: Types.Room, skin: Sectors.Sector, rect: Grid.Rect, rng: Rng.Rng)
	local w, d = rect.x1 - rect.x0, rect.z1 - rect.z0
	if room.typeId == "sec_vao" then
		return
	end
	local y = room.floorY
	local cx, cz = (rect.x0 + rect.x1) / 2, (rect.z0 + rect.z1) / 2
	local parent = make.folders[room.id]
	if room.kind == "corridor" then
		-- junta de dilatação a cada poucos ladrilhos: dá escala à passada
		local alongX = w >= d
		local length = if alongX then w else d
		local count = math.floor(length / JOINT_STEP) - 1
		for index = 1, count do
			local at = (if alongX then rect.x0 else rect.z0) + length * index / (count + 1)
			make:box(
				parent,
				if alongX then Vector3.new(0.12, INLAY, d - 1) else Vector3.new(w - 1, INLAY, 0.12),
				if alongX then CFrame.new(at, y, cz) else CFrame.new(cx, y, at),
				"SmoothPlastic",
				make:floor(skin.floor.color, 0.55),
				{ name = "Junta" }
			)
		end
	elseif skin.floor.material == "Marble" and w >= 20 and d >= 20 then
		-- granilite com tabeira: um tapete de pedra mais claro no miolo
		local border = 3.2
		make:box(
			parent,
			Vector3.new(w - border * 2, INLAY, d - border * 2),
			CFrame.new(cx, y - 0.005, cz),
			"SmoothPlastic",
			make:floor({ 120, 92, 48 }),
			{ name = "Junta" }
		)
		make:box(
			parent,
			Vector3.new(w - border * 2 - 0.3, INLAY, d - border * 2 - 0.3),
			CFrame.new(cx, y + 0.004, cz),
			"Marble",
			make:floor(skin.floor.color, 1.12),
			{ name = "Granilite" }
		)
	elseif skin.floor.material == "Carpet" and w >= 20 and d >= 20 then
		make:box(
			parent,
			Vector3.new(w - 5, INLAY, d - 5),
			CFrame.new(cx, y, cz),
			"Carpet",
			make:floor(skin.floor.color, 0.78),
			{ name = "Passadeira" }
		)
	elseif w >= 25 or d >= 25 then
		local alongX = w >= d
		local at = (if alongX then cx else cz) + rng:range(-3, 3)
		make:box(
			parent,
			if alongX then Vector3.new(0.14, INLAY, d - 1) else Vector3.new(w - 1, INLAY, 0.14),
			if alongX then CFrame.new(at, y, cz) else CFrame.new(cx, y, at),
			"Metal",
			make:floor(skin.trim.color),
			{ name = "Junta" }
		)
	end
	-- mancha de umidade seca no piso
	if rng:chance(0.45) and room.sector ~= "secreta" and room.typeId ~= "sec_jantar" then
		make:box(
			parent,
			Vector3.new(rng:range(2.5, 5.5), 0.06, rng:range(2, 4)),
			CFrame.new(rng:range(rect.x0 + 3.5, rect.x1 - 3.5), y + 0.008, rng:range(rect.z0 + 3.5, rect.z1 - 3.5))
				* CFrame.Angles(0, math.rad(rng:range(0, 180)), 0),
			"SmoothPlastic",
			make:floor({ 46, 40, 32 }),
			{ name = "Mancha", shape = "ball", transparency = 0.72 }
		)
	end
end

-- ===== Forros =====
local Ceilings: { [string]: (Make.Make, Types.Room, Sectors.Sector, Grid.Rect, Rng.Rng, number) -> () } = {}

-- Forro modular: perfis em T, uma ou outra placa faltando (e caída no chão, se couber)
function Ceilings.forro(make, room, skin, rect, rng, y)
	local parent = make.folders[room.id]
	local w, d = rect.x1 - rect.x0, rect.z1 - rect.z0
	local alongX = w >= d
	local length = if alongX then w else d
	local cx, cz = (rect.x0 + rect.x1) / 2, (rect.z0 + rect.z1) / 2
	local step = if length > 30 then GRID_STEP * 2 else GRID_STEP
	for at = step, length - 1, step do
		make:box(
			parent,
			if alongX then Vector3.new(0.12, 0.08, d - 1) else Vector3.new(w - 1, 0.08, 0.12),
			if alongX then CFrame.new(rect.x0 + at, y, cz) else CFrame.new(cx, y, rect.z0 + at),
			"Metal",
			make:wall(skin.ceiling.color, 0.62),
			{ name = "Perfil" }
		)
	end
	local gaps = math.floor(w * d / 420) + (if rng:chance(0.5) then 1 else 0)
	for _ = 1, math.min(gaps, 3) do
		-- placas alinhadas à modulação de 2.5
		local x = rect.x0 + (math.floor(rng:range(1, math.max(1.1, w / 2.5 - 1))) + 0.5) * 2.5
		local z = rect.z0 + (math.floor(rng:range(1, math.max(1.1, d / 2.5 - 1))) + 0.5) * 2.5
		if not lightNear(make, room, x, z, 2.6) then
			make:box(parent, Vector3.new(2.3, 0.05, 2.3), CFrame.new(x, y - 0.01, z), "SmoothPlastic", PLENUM, { name = "PlacaFaltando" })
			local tilt = CFrame.Angles(math.rad(rng:range(48, 74)), math.rad(rng:int(0, 3) * 90), 0)
			if rng:chance(0.5) then
				-- placa pendurada por um canto
				make:box(
					parent,
					Vector3.new(2.2, 0.1, 2.2),
					CFrame.new(x, y - 0.95, z) * tilt,
					skin.ceiling.material,
					make:wall(skin.ceiling.color, 0.86),
					{ name = "PlacaSolta", shadow = true }
				)
			else
				make:box(
					parent,
					Vector3.new(2.1, 0.09, 1.7),
					CFrame.new(x + rng:range(-0.4, 0.4), room.floorY + 0.04, z) * CFrame.Angles(0, math.rad(rng:range(0, 90)), 0),
					skin.ceiling.material,
					make:wall(skin.ceiling.color, 0.8),
					{ name = "PlacaCaida" }
				)
			end
		end
	end
end

function Ceilings.laje(make, room, skin, rect, _rng, y)
	local parent = make.folders[room.id]
	local w, d = rect.x1 - rect.x0, rect.z1 - rect.z0
	local alongX = w >= d
	local length = if alongX then w else d
	local cx, cz = (rect.x0 + rect.x1) / 2, (rect.z0 + rect.z1) / 2
	local count = math.max(1, math.floor(length / 7.5) - 1)
	for index = 1, count do
		local at = (if alongX then rect.x0 else rect.z0) + length * index / (count + 1)
		if not lightNear(make, room, if alongX then at else nil, if alongX then nil else at, 1.1) then
			make:box(
				parent,
				if alongX then Vector3.new(0.9, 0.9, d - 1) else Vector3.new(w - 1, 0.9, 0.9),
				if alongX then CFrame.new(at, y - 0.45, cz) else CFrame.new(cx, y - 0.45, at),
				"Concrete",
				make:wall(skin.ceiling.color, 0.88),
				{ name = "Viga", shadow = true }
			)
		end
	end
end

local PIPES = { { 196, 96, 52 }, { 122, 128, 124 }, { 86, 104, 112 }, { 168, 142, 74 } }
function Ceilings.tubos(make, room, _skin, rect, rng, y)
	local parent = make.folders[room.id]
	local w, d = rect.x1 - rect.x0, rect.z1 - rect.z0
	local alongX = w >= d
	local across = if alongX then d else w
	local length = (if alongX then w else d) - 1
	local cx, cz = (rect.x0 + rect.x1) / 2, (rect.z0 + rect.z1) / 2
	local colors = rng:shuffle(table.clone(PIPES))
	local offset = 2.2
	for index = 1, math.min(4, math.floor(across / 5)) do
		local diameter = rng:range(0.45, 1.1)
		local at = (if alongX then rect.z0 else rect.x0) + offset
		if not lightNear(make, room, if alongX then nil else at, if alongX then at else nil, 1.4) then
			local frame = if alongX
				then CFrame.new(cx, y - 0.4 - diameter / 2, at)
				else CFrame.new(at, y - 0.4 - diameter / 2, cz) * CFrame.Angles(0, math.rad(90), 0)
			make:box(
				parent,
				Vector3.new(length, diameter, diameter),
				frame,
				if index % 2 == 0 then "CorrodedMetal" else "Metal",
				make:wall(colors[(index - 1) % #colors + 1], 0.8),
				{ name = "Tubo", shape = "cyl", shadow = true }
			)
			-- flange e abraçadeira quebram a linha reta
			for _, t in { -0.32, 0.28 } do
				make:box(
					parent,
					Vector3.new(0.3, diameter + 0.26, diameter + 0.26),
					frame * CFrame.new(length * t, 0, 0),
					"Metal",
					make:wall({ 74, 76, 76 }),
					{ name = "Flange", shape = "cyl" }
				)
			end
		end
		offset += rng:range(3.4, 5.6)
	end
end

local WOOD = { 104, 76, 50 }
function Ceilings.rocha(make, room, skin, rect, rng, y)
	local parent = make.folders[room.id]
	local w, d = rect.x1 - rect.x0, rect.z1 - rect.z0
	local alongX = w >= d
	local length, across = if alongX then w else d, if alongX then d else w
	-- blocos tortos que descem da laje
	for _ = 1, math.clamp(math.floor(w * d / 90), 2, 9) do
		local size = Vector3.new(rng:range(2.5, 6), rng:range(0.8, 1.7), rng:range(2.5, 5))
		local x, z = rng:range(rect.x0 + 2, rect.x1 - 2), rng:range(rect.z0 + 2, rect.z1 - 2)
		if not lightNear(make, room, x, z, 3.2) then
			make:box(
				parent,
				size,
				CFrame.new(x, y + 0.1, z)
					* CFrame.Angles(math.rad(rng:range(-14, 14)), math.rad(rng:range(0, 180)), math.rad(rng:range(-14, 14))),
				"Rock",
				make:wall(skin.ceiling.color, rng:range(0.8, 1.05)),
				{ name = "Rocha", shadow = true }
			)
		end
	end
	-- escoras de madeira: verga de parede a parede e dois prumos colados nela
	local count = math.floor(length / 9)
	for index = 1, count do
		local at = (if alongX then rect.x0 else rect.z0) + length * (index - 0.5) / count
		local blocked = lightNear(make, room, if alongX then at else nil, if alongX then nil else at, 0.9)
		if not blocked then
			local cross = (if alongX then rect.z0 + rect.z1 else rect.x0 + rect.x1) / 2
			local frame = if alongX
				then CFrame.new(at, y - 0.9, cross) * CFrame.Angles(0, math.rad(90), 0)
				else CFrame.new(cross, y - 0.9, at)
			make:box(
				parent,
				Vector3.new(across - 1, 0.75, 0.75),
				frame,
				"Wood",
				make:wall(WOOD, rng:range(0.8, 1)),
				{ name = "Escora", shadow = true }
			)
			for _, edge in { -1, 1 } do
				local post = frame * CFrame.new(edge * (across / 2 - 0.85), 0, 0)
				local free = make:roomAt(post.X, post.Z) == room.id
				for _, door in make.layout.doors do
					if math.abs(door.x - post.X) < 3.6 and math.abs(door.z - post.Z) < 3.6 then
						free = false
					end
				end
				for _, prop in make.layout.props do
					local def = PropDefs[prop.kind]
					if prop.roomId == room.id and def then
						local reach = math.max(def.w, def.d) / 2 + 0.5
						if math.abs(prop.x - post.X) < reach and math.abs(prop.z - post.Z) < reach then
							free = false
						end
					end
				end
				if free then
					local height = y - 1.2 - room.floorY
					make:box(
						parent,
						Vector3.new(0.6, height, 0.6),
						CFrame.new(post.X, room.floorY + height / 2, post.Z),
						"Wood",
						make:wall(WOOD, rng:range(0.75, 0.95)),
						{ name = "Escora", shadow = true }
					)
				end
			end
		end
	end
end

-- Degraus à vista sobre uma rampa invisível: quem corre não tropeça e a câmera não pula
local function stairs(make: Make.Make, room: Types.Room, skin: Sectors.Sector, rect: Grid.Rect)
	local parent = make.folders[room.id]
	local alongX = room.stairsAxis == "x"
	local a, b = if alongX then rect.x0 else rect.z0, if alongX then rect.x1 else rect.z1
	local cross = (if alongX then rect.z0 + rect.z1 else rect.x0 + rect.x1) / 2
	local width = if alongX then rect.z1 - rect.z0 else rect.x1 - rect.x0
	local y1, y2 = room.floorY, room.floorY2 or room.floorY
	local function frame(at: number, y: number): CFrame
		return if alongX then CFrame.new(at, y, cross) * CFrame.Angles(0, math.rad(90), 0) else CFrame.new(cross, y, at)
	end
	local color = make:floor(skin.floor.color)
	-- patamares
	for _, landing in { { a + Grid.LANDING / 2, y1 }, { b - Grid.LANDING / 2, y2 } } do
		make:box(
			parent,
			Vector3.new(width, FLOOR_THICK, Grid.LANDING),
			frame(landing[1], landing[2] - FLOOR_THICK / 2),
			skin.floor.material,
			color,
			{ name = "Piso", collide = true, shadow = true }
		)
	end
	local from, to = a + Grid.LANDING, b - Grid.LANDING
	local run, drop = to - from, y2 - y1
	local length = math.sqrt(run * run + drop * drop)
	-- eixo da rampa: Z local acompanha a descida
	local first, last = frame(from, y1).Position, frame(to, y2).Position
	local slope = CFrame.lookAt(first:Lerp(last, 0.5), last)
	make:box(
		parent,
		Vector3.new(width, RAMP_THICK, length),
		slope * CFrame.new(0, -RAMP_THICK / 2, 0),
		"SmoothPlastic",
		color,
		{ name = "Rampa", collide = true, transparency = 1 }
	)
	local count = math.max(4, math.round(math.abs(drop) / STEP_RISE))
	local tread = run / count
	for index = 1, count do
		-- cada degrau é centrado na rampa: o pé encosta no espelho, não flutua
		local y = y1 + drop * (index - 0.5) / count
		make:box(
			parent,
			Vector3.new(width, math.abs(drop) / count + 0.5, tread + 0.02),
			frame(from + tread * (index - 0.5), y - (math.abs(drop) / count + 0.5) / 2),
			skin.floor.material,
			make:floor(skin.floor.color, if index % 2 == 0 then 1 else 0.93),
			{ name = "Degrau", shadow = true }
		)
	end
	-- corrimão dos dois lados
	for _, edge in { -1, 1 } do
		local offset = edge * (width / 2 - 0.85)
		make:box(
			parent,
			Vector3.new(length, 0.22, 0.22),
			slope * CFrame.new(offset, RAIL_HEIGHT, 0) * CFrame.Angles(0, math.rad(90), 0),
			"Metal",
			make:wall({ 126, 52, 42 }),
			{ name = "Corrimao", shape = "cyl" }
		)
		for index = 0, 3 do
			local t = index / 3
			local foot = first:Lerp(last, 0.04 + t * 0.92)
			local side = slope:VectorToWorldSpace(Vector3.new(offset, 0, 0))
			make:box(
				parent,
				Vector3.new(0.14, RAIL_HEIGHT, 0.14),
				CFrame.new(foot + side + Vector3.new(0, RAIL_HEIGHT / 2, 0)),
				"Metal",
				make:wall({ 92, 44, 36 }),
				{ name = "Corrimao" }
			)
		end
	end
end

function Floors.build(make: Make.Make, room: Types.Room)
	local skin = make:surface(room)
	local rng = Rng.new(room.seed):fork("piso")
	local void = room.typeId == "sec_vao"
	local _, top = Grid.span(room)
	for _, rect in Grid.rects(make, room) do
		if room.kind == "stairs" and room.floorY2 then
			stairs(make, room, skin, rect)
		else
			flat(
				make,
				room,
				rect,
				room.floorY - FLOOR_THICK / 2,
				FLOOR_THICK,
				if void then "Neon" else skin.floor.material,
				if void then BLACK else make:floor(skin.floor.color),
				{ name = "Piso", collide = true, shadow = true }
			)
			floorDetail(make, room, skin, rect, rng)
		end
		flat(
			make,
			room,
			rect,
			top + CEILING_THICK / 2,
			CEILING_THICK,
			if void then "Neon" else skin.ceiling.material,
			if void then BLACK else make:wall(skin.ceiling.color),
			{ name = "Forro", collide = true, shadow = true }
		)
		local style = Ceilings[skin.ceilingStyle]
		if style and not void and room.kind ~= "stairs" then
			style(make, room, skin, rect, rng, top)
		end
	end
end

return Floors
