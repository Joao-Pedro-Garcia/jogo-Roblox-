--!strict
-- Observação (sala dividida por espelho falso) e projeção.
local KitModule = require(script.Parent.Parent.Kit)
local Types = require(script.Parent.Parent.Parent.Types)
local Entrada = require(script.Parent.Entrada)

type Kit = KitModule.Kit
type Frame = Entrada.Frame
type Prop = Types.Prop
local Frame = Entrada.Frame

local BOOTH_MIN, FRONT_MIN = 8, 10 -- profundidade mínima da cabine e do lado do paciente
local DOOR_MARGIN = 1.2
local PIECES: { [string]: { string } } = {
	-- combinações que fecham a largura da sala junto com a passagem de 5
	["24"] = { "divisoria_espelho divisoria_vidro", "divisoria_vidro divisoria_espelho", "divisoria_vidro divisoria_cega divisoria_vidro" },
	["29"] = {
		"divisoria_espelho divisoria_espelho",
		"divisoria_vidro divisoria_espelho divisoria_cega",
		"divisoria_cega divisoria_espelho divisoria_vidro",
	},
	["34"] = {
		"divisoria_espelho divisoria_cega divisoria_espelho",
		"divisoria_cega divisoria_vidro divisoria_cega divisoria_espelho",
		"divisoria_vidro divisoria_cega divisoria_cega divisoria_espelho",
	},
}

-- Distância da divisória até a parede de destaque que não corta nenhuma porta lateral.
local function boothDepth(f: Frame, wanted: number): number
	local best, bestCost = wanted, math.huge
	for depth = BOOTH_MIN, math.max(BOOTH_MIN, f.P - FRONT_MIN), 0.5 do
		local cost = math.abs(depth - wanted)
		for _, door in f.k.doors do
			local rel = f:relOf(door.side)
			if rel == "left" or rel == "right" then
				local x = if door.side == "n" or door.side == "s" then door.along else 0
				local z = if door.side == "w" or door.side == "e" then door.along else 0
				local _, v = f:uv(x, z)
				if math.abs(v - depth) < door.width / 2 + DOOR_MARGIN then
					cost += 100
				end
			end
		end
		if cost < bestCost then
			best, bestCost = depth, cost
		end
	end
	return best
end

