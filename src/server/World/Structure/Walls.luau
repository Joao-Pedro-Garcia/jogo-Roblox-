--!strict
--[[
	Walls — paredes com barrado de tinta óleo, friso, rodapé, vergas, cobogós, meias-colunas e desgaste.
	Cada pano é da sala que olha para ele; o vão de porta e o cobogó são cortados com a medida exata nos dois lados.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Sectors = require(Shared.Config.Sectors)
local Rng = require(Shared.Util.Rng)
local Grid = require(script.Parent.Grid)
local Make = require(script.Parent.Make)

local HALF = Balance.WALL / 2
local TILE = Balance.TILE
local STRIPE_HEIGHT, STRIPE_OUT = 0.18, 0.03
local SKIRT_HEIGHT, SKIRT_OUT = 0.6, 0.09
local MIN_PIECE = 0.05

local WINDOW_BOTTOM, WINDOW_TOP = 6.4, 9.6 -- acima da linha dos olhos: passa luz, não passa olhar
local WINDOW_MODULE = 1.25
local WINDOW_WIDTHS = { 5, 6.25, 7.5 }
local WINDOW_MARGIN = 1.4
local COBOGO_CHANCE, WELL_CHANCE = 0.55, 0.5
local FIN = 0.16

local BRICK = { 132, 82, 62 }
local DAMP = { 52, 48, 38 }
local MOONLIGHT = Color3.fromRGB(58, 74, 98)
local CONCRETE = { 176, 170, 154 }

local Walls = {}

-- Caixa colada no pano. `out` = quanto a face avança para dentro da sala além do reboco.
local function slab(
	make: Make.Make,
	run: Grid.Run,
	from: number,
	to: number,
	y0: number,
	y1: number,
	thickness: number,
	face: number,
	material: string,
	color: Color3,
	extra: Make.Extra?
): BasePart?
	if to - from < MIN_PIECE or y1 - y0 < MIN_PIECE then
		return nil
	end
	local at = Grid.frame(run, (from + to) / 2, (y0 + y1) / 2, face - thickness / 2)
	return make:box(make.folders[run.room.id], Vector3.new(to - from, y1 - y0, thickness), at, material, color, extra)
end

local SOLID = { name = "Parede", collide = true, shadow = true }
local VOID_COLOR = Color3.fromRGB(0, 0, 0)

-- Trecho cheio entre duas alturas, já com barrado, friso e rodapé
local function panel(make: Make.Make, run: Grid.Run, skin: Sectors.Sector, from: number, to: number, y0: number, y1: number, floorY: number)
	if run.room.typeId == "sec_vao" then
		slab(make, run, from, to, y0, y1, HALF, HALF, "Neon", VOID_COLOR, SOLID)
		return
	end
	local band = floorY + skin.lowerHeight
	local split = math.clamp(band, y0, y1)
	slab(make, run, from, to, y0, split, HALF, HALF, skin.wallLower.material, make:wall(skin.wallLower.color), SOLID)
	slab(make, run, from, to, split, y1, HALF, HALF, skin.wallUpper.material, make:wall(skin.wallUpper.color), SOLID)
	if skin.stripe and band > y0 + STRIPE_HEIGHT and band < y1 - STRIPE_HEIGHT then
		slab(
			make,
			run,
			from,
			to,
			band - STRIPE_HEIGHT / 2,
			band + STRIPE_HEIGHT / 2,
			0.1,
			HALF + STRIPE_OUT,
			"SmoothPlastic",
			make:wall(skin.stripe),
			{ name = "Friso" }
		)
	end
	if y0 <= floorY + 0.01 and y1 > floorY + SKIRT_HEIGHT then
		slab(
			make,
			run,
			from,
			to,
			floorY,
			floorY + SKIRT_HEIGHT,
			0.16,
			HALF + SKIRT_OUT,
			skin.trim.material,
			make:wall(skin.trim.color),
			{ name = "Rodape" }
		)
	end
end

-- ===== Cobogó =====
local function lattice(make: Make.Make, run: Grid.Run, cut: Grid.Cut, color: Color3)
	local parent = make.folders[run.room.id]
	local width, height = cut.to - cut.from, cut.y1 - cut.y0
	local mid, y = (cut.from + cut.to) / 2, (cut.y0 + cut.y1) / 2
	local depth = if cut.outside then HALF / 2 else 0
	local thick = if cut.outside then HALF else Balance.WALL * 0.7
	local fin = { name = "Cobogo", shadow = true }
	if cut.window == "brise" then
		-- lâminas inclinadas de concreto
		local count = math.floor(height / 0.62)
		for index = 1, count do
			local at = cut.y0 + height * (index - 0.5) / count
			local frame = Grid.frame(run, mid, at, depth) * CFrame.Angles(math.rad(32), 0, 0)
			make:box(parent, Vector3.new(width, FIN, thick), frame, "Concrete", color, fin)
		end
	else
		local columns = math.round(width / WINDOW_MODULE)
		for index = 1, columns - 1 do
			local along = cut.from + width * index / columns
			make:box(parent, Vector3.new(FIN, height, thick), Grid.frame(run, along, y, depth), "Concrete", color, fin)
		end
		local rows = math.max(2, math.round(height / WINDOW_MODULE))
		for index = 1, rows - 1 do
			local at = cut.y0 + height * index / rows
			make:box(parent, Vector3.new(width, FIN, thick * 0.96), Grid.frame(run, mid, at, depth), "Concrete", color, fin)
		end
	end
	-- moldura e bloqueio invisível (ninguém atravessa, a luz atravessa)
	for _, edge in { cut.y0 + FIN / 2, cut.y1 - FIN / 2 } do
		make:box(parent, Vector3.new(width, FIN, thick + 0.16), Grid.frame(run, mid, edge, depth), "Concrete", color, { name = "Cobogo" })
	end
	make:box(
		parent,
		Vector3.new(width, height, thick),
		Grid.frame(run, mid, y, depth),
		"SmoothPlastic",
		color,
		{ name = "Bloqueio", collide = true, query = false, transparency = 1 }
	)
	if cut.outside then
		-- poço de luz: a noite azulada por trás dos vazados
		make:box(
			parent,
			Vector3.new(width + 2.4, height + 2, 0.2),
			Grid.frame(run, mid, y, -1.1),
			"Neon",
			MOONLIGHT,
			{ name = "PocoDeLuz" }
		)
	end
end

-- Escolhe trechos de corredor que dão para salas (ou para fora) e corta a mesma janela nos dois panos
function Walls.windows(make: Make.Make, runs: { Grid.Run }): { [number]: { Grid.Cut } }
	local rng = make:rng("cobogo")
	local byRoom: { [number]: { Grid.Cut } } = {}
	local taken: { [number]: boolean } = {}
	for _, run in runs do
		if run.room.kind == "corridor" and run.room.sector ~= "subsolo" and run.room.floorY >= 0 then
			for _, part in run.near do
				local neighbor = make.layout.rooms[part.room]
				local outside = part.room == 0
				local key = if outside then -run.room.id else part.room
				local width = rng:pick(WINDOW_WIDTHS)
				local wanted = rng:chance(if outside then WELL_CHANCE else COBOGO_CHANCE)
				local ok = outside
					or (
						neighbor.kind == "room"
						and neighbor.sector ~= "contencao"
						and neighbor.sector ~= "observacao"
						and neighbor.sector ~= "saida"
						and math.abs(neighbor.floorY - run.room.floorY) < 0.01
						and neighbor.height >= WINDOW_TOP + 1
					)
				if wanted and ok and not taken[key] and run.room.height >= WINDOW_TOP + 1 then
					local slack = (part.to - part.from) - width - WINDOW_MARGIN * 2
					if slack >= 0 then
						-- a janela do outro lado precisa do pano correspondente
						local twin: Grid.Run? = nil
						local along = part.from + WINDOW_MARGIN + width / 2 + rng:next() * slack
						for _, candidate in runs do
							if
								not outside
								and candidate.room.id == part.room
								and candidate.fixed == run.fixed
								and Grid.horizontal(candidate.side) == Grid.horizontal(run.side)
								and candidate.inward == -run.inward
								and candidate.from <= along
								and candidate.to >= along
							then
								twin = candidate
							end
						end
						local base = run.room.floorY
						local half = width / 2 + 0.8
						local clear = Grid.clear(run, along, half) and not Grid.crowded(make, run, along, half, base + 6, base + 10)
						if twin then
							clear = clear
								and Grid.clear(twin, along, half)
								and not Grid.crowded(make, twin, along, half, base + 6, base + 10)
						end
						if clear and (outside or twin) then
							taken[key] = true
							local cut: Grid.Cut = {
								from = along - width / 2,
								to = along + width / 2,
								y0 = base + WINDOW_BOTTOM,
								y1 = base + WINDOW_TOP,
								window = if rng:chance(0.7) then "cobogo" else "brise",
								outside = outside,
							}
							table.insert(run.cuts, cut)
							if twin then
								table.insert(twin.cuts, cut)
							end
							byRoom[run.room.id] = byRoom[run.room.id] or {}
							table.insert(byRoom[run.room.id], cut)
							lattice(make, run, cut, make:wall(CONCRETE))
						end
					end
				end
			end
		end
	end
	return byRoom
end

-- ===== Desgaste =====
local function plasterLoss(make: Make.Make, run: Grid.Run, rng: Rng.Rng, along: number, floorY: number)
	local parent = make.folders[run.room.id]
	local y = floorY + rng:range(1.6, 6.5)
	local patches = rng:int(2, 3)
	for index = 1, patches do
		local size = Vector3.new(rng:range(0.8, 2.4), rng:range(0.6, 1.7), 0.06)
		local frame = Grid.frame(run, along + rng:range(-0.7, 0.7), y + rng:range(-0.5, 0.5), HALF + 0.002 * index)
			* CFrame.Angles(0, 0, math.rad(rng:range(-24, 24)))
		make:box(parent, size, frame, "Brick", make:wall(BRICK, rng:range(0.8, 1.05)), { name = "Tijolo" })
	end
	-- o que caiu continua no chão
	make:box(
		parent,
		Vector3.new(rng:range(1, 2), 0.14, rng:range(0.5, 0.9)),
		Grid.frame(run, along, floorY + 0.05, HALF + 0.5) * CFrame.Angles(0, math.rad(rng:range(-12, 12)), 0),
		"Pebble",
		make:wall({ 150, 142, 126 }),
		{ name = "Reboco", shape = "ball" }
	)
end

local function damp(make: Make.Make, run: Grid.Run, rng: Rng.Rng, along: number, top: number)
	local parent = make.folders[run.room.id]
	for index = 1, rng:int(3, 4) do
		local length = rng:range(1.4, 5.2)
		local width = rng:range(0.5, 1.6)
		make:box(
			parent,
			Vector3.new(width, length, 0.05),
			-- a mancha nasce no forro e escorre: metade do elipsoide fica escondida acima dele
			Grid.frame(run, along + rng:range(-1.5, 1.5), top, HALF + 0.004 * index),
			"SmoothPlastic",
			make:wall(DAMP),
			{ name = "Infiltracao", shape = "ball", transparency = rng:range(0.58, 0.78) }
		)
	end
end

local function stain(make: Make.Make, run: Grid.Run, rng: Rng.Rng, along: number, floorY: number)
	make:box(
		make.folders[run.room.id],
		Vector3.new(rng:range(1.2, 3.4), rng:range(0.8, 2.6), 0.05),
		Grid.frame(run, along, floorY + rng:range(0.8, 5), HALF + 0.006) * CFrame.Angles(0, 0, math.rad(rng:range(-30, 30))),
		"SmoothPlastic",
		make:wall(DAMP),
		{ name = "Mancha", shape = "ball", transparency = rng:range(0.72, 0.86) }
	)
end

local NO_WEAR: { [string]: boolean } = { sec_vao = true, sec_jantar = true, sec_quarto44 = true }

local function wear(make: Make.Make, run: Grid.Run, rng: Rng.Rng, top: number)
	if NO_WEAR[run.room.typeId] or run.room.kind == "stairs" then
		return
	end
	local length = run.to - run.from
	local tries = math.floor(length / 14) + (if rng:chance((length % 14) / 14) then 1 else 0)
	local floorY = run.room.floorY
	for _ = 1, tries do
		local along = rng:range(run.from + 1.5, run.to - 1.5)
		if Grid.clear(run, along, 1.8) then
			local roll = rng:next()
			if roll < 0.3 and not Grid.crowded(make, run, along, 1.6, floorY + 0.2, floorY + 7) then
				plasterLoss(make, run, rng, along, floorY)
			elseif roll < 0.62 then
				damp(make, run, rng, along, top)
			elseif roll < 0.9 then
				stain(make, run, rng, along, floorY)
			end
		end
	end
end

-- Meias-colunas arredondadas nas salas grandes. Só o relevo aparece: a malha de navegação não sabe de pilares soltos.
local COLUMN_DIAMETER, COLUMN_OUT, COLUMN_STEP = 1.5, 0.6, 3 * TILE
local function columns(make: Make.Make, run: Grid.Run, skin: Sectors.Sector, top: number)
	local rect = run.room.rect
	local tilesWide, tilesDeep = rect.x1 - rect.x0 + 1, rect.z1 - rect.z0 + 1
	if run.room.kind ~= "room" or math.min(tilesWide, tilesDeep) < 6 or run.room.sector == "observacao" then
		return
	end
	local count = math.floor((run.to - run.from) / COLUMN_STEP)
	for index = 1, count do
		local along = run.from + (run.to - run.from) * index / (count + 1)
		local floorY = run.room.floorY
		if Grid.clear(run, along, 1.3) and not Grid.crowded(make, run, along, 0.8, floorY, top) then
			make:box(
				make.folders[run.room.id],
				Vector3.new(top - floorY, COLUMN_DIAMETER, COLUMN_DIAMETER),
				Grid.frame(run, along, (top + floorY) / 2, HALF + COLUMN_OUT - COLUMN_DIAMETER / 2) * CFrame.Angles(0, 0, math.rad(90)),
				"Concrete",
				make:wall(skin.wallUpper.color, 0.92),
				{ name = "Coluna", shape = "cyl", shadow = true }
			)
		end
	end
end

local function plainRun(make: Make.Make, run: Grid.Run, skin: Sectors.Sector, rng: Rng.Rng)
	local bottom, top = Grid.span(run.room)
	-- nas pontas da escada o piso é o do patamar correspondente
	local floorY = run.room.floorY
	if run.room.kind == "stairs" then
		local mid = (run.from + run.to) / 2
		local x, z = if Grid.horizontal(run.side) then mid else run.fixed, if Grid.horizontal(run.side) then run.fixed else mid
		floorY = Grid.floorAt(run.room, x, z)
	end
	Grid.sortCuts(run)
	local at = run.from
	for _, cut in run.cuts do
		panel(make, run, skin, at, cut.from, bottom, top, floorY)
		panel(make, run, skin, cut.from, cut.to, bottom, math.min(cut.y0, top), floorY)
		panel(make, run, skin, cut.from, cut.to, math.min(cut.y1, top), top, floorY)
		at = cut.to
	end
	panel(make, run, skin, at, run.to, bottom, top, floorY)
	wear(make, run, rng, top)
	columns(make, run, skin, top)
	-- faixa escura de granilite no pé das paredes dos corredores: guia o olho até o fim
	if run.room.kind == "corridor" and run.room.sector ~= "subsolo" then
		make:box(
			make.folders[run.room.id],
			Vector3.new(run.to - run.from - HALF * 2, 0.06, 0.55),
			Grid.frame(run, (run.from + run.to) / 2, floorY, HALF + 0.275),
			"Marble",
			make:floor(skin.trim.color, 1.1),
			{ name = "Filete" }
		)
	end
end

-- Parede lateral da escada: um pano por ladrilho, com o barrado descendo em degraus junto com o piso
local function steppedRun(make: Make.Make, run: Grid.Run, skin: Sectors.Sector)
	local bottom, top = Grid.span(run.room)
	local horizontal = Grid.horizontal(run.side)
	Grid.sortCuts(run)
	local at = run.from
	while at < run.to - 0.01 do
		local to = math.min(at + TILE, run.to)
		local mid = (at + to) / 2
		local floorY = if horizontal then Grid.floorAt(run.room, mid, run.fixed) else Grid.floorAt(run.room, run.fixed, mid)
		local cursor = at
		for _, cut in run.cuts do
			local a, b = math.max(cut.from, at), math.min(cut.to, to)
			if b > a then
				panel(make, run, skin, cursor, a, bottom, top, floorY)
				panel(make, run, skin, a, b, bottom, cut.y0, floorY)
				panel(make, run, skin, a, b, cut.y1, top, floorY)
				cursor = b
			end
		end
		panel(make, run, skin, cursor, to, bottom, top, floorY)
		at = to
	end
end

function Walls.build(make: Make.Make, runs: { Grid.Run })
	for index, run in runs do
		local skin = make:surface(run.room)
		local stairs = run.room.kind == "stairs" and run.room.floorY2 ~= nil
		if stairs and Grid.horizontal(run.side) == (run.room.stairsAxis == "x") then
			steppedRun(make, run, skin)
		else
			plainRun(make, run, skin, Rng.new(run.room.seed):fork("parede" .. index))
		end
	end
end

return Walls
