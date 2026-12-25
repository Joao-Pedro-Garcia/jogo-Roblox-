--!strict
-- Contenção: celas, câmara da amostra e triagem.
local KitModule = require(script.Parent.Parent.Kit)
local Types = require(script.Parent.Parent.Parent.Types)
local Entrada = require(script.Parent.Entrada)

type Kit = KitModule.Kit
type Frame = Entrada.Frame
type Prop = Types.Prop
local Frame = Entrada.Frame

local CELL_W, CELL_D = 8, 7.6

-- Começo da fileira que aproveita mais vãos sem bater em porta lateral.
local function cellRow(f: Frame): (number, { boolean })
	local bestStart, bestSlots, bestCount = 0, {} :: { boolean }, -1
	local count = math.floor(f.L / CELL_W)
	local slack = f.L - count * CELL_W
	for _, start in { 0, slack, slack / 2, 5.2, slack + CELL_W - 5.2 } do
		local slots, total = {} :: { boolean }, 0
		for index = 1, count do
			local u = start + (index - 0.5) * CELL_W
			slots[index] = u + CELL_W / 2 <= f.L + 0.01 and f:free(u, CELL_D / 2, CELL_W, CELL_D, 0)
			if slots[index] then
				total += 1
			end
		end
		if total > bestCount then
			bestStart, bestSlots, bestCount = start, slots, total
		end
	end
	return bestStart, bestSlots
end

