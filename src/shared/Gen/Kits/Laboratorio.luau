--!strict
-- Laboratórios: amostras (química), vácuo e câmara do silêncio.
local KitModule = require(script.Parent.Parent.Kit)
local Types = require(script.Parent.Parent.Parent.Types)
local Entrada = require(script.Parent.Entrada)

type Kit = KitModule.Kit
type Frame = Entrada.Frame
type Prop = Types.Prop
local Frame = Entrada.Frame

local STOOL_GAP = 0.25 -- banqueta fica encaixada na bancada

local function stools(f: Frame, bench: Prop?, turn: number, side: number, count: number)
	if not bench then
		return
	end
	local u, v = f:at(bench)
	local along, out = math.cos(math.rad(turn)), math.sin(math.rad(turn))
	local distance = f.k:def(bench.kind).d / 2 + 1.1
	for index = 1, count do
		local shift = (index - (count + 1) / 2) * 3 + f.k.rng:range(-0.3, 0.3)
		f:place("banqueta", u + along * shift + out * distance * side, v - out * shift + along * distance * side, turn, { gap = STOOL_GAP })
	end
end

local function chemistry(k: Kit)
	local rng = k.rng
	local f: Frame = Frame.new(k)
	local L, P = f.L, f.P
	local area = L * P
	local arrangement = rng:int(1, 3)
	local story = rng:int(1, 4)

	-- parede de destaque: capela, pia e vidraria
	local hood = f:any("capela_exaustao", { "back" }, ({ 0.5, 0.05, 0.95 })[arrangement])
	local sink = f:any("bancada_pia", { "back", "left", "right" }, ({ 0.95, 0.4, 0.55 })[arrangement])
	local shelf = f:any("estante_amostras", { "back", "left", "right" }, ({ 0.05, 0.9, 0.1 })[arrangement], {
		data = { gap = story == 2 },
	})
	local side = f:any("bancada_lab", { "left", "right" }, 0.6)
	local other = if area > 640 then f:any("bancada_lab", { "right", "left" }, 0.6) else nil

	-- ilhas de trabalho: 1 paralelas ao destaque · 2 perpendiculares · 3 uma ilha e um corredor largo de amostras
	local islands: { Prop } = {}
	local turn = if arrangement == 2 then 90 else 0
	local wanted = if area > 1000 then 3 elseif area > 760 then 2 else 1
	for index = 1, wanted do
		local shift = (index - (wanted + 1) / 2)
		local u = if arrangement == 2 then L * 0.5 + shift * 8.4 else L * (if arrangement == 3 then 0.42 else 0.5)
		local v = if arrangement == 2 then P * 0.56 else P * 0.56 + shift * 8
		local island = f:near("ilha_lab", u, v, turn, 4)
		if island then
			table.insert(islands, island)
		end
	end
	stools(f, islands[1], turn, 1, 2)
	if islands[2] then
		stools(f, islands[2], turn, -1, 2)
	end

	local main = islands[1] or side or sink
	local microscope = k:on(main, "microscopio", -2.4, -1.4, 0)
	if microscope then
		f:label(main, "Microscópio binocular", -1.4, -1.6)
	end
	k:on(main, "vidraria", 2.6, 1.4, 180)
	k:spotOn(main, "paper", 0.4, -1.5)
	k:spotOn(main, "loot", 2.6, -1.4)
	k:spotOn(side or sink, "paper", -1.6, -0.5)
	k:spotOn(side or main, "loot", 1.4, -0.4)
	k:on(side, "balanca_precisao", 2.6, 0.2, 0)
	k:spotOn(hood or sink, "loot", 0, -0.3)
	k:spotOn(shelf or other or sink, "supply", 0.4, 0)
	k:on(other, "vidraria", -2, 0.3, 0)
	k:spotOn(other, "loot", 1.2, -0.3)

	if story == 1 then
		-- experimento repetido: a mesma vidraria montada em toda superfície
		k:on(side, "vidraria", -0.2, 0.5, 0)
		k:on(sink, "vidraria", 1.4, 0.4, 0)
		k:on(islands[2], "vidraria", -2.6, 1.3, 0)
	elseif story == 3 then
		-- todas as banquetas viradas para um canto vazio, onde alguém "dava aula"
		for index = 0, 2 do
			f:near("banqueta", L - 4 - index * 2, P * 0.8, 40, 3, { gap = 0.5 })
		end
	elseif story == 4 then
		f:near("cadeira_rodas", L * 0.8, P * 0.3, 180, 5)
	end
	f:any("cilindros_gas", { "right", "left", "front" }, 0.95)
	f:furnish(rng:range(0.21, 0.27), {
		{ kind = "chuveiro_emergencia", on = { "front", "left", "right" }, t = 0.95 },
		{ kind = "bancada_lab", on = { "front", "left", "right" }, t = 0.2 },
		{ kind = "estante_amostras", on = { "front", "right", "left" }, t = 0.85 },
		{ kind = "bancada_lab", on = { "right", "left", "front" }, t = 0.15 },
		{ kind = "tanque_dewar", on = { "back", "left", "right" }, t = 0.3 },
		{ kind = "capela_exaustao", on = { "back", "left", "right" }, t = 0.7 },
		{ kind = "mesa_escritorio", on = { "front", "right", "left" }, t = 0.5 },
	})
	f:hang("quadro_negro", { "right", "left", "front" }, 0.5, 4)
	f:hang("extintor", { "front", "left", "right" }, 0.1, 2.6)

	local columns = if L > 28 then 2 else 1
	for index = 1, columns do
		local u = L * (index - 0.5) / columns
		f:light("tube", u, P * 0.32, { range = 22, mode = if index == 2 then "flicker" else "on" })
		f:light("tube", u, P * 0.74, { range = 22, mode = rng:pick({ "on", "on", "dead" }) })
	end
