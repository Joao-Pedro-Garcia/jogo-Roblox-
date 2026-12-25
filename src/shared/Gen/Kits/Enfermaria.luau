--!strict
-- Ala médica: leitos, consultório, procedimentos e farmácia.
local KitModule = require(script.Parent.Parent.Kit)
local Types = require(script.Parent.Parent.Parent.Types)
local Entrada = require(script.Parent.Entrada)

type Kit = KitModule.Kit
type Frame = Entrada.Frame
type Prop = Types.Prop
local Frame = Entrada.Frame

local BED_PITCH = 6.6 -- leito + criado-mudo + passagem de quem cuida
local UNDER_BED = 0.1

-- `states`: como cada leito foi deixado ("desfeito" | "esticado" | "nu" | "coberto")
local function bedRow(f: Frame, rel: string, count: number, states: { string }, offset: number): { Prop }
	local beds: { Prop } = {}
	local length = f:span(rel)
	local pitch = math.max(BED_PITCH, (length - 2) / count)
	for index = 1, count do
		local at = 2.6 + (index - 1) * pitch
		if at > length - 1.8 then
			break
		end
		local bed = f:wallAt("leito_ferro", rel, at, { data = { state = states[(offset + index - 1) % #states + 1] } })
		if bed then
			table.insert(beds, bed)
			f.k:spotOn(bed, "bed", 0, 0)
			if at + 2.7 < length - 1 then
				f:wallAt("criado_mudo", rel, at + 2.7)
			end
		end
	end
	return beds
end

local function beds(k: Kit)
	local rng = k.rng
	local f: Frame = Frame.new(k)
	local L, P = f.L, f.P
	local arrangement = rng:int(1, 3)
	local story = rng:int(1, 4)
	-- 1: seis desfeitos e um impecável · 2: todos esticados, menos um · 3: colchões nus · 4: alguém coberto atrás do biombo
	local common = ({ "desfeito", "esticado", "nu", "desfeito" })[story]
	local odd = ({ "esticado", "desfeito", "esticado", "coberto" })[story]
	local states = { common, common, common, common, common, common, common, common, common, common, common, common }
	states[rng:int(2, 4)] = odd

	local perRow = math.floor((L - 1) / BED_PITCH)
	local all = bedRow(f, "back", if arrangement == 3 then perRow - 1 else perRow, states, 0)
	if arrangement == 1 then
		for _, bed in bedRow(f, "front", if L * P > 1000 then perRow else math.ceil(perRow / 2), states, 6) do
			table.insert(all, bed)
		end
	elseif arrangement == 2 then
		local rel = if rng:chance(0.5) then "left" else "right"
		for _, bed in bedRow(f, rel, 4, states, 7) do
			table.insert(all, bed)
		end
	end
	-- mínimo garantido mesmo com porta no meio da fileira
	for _, rel in { "front", "left", "right", "back" } do
		if #all >= 3 then
			break
		end
		for _, bed in bedRow(f, rel, 3, states, 0) do
			table.insert(all, bed)
		end
	end

	-- posto de enfermagem: de onde se veem todos os leitos
	local lockers = { "left", "right", "front" }
	local hideOk = f:hide(lockers, if rng:chance(0.5) then 0.05 else 0.95)
	local cabinet = f:any("armario_remedios", { "right", "left", "front" }, 0.6)
	k:spotOn(cabinet, "supply", 0, -0.2)
	local desk
	if arrangement == 1 then
		desk = f:any("mesa_escritorio", { "right", "left" }, 0.5)
	elseif arrangement == 2 then
		desk = f:near("mesa_escritorio", L * 0.5, P * 0.68, 180, 5)
	else
		desk = f:near("mesa_escritorio", L * 0.5, P * 0.7, 180, 6)
	end
	desk = desk or f:any("mesa_escritorio", { "left", "right", "front", "back" }, 0.5)
	if desk then
		k:spotOn(desk, "paper", 0.4, -0.3)
		k:on(desk, "prontuario", -1.4, 0.2, rng:int(-25, 25))
		k:on(desk, "luminaria_mesa", 2, 0.4, 150)
		local du, dv = f:at(desk)
		if arrangement ~= 1 then
			f:place("cadeira_giratoria", du, dv + 2.7, 180, { gap = 0.3 })
		end
	end

	for index, bed in all do
		if index % 2 == 1 and index < 8 then
			k:on(bed, "prontuario", 0.8, -2.4, rng:int(-40, 40))
		end
	end
	if not desk then
		k:spotOn(all[1], "paper", 0.6, -1.8)
	end
	if not cabinet then
		k:spotOn(all[1], "supply", -0.8, 1)
	end
	k:spotOn(all[2], "loot", 0.7, -1.6)
	if rng:chance(0.5) then
		k:spotOn(all[3], "loot", -0.7, -1.4)
	end
	if not hideOk or rng:chance(0.5) then
		k:spotOn(all[#all], "hide", 0, 0, { dy = UNDER_BED })
	end

	if story == 1 or story == 3 then
		-- cadeiras de rodas reunidas em volta do leito impecável, como numa visita
		f:near("cadeira_rodas", L * 0.42, P * 0.5, 180, 5)
		f:near("cadeira_rodas", L * 0.58, P * 0.5, 180, 5)
	elseif story == 4 then
		f:near("biombo", L * 0.4, P * 0.45, 0, 6)
		f:near("suporte_soro", L * 0.4 + 3, P * 0.45, 0, 6, { gap = 1.2 })
	else
		f:near("maca_rodas", L * 0.5, P * 0.5, 90, 6)
	end
	if arrangement == 3 then
		-- enfermaria dividida: biombos criam dois ambientes
		f:near("biombo", L * 0.25, P * 0.55, 90, 5)
		f:near("biombo", L * 0.75, P * 0.55, 90, 5)
		bedRow(f, "front", 2, states, 3)
	end
	f:any("pia_clinica", { "front", "left", "right" }, 0.7)
	f:any("suporte_soro", { "back", "front" }, 0.5)
	f:furnish(rng:range(0.2, 0.27), {
		{ kind = "mesa_instrumental", at = { L * 0.7, P * 0.55 } },
		{ kind = "armario_remedios", on = { "front", "left", "right" }, t = 0.3 },
		{ kind = "maca_rodas", at = { L * 0.3, P * 0.5 }, turn = 90, reach = 7 },
		{ kind = "biombo", on = { "left", "right", "front" }, t = 0.8 },
		{ kind = "cadeira_rodas", on = { "front", "left", "right" }, t = 0.1 },
		{ kind = "leito_ferro", on = { "front", "left", "right" }, t = 0.5, options = { data = { state = "nu" } } },
	})
	f:hang("quadro_anatomia", { "left", "right" }, 0.5, 4)
	f:hang("relogio_parede", { "front", "left", "right" }, 0.5, 9)

	local columns = if L > 32 then 3 else 2
	for index = 1, columns do
		f:light(k.sector.fixture, L * (index - 0.5) / columns, P * 0.5, {
			range = 24,
			mode = if index == columns then rng:pick({ "flicker", "dead", "on" }) else "on",
		})
	end
	if odd == "coberto" or story == 1 then
		f:light("bulb", L * 0.35, 5, { y = 9, brightness = 0.6, range = 12, color = { 255, 226, 176 } })
	end
end

local function office(k: Kit)
	local rng = k.rng
	local f: Frame = Frame.new(k)
	local L, P = f.L, f.P
	local arrangement = rng:int(1, 3)
	local story = rng:int(1, 4)

	-- mesa do médico: 1 de frente para a porta · 2 de lado, sob o negatoscópio · 3 encostada na parede de destaque
	local desk, du, dv, look
	if arrangement == 1 then
		desk, look = f:near("mesa_escritorio", L * 0.42, 5.6, 0, 4), 0
	elseif arrangement == 2 then
		desk, look = f:near("mesa_escritorio", 5.4, P * 0.42, 90, 4), 90
	else
		desk, look = f:any("mesa_escritorio", { "back", "left", "right" }, 0.35), 0
	end
	if not desk then
		desk, look = f:any("mesa_escritorio", { "back", "left", "right", "front" }, 0.5), 0
	end
	if desk then
		du, dv = f:at(desk)
		local fu, fv = math.sin(math.rad(look)), math.cos(math.rad(look))
		-- história 1: a cadeira do paciente está virada para a parede
		local patientTurn = if story == 1 then look else look + 180
		if arrangement ~= 3 then
			f:place("cadeira_giratoria", du - fu * 2.6, dv - fv * 2.6, look, { gap = 0.3 })
			f:place("cadeira", du + fu * 2.7, dv + fv * 2.7, patientTurn + rng:int(-12, 12), { gap = 0.4 })
			if story == 2 then
				-- três cadeiras de paciente: ele vinha acompanhado
				f:place("cadeira", du + fu * 2.7 + fv * 2.2, dv + fv * 2.7 - fu * 2.2, look + 170, { gap = 0.3 })
			end
		end
		k:spotOn(desk, "paper", -0.7, -0.4)
		k:spotOn(desk, "paper", 1.1, 0.2)
		k:spotOn(desk, "loot", 2, -0.5)
		k:on(desk, "luminaria_mesa", -2, 0.5, 170)
		k:on(desk, "telefone", 1.9, 0.7, rng:int(-20, 20))
	end

	f:hide({ "left", "right", "front", "back" }, if rng:chance(0.5) then 0.95 else 0.05)
	local exam = f:any("mesa_exame", { if arrangement == 2 then "right" else "left", "right", "back", "left", "front" }, 0.5)
	local cabinet = f:any("armario_remedios", { "back", "right", "left", "front" }, 0.85)
	k:spotOn(cabinet or exam, "loot", 0.3, 0)
	if exam then
		local eu, ev = f:at(exam)
		if story == 3 then
			-- biombo fechado em volta da mesa de exame: a consulta não terminou
			f:near("biombo", eu + (if eu < L / 2 then 4.6 else -4.6), ev, 90, 3, { gap = 1 })
		end
	end
	f:hang("relogio_parede", { "back", "front", "left", "right" }, 0.5, 8.4)
	local clock = nil
	for index = #k.layout.props, 1, -1 do
		if k.layout.props[index].kind == "relogio_parede" then
			clock = k.layout.props[index]
			break
		end
	end
	k:spotOn(clock, "task", 0, 0, { tag = "clock", dy = 0.85 })
	f:any("balanca_clinica", { "right", "left", "front", "back" }, 0.3)
	f:any("pia_clinica", { "front", "right", "left", "back" }, 0.7)
	f:hang("negatoscopio", { "left", "back", "right" }, 0.5, 4.4)
	f:hang("quadro_anatomia", { "right", "left", "front" }, 0.4, 3.6)
	if story == 4 then
		-- o paciente chegou em cadeira de rodas e saiu andando: ela ficou de frente para o canto
		f:near("cadeira_rodas", L - 3, P * 0.5, 200, 5)
	end
	f:furnish(rng:range(0.2, 0.26), {
		{ kind = "arquivo_aco", on = { "back", "left", "right" }, t = 0.1 },
		{ kind = "banco_madeira", on = { "front", "left", "right" }, t = 0.3 },
		{ kind = "biombo", on = { "left", "right", "front" }, t = 0.8 },
		{ kind = "estante_metal", on = { "front", "right", "back", "left" }, t = 0.6 },
		{ kind = "mesa_instrumental", on = { "left", "right", "back" }, t = 0.35 },
		{ kind = "maca_rodas", on = { "right", "left", "front" }, t = 0.6 },
		{ kind = "arquivo_aco", on = { "back", "left", "right", "front" }, t = 0.2 },
		{ kind = "armario_remedios", on = { "front", "right", "left" }, t = 0.9 },
		{ kind = "suporte_soro", on = { "left", "right", "back", "front" }, t = 0.6 },
	})
	f:light(k.sector.fixture, L / 2, P / 2, { range = 22, mode = rng:pick({ "on", "on", "flicker" }) })
	if desk then
		f:light("bulb", du :: number, dv :: number, { y = 8.6, brightness = 0.7, range = 13, color = { 255, 222, 168 } })
	end
end

local function surgery(k: Kit)
	local rng = k.rng
	local f: Frame = Frame.new(k)
	local L, P = f.L, f.P
	local arrangement = rng:int(1, 3)
	local story = rng:int(1, 4)
	local turn = ({ 0, 90, 35 })[arrangement]
	local cu, cv = L * ({ 0.5, 0.5, 0.44 })[arrangement], P * ({ 0.46, 0.42, 0.46 })[arrangement]

	local operating = f:near("mesa_cirurgica", cu, cv, turn, 5, { data = { state = if story == 2 then "coberto" else "limpa" } })
	if operating then
		cu, cv = f:at(operating)
		k:spotOn(operating, "bed", 0, 0)
	end
	-- foco no forro, exatamente sobre a mesa
	local x, z = f:xy(cu, cv)
	k:place("foco_cirurgico", x, z, f:turned(turn), { y = k.H - k:def("foco_cirurgico").h })
	k:light("bulb", x, z, { y = k.H - k:def("foco_cirurgico").h - 0.4, brightness = 1.5, range = 20, color = { 236, 244, 236 } })

	local tray = f:near("mesa_instrumental", cu + 5, cv + 1, 90, 4, { gap = 1.6 })
	if tray then
		local spot = f:label(tray, "Mesa de instrumentos", 1, 0.6)
		assert(spot)
	end
	f:near("suporte_soro", cu - 3.6, cv - 2.4, 0, 3, { gap = 1 })

	local cabinet = f:any("armario_remedios", { "back", "left", "right" }, 0.2)
	local second = f:any("armario_remedios", { "back", "right", "left" }, 0.36)
	local sterile = f:any("autoclave", { "back", "right", "left" }, 0.85)
	f:any("pia_clinica", { "back", "left", "right" }, 0.65)
	local bench = f:any("balcao_farmacia", { "left", "right", "back", "front" }, 0.4)
	k:spotOn(cabinet or second, "supply", 0, -0.1)
	k:spotOn(bench, "paper", 1.6, -0.3)
	k:spotOn(bench, "loot", -1.6, -0.2)
	k:spotOn(second or cabinet, "loot", 0.4, 0)
	if not tray then
		f:label(bench or sterile, "Bancada de instrumentos", 0, 0.7)
	end
	k:on(bench, "frascos", 0.2, 0.5, 0)

	if story == 1 then
		-- banquetas em semicírculo: a cirurgia tinha plateia
		for index = -1, 2 do
			local angle = math.rad(index * 34 - 17)
			f:near("banqueta", cu + math.sin(angle) * 8, cv + math.cos(angle) * 8, 0, 2, { gap = 0.6 })
		end
	elseif story == 2 then
		f:near("biombo", cu, cv + 7.5, 0, 3, { gap = 1.8 })
	elseif story == 3 then
		-- a maca entrou, encostou na mesa e nunca foi embora
		f:near("maca_rodas", cu + 3.6, cv + 6, turn, 5, { gap = 1.8, data = { state = "coberto" } })
	else
		f:near("cadeira_rodas", cu, cv + 8, 180, 4)
		f:near("biombo", cu - 6, cv + 5, 60, 4)
	end
	f:hang("negatoscopio", { "right", "left" }, 0.5, 4.4)
	f:hang("relogio_parede", { "back", "left", "right" }, 0.5, 9)
	f:furnish(rng:range(0.2, 0.25), {
		{ kind = "balcao_farmacia", on = { "right", "left", "front" }, t = 0.6 },
		{ kind = "maca_rodas", on = { "front", "right", "left" }, t = 0.2 },
		{ kind = "autoclave", on = { "back", "left", "right" }, t = 0.5 },
		{ kind = "biombo", on = { "front", "left", "right" }, t = 0.75 },
		{ kind = "prateleira_frascos", on = { "left", "right", "front" }, t = 0.85 },
		{ kind = "banco_madeira", on = { "front", "right", "left" }, t = 0.6 },
		{ kind = "mesa_exame", on = { "right", "left", "front" }, t = 0.25 },
		{ kind = "mesa_instrumental", on = { "left", "right", "front" }, t = 0.1 },
	})
	f:light(k.sector.fixture, L * 0.22, P * 0.75, { range = 18, brightness = 0.7, mode = rng:pick({ "on", "flicker", "dead" }) })
	f:light(k.sector.fixture, L * 0.78, P * 0.75, { range = 18, brightness = 0.7 })
end

local function pharmacy(k: Kit)
	local rng = k.rng
	local f: Frame = Frame.new(k)
	local L, P = f.L, f.P
	local arrangement = rng:int(1, 3)
	local story = rng:int(1, 3)
	-- história: 1 uma prateleira inteira de um só remédio · 2 tudo no lugar, um vão no meio · 3 frascos caídos
	local fill = ({ "iguais", "vao", "caidos" })[story]

	-- balcão de entrega: 1 atravessado diante das prateleiras · 2 encostado de lado · 3 em L com o canto
	local counter
	if arrangement == 1 and P >= 18 then
		counter = f:near("balcao_farmacia", L * 0.36, 6.2, 0, 3)
	elseif arrangement == 3 then
		counter = f:near("balcao_farmacia", L * 0.6, 7, 90, 4)
	end
	counter = counter or f:any("balcao_farmacia", { "left", "right", "front" }, 0.6)

	local shelves: { Prop } = {}
	local wanted = if L * P > 400 then 6 elseif L * P > 300 then 5 else 4
	for index, rel in { "back", "back", "right", "left", "front", "right", "back" } do
		if #shelves < wanted then
			local shelf = f:wall("prateleira_frascos", rel, ({ 0.05, 0.95, 0.4, 0.4, 0.9, 0.9, 0.5 })[index], { data = { fill = fill } })
			if shelf then
				table.insert(shelves, shelf)
			end
		end
	end
	if #shelves == 0 then
		local shelf = f:any("prateleira_frascos", { "left", "right", "back", "front" }, 0.5, { data = { fill = fill } })
		if shelf then
			table.insert(shelves, shelf)
		end
	end
	f:any("geladeira_vacinas", { "right", "left", "back", "front" }, 0.7)
	local first = shelves[1]
	local other = shelves[2] or counter or first
	k:spotOn(first, "supply", -1, 0)
	k:spotOn(first, "supply", 1, 0)
	k:spotOn(other, "supply", 0.2, 0)
	k:spotOn(shelves[3], "supply", 0, 0)
	k:spotOn(counter or other, "loot", if counter then 2 else -1.2, 0)
	k:spotOn(counter or first, "paper", if counter then -0.4 else 0, -0.2)
	k:on(counter, "frascos", -2.2, 0.3, rng:int(0, 60))
	k:on(counter, "balanca_precisao", 0.9, 0.4, 0)
	f:furnish(rng:range(0.21, 0.27), {
		{ kind = "caixa_papelao", on = { "front", "right", "left" }, t = 0.05 },
		{ kind = "armario_remedios", on = { "left", "right", "front" }, t = 0.2 },
		{ kind = "caixa_papelao", on = { "front", "right", "left" }, t = 0.15 },
		{ kind = "prateleira_frascos", at = { L * 0.5, P * 0.62 }, turn = 90, options = { data = { fill = fill } } },
		{ kind = "mesa_escritorio", on = { "front", "left", "right" }, t = 0.7 },
		{ kind = "armario_remedios", on = { "right", "left", "front", "back" }, t = 0.6 },
		{ kind = "arquivo_aco", on = { "front", "left", "right" }, t = 0.9 },
	})
	if story == 3 then
		f:near("cadeira", L * 0.5, P * 0.5, rng:int(0, 359), 4, { gap = 2.4 })
	end
	f:hang("quadro_aviso", { "left", "right", "front" }, 0.8, 4)
	f:light(k.sector.fixture, L / 2, P * 0.45, { range = 20, mode = rng:pick({ "on", "flicker" }) })
end

return {
	leitos = beds,
	consultorio = office,
	cirurgia = surgery,
	farmacia = pharmacy,
}
