--!strict
--[[
	Distribute — dá conteúdo ao prédio mobiliado: tarefas, trancas, saídas, caso, papéis, saque e suprimentos.
	Princípio: o que é ESSENCIAL (pista, papel de tarefa, fusível, chave) nunca fica atrás de tranca; tranca guarda recompensa.
]]
local Shared = script.Parent.Parent
local Artifacts = require(Shared.Config.Artifacts)
local Facilities = require(Shared.Config.Facilities)
local Secrets = require(Shared.Config.Secrets)
local Tasks = require(Shared.Config.Tasks)
local CaseMaker = require(Shared.Content.CaseMaker)
local Documents: any = require(Shared.Content.Documents)
local TaskDocs = require(Shared.Content.TaskDocs)
local Types = require(Shared.Types)
local Rng = require(Shared.Util.Rng)

local Distribute = {}

export type Options = { tasks: { string }, ownedDocs: { [string]: boolean }, finale: boolean }
type Spot = Types.Spot

local CIRCUIT_COLORS = { "vermelho", "amarelo", "azul", "verde" }
local LORE = { 2, 4 }
local LORE_WINDOW = 9 -- sorteia entre os próximos capítulos ainda não lidos: ordem dramática sem ser trilho
local BASE_LOOT, LOOT_PER_PLAYER = 11, 2
local BASE_SUPPLIES = 4
local MAX_LOCKS = 3
local LOCK_BY_SECTOR: { [string]: { string } } = {
	contencao = { "chain", "crowbar" },
	maquinas = { "chain", "key" },
	subsolo = { "crowbar", "chain" },
	manutencao = { "crowbar", "key" },
}
local SUPPLIES = { pilhas = 5, bandagem = 3, sinalizador = 2, calco = 1.5 }
-- móveis com etiqueta de patrimônio e o nome que consta (ou não) na relação
local ITEM_NAMES: { [string]: string } = {
	mesa_escritorio = "Mesa de escritório",
	caixa_papelao = "Caixa sem descrição",
	bancada_lab = "Bancada de laboratório",
	bancada_morsa = "Bancada com morsa",
	autoclave = "Autoclave",
	mesa_instrumental = "Mesa de instrumental",
	balanca_clinica = "Balança clínica",
	estante_metal = "Estante de aço",
	arquivo_aco = "Arquivo de aço",
	mesa_formica = "Mesa de fórmica",
	bomba_vacuo = "Bomba de vácuo",
	tanque_dewar = "Vaso Dewar",
	gaiola_objetos = "Gaiola de guarda",
	esteira_triagem = "Esteira de triagem",
	carrinho_carga = "Carrinho de carga",
	ilha_lab = "Bancada central",
	capela_exaustao = "Capela de exaustão",
	cavalete_tabuas = "Cavalete",
	furadeira_coluna = "Furadeira de coluna",
	campanula_vacuo = "Campânula",
	painel_vacuo = "Painel de vácuo",
	bancada_pia = "Bancada com pia",
	estante_amostras = "Estante de amostras",
	suporte_soro = "Suporte de soro",
	cilindros_gas = "Cilindros de gás",
	mesa_cirurgica = "Mesa cirúrgica",
	cabide_trajes = "Cabideiro de trajes",
}

local function nearestName(layout: Types.Layout, spot: Spot, taken: { [string]: number }): string
	local best, distance = "Objeto de uso comum", math.huge
	-- o kit que pôs a plaquinha sabe o nome do objeto
	local tag = if spot.propId then layout.props[spot.propId].data else nil
	if type(tag) == "table" and tag.name then
		best, distance = tag.name, -1
	end
	for _, prop in layout.props do
		local name = ITEM_NAMES[prop.kind]
		if prop.roomId == spot.roomId and name then
			local d = (prop.x - spot.x) ^ 2 + (prop.z - spot.z) ^ 2
			if d < distance then
				best, distance = name, d
			end
		end
	end
	taken[best] = (taken[best] or 0) + 1
	return if taken[best] > 1 then `{best} (nº {taken[best]})` else best
end