end

local function vacuum(k: Kit)
	local rng = k.rng
	local f: Frame = Frame.new(k)
	local L, P = f.L, f.P
	local area = L * P
	local arrangement = rng:int(1, 3)
	local story = rng:int(1, 3)

	-- a campânula é o altar da sala: 1 no centro · 2 contra o destaque · 3 deslocada, com painel de comando em frente
	local bu, bv = L * 0.5, P * 0.5
	if arrangement == 2 then
		bv = 6
	elseif arrangement == 3 then
		bu, bv = L * 0.36, P * 0.44
	end
	-- história 1: bancada e piso raspados num círculo perfeito; a campânula, intacta
	local bell = f:near("campanula_vacuo", bu, bv, 0, 5, { data = { cracked = story == 3 } })
	if bell then
		bu, bv = f:at(bell)
		k:spotOn(bell, "artifact", 0, 0, { dy = k:def("campanula_vacuo").top })
		if story ~= 3 then
			f:place("piso_raspado", math.clamp(bu, 5.6, L - 5.6), math.clamp(bv, 5.6, P - 5.6), 0)
		end
	end

	local pumps = if arrangement == 2 then { 0.12, 0.88 } else { 0.35, 0.65 }
	for _, t in pumps do
		f:any("bomba_vacuo", { "back", "left", "right" }, t)
	end
	local panel = f:any("painel_vacuo", { if arrangement == 3 then "right" else "left", "right", "back", "left" }, 0.4)
	if area > 850 then
		f:any("painel_vacuo", { "right", "left", "back" }, 0.55)
	end
	f:gauge({ "back", "left", "right", "front" }, 0.5)

	local worn = { data = { scraped = story == 1 } }
	local bench = f:any("bancada_lab", { "right", "left", "front" }, 0.7, worn)
	local second = f:any("bancada_lab", { "left", "right", "front" }, 0.75, worn)
	local shelf = f:any("estante_amostras", { "front", "right", "left" }, 0.8, { data = { gap = story == 2 } })
	k:spotOn(bench or panel, "paper", 0.8, -0.4)
	k:spotOn(second or bench or panel, "paper", if second then -1.4 else -1, -0.4)
	k:spotOn(second or bench or shelf, "loot", 1.5, -0.3)
	k:spotOn(shelf or bench or panel, "loot", 0, 0)
	k:on(bench, "vidraria", 2.4, 0.3, 0)
	local gauge = k:on(second or bench, "balanca_precisao", -2.6, 0.1, 0)
	if gauge then
		f:label(second or bench, "Balança de precisão", -1.3, 0.6)
	else
		f:label(panel, "Painel de manômetros", 0.6, -0.2)
	end

	for index = 0, (if area > 900 then 3 else 1) do
		f:any("tanque_dewar", { "front", "left", "back", "right" }, 0.06 + index * 0.09)
	end
	f:any("cilindros_gas", { "back", "right", "left" }, 0.95)
	if area > 800 then
		f:any("bancada_pia", { "front", "left", "right" }, 0.5)
		local station = f:near("ilha_lab", if bu > L / 2 then L * 0.24 else L * 0.76, P * 0.6, 90, 5)
		stools(f, station, 90, 1, 2)
		k:on(station, "microscopio", 2.4, -1.4, 0)
	end
	f:furnish(rng:range(0.21, 0.27), {
		{ kind = "bancada_lab", on = { "front", "right", "left", "back" }, t = 0.25, options = worn },
		{ kind = "estante_amostras", on = { "left", "right", "back" }, t = 0.15 },
		{ kind = "bomba_vacuo", on = { "back", "right", "left" }, t = 0.2 },
		{ kind = "tanque_dewar", on = { "back", "left", "right" }, t = 0.4 },
		{ kind = "ilha_lab", at = { L * 0.3, P * 0.66 }, reach = 7 },
		{ kind = "mesa_escritorio", on = { "front", "left", "right" }, t = 0.6 },
		{ kind = "painel_vacuo", on = { "left", "right", "back" }, t = 0.8 },
	})
	if story == 2 then
		-- alguém passou a noite olhando para dentro do vidro
		f:near("cadeira", bu, bv + 5.4, 180, 3, { gap = 1.6 })
	end
	f:hang("quadro_negro", { "left", "right", "front" }, 0.3, 4)

	f:light("bulb", bu, bv, { y = 10, brightness = 1.2, range = 17, color = { 210, 236, 255 } })
	f:light("tube", L * 0.25, P * 0.75, { range = 22, mode = rng:pick({ "on", "flicker" }) })
	f:light("tube", L * 0.75, P * 0.28, { range = 22, mode = rng:pick({ "on", "dead" }) })