local function mirrorRoom(k: Kit)
	local rng = k.rng
	local f: Frame = Frame.new(k)
	local L, P = f.L, f.P
	local area = L * P
	local arrangement = rng:int(1, 3)
	local story = rng:int(1, 4)
	local depth = boothDepth(f, if P > 28 then 10 else 8.5)

	-- divisória: 1 passagem na ponta · 2 passagem na outra ponta (Frame já espelha) · 3 passagem entre os vidros
	local list = string.split(rng:pick(PIECES[tostring(math.round(L))] or { "divisoria_espelho divisoria_vidro" }), " ")
	table.insert(list, if arrangement == 3 then 2 else 1, "divisoria_porta")
	local glasses: { { u: number, prop: Prop } } = {}
	local cursor, passage = 0, 2.5
	for _, kind in list do
		local width = k:def(kind).w
		local u = cursor + width / 2
		cursor += width
		if cursor <= L + 0.01 then
			local prop = f:place(kind, u, depth, 0, { gap = 0, data = { hands = story == 1, words = story == 3 } })
			if kind == "divisoria_porta" then
				passage = u
			elseif prop and kind ~= "divisoria_cega" then
				table.insert(glasses, { u = u, prop = prop })
			end
		end
	end
	f:reserve(passage, depth, 5, 7)

	-- quem observa aparece atrás do vidro maior; o segundo vidro, se houver, ganha o console
	table.sort(glasses, function(a, b)
		return k:def(a.prop.kind).w > k:def(b.prop.kind).w
	end)
	local main = if glasses[1] then glasses[1].u else L / 2
	local consoleU = if glasses[2] then glasses[2].u else main + 3
	f:spot("vantage", main, 0, depth - 2.2, 0, { prop = glasses[1] and glasses[1].prop })
	f:reserve(main, depth - 2.2, 3, 2.4)
	if P > 28 then
		f:spot("vantage", if passage < L / 2 then L - 2.4 else 2.4, 0, 1.8, 0)
	end

	-- cabine
	local console = f:near("console_observacao", consoleU, depth - 1.8, 180, 3, { gap = 0.1 })
		or f:any("console_observacao", { "back", "left", "right" }, 0.5)
	if console then
		local u, v = f:at(console)
		f:near("cadeira_giratoria", u, v - 2.7, 0, 2, { gap = 0.4 })
		k:spotOn(console, "paper", -1.9, -0.5)
	end
	if story == 2 then
		-- uma fileira inteira de cinema voltada para o vidro: observar virou programa
		f:any("fileira_poltronas", { "back" }, 0.5)
	else
		local seat = f:any("poltrona_observador", { "back" }, main / L)
		if story == 4 and seat then
			f:any("poltrona_observador", { "back" }, main / L + 0.2)
		end
	end
	f:any("arquivo_aco", { "back" }, 0.02)
	local shelf = f:any("estante_rolos", { "back", "left", "right" }, 0.95)

	-- lado do paciente
	local pu, pv = main, depth + (P - depth) * 0.52
	local desk
	if story == 1 or story == 3 then
		-- poltrona voltada para o espelho; as marcas de mãos estão do lado de dentro do vidro
		f:near("poltrona_observador", main, depth + 5.5, 180, 3)
		desk = f:any("mesa_entrevista", { "right", "left", "front" }, 0.8)
	else
		desk = f:near("mesa_entrevista", pu, pv, if arrangement == 2 then 90 else 0, 4)
		if desk then
			local du, dv = f:at(desk)
			local across = arrangement == 2
			f:place(
				"cadeira",
				du + (if across then 2.7 else 0),
				dv + (if across then 0 else 2.7),
				if across then 270 else 180,
				{ gap = 0.4 }
			)
			f:place("cadeira", du - (if across then 2.7 else 0), dv - (if across then 0 else 2.7), if across then 90 else 0, { gap = 0.4 })
		end
	end
	desk = desk or f:any("mesa_entrevista", { "left", "right", "front" }, 0.6)
	k:spotOn(desk or console, "paper", if desk then 1 else 1.4, -0.5)
	k:spotOn(desk or shelf or console, "loot", if desk then -1.4 else 0, 0)
	if shelf and desk and rng:chance(0.6) then
		k:spotOn(shelf, "loot", 0, 0)
	end
	k:on(desk, "luminaria_mesa", 2, 0.7, 160)

	local meter = f:any("medidor_frequencia", { "left", "right", "front" }, 0.7) or f:any("medidor_frequencia", { "back" }, 0.5)
	k:spotOn(meter, "task", 0, 0, { tag = "meter", dy = 4 })
	f:near("camera_tripe", main + 5, depth + 8, 160, 4)
	f:near("luminaria_pe", main - 4.4, depth + 3, 0, 4, { gap = 1.4 })
	f:place("tapete", math.clamp(main, 4.8, L - 4.8), math.min(depth + 6.5, P - 3.7), 0)
	f:hang("mural_retratos", { "front", "left", "right" }, 0.3, 3.6)
	if area > 850 then
		-- roda de entrevista em grupo, com uma cadeira a mais do que fichas
		local cu, cv = if main > L / 2 then L * 0.27 else L * 0.73, depth + (P - depth) * 0.62
		for index = 1, 6 do
			local angle = index / 6 * math.pi * 2
			f:near("cadeira", cu + math.sin(angle) * 4.4, cv + math.cos(angle) * 4.4, math.deg(angle) + 180, 1, { gap = 0.8 })
		end
	end
	f:furnish(rng:range(0.2, 0.26), {
		{ kind = "sofa_espera", on = { "front", "left", "right" }, t = 0.2 },
		{ kind = "fichario_madeira", on = { "right", "left", "front" }, t = 0.9 },
		{ kind = "estante_rolos", on = { "right", "left", "front" }, t = 0.6 },
		{ kind = "mesa_escritorio", on = { "left", "right", "front" }, t = 0.8 },
		{ kind = "poltrona_observador", on = { "back" }, t = 0.75 },
		{ kind = "console_observacao", on = { "right", "left", "front" }, t = 0.5 },
		{ kind = "armario_aco", on = { "front", "left", "right" }, t = 0.95 },
		{ kind = "estante_metal", on = { "front", "right", "left" }, t = 0.75 },
		{ kind = "sofa_espera", on = { "left", "right", "front" }, t = 0.4 },
	})

	-- claro do lado do paciente, penumbra na cabine: é isso que faz o vidro virar espelho
	f:light("lamp", main, depth + 5, { range = 20, brightness = 1.2 })
	f:light("lamp", L - main, P * 0.8, { range = 18, brightness = 0.7, mode = rng:pick({ "on", "flicker" }) })
	f:light(
		"bulb",
		consoleU,
		depth * 0.45,
		{ y = 9, range = 12, brightness = 0.45, color = { 255, 150, 96 }, mode = rng:pick({ "on", "flicker" }) }
	)
