--!strict
--[[
	Signs — a orientação do jogo, toda dentro do mundo:
	  * linhas coloridas no piso, uma por setor, da entrada até a porta mais próxima de cada setor;
	  * placas de parede com seta, calculadas pela distância real a pé (a placa nunca erra; quem mente é a Arquivista);
	  * a Norma nº 1 pintada acima de cada saída.
	Nomes para o cliente alterar durante a mentira: peças "Linha" (atributo LineSector) e Models com tag "Sinalizacao".
]]
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Sectors = require(Shared.Config.Sectors)
local Types = require(Shared.Types)
local Grid = require(script.Parent.Grid)
local Make = require(script.Parent.Make)

local TILE = Balance.TILE
local LANE_WIDTH, LANE_STEP = 0.28, 0.4
local STEP_COST, TURN_COST = 4, 7 -- curva custa mais que um ladrilho: a linha prefere ir reto
local PAINT = 0.05
local DASH = { 5, 13 }
local BREAK_CHANCE = 0.4
local SIGN_WIDTH, ROW = 5.4, 0.62
local SIGN_TOP = 9.2
local SIGN_ROWS = 4
local SIGN_SPACING = 18
local PHRASE = "NÃO SAIA COM AS MÃOS VAZIAS"
local CREAM = { 232, 224, 200 }
local BOARD = { 40, 52, 46 }

local LINE_ORDER = {
	"saida",
	"enfermaria",
	"laboratorio",
	"observacao",
	"contencao",
	"administracao",
	"escritorio",
	"arquivo",
	"maquinas",
	"manutencao",
	"subsolo",
}
local DIRECTIONS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

type Step = { tile: number, dir: number, cost: number, from: Step?, door: number? }
type Crossing = { [number]: { [number]: number } } -- ladrilho -> ladrilho vizinho -> porta

local Signs = {}

local function key(make: Make.Make, tx: number, tz: number): number
	return (tx - 1) * make.layout.depth + tz
end
local function center(make: Make.Make, tile: number): (number, number)
	local tx = math.floor((tile - 1) / make.layout.depth)
	local tz = (tile - 1) % make.layout.depth
	return (tx + 0.5) * TILE, (tz + 0.5) * TILE
end

-- Pares de ladrilhos ligados por porta (porta larga liga mais de um par)
local function crossings(make: Make.Make): Crossing
	local out: Crossing = {}
	local function link(a: number, b: number, door: number)
		out[a] = out[a] or {}
		out[a][b] = door
	end
	local secret = make.layout.secret
	for _, door in make.layout.doors do
		if not (secret and secret.doorId == door.id) then
			local reach = math.max(door.width / 2 - 1.2, 0)
			for _, shift in { 0, -reach, reach } do
				local ax, az, bx, bz
				if door.axis == "x" then
					ax, bx = door.x + shift, door.x + shift
					az, bz = door.z - 1, door.z + 1
				else
					az, bz = door.z + shift, door.z + shift
					ax, bx = door.x - 1, door.x + 1
				end
				local a = key(make, math.floor(ax / TILE) + 1, math.floor(az / TILE) + 1)
				local b = key(make, math.floor(bx / TILE) + 1, math.floor(bz / TILE) + 1)
				link(a, b, door.id)
				link(b, a, door.id)
			end
		end
	end
	return out
end

local function neighbours(make: Make.Make, links: Crossing, tile: number, visit: (number, number, number?) -> ())
	local depth = make.layout.depth
	local tx, tz = math.floor((tile - 1) / depth) + 1, (tile - 1) % depth + 1
	local id = make:cell(tx, tz)
	for dir, d in DIRECTIONS do
		local nx, nz = tx + d[1], tz + d[2]
		local other = make:cell(nx, nz)
		if other ~= 0 then
			local next = key(make, nx, nz)
			if other == id then
				visit(next, dir, nil)
			elseif links[tile] and links[tile][next] then
				visit(next, dir, links[tile][next])
			end
		end
	end
end

