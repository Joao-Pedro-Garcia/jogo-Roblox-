--!nonstrict
--[[
	Bench — bancada de testes. SÓ existe no Studio: o Main só a carrega com RunService:IsStudio(), então o jogo publicado não tem esta porta.
	Serve para provocar na hora o que no jogo depende da sorte. Com o jogo rodando, no lado do SERVIDOR (barra de comandos ou ferramenta do Studio):

		local T = game.ServerStorage.Teste
		T:Invoke("ajuda")                            -- lista tudo
		T:Invoke("descer", "barro_preto", 7003)      -- desce já, com mapa conhecido
		T:Invoke("quieto", true)                     -- nada nasce nem acontece sozinho
		T:Invoke("capturar", "surdina")              -- captura o primeiro jogador
		T:Invoke("matar")  /  T:Invoke("resgatar")   -- desfecho
		T:Invoke("estado")                           -- situação e últimos erros

	Não use require() dos módulos pela barra de comandos: ela carrega uma cópia separada, sem o estado do jogo.
]]
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local CreaturesConfig = require(Shared.Config.Creatures)
local Facilities = require(Shared.Config.Facilities)
local Items = require(Shared.Config.Items)
local Occurrences = require(Shared.Config.Occurrences)
local S: any = (require :: any)(script.Parent.Services)

local Bench: any = {}
local CAPTURE = {
	surdina = "_seize",
	plantonista = "_admit",
	observado = "_develop",
	arquivista = "_file",
	acompanhante = "_lead",
	inquilino = "_pull",
}
local quiet: { [string]: any }? = nil

local function fail(text: string)
	error("[Teste] " .. text, 0)
end
local function keys(map: any): string
	local out = {}
	for key in map do
		table.insert(out, tostring(key))
	end
	table.sort(out)
	return table.concat(out, ", ")
end
local function expedition(): any
	return S.Session.exp or fail('ninguém desceu ainda. Use "descer" e espere uns 8 segundos')
end
local function someone(name: string?): Player
	for _, player in Players:GetPlayers() do
		if not name or player.Name == name or player.DisplayName == name then
			return player
		end
	end
	return fail("jogador não encontrado: " .. tostring(name))
end
local function member(name: string?): any
	return S.Crew:member(someone(name)) or fail("esse jogador não está na expedição")
end
local function near(position: Vector3, distance: number): Vector3
	local exp = expedition()
	local at = exp.world:toLocal(position)
	for index = 0, 11 do
		local angle = index * math.pi / 6
		local x, z = exp.nav:nearestWalkable(at.X + math.cos(angle) * distance, at.Z + math.sin(angle) * distance, 4)
		if x and exp.nav:roomAt(x, z) == exp.nav:roomAt(at.X, at.Z) then
			return exp.world:toWorld(Vector3.new(x, exp.nav:floorAt(x, z), z))
		end
	end
	return position - Vector3.new(0, 3, 0)
end
local function spawnNear(kind: string, name: string?, distance: number): any
	if not CreaturesConfig[kind] then
		fail("criaturas: " .. keys(CreaturesConfig))
	end
	local who = member(name)
	local old = S.Creatures:find(kind) -- só existe uma de cada: a anterior dá lugar
	if old then
		S.Creatures:despawn(old.id)
	end
	local creature = S.Creatures:spawn(kind, near(who.position, distance)) or fail("não nasceu: a partida acabou?")
	for _, entry in S.Creatures._list do
		if entry.brain.c.id == creature.id then
			return entry.brain, who
		end
	end
	return fail("nasceu sem cérebro")
end

