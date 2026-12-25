--!strict
--[[
	Validate — a última palavra antes de um mapa ir para os jogadores. Não confia em nenhuma etapa anterior: mede de novo.
	  check(layout, nav) -> (aprovado, { problemas })
]]
local Shared = script.Parent.Parent
local Balance = require(Shared.Config.Balance)
local Exits = require(Shared.Config.Exits)
local RoomTypes = require(Shared.Config.RoomTypes)
local Types = require(Shared.Types)

local Validate = {}
local MIN_ROOMS, MAX_ROOMS = 18, 46 -- salas de verdade, sem contar trechos de corredor
local MIN_EXIT_DEPTH = 3
local REACH = 7 -- distância horizontal máxima entre o ponto e o chão de onde se mexe nele
local GROUND = 2.8 -- pontos que são o próprio chão
local GROUND_KINDS = { corner = true, spawn = true, bigloot = true }
local IGNORE = { vantage = true, gauge = true, poster = true } -- só precisam ser vistos

function Validate.check(layout: Types.Layout, nav: any): (boolean, { string })
	local problems: { string } = {}
	local function bad(text: string)
		if #problems < 12 then
			table.insert(problems, text)
		end
	end
	local rooms, doors = layout.rooms, layout.doors

	-- grade: cada ladrilho de sala pertence só a ela
	local real = 0
	for id, room in rooms do
		if room.id ~= id then
			bad(`sala {id} com id trocado`)
		end
		if room.kind == "room" then
			real += 1
		end
		for x = room.rect.x0, room.rect.x1 do
			for z = room.rect.z0, room.rect.z1 do
				if layout.grid[(x - 1) * layout.depth + z] ~= id then
					bad(`salas sobrepostas em {room.typeId}`)
					return false, problems
				end
			end
		end
		if #room.doors == 0 then
			bad(`{room.typeId} sem porta`)
		end
		local reach = nav.reach[id]
		if not reach or reach.reached == 0 then
			bad(`{room.typeId} inacessível`)
		elseif room.kind ~= "secret" and reach.reached < reach.free * 0.6 then
			bad(`{room.typeId}: {math.floor(100 * reach.reached / reach.free)}% do chão alcançável`)
		end
	end
	if real < MIN_ROOMS or real > MAX_ROOMS then
		bad(`{real} salas, fora do esperado`)
	end

	-- portas: na divisa entre exatamente as duas salas que dizem ligar, com chão dos dois lados
	local tile = Balance.TILE
	for id, door in doors do
		local ax, az = if door.axis == "x" then 0 else -1, if door.axis == "x" then -1 else 0
		local one = nav:roomAt(door.x + ax * tile / 2, door.z + az * tile / 2)
		local two = nav:roomAt(door.x - ax * tile / 2, door.z - az * tile / 2)
		if not ((one == door.a and two == door.b) or (one == door.b and two == door.a)) then
			bad(`porta {id} dá para parede ({rooms[door.a].typeId} / {rooms[door.b].typeId})`)
		end
	end
	if #doors < #rooms then
		bad("nenhuma rota alternativa")
	end

	-- pontos ao alcance e pontos prometidos
	local counts: { [number]: { [string]: number } } = {}
	for _, spot in layout.spots do
		local c = counts[spot.roomId] or {}
		counts[spot.roomId] = c
		c[spot.kind] = (c[spot.kind] or 0) + 1
		if spot.tag then
			local key = spot.kind .. ":" .. spot.tag
			c[key] = (c[key] or 0) + 1
		end
		if not IGNORE[spot.kind] then
			local x = nav:nearestWalkable(spot.x, spot.z, if GROUND_KINDS[spot.kind] then GROUND else REACH)
			if not x then
				bad(`{rooms[spot.roomId].typeId}: ponto {spot.kind}{if spot.tag then ":" .. spot.tag else ""} fora de alcance`)
			end
		end
	end
	for id, room in rooms do
		for need, amount in RoomTypes[room.typeId].provides do
			if ((counts[id] or {})[need] or 0) < amount then
				bad(`{room.typeId}: faltou {need}`)
			end
		end
	end

	-- chave e fechadura: equipe SEM ferramenta nenhuma, andando e pegando o que encontra
	local reached: { [number]: boolean } = {}
	local keys: { [string]: boolean } = {}
	local items: { [number]: { Types.Placement } } = {}
	for _, placement in layout.placements do
		items[placement.roomId] = items[placement.roomId] or {}
		table.insert(items[placement.roomId], placement)
	end
	local grew = true
	reached[layout.entranceRoomId] = true
	while grew do
		grew = false
		for _, door in doors do
			if reached[door.a] ~= reached[door.b] then
				local passes = door.kind ~= "hidden" and (not door.lock or (door.lock == "key" and door.keyId ~= nil and keys[door.keyId]))
				if passes then
					reached[door.a], reached[door.b] = true, true
					grew = true
				end
			end
		end
		for id in reached do
			for _, placement in items[id] or {} do
				local key = if placement.category == "key" then placement.data and placement.data.keyId or placement.ref else nil
				if key and not keys[key] then
					keys[key] = true
					grew = true
				end
			end
		end
	end
	for _, plan in layout.tasks do
		for _, point in plan.points do
			if not reached[point.roomId] then
				bad(`tarefa {plan.id} atrás de tranca`)
			end
		end
	end
	local fuses, found = 0, {} :: { [string]: boolean }
	for _, placement in layout.placements do
		if reached[placement.roomId] then
			if placement.category == "fuse" then
				fuses += 1
			elseif placement.category == "evidence" then
				found[placement.ref] = true
			end
		end
	end
	for _, plan in layout.tasks do
		if plan.id == "energia" and fuses < plan.data.fuses then
			bad("fusível atrás de tranca")
		elseif (plan.id == "valvulas" or plan.id == "inventario" or plan.id == "relogios") and not found["task_" .. plan.id] then
			bad(`papel da tarefa {plan.id} fora de alcance`)
		end
	end
	if #layout.exits ~= 2 or layout.exits[1].roomId == layout.exits[2].roomId then
		bad("são precisas duas saídas diferentes")
	end
	for _, exit in layout.exits do
		if not reached[exit.roomId] then
			bad(`saída {exit.id} atrás de tranca`)
		end
		if rooms[exit.roomId].depth < MIN_EXIT_DEPTH then
			bad(`saída {exit.id} perto demais da entrada`)
		end
		if rooms[exit.roomId].typeId ~= Exits[exit.id].roomType then
			bad(`saída {exit.id} na sala errada`)
		end
		if exit.id == "doca" and not keys.chave_ambulancia then
			bad("chave da ambulância fora de alcance")
		end
	end

	-- caso: com o que se alcança, sobra exatamente a resposta certa em cada lacuna
	local case = layout.case
	local function left(options: { any }, field: string): { string }
		local out = {}
		for _, option in options do
			local id = if type(option) == "table" then option.id else option
			local excluded = false
			for _, evidence: any in case.evidence do
				if found[evidence.id] and evidence[field] and table.find(evidence[field], id) then
					excluded = true
				end
			end
			if not excluded then
				table.insert(out, id)
			end
		end
		return out
	end
	for _, question in
		{
			{ "who", case.candidates, "excludesWho" },
			{ "where", case.places, "excludesWhere" },
			{ "what", case.entities, "excludesWhat" },
		} :: { { any } }
	do
		local options = left(question[2], question[3])
		if #options ~= 1 or options[1] ~= (case.answer :: any)[question[1]] then
			bad(`lacuna "{question[1]}" com {#options} respostas possíveis`)
		end
	end
	return #problems == 0, problems
end

return Validate