-- Busca de custo mínimo em baldes: estado = (ladrilho, direção), então curvas custam e a árvore de caminhos é única
local function explore(make: Make.Make, links: Crossing, start: number, dirStart: number): { [string]: Step }
	local layout = make.layout
	local reached: { [string]: Step } = {}
	local best: { [number]: number } = {}
	local buckets: { [number]: { Step } } = { [0] = { { tile = start, dir = dirStart, cost = 0 } } }
	local cost, empty = 0, 0
	while empty <= STEP_COST + TURN_COST do
		local bucket = buckets[cost]
		if bucket then
			empty = 0
			for _, step in bucket do
				local state = step.tile * 4 + step.dir
				if not best[state] then
					best[state] = step.cost
					local room = layout.rooms[layout.grid[step.tile]]
					if not reached[room.sector] and room.kind == "room" then
						reached[room.sector] = step
					end
					-- as linhas só seguem por circulação: chegou numa sala, acabou
					if room.kind == "corridor" or room.kind == "stairs" or room.id == layout.entranceRoomId then
						neighbours(make, links, step.tile, function(next, dir, door)
							local extra = STEP_COST + (if dir ~= step.dir then TURN_COST else 0)
							if not best[next * 4 + dir] then
								local at = step.cost + extra
								buckets[at] = buckets[at] or {}
								table.insert(buckets[at], { tile = next, dir = dir, cost = at, from = step, door = door })
							end
						end)
					end
				end
			end
			buckets[cost] = nil
		else
			empty += 1
		end
		cost += 1
		make:breathe()
	end
	return reached
end

-- Desenha um trecho reto com falhas de tinta. Escada não recebe linha: o degrau comeria a pintura.
local function paint(make: Make.Make, rng: any, sector: string, a: Vector3, b: Vector3)
	local delta = b - a
	local length = delta.Magnitude
	if length < 0.1 then
		return
	end
	local dir = delta.Unit
	local color = Sectors[sector].line
	local at = -LANE_WIDTH / 2
	local finish = length + LANE_WIDTH / 2
	while at < finish - 0.05 do
		local to = math.min(at + rng:range(DASH[1], DASH[2]), finish)
		if finish - to < 1.5 then
			to = finish
		end
		local mid = a + dir * ((at + to) / 2)
		local id = make:roomAt(mid.X, mid.Z)
		local room = make.layout.rooms[id]
		if room and room.kind == "corridor" then
			local along = math.abs(dir.X) > 0.5
			local part = make:box(
				make.folders[id],
				if along then Vector3.new(to - at, PAINT, LANE_WIDTH) else Vector3.new(LANE_WIDTH, PAINT, to - at),
				CFrame.new(mid.X, room.floorY + 0.012, mid.Z),
				"SmoothPlastic",
				make:floor(color, rng:range(0.86, 1.06)),
				{ name = "Linha", transparency = if rng:chance(0.3) then rng:range(0.2, 0.5) else 0.06 }
			)
			part:SetAttribute("LineSector", sector)
		end
		at = to + (if rng:chance(BREAK_CHANCE) then rng:range(0.25, 1.1) else 0.04)
	end
end