end

local function projection(k: Kit)
	local rng = k.rng
	local f: Frame = Frame.new(k)
	local L, P = f.L, f.P
	local arrangement = rng:int(1, 3)
	local story = rng:int(1, 4)

	-- a tela domina o destaque; o ponto de aparição é na frente dela, onde o olho já está
	local screenU = L * ({ 0.5, 0.5, 0.42 })[arrangement]
	f:hang("tela_projecao", { "back" }, screenU / L, 3.6, { data = { torn = story == 3 } })
	f:spot("vantage", screenU, 0, 2, 0)
	f:reserve(screenU, 2.6, 10, 5)

	-- plateia: 1 duas colunas com corredor central · 2 fileiras centrais · 3 coluna larga e corredor lateral
	local columns = if arrangement == 1
		then { L / 2 - 6.1, L / 2 + 6.1 }
		elseif arrangement == 2 then { L / 2 }
		else { L * 0.42 - 3.8, L * 0.42 + 3.8 }
	local rowPitch = 5.8
	local rows = math.max(2, math.floor((P - 13.5) / rowPitch) + 1)
	for row = 1, rows do
		for _, u in columns do
			-- história 2: a última fileira está virada de costas para a tela, de frente para o projetor
			local turned = story == 2 and row == rows
			f:place("fileira_poltronas", u, 8.4 + (row - 1) * rowPitch, if turned then 0 else 180, {
				gap = if arrangement == 3 then 0.1 else 2.6,
				data = { occupied = story == 1 and row == 1, dusty = story ~= 1 },
			})
		end
	end

	local projector = f:near("projetor", screenU, P - 4, 180, 7) or f:any("projetor", { "front", "left", "right" }, 0.5)
	if projector then
		local u, v = f:at(projector)
		f:near("banqueta", u + 2.4, v + 0.8, 0, 2, { gap = 0.4 })
	end
	local curtain = f:any("cortina_pesada", { "left", "right", "front" }, if rng:chance(0.5) then 0.05 else 0.95)
	if curtain then
		k:spotOn(curtain, "hide", 0, 0.2, { dy = 0 })
	else
		f:hide({ "left", "right", "front" }, 0.5)
	end
	f:any("cortina_pesada", { "right", "left" }, 0.05)
	local shelf = f:any("estante_rolos", { "front", "right", "left" }, 0.85)
	local second = f:any("estante_rolos", { "front", "left", "right" }, 0.15)
	local desk = f:any("mesa_escritorio", { "front", "right", "left" }, 0.6)
	k:spotOn(desk or shelf, "paper", if desk then -1 else 0, -0.2)
	k:spotOn(desk or second, "loot", if desk then 1.2 else -0.3, 0)
	k:spotOn(shelf or second, "loot", 0.2, 0)
	if second and rng:chance(0.4) then
		k:spotOn(second, "loot", 0.2, 0)
	end
	k:on(desk, "luminaria_mesa", 2, 0.4, 170)
	if story == 4 then
		-- câmera no lugar do projetor: era a plateia que estava sendo filmada
		f:near("camera_tripe", screenU + 7.5, 3.2, 0, 4, { gap = 1 })
	end
	f:furnish(rng:range(0.21, 0.27), {
		{ kind = "console_observacao", on = { "right", "left", "front" }, t = 0.75 },
		{ kind = "fichario_madeira", on = { "front", "left", "right" }, t = 0.35 },
		{ kind = "poltrona_observador", on = { "left", "right" }, t = 0.9 },
		{ kind = "sofa_espera", on = { "left", "right", "front" }, t = 0.7 },
		{ kind = "estante_metal", on = { "right", "left", "front" }, t = 0.6 },
		{ kind = "estante_rolos", on = { "left", "right", "front" }, t = 0.4 },
		{ kind = "banco_madeira", on = { "front", "left", "right", "back" }, t = 0.2 },
		{ kind = "arquivo_aco", on = { "front", "back", "left", "right" }, t = 0.5 },
	})
	f:hang("mural_retratos", { "left", "right", "front" }, 0.5, 3.6)

	f:light(
		"bulb",
		screenU,
		5,
		{ y = 10.4, brightness = 0.9, range = 18, color = { 214, 226, 255 }, mode = if story == 1 then "on" else "flicker" }
	)
	f:light("lamp", L * 0.16, P * 0.7, { range = 16, brightness = 0.6 })
	f:light("lamp", L * 0.84, P * 0.7, { range = 16, brightness = 0.6, mode = rng:pick({ "on", "dead" }) })
end

return {
	espelho = mirrorRoom,
	projecao = projection,
}