local Commands: { [string]: { help: string, run: (...any) -> any } } = {
	descer = {
		help = '("barro_preto"|"morro_do_eco"|"poco_zero", semente?) desce com todos os jogadores',
		run = function(facility: string?, seed: number?)
			local id = facility or "barro_preto"
			if not Facilities[id] then
				fail("instalações: " .. keys(Facilities))
			end
			if S.Session.phase ~= "base" then
				fail('já há uma partida. Use "terminar" e espere voltar à base')
			end
			task.spawn(function()
				S.Session:launch(id, Players:GetPlayers(), seed)
			end)
			return "descendo; espere uns 8 segundos e veja o estado"
		end,
	},
	quieto = {
		help = "(true|false) desliga ou religa criaturas e acontecimentos espontâneos",
		run = function(on: boolean?)
			if on ~= false and not quiet then
				quiet = { populate = S.Creatures._populate, happen = S.Director._happen, pick = S.Occurrence.pick }
				S.Creatures._populate = function() end
				S.Director._happen = function() end
				S.Occurrence.pick = function() end -- vale também para as próximas partidas
				S.Occurrence.current = nil
			elseif on == false and quiet then
				S.Creatures._populate, S.Director._happen, S.Occurrence.pick = quiet.populate, quiet.happen, quiet.pick
				quiet = nil
			end
			return if quiet then "quieto" else "normal"
		end,
	},
	criatura = {
		help = "(nome, jogador?, distância?) faz nascer perto do jogador, para ver andar e caçar",
		run = function(kind: string, name: string?, distance: number?)
			local brain = spawnNear(kind, name, distance or 16)
			return `{kind} nasceu ({brain.c.id})`
		end,
	},
	capturar = {
		help = "(criatura, jogador?) captura já, com a cena inteira",
		run = function(kind: string, name: string?)
			local brain, who = spawnNear(kind, name, 6)
			if kind == "inquilino" then
				brain.room = who.roomId
			elseif kind == "acompanhante" then
				brain.corner = brain:_corner(who.position)
			end
			-- repõe a Presença: senão a quarta captura seguida já seria definitiva
			who.rescuesLeft = 3
			for _ = 1, 3 do
				S.Crew:refundPresence(who.player)
			end
			brain[CAPTURE[kind]](brain, who)
			local state = S.Capture:of(who.player)
			return if state then `{who.name} preso por {kind}` else "não prendeu: a pessoa pode estar no respiro de 9 s depois de solta"
		end,
	},
	matar = {
		help = "(jogador?) conclui a captura em morte",
		run = function(name: string?)
			S.Capture:kill(someone(name))
			return "morte em cena"
		end,
	},
	resgatar = {
		help = "(jogador?) solta quem está preso",
		run = function(name: string?)
			S.Capture:rescue(someone(name), {})
			return "resgate em cena"
		end,
	},
	ocorrencia = {
		help = "(id) liga a ocorrência do dia e a faz agir em 10 segundos",
		run = function(id: string)
			local exp = expedition()
			S.Occurrence.current = Occurrences.List[id] or fail("ocorrências: " .. table.concat(Occurrences.Order, ", "))
			S.Occurrence._at, S.Occurrence._warned = exp:elapsed() + 10, false
			return Occurrences.List[id].order
		end,
	},
	vacancia = {
		help = "(0 a 100) põe a Vacância nesse valor",
		run = function(value: number)
			expedition()
			S.Vacancy.value = math.clamp(value, 0, 100)
			S.Vacancy:add(0.01, "teste", nil)
			return S.Vacancy.value
		end,
	},
	item = {
		help = "(id, jogador?) põe um item no bolso",
		run = function(id: string, name: string?)
			if not Items[id] then
				fail("itens: " .. keys(Items))
			end
			return S.Inventory:give(someone(name), S.Inventory:newStack(id))
		end,
	},
	luz = {
		help = "(true|false) liga ou desliga todos os circuitos",
		run = function(on: boolean?)
			for _, circuit in { "A", "B", "C" } do
				S.Power:set(circuit, on ~= false)
			end
			return on ~= false
		end,
	},
	salas = {
		help = "() lista os tipos de sala deste mapa",
		run = function()
			local seen = {}
			for _, room in expedition().layout.rooms do
				seen[room.typeId] = true
			end
			return keys(seen)
		end,
	},
	ir = {
		help = '(tipo de sala, jogador?) leva até a primeira sala desse tipo. Ex.: "saida_doca"',
		run = function(typeId: string, name: string?)
			local exp = expedition()
			for _, room in exp.layout.rooms do
				if room.typeId == typeId then
					local r = room.rect
					local x, z = exp.nav:nearestWalkable((r.x0 - 1 + r.x1) * 2.5, (r.z0 - 1 + r.z1) * 2.5, 20)
					if x then
						S.Crew:teleport(member(name).player, CFrame.new(exp.world:toWorld(Vector3.new(x, exp.nav:floorAt(x, z), z))))
						return `sala {room.number}`
					end
				end
			end
			return fail('não há essa sala neste mapa. Veja "salas"')
		end,
	},
	terminar = {
		help = "() encerra a partida e mostra os resultados",
		run = function()
			expedition()
			S.Session:finish("extracted")
			return "encerrada"
		end,
	},
	estado = {
		help = "() situação completa e os últimos avisos e erros, em JSON",
		run = function()
			local exp = S.Session.exp
			local out: any = { fase = S.Session.phase, jogadores = {}, criaturas = {}, avisos = {} }
			for _, player in Players:GetPlayers() do
				local who = S.Crew:member(player)
				local state = S.Capture:of(player)
				table.insert(out.jogadores, {
					nome = player.Name,
					situacao = who and who.status,
					sala = who and exp and who.roomId > 0 and exp.layout.rooms[who.roomId].typeId or nil,
					presenca = who and who.presence,
					preso = state and `{state.spec.creature}/{state.phase}` or nil,
				})
			end
			if exp then
				out.instalacao, out.semente, out.segundos = exp.facility, exp.seed, math.floor(exp:elapsed())
				out.vacancia = math.floor(S.Vacancy.value)
				out.ocorrencia = S.Occurrence.current and S.Occurrence.current.id
				for _, entry in S.Creatures._list do
					table.insert(out.criaturas, `{entry.brain.c.kind}: {entry.brain.c.state}`)
				end
			end
			for index = math.max(1, #S.Log.history - 14), #S.Log.history do
				local entry = S.Log.history[index]
				if entry.level ~= "info" then
					table.insert(out.avisos, `{entry.level} [{entry.tag}] {entry.message}`)
				end
			end
			return HttpService:JSONEncode(out)
		end,
	},
}

function Bench.start()
	local door = Instance.new("BindableFunction")
	door.Name = "Teste"
	door.OnInvoke = function(name: string, ...: any): any
		local command = Commands[name]
		if command then
			local ok, result = pcall(command.run, ...)
			return if ok then result else "FALHOU " .. tostring(result)
		end
		local lines = { "Comandos da bancada:" }
		for id, entry in Commands do
			table.insert(lines, `  {id} {entry.help}`)
		end
		table.sort(lines, function(a: string, b: string): boolean
			return if a:sub(1, 1) ~= b:sub(1, 1) then a:sub(1, 1) == "C" else a < b
		end)
		return table.concat(lines, "\n")
	end
	door.Parent = ServerStorage
	print('[Teste] bancada pronta: game.ServerStorage.Teste:Invoke("ajuda")')
end

return Bench