function Signs.lines(make: Make.Make)
	local layout = make.layout
	local entrance = layout.rooms[layout.entranceRoomId]
	if not entrance then
		return
	end
	local links = crossings(make)
	-- começa na porta da entrada que dá para a circulação
	local start: number?, dirStart = nil, 1
	for tile, group in links do
		if not start or tile < start then
			for next in group do
				local from, to = layout.rooms[layout.grid[tile]], layout.rooms[layout.grid[next]]
				if from and to and from.id == entrance.id and to.kind == "corridor" then
					start = tile
					local ax, az = center(make, tile)
					local bx, bz = center(make, next)
					for dir, d in DIRECTIONS do
						if d[1] == math.sign(bx - ax) and d[2] == math.sign(bz - az) then
							dirStart = dir
						end
					end
				end
			end
		end
	end
	if not start then
		return
	end
	local reached = explore(make, links, start, dirStart)
	local active: { string } = {}
	for _, sector in LINE_ORDER do
		if reached[sector] then
			table.insert(active, sector)
		end
	end
	local rng = make:rng("linhas")
	for lane, sector in active do
		local offset = (lane - (#active + 1) / 2) * LANE_STEP
		local points: { Vector3 } = {}
		local step: Step? = reached[sector]
		while step do
			local x, z = center(make, step.tile)
			table.insert(points, 1, Vector3.new(x, 0, z))
			step = step.from
		end
		-- junta passos colineares e desloca cada vértice para a faixa deste setor (sempre à direita de quem vem da entrada)
		local corners: { Vector3 } = {}
		for index, point in points do
			local before, after = points[index - 1], points[index + 1]
			local inDir = if before then (point - before).Unit else nil
			local outDir = if after then (after - point).Unit else nil
			local first, last = inDir or outDir, outDir or inDir
			if first and last and (not before or not after or first:Dot(last) < 0.9) then
				local right = Vector3.new(-first.Z, 0, first.X) * offset
				if first:Dot(last) < 0.9 then
					right += Vector3.new(-last.Z, 0, last.X) * offset
				end
				table.insert(corners, point + right)
			end
		end
		for index = 1, #corners - 1 do
			paint(make, rng, sector, corners[index], corners[index + 1])
		end
	end
end

-- Distância em ladrilhos de cada ponto até o setor (inunda a partir das salas dele)
local function field(make: Make.Make, links: Crossing, sector: string): { [number]: number }
	local layout = make.layout
	local distance: { [number]: number } = {}
	local queue: { number } = {}
	for tile, id in layout.grid do
		local room = layout.rooms[id]
		if room and room.sector == sector and (room.kind == "room") then
			distance[tile] = 0
			table.insert(queue, tile)
		end
	end
	local head = 1
	while head <= #queue do
		local tile = queue[head]
		head += 1
		neighbours(make, links, tile, function(next)
			if not distance[next] then
				distance[next] = distance[tile] + 1
				table.insert(queue, next)
			end
		end)
	end
	return distance
end

local function arrow(label: TextLabel, toRight: boolean)
	-- seta desenhada com quadros: nenhuma fonte embutida garante o glifo
	local holder = Instance.new("Frame")
	holder.Name = "Seta"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromScale(0.72, 0.72)
	holder.SizeConstraint = Enum.SizeConstraint.RelativeYY
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(if toRight then 0.93 else 0.07, 0.5)
	holder.Rotation = if toRight then 0 else 180
	for _, bar in { { 0.45, 0.5, 0.9, 0 }, { 0.72, 0.34, 0.5, 45 }, { 0.72, 0.66, 0.5, -45 } } do
		local line = Instance.new("Frame")
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.BorderSizePixel = 0
		line.BackgroundColor3 = Color3.fromRGB(CREAM[1], CREAM[2], CREAM[3])
		line.Position = UDim2.fromScale(bar[1], bar[2])
		line.Size = UDim2.fromScale(bar[3], 0.15)
		line.Rotation = bar[4]
		line.Parent = holder
	end
	holder.Parent = label
end

function Signs.plates(make: Make.Make, runs: { Grid.Run })
	local layout = make.layout
	local links = crossings(make)
	local fields: { [string]: { [number]: number } } = {}
	local names = table.clone(LINE_ORDER)
	table.insert(names, "entrada")
	for _, sector in names do
		local f = field(make, links, sector)
		if next(f) then
			fields[sector] = f
		end
		make:breathe()
	end
	-- lugares que pedem placa: cada boca de corredor, e o meio dos trechos longos
	local wanted: { { room: number, x: number, z: number } } = {}
	for _, door in layout.doors do
		local a, b = layout.rooms[door.a], layout.rooms[door.b]
		local hallA, hallB = a.kind == "corridor", b.kind == "corridor"
		local gate = a.id == layout.entranceRoomId
			or b.id == layout.entranceRoomId
			or (hallA and hallB)
			or a.kind == "stairs"
			or b.kind == "stairs"
		if gate then
			if hallA then
				table.insert(wanted, { room = a.id, x = door.x, z = door.z })
			end
			if hallB then
				table.insert(wanted, { room = b.id, x = door.x, z = door.z })
			end
		end
	end
	for _, room in layout.rooms do
		local r = room.rect
		if room.kind == "corridor" and math.max(r.x1 - r.x0, r.z1 - r.z0) >= 8 then
			table.insert(wanted, { room = room.id, x = (r.x0 + r.x1 - 1) / 2 * TILE, z = (r.z0 + r.z1 - 1) / 2 * TILE })
		end
	end

	local placed: { Vector3 } = {}
	for _, want in wanted do
		local bestRun: Grid.Run? = nil
		local bestAlong, bestScore = 0, 30
		for _, run in runs do
			if run.room.id == want.room and run.to - run.from >= SIGN_WIDTH + 2 then
				local horizontal = Grid.horizontal(run.side)
				local target = if horizontal then want.x else want.z
				for shift = -12, 12, 1.5 do
					local along = target + shift
					local x = if horizontal then along else run.fixed
					local z = if horizontal then run.fixed else along
					local score = math.abs(x - want.x) + math.abs(z - want.z)
					if score < bestScore and Grid.clear(run, along, SIGN_WIDTH / 2 + 0.3) then
						local free = not Grid.crowded(make, run, along, SIGN_WIDTH / 2, run.room.floorY + 6.6, run.room.floorY + SIGN_TOP)
						for _, other in placed do
							if (other - Vector3.new(x, 0, z)).Magnitude < SIGN_SPACING then
								free = false
							end
						end
						if free then
							bestRun, bestAlong, bestScore = run, along, score
						end
					end
				end
			end
		end
		local run = bestRun
		if run then
			local horizontal = Grid.horizontal(run.side)
			local px = if horizontal then bestAlong else run.fixed + run.inward * TILE / 2
			local pz = if horizontal then run.fixed + run.inward * TILE / 2 else bestAlong
			local tx, tz = math.floor(px / TILE) + 1, math.floor(pz / TILE) + 1
			local sign = Grid.right(run) -- quem olha a placa vê a direita no sentido oposto ao X local dela
			local rows: { { sector: string, right: boolean, distance: number } } = {}
			for sector, f in fields do
				local function at(step: number): number
					local nx, nz = if horizontal then tx + step else tx, if horizontal then tz else tz + step
					if make:cell(nx, nz) ~= run.room.id then
						return math.huge
					end
					return f[key(make, nx, nz)] or math.huge
				end
				local more, less, here = at(1), at(-1), at(0)
				if math.min(more, less) < here then
					-- "along" crescente fica à direita de quem encara a parede quando o X local decresce com ele
					local towardMore = more < less
					table.insert(rows, { sector = sector, right = towardMore == (sign == -1), distance = here })
				end
			end
			table.sort(rows, function(a, b)
				if a.distance == b.distance then
					return a.sector < b.sector
				end
				return a.distance < b.distance
			end)
			local count = math.min(#rows, SIGN_ROWS)
			if count > 0 then
				table.insert(
					placed,
					Vector3.new(if horizontal then bestAlong else run.fixed, 0, if horizontal then run.fixed else bestAlong)
				)
				local height = ROW * count + 0.2
				local model = Instance.new("Model")
				model.Name = "Sinalizacao"
				local board = make:box(
					model,
					Vector3.new(SIGN_WIDTH, height, 0.12),
					Grid.frame(run, bestAlong, run.room.floorY + SIGN_TOP - height / 2, Balance.WALL / 2 + 0.06),
					"Metal",
					make:wall(BOARD),
					{ name = "Quadro" }
				)
				for index = 1, count do
					local row = rows[index]
					local sector = Sectors[row.sector]
					local label = make:text(board, sector.short, {
						name = "Rumo",
						font = "Highway",
						color = CREAM,
						size = UDim2.new(1, 0, 1 / count, 0),
						at = UDim2.new(0, 0, (index - 1) / count, 0),
						light = 0.85,
						distance = 80,
					})
					label:SetAttribute("LineSector", row.sector)
					label:SetAttribute("Right", row.right)
					local padding = Instance.new("UIPadding")
					padding.PaddingTop = UDim.new(0.14, 0)
					padding.PaddingBottom = UDim.new(0.14, 0)
					padding.Parent = label
					-- faixa na cor da linha do chão, do lado oposto ao da seta
					local band = Instance.new("Frame")
					band.Name = "Faixa"
					band.BorderSizePixel = 0
					band.BackgroundColor3 = Color3.fromRGB(sector.line[1], sector.line[2], sector.line[3])
					band.Size = UDim2.fromScale(0.05, 1.1)
					band.Position = UDim2.fromScale(if row.right then 0.01 else 0.94, -0.05)
					band.Parent = label
					arrow(label, row.right)
				end
				model.PrimaryPart = board
				CollectionService:AddTag(model, "Sinalizacao")
				model.Parent = make.folders[run.room.id]
			end
		end
	end
end

-- Norma nº 1 pintada na parede, dos dois lados de cada porta de saída
function Signs.phrases(make: Make.Make, runs: { Grid.Run })
	local layout = make.layout
	for _, exit in layout.exits do
		for _, doorId in layout.rooms[exit.roomId].doors do
			local door = layout.doors[doorId]
			for _, run in runs do
				for _, cut in run.cuts do
					if cut.doorId == doorId then
						local along = (cut.from + cut.to) / 2
						local half = math.min(along - run.from, run.to - along) - 0.6
						local width = math.min(13, half * 2)
						local ceiling = run.room.floorY + run.room.height
						local y = math.min(door.floorY + door.height + 1.95, ceiling - 0.75)
						if width >= 4 and y - 0.6 > door.floorY + door.height then
							local part = make:box(
								make.folders[run.room.id],
								Vector3.new(width, 1.2, 0.05),
								Grid.frame(run, along, y, Balance.WALL / 2 + 0.026),
								"SmoothPlastic",
								make:wall({ 214, 204, 178 }),
								{ name = "Norma1", transparency = 1 }
							)
							make:text(part, PHRASE, {
								name = "Norma",
								font = "Oswald",
								color = { 166, 58, 43 },
								transparency = 0.08,
								distance = 120,
								light = 0.7,
							})
						end
					end
				end
			end
		end
	end
end

return Signs