function Distribute.run(layout: Types.Layout, _nav: any, rng: Rng.Rng, options: Options, warnings: { string }): (boolean, string?)
	local facility = Facilities[layout.facility]
	local rooms = layout.rooms
	local maxDepth = 1
	for _, room in rooms do
		maxDepth = math.max(maxDepth, room.depth)
	end

	local free: { [string]: { Spot } } = {}
	local tasksByRole: { [string]: { Spot } } = {}
	for _, spot in layout.spots do
		if spot.kind == "task" then
			local role = spot.tag or ""
			if rooms[spot.roomId].kind ~= "secret" then
				tasksByRole[role] = tasksByRole[role] or {}
				table.insert(tasksByRole[role], spot)
			end
		else
			free[spot.kind] = free[spot.kind] or {}
			table.insert(free[spot.kind], spot)
		end
	end
	for _, list in { free, tasksByRole } do
		local keys = {}
		for key in list do
			table.insert(keys, key)
		end
		table.sort(keys)
		for _, key in keys do
			rng:shuffle(list[key])
		end
	end

	local function put(category: string, ref: string, spot: Spot, data: any?)
		table.insert(layout.placements, {
			id = #layout.placements + 1,
			category = category :: any,
			ref = ref,
			spotId = spot.id,
			roomId = spot.roomId,
			data = data,
		})
	end
	-- retira o melhor ponto livre segundo a nota (maior ganha); nil se nenhum serve
	local function take(kinds: { string }, score: (spot: Spot, room: Types.Room) -> number?): Spot?
		local bestList, bestIndex, bestScore = nil :: { Spot }?, 0, -math.huge
		for _, kind in kinds do
			for index, spot in free[kind] or {} do
				local value = score(spot, rooms[spot.roomId])
				if value and value > bestScore then
					bestList, bestIndex, bestScore = free[kind], index, value
				end
			end
		end
		return if bestList then table.remove(bestList, bestIndex) else nil
	end

	-- ===== tarefas =====
	local taskRooms: { [number]: boolean } = {}
	for _, id in options.tasks do
		local points, used = {}, {} :: { [number]: boolean }
		for _, role in Tasks[id].roles do
			local list = tasksByRole[role.role] or {}
			local got = 0
			for pass = 1, 2 do -- 1ª volta: salas diferentes; 2ª: repete sala só se a tarefa permitir
				for index = #list, 1, -1 do
					local spot = list[index]
					if got < role.count and (not used[spot.roomId] or (pass == 2 and not role.distinctRooms)) then
						table.insert(points, { role = role.role, spotId = spot.id, roomId = spot.roomId })
						used[spot.roomId] = true
						taskRooms[spot.roomId] = true
						table.remove(list, index)
						got += 1
					end
				end
			end
			if got < role.count then
				return false, `tarefa {id}: faltam pontos "{role.role}"`
			end
		end
		local data: any = {}
		if id == "energia" then
			data = { fuses = 2, window = 20 }
		elseif id == "transmissao" then
			data = { period = 45 }
		elseif id == "valvulas" then
			local colors = rng:shuffle(table.clone(CIRCUIT_COLORS))
			colors[4] = nil
			data = { colors = colors, order = rng:shuffle(table.clone(colors)) }
			for index, point in points do
				local propId = layout.spots[point.spotId].propId
				if propId then
					layout.props[propId].data = { color = colors[index] }
				end
			end
		elseif id == "relogios" then
			data = {} -- a hora certa só existe depois do caso; ver abaixo
		elseif id == "amostra" then
			data = { artifact = rng:pick({ "pedra_morna", "vela_escura", "pote_silencio", "relogio_atrasado", "fita_ontem" }) }
		elseif id == "inventario" then
			local items, taken = {}, {}
			for _, point in points do
				table.insert(
					items,
					{ tag = string.format("NON-%04d", rng:int(1100, 9890)), name = nearestName(layout, layout.spots[point.spotId], taken) }
				)
			end
			data = { items = items, wrong = rng:int(1, #items) }
		end
		table.insert(layout.tasks, { id = id, points = points, data = data })
	end

	-- ===== trancas: só salas sem saída para outro lugar e sem nada essencial =====
	local locked: { [number]: boolean } = {}
	local powered = table.find(options.tasks, "energia") ~= nil
	local candidates = {}
	for id, room in rooms do
		if
			room.kind == "room"
			and #room.doors == 1
			and room.depth >= 2
			and not taskRooms[id]
			and room.sector ~= "saida"
			and room.sector ~= "entrada"
		then
			if layout.doors[room.doors[1]].kind ~= "open" then
				table.insert(candidates, id)
			end
		end
	end
	rng:shuffle(candidates)
	local keyDoors: { Types.Door } = {}
	for index = 1, math.min(#candidates, rng:int(1, MAX_LOCKS)) do
		local id = candidates[index]
		local door = layout.doors[rooms[id].doors[1]]
		local kinds = LOCK_BY_SECTOR[rooms[id].sector] or { "key", "crowbar" }
		local lock = if index == 1 then "key" elseif powered and rng:chance(0.4) then "power" else rng:pick(kinds)
		door.lock = lock :: any
		if lock == "key" then
			door.keyId = "sala" .. rooms[id].number
			table.insert(keyDoors, door)
		end
		locked[id] = true
	end
	local function open(room: Types.Room): boolean
		return not locked[room.id] and room.kind ~= "secret"
	end

	-- ===== caso =====
	local present: { string } = {}
	for _, room in rooms do
		if room.kind == "room" and room.sector ~= "saida" and room.sector ~= "entrada" and not table.find(present, room.sector) then
			table.insert(present, room.sector)
		end
	end
	table.sort(present)
	layout.case = CaseMaker.make(rng:fork("caso"), layout.facility, present, facility.creatures)

	for _, plan in layout.tasks do
		if plan.id == "relogios" then
			local target = layout.case.time
			local wrong = {}
			while #wrong < 3 do
				local hour = string.format("%02d:%02d", rng:int(0, 23), rng:int(0, 11) * 5 + rng:int(0, 4))
				if hour ~= target and not table.find(wrong, hour) then
					table.insert(wrong, hour)
				end
			end
			plan.data = { target = target, start = table.clone(wrong), options = rng:shuffle({ target, wrong[1], wrong[2], wrong[3] }) }
			for index, point in plan.points do
				local propId = layout.spots[point.spotId].propId
				if propId then
					layout.props[propId].data = { hora = wrong[index] }
				end
			end
		end
	end

	local papersIn: { [number]: number } = {}
	local function paper(minDepth: number, maxDepthWanted: number, avoid: { [number]: boolean }?): Spot?
		local spot = take({ "paper" }, function(_spot, room)
			if not open(room) or (avoid and avoid[room.id]) then
				return nil
			end
			local d = room.depth / maxDepth
			local off = math.max(0, minDepth - d, d - maxDepthWanted)
			return -(papersIn[room.id] or 0) * 3 - off * 4 + rng:next()
		end)
		if spot then
			papersIn[spot.roomId] = (papersIn[spot.roomId] or 0) + 1
		end
		return spot
	end
	for index, evidence in layout.case.evidence do
		-- a primeira pista está perto da entrada: a investigação começa logo
		local spot = if index == 1 then paper(0, 0.35) else paper(0.1, 1)
		if not spot then
			return false, "sem lugar para as evidências"
		end
		put("evidence", evidence.id, spot)
	end
	for _, plan in layout.tasks do
		local document = TaskDocs.make(plan.id, plan, rng:fork("papel" .. plan.id), layout.case)
		if document then
			local own = {}
			for _, point in plan.points do
				own[point.roomId] = true
			end
			local spot = paper(0.1, 0.8, own) or paper(0, 1)
			if not spot then
				return false, "sem lugar para o papel da tarefa " .. plan.id
			end
			put("evidence", "task_" .. plan.id, spot, { document = document })
		end
	end

	-- ===== história =====
	local secretDocs: { [string]: boolean } = {}
	for _, secret in Secrets do
		secretDocs[secret.doc] = true
	end
	local pending = {}
	for id, document in Documents do
		if not options.ownedDocs[id] and not secretDocs[id] and (not document.facility or document.facility == layout.facility) then
			table.insert(pending, document)
		end
	end
	table.sort(pending, function(a, b)
		return if a.order ~= b.order then a.order < b.order else a.id < b.id
	end)
	for _ = 1, rng:int(LORE[1], LORE[2]) do
		if #pending == 0 then
			break
		end
		local document = table.remove(pending, rng:int(1, math.min(LORE_WINDOW, #pending))) :: any
		local spot = take({ "paper" }, function(_spot, room)
			if room.kind == "secret" then
				return nil
			end
			local fits = document.sectors and table.find(document.sectors, room.sector) ~= nil
			return (if fits then 6 else 0) - (papersIn[room.id] or 0) * 2 + rng:next()
		end)
		if spot then
			papersIn[spot.roomId] = (papersIn[spot.roomId] or 0) + 1
			put("lore", document.id, spot)
		end
	end

	-- ===== normas: a nº 1 na entrada; as outras espalhadas =====
	local numbers = rng:shuffle({ 2, 3, 4, 5, 6, 7, 8, 9 })
	local first = take({ "poster" }, function(_spot, room)
		return if room.id == layout.entranceRoomId then 1 else nil
	end)
	if first then
		put("rule", "rule_1", first)
	end
	for _ = 1, rng:int(2, 3) do
		local spot = take({ "poster" }, function(_spot, room)
			return if open(room) then rng:next() else nil
		end)
		if spot then
			put("rule", "rule_" .. table.remove(numbers) :: number, spot)
		end
	end

	-- ===== peças essenciais =====
	local function essential(category: string, ref: string, data: any?, avoid: { [number]: boolean }?): Types.Placement?
		local spot = take({ "supply", "loot" }, function(spot, room)
			if not open(room) or (avoid and avoid[room.id]) then
				return nil
			end
			return (if spot.kind == "supply" then 1 else 0) + rng:next() * 2
		end)
		if not spot then
			return nil
		end
		if avoid then
			avoid[spot.roomId] = true
		end
		put(category, ref, spot, data)
		return layout.placements[#layout.placements]
	end
	if powered then
		local rooms2 = {}
		for _ = 1, 2 do
			if not essential("fuse", "fusivel", nil, rooms2) then
				return false, "sem lugar para fusível"
			end
		end
	end
	for _, door in keyDoors do
		if not essential("key", "chave_porta", { doorId = door.id, keyId = door.keyId }) then
			return false, "sem lugar para chave"
		end
	end
	for _, exit in layout.exits do
		if exit.id == "doca" and not essential("key", "chave_ambulancia", { exit = "doca" }, { [exit.roomId] = true }) then
			return false, "sem lugar para a chave da ambulância"
		end
		exit.data.finale = options.finale and exit.official
	end

	-- ===== sala secreta =====
	if layout.secret then
		local config = Secrets[layout.secret.id]
		local roomId = layout.secret.roomId
		local spot = take({ "paper" }, function(_spot, room)
			return if room.id == roomId then 1 else nil
		end)
		if spot and Documents[config.doc] then
			put("lore", config.doc, spot)
		end
		local pedestal = take({ "artifact" }, function(_spot, room)
			return if room.id == roomId then 1 else nil
		end)
		if pedestal then
			if config.fragment then
				put("fragment", "fragmento_" .. config.fragment, pedestal)
			else
				put("artifact", rng:pick({ "boneca_ramal", "chave_nenhuma", "fita_ontem" }), pedestal)
			end
		end
	end

	-- ===== peças anômalas: longe da entrada, ou como prêmio de sala trancada =====
	local anomalous, valuables = {}, {}
	local ids = {}
	for id in Artifacts do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in ids do
		local kind = Artifacts[id].kind
		if kind == "anomalous" then
			table.insert(anomalous, id)
		elseif kind == "valuable" then
			table.insert(valuables, id)
		end
	end
	rng:shuffle(anomalous)
	for _ = 1, rng:int(1, 2) do
		local id = table.remove(anomalous) :: string
		local spot = take(if Artifacts[id].big then { "bigloot" } else { "artifact", "loot" }, function(spot, room)
			if room.kind == "secret" then
				return nil
			end
			return room.depth / maxDepth * 2
				+ (if spot.kind == "artifact" then 3 else 0)
				+ (if locked[room.id] then 1.5 else 0)
				+ rng:next()
		end)
		if spot then
			put("artifact", id, spot)
		end
	end

	-- ===== acervo: o que é do setor, e o melhor mais fundo =====
	local perRoom: { [number]: number } = {}
	local seen: { [string]: number } = {}
	for _ = 1, BASE_LOOT + LOOT_PER_PLAYER * layout.players do
		local spot = take({ "loot", "bigloot" }, function(_spot, room)
			if room.kind == "secret" then
				return nil
			end
			return -(perRoom[room.id] or 0) * 1.5 + (if locked[room.id] then 1.2 else 0) + rng:next()
		end)
		if not spot then
			break
		end
		local room = rooms[spot.roomId]
		local depth = room.depth / maxDepth
		local weights: { [string]: number } = {}
		for _, id in valuables do
			local item = Artifacts[id]
			if item.big == (spot.kind == "bigloot") then
				local fit = if not item.sectors then 1 elseif table.find(item.sectors, room.sector) then 5 else 0.25
				-- raso prefere o barato; fundo prefere o caro
				local worth = item.value / 60
				weights[id] = fit * math.exp(-((worth - depth) ^ 2) * 2) / (1 + (seen[id] or 0) * 2)
			end
		end
		local id = rng:weighted(weights)
		if id then
			seen[id] = (seen[id] or 0) + 1
			perRoom[room.id] = (perRoom[room.id] or 0) + 1
			put("valuable", id, spot)
		end
	end

	-- ===== suprimentos =====
	for _ = 1, BASE_SUPPLIES + math.ceil(layout.players / 2) do
		local spot = take({ "supply" }, function(_spot, room)
			return if room.kind == "secret" then nil else rng:next()
		end)
		if not spot then
			table.insert(warnings, "poucos pontos de suprimento")
			break
		end
		put("supply", rng:weighted(SUPPLIES) :: string, spot)
	end
	return true, nil
end

return Distribute
