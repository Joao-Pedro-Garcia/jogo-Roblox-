--!strict
--[[
	Grid — transforma a grade de ladrilhos em geometria: panos de parede por sala, vãos e retângulos de piso.
	Cada sala é dona da SUA metade da parede (0.5 stud), então cada face pode ter cor, altura e desgaste próprios.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local PropDefs: any = require(Shared.Gen.PropDefs)
local Types = require(Shared.Types)
local Make = require(script.Parent.Make)

export type Cut = {
	from: number,
	to: number,
	y0: number,
	y1: number,
	doorId: number?,
	window: string?, -- "cobogo" | "brise"
	outside: boolean?, -- poço de luz: do outro lado é a noite
}
export type Run = {
	room: Types.Room,
	side: string, -- "n" | "s" | "w" | "e": em que lado da sala está
	fixed: number, -- z (n/s) ou x (w/e) da divisa
	inward: number, -- +1 ou -1: sentido para dentro da sala
	from: number,
	to: number,
	near: { { from: number, to: number, room: number } }, -- vizinhos ao longo do pano
	cuts: { Cut },
}
export type Rect = { x0: number, z0: number, x1: number, z1: number } -- studs

local TILE = Balance.TILE
local SIDES = {
	{ side = "n", dx = 0, dz = -1, inward = 1 },
	{ side = "s", dx = 0, dz = 1, inward = -1 },
	{ side = "w", dx = -1, dz = 0, inward = 1 },
	{ side = "e", dx = 1, dz = 0, inward = -1 },
}
local ROT: { [string]: number } = { n = 180, s = 0, w = 270, e = 90 }

local Grid = { ROT = ROT }

function Grid.horizontal(side: string): boolean
	return side == "n" or side == "s"
end

-- CFrame local de um ponto do pano; a frente (-Z) olha para dentro da sala. `depth` = distância da divisa.
function Grid.frame(run: Run, along: number, y: number, depth: number): CFrame
	local normal = run.fixed + run.inward * depth
	local position = if Grid.horizontal(run.side) then Vector3.new(along, y, normal) else Vector3.new(normal, y, along)
	return CFrame.new(position) * CFrame.Angles(0, math.rad(ROT[run.side]), 0)
end

-- Sentido do eixo X local do pano em relação ao crescimento de `along` (para setas e textos alinhados)
function Grid.right(run: Run): number
	return if run.side == "s" or run.side == "w" then 1 else -1
end

function Grid.runs(make: Make.Make): { Run }
	local layout = make.layout
	local runs: { Run } = {}
	for _, s in SIDES do
		local horizontal = Grid.horizontal(s.side)
		local lines = if horizontal then layout.depth else layout.width
		local steps = if horizontal then layout.width else layout.depth
		for line = 1, lines do
			local current: Run? = nil
			for step = 1, steps + 1 do
				local tx, tz = if horizontal then step else line, if horizontal then line else step
				local id = make:cell(tx, tz)
				local next = make:cell(tx + s.dx, tz + s.dz)
				local isWall = step <= steps and id ~= 0 and next ~= id
				local open = current
				if open and (not isWall or open.room.id ~= id) then
					-- quina que avança para dentro da sala: fecha o cantinho de meio stud (só um dos lados estende)
					if horizontal and id == open.room.id and next == id then
						open.to += Balance.WALL / 2
					end
					current = nil
				end
				if isWall then
					if not current then
						local from = (step - 1) * TILE
						local bx, bz = if horizontal then step - 1 else line, if horizontal then line else step - 1
						if horizontal and make:cell(bx, bz) == id and make:cell(bx + s.dx, bz + s.dz) == id then
							from -= Balance.WALL / 2
						end
						local boundary = if s.inward == 1 then (line - 1) * TILE else line * TILE
						local created: Run = {
							room = layout.rooms[id],
							side = s.side,
							fixed = boundary,
							inward = s.inward,
							from = from,
							to = step * TILE,
							near = {},
							cuts = {},
						}
						current = created
						table.insert(runs, created)
					end
					local run = current :: Run
					run.to = step * TILE
					local last = run.near[#run.near]
					if last and last.room == next then
						last.to = step * TILE
					else
						table.insert(run.near, { from = (step - 1) * TILE, to = step * TILE, room = next })
					end
				end
			end
		end
	end
	-- vãos de porta: cada porta corta a metade de cada sala
	for _, door in layout.doors do
		local horizontal = door.axis == "x"
		local along, fixed = if horizontal then door.x else door.z, if horizontal then door.z else door.x
		for _, run in runs do
			if
				Grid.horizontal(run.side) == horizontal
				and math.abs(run.fixed - fixed) < 0.01
				and (run.room.id == door.a or run.room.id == door.b)
				and along > run.from
				and along < run.to
			then
				table.insert(run.cuts, {
					from = along - door.width / 2,
					to = along + door.width / 2,
					y0 = door.floorY,
					y1 = door.floorY + door.height,
					doorId = door.id,
				})
			end
		end
	end
	return runs
end

function Grid.sortCuts(run: Run)
	table.sort(run.cuts, function(a, b)
		return a.from < b.from
	end)
end

-- Distância livre de portas e janelas em torno de um ponto do pano
function Grid.clear(run: Run, along: number, half: number): boolean
	if along - half < run.from + 0.5 or along + half > run.to - 0.5 then
		return false
	end
	for _, cut in run.cuts do
		if along + half > cut.from and along - half < cut.to then
			return false
		end
	end
	return true
end

-- Há objeto encostado neste trecho do pano, entre as alturas y0 e y1 (locais)?
function Grid.crowded(make: Make.Make, run: Run, along: number, half: number, y0: number, y1: number): boolean
	local horizontal = Grid.horizontal(run.side)
	for _, prop in make.layout.props do
		local def = PropDefs[prop.kind]
		if prop.roomId == run.room.id and def then
			local propAlong = if horizontal then prop.x else prop.z
			local normal = if horizontal then prop.z else prop.x
			local reach = math.max(def.w, def.d) / 2
			if
				math.abs(normal - run.fixed) < reach + 1
				and math.abs(propAlong - along) < half + reach
				and prop.y < y1
				and prop.y + def.h > y0
			then
				return true
			end
		end
	end
	return false
end

-- Cobre a sala com poucos retângulos (guloso por linha). Serve para piso e forro.
function Grid.rects(make: Make.Make, room: Types.Room): { Rect }
	local rect = room.rect
	local done: { [number]: boolean } = {}
	local depth = make.layout.depth
	local out: { Rect } = {}
	local function free(tx: number, tz: number): boolean
		return make:cell(tx, tz) == room.id and not done[(tx - 1) * depth + tz]
	end
	for tx = rect.x0, rect.x1 do
		for tz = rect.z0, rect.z1 do
			if free(tx, tz) then
				local x1, z1 = tx, tz
				while z1 < rect.z1 and free(tx, z1 + 1) do
					z1 += 1
				end
				local grow = true
				while grow and x1 < rect.x1 do
					for z = tz, z1 do
						if not free(x1 + 1, z) then
							grow = false
						end
					end
					if grow then
						x1 += 1
					end
				end
				for x = tx, x1 do
					for z = tz, z1 do
						done[(x - 1) * depth + z] = true
					end
				end
				table.insert(out, { x0 = (tx - 1) * TILE, z0 = (tz - 1) * TILE, x1 = x1 * TILE, z1 = z1 * TILE })
			end
		end
	end
	return out
end

-- Altura do piso num ponto (escadas interpolam entre os dois patamares)
Grid.LANDING = 2.5
function Grid.floorAt(room: Types.Room, x: number, z: number): number
	if room.kind ~= "stairs" or not room.floorY2 then
		return room.floorY
	end
	local r = room.rect
	local alongX = room.stairsAxis == "x"
	local from = (if alongX then r.x0 - 1 else r.z0 - 1) * TILE + Grid.LANDING
	local to = (if alongX then r.x1 else r.z1) * TILE - Grid.LANDING
	local t = math.clamp(((if alongX then x else z) - from) / (to - from), 0, 1)
	return room.floorY + (room.floorY2 - room.floorY) * t
end

-- Teto e fundo da sala: na escada o teto é único, na altura do patamar de cima
function Grid.span(room: Types.Room): (number, number)
	local other = room.floorY2 or room.floorY
	return math.min(room.floorY, other), math.max(room.floorY, other) + room.height
end

return Grid