local function cells(k: Kit)
	local rng = k.rng
	local f: Frame = Frame.new(k)
	local L, P = f.L, f.P
	local arrangement = rng:int(1, 3)
	local story = rng:int(1, 4)
	local start, slots = cellRow(f)

	-- cela aberta: precisa de vizinha fechada (ou parede) dos dois lados para ter paredes
	local open: { number } = {}
	for index, ok in slots do
		local left = slots[index - 1] or (index == 1 and start < 0.6)
		local right = slots[index + 1] or (index == #slots and L - (start + #slots * CELL_W) < 0.6)
		if ok and left and right then
			table.insert(open, index)
		end
	end
	local openIndex = if #open > 0 then open[(arrangement - 1) % #open + 1] else 0

	local states = ({
		{ "ocupada", "vazia", "arrumada", "vazia" }, -- 1: uma delas tem alguém sentado de costas
		{ "maos", "maos", "maos", "maos" }, -- 2: marcas de mãos por dentro de todos os vidros
		{ "vazia", "cadeira", "vazia", "cadeira" }, -- 3: cadeira voltada para a parede
		{ "arrumada", "arrumada", "ocupada", "arrumada" }, -- 4: camas esticadas, prontas para receber
	})[story]
	local vantages = 0
	for index, ok in slots do
		local u = start + (index - 0.5) * CELL_W
		if index == openIndex then
			local side = if rng:chance(0.5) then -1 else 1
			f:place("catre", u + side * 2.3, 3.4, 0, { gap = 0, data = { state = states[index] } })
			f:place("frente_cela", u, CELL_D - 0.4, 0, { text = `C-{index}`, data = { side = side } })
			f:hang("riscos_parede", { "back" }, u / L, 3.2)
			f:spot("corner", u - side * 2, 0, 1.8, 180)
			f:light("cage", u, 3.8, { y = 9.4, range = 11, brightness = 0.5, mode = "flicker", color = { 255, 196, 130 } })
		elseif ok then
			local cell =
				f:place("cela_fechada", u, CELL_D / 2, 0, { gap = 0, text = `C-{index}`, data = { state = states[(index - 1) % 4 + 1] } })
			if cell and vantages < 2 then
				vantages += 1
				f:spot("vantage", u, 0.4, 4.6, 0, { prop = cell })
			end
		end
		if ok then
			f:place("marcacao_chao", u, CELL_D + 1.5, 0, { text = `C-{index}` })
			f:reserve(u, CELL_D + 1.6, 5, 3)
		end
	end
	if vantages == 0 then
		f:spot("vantage", L / 2, 0, 2, 0)
	end

	-- posto de guarda, sempre de frente para os vidros
	local panel = f:any(
		"painel_contencao",
		({ { "front", "left", "right" }, { "left", "right", "front" }, { "right", "left", "front" } })[arrangement],
		0.6
	)
	if panel then
		k:spotOn(panel, "paper", -1.6, -0.5)
	end
	local desk = f:near("mesa_escritorio", L * ({ 0.5, 0.3, 0.7 })[arrangement], CELL_D + (P - CELL_D) * 0.62, 180, 6)
		or f:any("mesa_escritorio", { "front", "left", "right" }, 0.3)
	if desk then
		local u, v = f:at(desk)
		f:near("cadeira_giratoria", u, v + 2.7, 180, 2, { gap = 0.4 })
		k:spotOn(desk, "loot", 1.4, -0.3)
		k:on(desk, "telefone", -1.9, 0.4, rng:int(-20, 20))
		k:on(desk, "luminaria_mesa", 2.1, 0.6, 200)
	end
	if not panel then
		k:spotOn(desk, "paper", -0.4, -0.4)
	end
	local cage = f:any("gaiola_objetos", { "left", "right", "front" }, 0.85)
	k:spotOn(cage or panel, "loot", 0, -0.2)
	if not desk then
		k:spotOn(cage or panel, "loot", 1.6, -0.2)
	end
	local barrels = f:any("tambores", { "front", "right", "left" }, 0.05)
	if barrels and rng:chance(0.4) then
		k:spotOn(barrels, "loot", 1.1, 0)
	end
	f:any("carrinho_carga", { "right", "left", "front" }, 0.7)
	f:furnish(rng:range(0.22, 0.28), {
		{ kind = "chuveiro_emergencia", on = { "left", "right", "front" }, t = 0.98 },
		{ kind = "cabide_trajes", on = { "front", "left", "right" }, t = 0.8 },
		{ kind = "banco_madeira", on = { "front", "right", "left" }, t = 0.4 },
		{ kind = "gaiola_objetos", on = { "right", "left", "front" }, t = 0.8 },
		{ kind = "esteira_triagem", on = { "front", "right", "left" }, t = 0.5 },
		{ kind = "armario_aco", on = { "front", "left", "right" }, t = 0.95 },
		{ kind = "tambores", on = { "right", "left", "front" }, t = 0.6 },
	})
	f:hang("camera_vigilancia", { "front", "left", "right" }, 0.5, 9.6)
	f:hang("extintor", { "left", "right", "front" }, 0.6, 2.6)
	if openIndex == 0 then
		f:corner()
	end
	f:light(k.sector.fixture, L * 0.3, CELL_D + 4, { range = 22 })
	f:light(k.sector.fixture, L * 0.72, P - 5, { range = 22, mode = rng:pick({ "on", "flicker", "dead" }) })
end

local function chamber(k: Kit)
	local rng = k.rng
	local f: Frame = Frame.new(k)
	local L, P = f.L, f.P
	local arrangement = rng:int(1, 3)
	local story = rng:int(1, 3)

	-- a vitrine: 1 centrada contra o destaque · 2 ilha no meio · 3 deslocada, com trilho de guarda-corpo
	local vu = L * ({ 0.5, 0.5, 0.3 })[arrangement]
	local vv = ({ 3.1, math.min(P * 0.36, 9), 3.1 })[arrangement]
	local case = f:near("vitrine_contencao", vu, vv, 0, 5, { gap = 0.1 }) or f:any("vitrine_contencao", { "back", "left", "right" }, 0.5)
	if not case then
		return
	end
	k:spotOn(case, "task", 0, -1, { tag = "sample" })
	vu, vv = f:at(case)

	-- pedal com a grade à vista, longe o bastante para exigir duas pessoas ou um peso
	local pedal
	for _, distance in { 13, 14.5, 11.5, 16, 10, 8.5 } do
		for _, shift in { 0, 3, -3, 6, -6, 9, -9 } do
			local u, v = vu + shift, vv + distance
			if not pedal and v < P - 1.6 and u > 1.6 and u < L - 1.6 and f:free(u, v, 3.2, 3.2, 1.2) then
				pedal = f:place("pedal_seguranca", u, v, 180)
				f:reserve(u, v, 5, 5)
			end
		end
	end
	pedal = pedal or f:place("pedal_seguranca", math.clamp(vu + 6, 2, L - 2), vv + 4, 180)
	k:spotOn(pedal, "task", 0, 0, { tag = "deadman" })

	-- frente da vitrine sempre livre
	f:place("marcacao_chao", math.clamp(vu, 4.1, L - 4.1), vv + 4.6, 0, { text = "NÃO CRUZAR SOZINHO" })
	f:reserve(vu, vv + 5.4, 6, 4.4)
	if arrangement ~= 2 then
		f:near("guarda_corpo", vu - 7.4, vv + 3.4, 0, 2, { gap = 0.3 })
		f:near("guarda_corpo", vu + 7.4, vv + 3.4, 0, 2, { gap = 0.3 })
	end

	local panel = f:any("painel_contencao", { if arrangement == 3 then "right" else "left", "right", "left", "front" }, 0.55)
	k:spotOn(panel, "paper", 1.6, -0.5)
	local piece
	if arrangement == 3 then
		piece = f:near("vitrine_peca", L * 0.76, 5, 0, 5)
	else
		piece = f:any("vitrine_peca", { "right", "left", "back", "front" }, if rng:chance(0.5) then 0.15 else 0.85)
	end
	piece = piece or f:any("vitrine_peca", { "left", "right", "front", "back" }, 0.5)
	k:spotOn(piece, "artifact", 0, 0)
	f:gauge({ "left", "right", "front", "back" }, 0.45)
	if not panel then
		k:spotOn(case, "paper", 2.6, -2.6)
	end

	f:any("tambores", { "back", "left", "right" }, 0.02)
	f:any("tambores", { "back", "right", "left" }, 0.98)
	if story == 1 then
		-- trajes em ordem no cabide, um a menos do que ganchos
		f:any("cabide_trajes", { "front", "right", "left" }, 0.2)
	elseif story == 2 then
		-- cadeira parada diante do vidro: alguém ficou de guarda até o fim
		f:near("cadeira", vu + 3.6, vv + 8.6, 180, 3, { gap = 1.2 })
		f:any("cabide_trajes", { "right", "left", "front" }, 0.8)
	else
		-- carrinho pronto para levar a amostra embora
		f:near("carrinho_carga", vu - 6, vv + 9, 25, 5)
	end
	f:any("armario_aco", { "front", "left", "right" }, 0.95)
	f:any("gaiola_objetos", { "right", "left", "front" }, 0.7)
	f:furnish(rng:range(0.21, 0.27), {
		-- sala com folga: uma cela de espera ao alcance da câmara
		{ kind = "cela_fechada", on = { "left", "right", "front" }, t = 0.95, options = { text = "E-1", data = { state = "cadeira" } } },
		{ kind = "carrinho_carga", on = { "left", "right", "front" }, t = 0.8 },
		{ kind = "cilindros_gas", on = { "back", "left", "right" }, t = 0.25 },
		{ kind = "chuveiro_emergencia", on = { "front", "right", "left" }, t = 0.05 },
		{ kind = "esteira_triagem", on = { "front", "left", "right" }, t = 0.4 },
		{ kind = "gaiola_objetos", on = { "left", "front", "right" }, t = 0.3 },
		{ kind = "mesa_escritorio", on = { "front", "left", "right" }, t = 0.6 },
		{ kind = "tambores", on = { "right", "left", "front" }, t = 0.6 },
	})
	f:hang("camera_vigilancia", { "front", "right", "left" }, 0.5, 11)

	local x, z = f:xy(vu, vv + 2)
	k:light("bulb", x, z, { y = 11.6, brightness = 1.4, range = 18, color = { 220, 240, 232 } })
	f:light(k.sector.fixture, L * 0.2, P * 0.72, { range = 24, mode = rng:pick({ "on", "flicker" }) })
	f:light(k.sector.fixture, L * 0.8, P * 0.72, { range = 24 })
end

local function screening(k: Kit)
	local rng = k.rng
	local f: Frame = Frame.new(k)
	local L, P = f.L, f.P
	local arrangement = rng:int(1, 3)
	local story = rng:int(1, 3)

	-- fluxo da triagem: guichê -> esteira -> gaiola
	local belt
	if arrangement == 1 then
		belt = f:near("esteira_triagem", L * 0.5, P * 0.48, 0, 4)
	elseif arrangement == 2 then
		belt = f:near("esteira_triagem", L * 0.42, P * 0.5, 90, 4)
	end
	belt = belt or f:any("esteira_triagem", { "back", "left", "right", "front" }, 0.7)
	local cage = f:any("gaiola_objetos", { "back", "right", "left" }, 0.1, { data = { packed = story == 1 } })
	local booth = f:any("guiche_triagem", { if arrangement == 3 then "right" else "back", "left", "right", "front" }, 0.9)
	local hidden = f:hide({ "left", "right", "front", "back" }, if rng:chance(0.5) then 0.05 else 0.95)
	if not hidden then
		local suits = f:any("cabide_trajes", { "front", "left", "right", "back" }, 0.5)
		k:spotOn(suits, "hide", 0, 0, { dy = 0 })
	else
		f:any("cabide_trajes", { "right", "left", "front" }, 0.4, { data = { missing = story == 2 } })
	end

	local base = belt or cage or booth
	k:spotOn(belt or booth, "paper", if belt then 2.6 else 1.2, -0.4)
	k:spotOn(booth or cage or belt, "paper", if booth then -1.2 else 0.6, -0.4)
	k:spotOn(cage or base, "loot", -1.4, -0.2)
	k:spotOn(belt or cage, "loot", if belt then -2.6 else 1.4, 0)
	if belt and rng:chance(0.5) then
		k:spotOn(belt, "loot", 0.2, 0)
	end
	if cage then
		f:label(cage, "Gaiola de pertences", 1.4, -0.75)
	else
		f:label(base, "Esteira de roletes", 0, -1)
	end
	f:any("chuveiro_emergencia", { "front", "left", "right" }, 0.95)
	f:any("balanca_clinica", { "right", "left", "back" }, 0.6)

	if story == 1 then
		-- pertences etiquetados de quem entrou; ninguém os retirou na saída
		f:any("malas_empilhadas", { "left", "right", "front" }, 0.6)
		f:near("mala", L * 0.6, P * 0.7, 20, 4)
	elseif story == 3 then
		-- fila de cadeiras; a última, afastada, virada para a parede
		for index = 0, 2 do
			f:any("cadeira", { "left", "right" }, 0.3 + index * 0.1)
		end
		f:near("cadeira", L * 0.8, P * 0.75, 0, 3)
	end
	f:furnish(rng:range(0.21, 0.27), {
		{ kind = "tambores", on = { "front", "right", "left" }, t = 0.1 },
		{ kind = "banco_madeira", on = { "left", "right", "front" }, t = 0.5 },
		{ kind = "carrinho_carga", on = { "front", "left", "right" }, t = 0.6 },
		{ kind = "gaiola_objetos", on = { "right", "left", "back", "front" }, t = 0.4 },
		{ kind = "mesa_escritorio", on = { "front", "right", "left" }, t = 0.3 },
		{ kind = "caixa_papelao", on = { "left", "back", "front", "right" }, t = 0.8 },
		{ kind = "arquivo_aco", on = { "back", "right", "front" }, t = 0.6 },
	})
	f:place("marcacao_chao", L * 0.5, P * 0.8, 0, { text = "AGUARDE SER CHAMADO" })
	f:hang("quadro_aviso", { "left", "right", "front" }, 0.5, 4)
	f:light(k.sector.fixture, L * 0.5, P * 0.35, { range = 22 })
	f:light(k.sector.fixture, L * 0.5, P * 0.8, { range = 20, brightness = 0.8, mode = rng:pick({ "on", "flicker", "dead" }) })
end

return {
	celas = cells,
	camara = chamber,
	triagem = screening,
}
