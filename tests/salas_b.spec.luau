--!nocheck
-- Salas dos setores técnicos e de escritório: mesmas exigências de salas_a.spec.luau.
local Load = require("../tools/sim/Load")
local roblox = require("@lune/roblox")
local fs = require("@lune/fs")

local ONLY = require("@lune/process").env.ONLY
local MINE = { maquinas = true, subsolo = true, arquivo = true, escritorio = true, administracao = true, manutencao = true }
local SEEDS = tonumber(require("@lune/process").env.SEEDS or "12") -- por tamanho x portas (ao todo, mais de 200 por tipo)
local MIN_DENSITY, MAX_DENSITY = 0.12, 0.45
local REACH = 7.5 -- distância horizontal em que um ponto ainda é alcançável com a mão

local Balance = Load.shared("Config/Balance")
local RoomTypes = Load.shared("Config/RoomTypes")
local Facilities = Load.shared("Config/Facilities")
local PropDefs = Load.shared("Gen/PropDefs")
local Kit = Load.shared("Gen/Kit")
local Rng = Load.shared("Util/Rng")

local function kitOf(type)
	local file, name = type.kit:match("^(%w+)%.(%w+)$")
	return Load.shared("Gen/Kits/" .. file)[name]
end

local function sorted(map)
	local keys = {}
	for key in map do
		table.insert(keys, key)
	end
	table.sort(keys)
	return keys
end

local AGENT, CELL = Balance.AGENT_RADIUS, Balance.NAV_CELL
local HALF_WALL = Balance.WALL / 2 -- a malha se alinha ao ladrilho; as coordenadas da sala começam na face da parede

-- Sala isolada com 1 a 3 portas em paredes sorteadas.
local function build(type, w, d, doorCount, seed)
	local rng = Rng.new(seed)
	local tile, wall = Balance.TILE, Balance.WALL
	local room = {
		id = 1,
		kind = "room",
		typeId = type.id,
		sector = type.sector,
		rect = { x0 = 3, z0 = 3, x1 = 2 + w, z1 = 2 + d },
		floorY = 0,
		height = type.height or Balance.CEILING,
		doors = {},
		depth = 1,
		label = type.name,
		number = 101,
		circuit = "A",
		tags = {},
		seed = seed,
	}
	local layout = { seed = seed, players = 3, rooms = { room }, doors = {}, props = {}, spots = {}, lights = {} }
	local x0, z0 = 2 * tile, 2 * tile
	local sides = rng:shuffle({ "n", "s", "w", "e" })
	for index = 1, doorCount do
		-- em salas grandes duas portas podem cair na mesma parede
		local side = sides[if index == 3 and rng:chance(0.3) and math.min(w, d) >= 6 then 1 else index]
		local along = side == "n" or side == "s"
		local count = if along then w else d
		local at = rng:int(1, count - 1) * tile
		local clash = false
		for _, other in layout.doors do
			if other.side == side and math.abs(other.at - at) < 8 then
				clash = true
			end
		end
		if not clash then
			local door = {
				id = #layout.doors + 1,
				a = 1,
				b = 2,
				side = side,
				at = at,
				x = if along then x0 + at else (if side == "w" then x0 else x0 + w * tile),
				z = if along then (if side == "n" then z0 else z0 + d * tile) else z0 + at,
				axis = if along then "x" else "z",
				width = Balance.DOOR_CLEAR,
				height = Balance.DOOR_HEIGHT,
				floorY = 0,
				kind = "swing",
			}
			table.insert(layout.doors, door)
			table.insert(room.doors, door.id)
		end
	end
	local k = Kit.new(layout, room, Facilities.barro_preto, rng:fork("kit"))
	kitOf(type)(k)
	return k, layout
end

local function footprint(prop, k)
	local def = PropDefs[prop.kind]
	local w, d = Kit.extent(def.w, def.d, prop.rot)
	local x, z = prop.x - k._ox, prop.z - k._oz
	return x - w / 2, z - d / 2, x + w / 2, z + d / 2, def
end