end

local function silence(k: Kit)
	local rng = k.rng
	local f: Frame = Frame.new(k)
	local L, P = f.L, f.P
	local arrangement = rng:int(1, 3)
	local story = rng:int(1, 3)

	-- mesa de gravação junto da entrada; ela marca onde acaba a sala e começa o silêncio
	local desk = f:any("mesa_gravacao", ({ { "left", "right" }, { "right", "left" }, { "front", "left", "right" } })[arrangement], 0.92)
		or f:any("mesa_gravacao", { "front", "back" }, 0.5)
	k:spotOn(desk, "paper", 1.5, -0.4)
	k:spotOn(desk, "loot", 0.4, -0.5)
	if desk then
		local du, dv = f:at(desk)
		f:near("cadeira_giratoria", du, dv, 0, 5, { gap = 0.4 })
	end

	-- a cadeira de escuta é o centro; os microfones apontam para quem senta, não para a sala
	local cu, cv = L * ({ 0.5, 0.42, 0.5 })[arrangement], P * ({ 0.52, 0.5, 0.4 })[arrangement]
	local chairTurn = if story == 2 then 180 else 0 -- história 2: a cadeira encara a parede do fundo
	local chair = f:near("cadeira_escuta", cu, cv, chairTurn, 4)
	if chair then
		cu, cv = f:at(chair)
	end
	local pedestal = f:near("pedestal_peca", cu, cv - 5.4, 0, 4, { gap = 1.8 })
	k:spotOn(pedestal or desk, "artifact", 0, 0)
	local microphones = ({ 4, 2, 6 })[story]
	for index = 1, microphones do
		local angle = (index - 0.5) / microphones * math.pi * 2
		f:near("microfone_pedestal", cu + math.sin(angle) * 5, cv + math.cos(angle) * 5, math.deg(angle) + 180, 1, { gap = 1 })
	end
	if story == 3 then
		-- alguém arrancou a espuma das paredes e fez um ninho no canto
		f:any("ninho_espuma", { "back", "left", "right" }, 0.05)
	end

	-- fitas do ensaio e o fichário de quem ouviu
	f:any("estante_rolos", { "left", "right", "front", "back" }, 0.2)
	f:any("fichario_madeira", { "right", "left", "front", "back" }, 0.3)

	-- cunhas de espuma em toda parede livre, exceto nas falhas da história 3
	local missing = 0
	for _, rel in { "back", "left", "right", "front" } do
		local length = f:span(rel)
		local width = k:def("painel_anecoico").w + 0.12
		local count = math.floor(length / width)
		for index = 1, count do
			missing += 1
			if story ~= 3 or missing % 5 ~= 0 then
				f:wallAt("painel_anecoico", rel, length / 2 + (index - (count + 1) / 2) * width)
			end
		end
	end
	-- equipamento de medida encostado na espuma
	f:furnish(rng:range(0.2, 0.26), {
		{ kind = "ninho_espuma", at = { L * 0.2, P * 0.75 } },
		{ kind = "mesa_gravacao", at = { L * 0.8, P * 0.7 }, turn = 90 },
		{ kind = "tanque_dewar", at = { L * 0.15, P * 0.2 } },
		{ kind = "microfone_pedestal", at = { L * 0.8, P * 0.25 } },
		{ kind = "cadeira", at = { L * 0.3, P * 0.7 } },
		{ kind = "cadeira", at = { L * 0.7, P * 0.7 } },
	})
	f:corner()
	f:light("bulb", cu, cv, { y = 9.5, brightness = 1, range = 16, color = { 255, 232, 200 } })
	if L * P > 500 then
		f:light("bulb", L * 0.5, P * 0.86, { y = 11, brightness = 0.5, range = 14, mode = "flicker" })
	end
end

return {
	quimica = chemistry,
	vacuo = vacuum,
	acustica = silence,
}