-- Inunda a sala a partir da primeira porta com o raio do jogador; devolve o teste de alcance.
local function flood(k, layout)
	local cols, rows = math.floor((k.W + 1) / CELL), math.floor((k.D + 1) / CELL)
	local blocked = table.create(cols * rows, false)
	for index = 1, cols * rows do
		local cx, cz = ((index - 1) % cols + 0.5) * CELL - HALF_WALL, (math.floor((index - 1) / cols) + 0.5) * CELL - HALF_WALL
		if cx < AGENT or cz < AGENT or cx > k.W - AGENT or cz > k.D - AGENT then
			blocked[index] = true
		end
	end
	for _, prop in layout.props do
		local x0, z0, x1, z1, def = footprint(prop, k)
		if def.solid and prop.y < 6 then
			for c = 0, cols - 1 do
				for r = 0, rows - 1 do
					local cx, cz = (c + 0.5) * CELL - HALF_WALL, (r + 0.5) * CELL - HALF_WALL
					local dx = math.max(x0 - cx, 0, cx - x1)
					local dz = math.max(z0 - cz, 0, cz - z1)
					if dx * dx + dz * dz < AGENT * AGENT then
						blocked[r * cols + c + 1] = true
					end
				end
			end
		end
	end
	local seen = table.create(cols * rows, false)
	local function near(x, z)
		local best, bestDistance
		for index = 1, cols * rows do
			if not blocked[index] then
				local cx, cz = ((index - 1) % cols + 0.5) * CELL - HALF_WALL, (math.floor((index - 1) / cols) + 0.5) * CELL - HALF_WALL
				local distance = (cx - x) ^ 2 + (cz - z) ^ 2
				if not bestDistance or distance < bestDistance then
					best, bestDistance = index, distance
				end
			end
		end
		return best, bestDistance and math.sqrt(bestDistance)
	end
	local function doorCell(door)
		return near(
			if door.side == "w" then 1.2 elseif door.side == "e" then k.W - 1.2 else door.along,
			if door.side == "n" then 1.2 elseif door.side == "s" then k.D - 1.2 else door.along
		)
	end
	local start = doorCell(k.doors[1])
	local queue, head = { start }, 1
	seen[start] = true
	while queue[head] do
		local at = queue[head]
		head += 1
		local c = (at - 1) % cols
		for _, step in { if c > 0 then -1 else 0, if c < cols - 1 then 1 else 0, -cols, cols } do
			local to = at + step
			if step ~= 0 and to >= 1 and to <= cols * rows and not blocked[to] and not seen[to] then
				seen[to] = true
				table.insert(queue, to)
			end
		end
	end
	return function(x, z, reach)
		for index, ok in seen do
			if ok then
				local cx, cz = ((index - 1) % cols + 0.5) * CELL - HALF_WALL, (math.floor((index - 1) / cols) + 0.5) * CELL - HALF_WALL
				if (cx - x) ^ 2 + (cz - z) ^ 2 <= reach * reach then
					return true
				end
			end
		end
		return false
	end, doorCell, seen
end

local NEEDS_REACH = { paper = true, loot = true, supply = true, artifact = true, task = true, hide = true, bed = true, corner = true, spawn = true }

return function(t)
	local used = {}
	for _, id in sorted(RoomTypes) do
		local type = RoomTypes[id]
		if type.kit:find("^Circulacao") then continue end -- corredor e túnel não são salas mobiliadas
		if MINE[type.sector] then
			if ONLY and not id:find(ONLY, 1, true) then
				continue
			end
			t.test(id .. ": pontos, circulação e densidade", function()
				local rooms, problems, count = 0, {}, 0
				local low, high, sum = math.huge, 0, 0
				local arrangements = {}
				local function problem(text)
					count += 1
					if #problems < 8 then
						table.insert(problems, text)
					end
				end
				for w = type.minW, type.maxW do
					for d = type.minD, type.maxD do
						for turn = 0, 1 do
							for seed = 1, math.max(4, math.ceil(SEEDS / ((type.maxW - type.minW + 1) * (type.maxD - type.minD + 1)) * 5)) do
								local tw, td = if turn == 0 then w else d, if turn == 0 then d else w
								local doors = (seed - 1) % 3 + 1
								local full = seed * 7919 + w * 131 + d * 17 + turn * 5
								local where = `{tw}x{td} portas={doors} seed={full}`
								-- como o jogo faz (Gen/Furnish): sala ruim é refeita com outra semente; só conta se nenhuma servir
								for attempt = 1, 8 do
								local bad = {}
								local function report(text) table.insert(bad, text) end
								local k, layout = build(type, tw, td, doors, full + (attempt - 1) * 104729)
								rooms += 1
								for need, minimum in type.provides do
									if k:count(need) < minimum then
										report(`{where}: {need} {k:count(need)}/{minimum}`)
									end
								end
								local area = 0
								local signature = {}
								for _, prop in layout.props do
									used[prop.kind] = true
									local x0, z0, x1, z1, def = footprint(prop, k)
									if x0 < -0.3 or z0 < -0.3 or x1 > k.W + 0.3 or z1 > k.D + 0.3 then
										report(`{where}: {prop.kind} atravessa a parede`)
									end
									if def.solid and prop.y < 6 then
										area += (x1 - x0) * (z1 - z0)
										table.insert(signature, `{prop.kind}@{math.round(x0 / 4)},{math.round(z0 / 4)}`)
									end
								end
								arrangements[table.concat(signature, " ")] = true
								local density = area / (k.W * k.D)
								low, high, sum = math.min(low, density), math.max(high, density), sum + density
								if density < MIN_DENSITY or density > MAX_DENSITY then
									report(string.format("%s: densidade %.2f", where, density))
								end
								local reachable, doorCell, seen = flood(k, layout)
								for index, door in k.doors do
									if not seen[doorCell(door)] then
										report(`{where}: porta {index} isolada`)
									end
								end
								for _, spot in layout.spots do
									if NEEDS_REACH[spot.kind] then
										local reach = if spot.kind == "corner" or spot.kind == "spawn" or spot.tag == "deadman" then CELL else REACH
										if not reachable(spot.x - k._ox, spot.z - k._oz, reach) then
											report(`{where}: {spot.kind}:{spot.tag or ""} inalcançável`)
										end
									end
								end
								if #bad == 0 then break end
								if attempt == 8 then for _, text in bad do problem(text) end end
								end
							end
						end
					end
				end
				local distinct = #sorted(arrangements)
				print(
					string.format(
						"      %d salas · densidade %.2f..%.2f (média %.2f) · %d arranjos distintos · %d problemas",
						rooms,
						low,
						high,
						sum / rooms,
						distinct,
						count
					)
				)
				t.ok(rooms >= 100, "poucas salas testadas: " .. rooms)
				t.ok(distinct > rooms * 0.8, "salas repetidas demais")
				t.ok(count == 0, `{count} problemas em {rooms} salas\n` .. table.concat(problems, "\n"))
			end)
		end
	end
end
