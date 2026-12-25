--!strict
--[[
	CaseMaker — monta o caso da expedição: QUEM não saiu, ONDE foi visto por último, O QUE ocupou o lugar.

	Primeiro se decide o que ACONTECEU (quem estava de folga, quem saiu, quem ficou; que setores foram conferidos; que vazios
	estavam preenchidos). Cada evidência é uma leitura parcial desse mesmo mundo, e `excludes*` é calculado do que o texto diz.
	Garantias, provadas aqui e em tests/conteudo.spec.luau:
	  * todas juntas deixam UMA resposta em cada lacuna;
	  * perder qualquer UMA delas não muda isso (inclusive a lista de ramais, de que a ligação depende);
	  * nenhuma, sozinha, resolve sequer uma lacuna.
]]
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Types = require(Shared.Types)
local Rng = require(Shared.Util.Rng)
local Creatures = require(Shared.Config.Creatures)
local Facilities = require(Shared.Config.Facilities)
local Sectors = require(Shared.Config.Sectors)
local Staff = require(script.Parent.Staff)
local Clues = require(script.Parent.Case.Clues)

type Rng = Rng.Rng
type Person = Staff.Person
type Field = "who" | "where" | "what"
type Presence = "off" | "left" | "stayed"

local FIELDS: { Field } = { "who" :: Field, "where" :: Field, "what" :: Field }

local CANDIDATES = 5
local PLACES = 4
local ENTITIES = 4
local COVER = 2 -- cada alternativa errada cai em pelo menos duas evidências independentes
local MAX_ATTEMPTS = 400
local SMUDGE = "?" -- algarismo ilegível
local LAST_YEAR = 1983
local LAST_YEAR_MONTHS = 7 -- a Desocupação foi em agosto de 1983: nenhum caso é posterior
local SHIFT_START = 19 * 60
local LEFT_FROM, LEFT_TO = 21 * 60 + 5, 23 * 60 + 50
local HOUR_FROM, HOUR_TO = 34, 4 * 60 + 20 -- 00:34 às 04:20

local PLACE_POOL = {
	"laboratorio",
	"enfermaria",
	"observacao",
	"contencao",
	"maquinas",
	"subsolo",
	"arquivo",
	"escritorio",
	"administracao",
	"manutencao",
}
local MONTHS =
	{ "janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro", "novembro", "dezembro" }

type Draft = {
	kind: string,
	title: string,
	body: string,
	style: string,
	who: { string }?,
	where: { string }?,
	what: { string }?,
	needs: string?, -- kind de outra evidência sem a qual a parte ONDE não se decifra
}

type World = {
	rng: Rng,
	facility: string,
	people: { Person },
	byId: { [string]: Person },
	who: string,
	presence: { [string]: Presence },
	leftAt: { [string]: number },
	offReason: { [string]: number },
	refuge: { place: string, doing: string },
	witnesses: { Person },
	places: { string },
	where: string,
	entities: { string },
	what: string,
	time: number,
	hour: string,
	date: string, -- "19 de março de 1979"
	night: string, -- "noite de 18 para 19 de março de 1979"
	fact: { [string]: { string } }, -- o fato que preencheu o vazio de cada criatura, neste caso
	wall: { [string]: string }, -- ramal de parede de cada setor
	cover: { [string]: { [string]: number } },
	spoken: { [string]: boolean }, -- frases já usadas neste caso
	symptomTold: boolean,
}

local CaseMaker = {}

-- ===== utilidades =====
local UPPER = {
	["á"] = "Á",
	["â"] = "Â",
	["ã"] = "Ã",
	["à"] = "À",
	["é"] = "É",
	["ê"] = "Ê",
	["í"] = "Í",
	["ó"] = "Ó",
	["ô"] = "Ô",
	["õ"] = "Õ",
	["ú"] = "Ú",
	["ç"] = "Ç",
}

-- string.upper só conhece ASCII; carimbo tem de sair em maiúscula com acento.
local function shout(text: string): string
	local out = text:upper():gsub(utf8.charpattern, UPPER :: any)
	return out
end

local function clock(minutes: number): string
	local m = minutes % (24 * 60)
	return string.format("%02d:%02d", m // 60, m % 60)
end

local function listing(names: { string }): string
	if #names <= 1 then
		return names[1] or ""
	end
	return table.concat(names, ", ", 1, #names - 1) .. " e " .. names[#names]
end

local function without(list: { string }, answer: string): { string }
	local out = {}
	for _, id in list do
		if id ~= answer then
			table.insert(out, id)
		end
	end
	return out
end

local function wrongOf(w: World, field: Field): { string }
	if field == "who" then
		return without(
			(function()
				local ids = {}
				for _, p in w.people do
					table.insert(ids, p.id)
				end
				return ids
			end)(),
			w.who
		)
	elseif field == "where" then
		return without(w.places, w.where)
	end
	return without(w.entities, w.what)
end

-- Uma evidência nunca elimina todas as alternativas erradas de uma lacuna.
local function capOf(w: World, field: Field): number
	return math.max(1, #wrongOf(w, field) - 1)
end

local function usable(w: World, field: Field, excluded: { string }): boolean
	return #excluded >= 1 and #excluded <= capOf(w, field)
end

-- Escolhe quem eliminar: primeiro quem ainda depende de menos evidências.
local function neediest(w: World, field: Field, pool: { string }): { string }
	local cap = math.min(capOf(w, field), #pool)
	local order = w.rng:shuffle(table.clone(pool)) :: { string }
	local rank: { [string]: number } = {}
	for index, id in order do
		rank[id] = (w.cover[field][id] or 0) * 100 + index
	end
	table.sort(order, function(a, b)
		return rank[a] < rank[b]
	end)
	local out = {}
	for index = 1, cap do
		local id = order[index]
		if index == 1 or (w.cover[field][id] or 0) < COVER then
			table.insert(out, id)
		end
	end
	return out
end

-- Frase ainda não usada neste caso (repete só se o banco acabar).
local function say(w: World, bank: { string }): string
	local fresh = {}
	for _, text in bank do
		if not w.spoken[text] then
			table.insert(fresh, text)
		end
	end
	local text = w.rng:pick(if #fresh > 0 then fresh else bank) :: string
	w.spoken[text] = true
	return text
end

local function capital(text: string): string
	return text:sub(1, 1):upper() .. text:sub(2)
end

local function fill(w: World, template: string, names: { string }): string
	local plural = #names > 1
	local text = template
		:gsub("{([^{}|]*)|([^{}|]*)}", if plural then "%2" else "%1")
		:gsub("{n}", listing(names))
		:gsub("{h}", w.hour)
		:gsub("%? {r}", "? " .. capital(w.refuge.place))
		:gsub("{r}", w.refuge.place)
		:gsub("{a}", w.refuge.doing)
	return capital(text)
end

local function sectorName(id: string): string
	return Sectors[id].name
end

local function sectorNames(ids: { string }): string
	local names = {}
	for _, id in ids do
		table.insert(names, sectorName(id))
	end
	return listing(names)
end

-- Junta linhas, ignorando partes ausentes e evitando dois espaços em branco seguidos.
local function joined(parts: { string? }): string
	local out = {}
	for _, part in parts :: { any } do
		if type(part) == "string" and not (part == "" and (#out == 0 or out[#out] == "")) then
			table.insert(out, part)
		end
	end
	return table.concat(out, "\n")
end

-- Quem assina nunca é candidato nem assina duas vezes. Ronda, de preferência, é de quem faz ronda.
local GUARDS = { "Vigia", "Porteiro", "Capataz" }
local function witness(w: World, guard: boolean?): Person
	if guard then
		for index, person in w.witnesses do
			for _, title in GUARDS do
				if person.role:sub(1, #title) == title then
					return table.remove(w.witnesses, index) :: Person
				end
			end
		end
	end
	return table.remove(w.witnesses, w.rng:int(1, #w.witnesses)) :: Person
end

local function signature(person: Person): string
	return person.name .. ", " .. person.role:lower()
end

-- ===== partes: O QUE =====
type Part = { text: string, excluded: { string } }

local function aliasNote(w: World, excluded: { string }): string
	local names = {}
	for _, id in excluded do
		table.insert(names, w.rng:pick(Clues.Aliases[id]))
	end
	return if w.rng:chance(0.5)
		then say(w, {
			"Triagem: não é caso de " .. table.concat(names, ", nem de ") .. ".",
			"À margem, a lápis: “isto não é de " .. table.concat(names, ", nem de ") .. ".”",
			"Carimbo por cima: NÃO SE TRATA DE " .. shout(table.concat(names, " nem de ")) .. ".",
		})
		else say(w, {
			"Despacho: riscar da lista o que for de " .. table.concat(names, " e o que for de ") .. ".",
			"Parecer da triagem: afastada a hipótese de " .. table.concat(names, " e a de ") .. ".",
			"Alguém escreveu embaixo: “então esqueçam " .. table.concat(names, " e ") .. "”.",
		})
end

local function featurePart(w: World, sense: "seen" | "heard"): Part?
	local options: { { text: { string }, excluded: { string }, gain: number } } = {}
	for _, feature in Clues.Features do
		local bank = if sense == "seen" then feature.seen else feature.heard
		if bank and table.find(feature.fits, w.what) then
			local excluded, gain = {}, 0
			for _, id in w.entities do
				if not table.find(feature.fits, id) then
					table.insert(excluded, id)
					if (w.cover.what[id] or 0) < COVER then
						gain += 1
					end
				end
			end
			if usable(w, "what", excluded) and gain > 0 then
				table.insert(options, { text = bank, excluded = excluded, gain = gain })
			end
		end
	end
	if #options == 0 then
		return nil
	end
	local option = w.rng:pick(options)
	return { text = say(w, option.text) .. "\n" .. aliasNote(w, option.excluded), excluded = option.excluded }
end

-- O vazio de que a criatura precisa estava preenchido: por isso não foi ela.
local function filledPart(w: World): Part
	local excluded = neediest(w, "what", wrongOf(w, "what"))
	local lines = {}
	for _, id in excluded do
		table.insert(lines, say(w, w.fact[id]))
	end
	return { text = table.concat(lines, "\n"), excluded = excluded }
end

local function whatPart(w: World, sense: "seen" | "heard"): Part
	local part = featurePart(w, sense)
	if part then
		return part
	end
	return filledPart(w)
end

local function symptom(w: World): string
	w.symptomTold = true
	local bank = table.clone(Clues.Symptoms[w.what])
	table.insert(bank, capital(Creatures[w.what].symptom) .. ".")
	return say(w, bank)
end

-- ===== partes: ONDE =====
local function sectorsWith(key: string, value: string): { string }
	local out = {}
	for _, id in PLACE_POOL do
		if (Sectors[id] :: any)[key] == value then
			table.insert(out, id)
		end
	end
	return out
end

-- Lê uma característica física do setor. Só serve se não entregar o lugar sozinha.
local function surfacePart(w: World, key: "floorSound" | "ceilingStyle" | "fixture"): (string?, { string })
	local value = (Sectors[w.where] :: any)[key] :: string
	local excluded = {}
	for _, id in w.places do
		if (Sectors[id] :: any)[key] ~= value then
			table.insert(excluded, id)
		end
	end
	if not usable(w, "where", excluded) then
		return nil, {}
	end
	return value, excluded
end

local function onlyIn(w: World, key: string, value: string): string
	local where = sectorNames(sectorsWith(key, value))
	return w.rng:pick({
		"No prédio, isso só existe em: " .. where .. ".",
		"A planta confirma o mesmo acabamento em: " .. where .. ".",
		"Igual a esse, só em: " .. where .. ".",
	})
end

local function checkedPart(w: World): Part
	local excluded = neediest(w, "where", wrongOf(w, "where"))
	local rest = {}
	for _, id in w.places do
		if not table.find(excluded, id) then
			table.insert(rest, id)
		end
	end
	local checked, unseen = sectorNames(excluded), sectorNames(rest)
	local text = say(w, {
		"Conferi pelo visor da porta, com lanterna: " .. checked .. ". Vazio e em ordem. Não cheguei a passar em: " .. unseen .. ".",
		"Lacrei antes da meia-noite e de manhã o lacre estava inteiro: " .. checked .. ". Não respondo por: " .. unseen .. ".",
		"Durante a ronda, nada nem ninguém em: " .. checked .. ". O bastão não foi batido em: " .. unseen .. ".",
	})
	return { text = text, excluded = excluded }
end

local function lookPart(w: World): Part
	local keys = w.rng:shuffle({ "floorSound", "ceilingStyle", "fixture" }) :: { any }
	for _, key in keys do
		local value, excluded = surfacePart(w, key)
		if value then
			local text = if key == "floorSound"
				then Clues.Floor[value].seen
				elseif key == "ceilingStyle" then Clues.Ceiling[value]
				else Clues.Fixture[value]
			return { text = text .. " " .. onlyIn(w, key, value), excluded = excluded }
		end
	end
	local part = checkedPart(w)
	return { text = "No verso, letra de vigia: “" .. part.text .. "”", excluded = part.excluded }
end

-- ===== partes: QUEM =====
local function peopleBy(w: World, presences: { [string]: boolean }): { string }
	local out = {}
	for _, person in w.people do
		if person.id ~= w.who and presences[w.presence[person.id]] then
			table.insert(out, person.id)
		end
	end
	return out
end

local function namesOf(w: World, ids: { string }): { string }
	local out = {}
	for _, id in ids do
		table.insert(out, w.byId[id].name)
	end
	return out
end

local function alibiPart(w: World): Part
	local excluded = neediest(w, "who", wrongOf(w, "who"))
	local groups: { [string]: { string } } = { stayed = {}, left = {}, off = {} }
	for _, id in excluded do
		table.insert(groups[w.presence[id]], id)
	end
	local lines = {}
	if #groups.stayed > 0 then
		table.insert(lines, fill(w, say(w, Clues.Stayed), namesOf(w, groups.stayed)))
	end
	if #groups.left > 0 then
		table.insert(lines, fill(w, say(w, Clues.Left), namesOf(w, groups.left)))
	end
	for _, id in groups.off do
		table.insert(lines, fill(w, Clues.Off[w.offReason[id]].long, { w.byId[id].name }))
	end
	return { text = table.concat(lines, " "), excluded = excluded }
end

local function traitPart(w: World, bank: { [string]: { [boolean]: any } }): Part?
	local answer = w.byId[w.who] :: any
	for _, key in w.rng:shuffle({ "lefty", "glasses", "smokes" }) :: { string } do
		local excluded = {}
		for _, person in w.people do
			if (person :: any)[key] ~= answer[key] then
				table.insert(excluded, person.id)
			end
		end
		if usable(w, "who", excluded) and not w.spoken["trait_" .. key] then
			w.spoken["trait_" .. key] = true
			local text = bank[key][answer[key]]
			return { text = if type(text) == "table" then say(w, text) else text, excluded = excluded }
		end
	end
	return nil
end

-- Número parcialmente ilegível: apaga um ou dois algarismos e vê quem ainda combina.
local function smudgePart(w: World, field: "badge" | "extension"): Part?
	local own = (w.byId[w.who] :: any)[field] :: string
	local masks = if field == "badge"
		then { { 6 }, { 7 }, { 8 }, { 6, 7 }, { 7, 8 }, { 6, 8 } }
		else { { 1 }, { 2 }, { 3 }, { 1, 2 }, { 2, 3 }, { 1, 3 } }
	for _, mask in w.rng:shuffle(masks) :: { { number } } do
		local function hide(text: string): string
			for _, at in mask do
				text = text:sub(1, at - 1) .. SMUDGE .. text:sub(at + 1)
			end
			return text
		end
		local shown = hide(own)
		local excluded = {}
		for _, person in w.people do
			if hide((person :: any)[field]) ~= shown then
				table.insert(excluded, person.id)
			end
		end
		if usable(w, "who", excluded) then
			return { text = shown, excluded = excluded }
		end
	end
	return nil
end

-- ===== evidências =====
type Composer = (w: World) -> Draft?
local Compose: { [string]: Composer } = {}

local function shuffledPeople(w: World): { Person }
	return w.rng:shuffle(table.clone(w.people)) :: { Person }
end

function Compose.ponto(w)
	local excluded = peopleBy(w, { off = true, left = true })
	if not usable(w, "who", excluded) then
		return nil
	end
	local lines = {}
	for _, person in shuffledPeople(w) do
		local presence = w.presence[person.id]
		if presence == "off" then
			table.insert(lines, person.name .. " — não compareceu")
		else
			local entry = clock(SHIFT_START + w.rng:int(-12, 9))
			local exit = if presence == "left" then clock(w.leftAt[person.id]) else "________"
			table.insert(lines, person.name .. " — entrada " .. entry .. " — saída " .. exit)
		end
	end
	local remark = say(w, {
		"Sexta linha: derramaram café. Lê-se que alguém entrou. Não se lê quem.",
		"Há uma linha a mais, raspada com gilete. O papel ficou tão fino que passa luz.",
		"A última linha foi escrita e apagada tantas vezes que o papel cedeu.",
		"Rubrica do chefe da seção: “saída em branco não é esquecimento. Ninguém esquece de ir para casa.”",
	})
	return {
		kind = "ponto",
		title = say(w, { "Livro de ponto", "Folha de ponto, turno da noite", "Página arrancada do livro de ponto" }),
		style = "form",
		body = "TURNO DA NOITE — " .. w.night .. "\n\n" .. table.concat(lines, "\n") .. "\n\n" .. remark,
		who = excluded,
	}
end

function Compose.escala(w)
	local excluded = peopleBy(w, { off = true })
	if not usable(w, "who", excluded) then
		return nil
	end
	local lines = {}
	for _, person in shuffledPeople(w) do
		local state = if w.presence[person.id] == "off"
			then Clues.Off[w.offReason[person.id]].short
			else "ESCALAD" .. (if person.female then "A" else "O")
		table.insert(lines, person.name .. " (" .. person.role:lower() .. "): " .. state)
	end
	local remark = say(w, {
		"Obs.: quem está fora da escala não entra no prédio. A portaria tem ordem por escrito.",
		"Obs.: as folgas foram confirmadas por telefone. Todas atenderam.",
		"Obs.: afixar ao lado da garrafa de café, onde se lê.",
		"Obs.: não rabiscar esta folha. Alguém anda acrescentando nomes.",
	})
	return {
		kind = "escala",
		title = say(w, { "Escala de plantão", "Quadro de folgas e plantões", "Escala da noite, cópia carbono" }),
		style = "form",
		body = "ESCALA — " .. w.night .. "\n\n" .. table.concat(lines, "\n") .. "\n\n" .. remark,
		who = excluded,
	}
end

-- Quadro de crachás: só números. É preciso cruzar com a lista de pessoas da prancheta.
function Compose.quadro(w)
	local excluded = peopleBy(w, { off = true, left = true })
	if not usable(w, "who", excluded) then
		return nil
	end
	local hung, bare = {}, {}
	for _, person in shuffledPeople(w) do
		table.insert(if w.presence[person.id] == "stayed" then bare else hung, person.badge)
	end
	return {
		kind = "ponto",
		title = say(w, { "Conferência do quadro de crachás", "Relação do claviculário de crachás" }),
		style = "form",
		body = "Quem sai do prédio pendura o crachá no prego. Conferência das "
			.. clock(w.time + w.rng:int(6, 24))
			.. ", madrugada de "
			.. w.date
			.. ".\n\nNo prego: "
			.. listing(hung)
			.. "\nPrego vazio: "
			.. listing(bare)
			.. "\n\n"
			.. say(w, {
				"Dos pregos vazios, todos foram localizados mais tarde, menos um.",
				"Um dos pregos vazios ainda balançava quando cheguei. Não havia vento.",
				"Contei os pregos. Contei de novo. Há um prego a mais do que gente.",
			}),
		who = excluded,
	}
end

function Compose.conducao(w)
	local excluded = peopleBy(w, { left = true })
	if not usable(w, "who", excluded) then
		return nil
	end
	local lines = {}
	table.sort(excluded, function(a, b)
		return w.leftAt[a] < w.leftAt[b]
	end)
	for index, id in excluded do
		table.insert(lines, string.format("%d. %s — embarque %s", index, w.byId[id].name, clock(w.leftAt[id] + 5)))
	end
	return {
		kind = "ponto",
		title = say(w, { "Lista de passageiros da condução", "Caderno do motorista" }),
		style = "handwritten",
		body = "Condução, " .. w.night .. ". Só anoto quem sobe.\n\n" .. table.concat(lines, "\n") .. "\n\n" .. say(w, {
			"Esperei mais dez minutos por quem faltava, com o motor ligado. Depois a gente aprende a não esperar.",
			"Um lugar foi ocupado sem ninguém subir. Não cobrei a passagem.",
			"Depois da meia-noite não fiz mais viagem. Quem não está aqui ficou lá.",
		}),
		who = excluded,
	}
end

-- Café anotado DEPOIS da hora: quem pediu café continuava por ali.
function Compose.cafe(w)
	local pool = peopleBy(w, { stayed = true })
	if #pool == 0 then
		return nil
	end
	local excluded = neediest(w, "who", pool)
	local rows: { { at: number, text: string } } = {}
	for _, id in excluded do
		local at = w.time + w.rng:int(9, 48)
		table.insert(rows, {
			at = at,
			text = clock(at) .. " — " .. w.byId[id].name .. ", " .. say(
				w,
				{ "um puro", "um pingado", "meia xícara", "dois, um atrás do outro", "um frio mesmo" }
			),
		})
	end
	table.sort(rows, function(a, b)
		return if a.at == b.at then a.text < b.text else a.at < b.at
	end)
	local lines = {}
	for _, row in rows do
		table.insert(lines, row.text)
	end
	return {
		kind = "objeto",
		title = say(w, { "Caderneta do café", "Fiado da copa" }),
		style = "handwritten",
		body = "Copa, madrugada de "
			.. w.date
			.. ". Anotado depois do ocorrido das "
			.. w.hour
			.. ", porque ninguém voltou a dormir.\n\n"
			.. table.concat(lines, "\n")
			.. "\n\n"
			.. say(w, {
				"Sobrou uma xícara servida. Não anotei em nome de ninguém.",
				"Quem bebeu assinou. A assinatura é a prova de que a mão é da pessoa.",
				"Alguém pediu e não veio buscar. Está frio até hoje, guardei a xícara.",
			}),
		who = excluded,
	}
end

function Compose.cracha(w)
	local badge = smudgePart(w, "badge")
	if not badge then
		return nil
	end
	return {
		kind = "objeto",
		title = say(w, { "Crachá queimado", "Crachá sem foto", "Metade de um crachá" }),
		style = "form",
		body = "OBJETO RECOLHIDO — "
			.. w.date
			.. "\n\nCrachá do Instituto. Número: "
			.. badge.text
			.. ", com "
			.. SMUDGE
			.. " onde não se lê mais.\n\n"
			.. say(w, {
				"A fotografia desbotou por igual. Resta o contorno dos ombros, muito calmo.",
				"O nome foi a primeira coisa a apagar. O alfinete estava fechado: não caiu, foi desprendido.",
				"Achado de face para baixo, a dois passos da parede. Quem o usava o usou até ali.",
			}),
		who = badge.excluded,
	}
end

function Compose.objeto(w)
	local trait = traitPart(w, Clues.TraitObject)
	if not trait then
		return nil
	end
	local lines = { "OBJETO RECOLHIDO — " .. w.date .. "\n", "Pertencia a quem não saiu. " .. trait.text }
	local value, excluded = surfacePart(w, "floorSound")
	if value then
		table.insert(lines, "Junto, um pé de sapato com " .. Clues.Floor[value].grit .. ". " .. onlyIn(w, "floorSound", value))
	end
	table.insert(lines, "\n" .. say(w, {
		"Ninguém veio reclamar. Guardar por trinta dias. Depois, guardar.",
		"Estava morno quando foi achado. Está morno ainda.",
		"Devolver ao dono quando houver dono.",
		"Dentro do bolso, uma lista de compras: açúcar, linha branca, pilha.",
	}))
	return {
		kind = "objeto",
		title = say(w, { "Objeto pessoal nº 7", "Achados e perdidos", "Envelope de pertences" }),
		style = "form",
		body = table.concat(lines, "\n"),
		who = trait.excluded,
		where = if value then excluded else nil,
	}
end

function Compose.ramal(w)
	local lines, excluded: { string } = {}, {}
	local sorted = table.clone(w.places)
	table.sort(sorted, function(a, b)
		return w.wall[a] < w.wall[b]
	end)
	for _, id in sorted do
		table.insert(lines, w.wall[id] .. " — " .. sectorName(id))
	end
	local away = peopleBy(w, { off = true })
	local note = ""
	if #away > 0 then
		excluded = neediest(w, "who", away)
		local texts = {}
		for _, id in excluded do
			local person = w.byId[id]
			table.insert(texts, person.extension .. " — não chamar: " .. Clues.Off[w.offReason[id]].short:lower())
		end
		note = "\n\nRAMAIS DE MESA, avisos de " .. w.date .. "\n" .. table.concat(texts, "\n")
	end
	return {
		kind = "ramal",
		title = say(w, { "Lista de ramais", "Ramais internos, folha da telefonista" }),
		style = "form",
		body = "APARELHOS DE PAREDE\n" .. table.concat(lines, "\n") .. note .. "\n\n" .. say(w, {
			"Não atender ramal que não conste nesta lista.",
			"O 644 toca de vez em quando. Não existe 644.",
			"Falar pouco. Desligar sempre. Nunca deixar a linha aberta e vazia.",
		}),
		who = if #excluded > 0 then excluded else nil,
	}
end

function Compose.ligacao(w)
	-- os setores não eliminados partilham o algarismo que ainda se lê; os outros, não
	local where = neediest(w, "where", wrongOf(w, "where"))
	local digits = w.rng:shuffle({ 1, 2, 3, 5, 6, 7, 8, 9 }) :: { number }
	local hideLast = w.rng:chance(0.5)
	local shared = digits[1]
	local others = w.rng:shuffle({ 1, 2, 3, 5, 6, 7, 8, 9 }) :: { number }
	for index, id in w.places do
		local kept = if table.find(where, id) then digits[index + 1] else shared
		w.wall[id] = "6" .. (if hideLast then kept .. others[index] else others[index] .. kept)
	end
	local shown = if hideLast then "6" .. shared .. SMUDGE else "6" .. SMUDGE .. shared
	local caller = smudgePart(w, "extension")
	local heard = if w.rng:chance(0.5) then whatPart(w, "heard") else nil
	local minutes = w.rng:int(1, 4)
	return {
		kind = "ligacao",
		title = say(w, { "Registro da mesa telefônica", "Talão de ligações internas" }),
		style = "form",
		body = joined({
			"MESA TELEFÔNICA — madrugada de " .. w.date,
			"",
			"Última ligação antes das " .. w.hour .. ".",
			if caller then "Quem ligou deu o próprio ramal: " .. caller.text .. "." else nil,
			"Falava do aparelho de parede " .. shown .. ".",
			"(" .. SMUDGE .. " = algarismo borrado. Confrontar com a lista de ramais.)",
			"",
			if heard then "Anotação da telefonista: " .. heard.text else nil,
			"Duração: " .. minutes .. " min. " .. say(w, {
				"Não desligou. A linha ficou aberta, e do outro lado ficou o aposento.",
				"Pediu que eu dissesse as horas. Eu disse. Agradeceu duas vezes, com duas vozes parecidas.",
				"Perguntou se eu estava sozinha na mesa. Respondi que sim. Disse: “então desligue”.",
				"Só queria saber se ainda havia alguém acordado.",
			}),
		}),
		who = if caller then caller.excluded else nil,
		where = where,
		what = if heard then heard.excluded else nil,
		needs = "ramal",
	}
end

function Compose.chaves(w)
	local excluded = neediest(w, "where", wrongOf(w, "where"))
	local lines = {}
	for _, id in w.rng:shuffle(table.clone(w.places)) :: { string } do
		if table.find(excluded, id) then
			table.insert(lines, sectorName(id) .. " — devolvida às " .. clock(LEFT_FROM + w.rng:int(0, 120)) .. ", setor trancado")
		else
			table.insert(lines, sectorName(id) .. " — não devolvida")
		end
	end
	return {
		kind = "ponto",
		title = say(w, { "Livro do claviculário", "Controle de chaves" }),
		style = "form",
		body = "CHAVES DE SETOR — " .. w.night .. "\n\n" .. table.concat(lines, "\n") .. "\n\n" .. say(w, {
			"Setor trancado não abre por dentro nem por fora. Testado.",
			"As que faltam apareceram de manhã, no prego, frias de geladeira.",
			"Assinar ao retirar. Assinar ao devolver. A letra tem de ser a mesma.",
		}),
		where = excluded,
	}
end

function Compose.ronda(w)
	local checked = checkedPart(w)
	local alibi = alibiPart(w)
	local author = witness(w, true)
	return {
		kind = "relato",
		title = say(w, { "Livro de ronda", "Ronda da madrugada" }),
		style = "handwritten",
		body = "Ronda das " .. w.hour .. ", " .. w.date .. ".\n\n" .. checked.text .. "\n\n" .. alibi.text .. "\n\n" .. say(w, {
			"No fim da ronda somei os passos. Deu o dobro.",
			"Chuva fina. O corredor comprido estava mais comprido.",
			"Deixei a lanterna acesa em cima da mesa, para o prédio não ficar sozinho.",
		}) .. "\n" .. signature(author),
		who = alibi.excluded,
		where = checked.excluded,
	}
end

function Compose.interdicao(w)
	local where = neediest(w, "where", wrongOf(w, "where"))
	local open = {}
	for _, id in w.places do
		if not table.find(where, id) then
			table.insert(open, id)
		end
	end
	local filled = filledPart(w)
	local reason = say(w, {
		"dedetização, com fita e veneno na soleira",
		"pintura do barrado: a tinta fresca amanheceu sem uma marca de mão",
		"cera no piso, que secou sem uma pegada",
		"troca de vidro, com tapume parafusado por fora",
	})
	return {
		kind = "escala",
		title = say(w, { "Comunicado de interdição", "Circular da zeladoria" }),
		style = "memo",
		body = "CIRCULAR INTERNA — "
			.. w.date
			.. "\n\nInterditado naquela noite: "
			.. sectorNames(where)
			.. ". Motivo: "
			.. reason
			.. ". Ali ninguém entrou.\nFora da interdição: "
			.. sectorNames(open)
			.. ".\n\nEm resposta à Curadoria, sobre as condições da noite:\n"
			.. filled.text,
		where = where,
		what = filled.excluded,
	}
end

function Compose.vulto(w)
	local look = lookPart(w)
	local part = whatPart(w, "seen")
	return {
		kind = "foto",
		title = say(w, { "Fotografia sem negativo", "Fotografia nº 12", "Prova de contato" }),
		style = "photo",
		body = "[Fotografia. Legenda: “" .. w.date .. ", " .. w.hour .. "”]\n\n" .. look.text .. "\n\n" .. say(w, {
			"Ninguém no quadro. No meio, uma área fora de foco, como se o ar tivesse se mexido.",
			"O corredor está vazio, e o fotógrafo pediu que alguém sorrisse: no canto, uma cadeira voltada para a câmera.",
			"A foto tremeu só de um lado.",
			"Vê-se uma porta aberta e, na maçaneta, um reflexo que não é o do fotógrafo.",
		}) .. "\n\nNo verso, de quem fotografou:\n" .. part.text,
		where = look.excluded,
		what = part.excluded,
	}
end

function Compose.retrato(w)
	local trait = traitPart(w, Clues.TraitPhoto)
	if not trait then
		return nil
	end
	local look = lookPart(w)
	return {
		kind = "foto",
		title = say(w, { "Última fotografia", "Fotografia de serviço", "Instantâneo do turno" }),
		style = "photo",
		body = "[Fotografia. Legenda: “"
			.. w.date
			.. ", minutos antes das "
			.. w.hour
			.. "”]\n\nUma pessoa de uniforme, de costas. O rosto saiu do foco; o resto, não. "
			.. trait.text
			.. "\n\n"
			.. look.text
			.. "\n\n"
			.. say(w, {
				"Ao lado, no espelho da parede, a mesma pessoa está um pouco mais adiantada no gesto.",
				"Há espaço demais à esquerda, como se a foto fosse de dois.",
				"No carimbo do laboratório: revelar de novo. No outro carimbo: não revelar de novo.",
			}),
		who = trait.excluded,
		where = look.excluded,
	}
end

function Compose.testemunho(w)
	local author = witness(w)
	local part = whatPart(w, "seen")
	local alone = say(w, {
		"Perguntaram o que eu tinha bebido. Café. Dois.",
		"Não corri. Digo isso porque depois me perguntaram por que não corri.",
		"Escrevo logo, porque de manhã a gente começa a arrumar a história.",
		"Assino embaixo, mas peço que não me chamem para contar de novo.",
	})
	local checked = if w.rng:chance(0.5) then checkedPart(w) else nil
	return {
		kind = "relato",
		title = say(w, { "Relato de ocorrência", "Declaração de testemunha", "Termo de declaração" }),
		style = "memo",
		body = joined({
			"Declaro que, às " .. w.hour .. " de " .. w.date .. ", presenciei o seguinte.",
			"",
			symptom(w),
			part.text,
			"",
			if checked then checked.text else nil,
			alone,
			signature(author),
		}),
		what = part.excluded,
		where = if checked then checked.excluded else nil,
	}
end

function Compose.vizinho(w)
	local author = witness(w)
	local alibi = alibiPart(w)
	local part = whatPart(w, "heard")
	return {
		kind = "relato",
		title = say(w, { "Depoimento ao chefe de turno", "Relato por ouvir", "Declaração, segunda via" }),
		style = "memo",
		body = joined({
			"Sobre as pessoas da noite de " .. w.date .. ":",
			alibi.text,
			"",
			"Sobre o que se ouviu às " .. w.hour .. ", da sala ao lado:",
			if w.symptomTold then nil else symptom(w),
			part.text,
			"",
			signature(author),
		}),
		who = alibi.excluded,
		what = part.excluded,
	}
end

function Compose.fita(w)
	local part = whatPart(w, "heard")
	local value, excluded = surfacePart(w, "floorSound")
	local place: Part
	if value then
		place = { text = Clues.Floor[value].heard .. " " .. onlyIn(w, "floorSound", value), excluded = excluded }
	else
		local checked = checkedPart(w)
		place = { text = "Voz do vigia, ao fundo: “" .. checked.text .. "”", excluded = checked.excluded }
	end
	return {
		kind = "fita",
		title = say(w, { "Fita 3, lado B", "Fita do corredor", "Transcrição de fita" }),
		style = "tape",
		body = "[TRANSCRIÇÃO — "
			.. w.date
			.. ", início "
			.. clock(w.time - w.rng:int(2, 6))
			.. "]\n\n"
			.. place.text
			.. "\n"
			.. part.text
			.. "\n\n"
			.. say(w, {
				"[" .. w.hour .. "] Uma voz diz: “pode entrar”. A outra não responde, e entra.",
				"[" .. w.hour .. "] Alguém conta até onze, devagar, e para antes do doze.",
				"[" .. w.hour .. "] Uma cadeira é oferecida. Ouve-se alguém aceitar.",
				"[" .. w.hour .. "] Trecho de quarenta segundos em que a fita roda e nada consta.",
			}),
		where = place.excluded,
		what = part.excluded,
	}
end

function Compose.triagem(w)
	local filled = filledPart(w)
	local author = witness(w)
	return {
		kind = "relato",
		title = say(w, { "Ficha de triagem", "Questionário de ocupação", "Ficha de avaliação da noite" }),
		style = "form",
		body = "FICHA DE TRIAGEM — "
			.. w.date
			.. "\nTodo vazio tem candidato certo. Registrar os que estavam PREENCHIDOS e, por isso, não chamaram ninguém.\n\n"
			.. filled.text
			.. "\n\nPreenchido por "
			.. signature(author)
			.. ".\n"
			.. say(w, {
				"Campo “observações”: “prefiro não ter observações”.",
				"Campo “parentesco com o ausente”: “sentava perto”.",
				"Campo “deseja acrescentar algo?”: um risco, uma mancha de lágrima ou café.",
			}),
		what = filled.excluded,
	}
end

function Compose.bilhete(w)
	local alibi = alibiPart(w)
	local filled = filledPart(w)
	return {
		kind = "relato",
		title = say(w, { "Bilhete dobrado em quatro", "Bilhete no verso de um cardápio" }),
		style = "handwritten",
		body = "Não assino porque aqui assinatura é coisa séria.\n\n" .. alibi.text .. "\n" .. filled.text .. "\n\n" .. say(w, {
			"Se eu também faltar, a chave do meu armário está na lata de biscoito.",
			"Queime depois de ler. Não por perigo: por educação.",
			"Quem sumiu me devia um favor. Agora devo eu.",
		}),
		who = alibi.excluded,
		what = filled.excluded,
	}
end

-- ===== estruturas de dedução =====
-- `steps`: ordem de montagem. As pistas rígidas (dependem de traço, piso, número) vêm antes das que se ajustam ao que falta.
type Structure = { id: string, steps: { string }, hook: { string } }
local STRUCTURES: { Structure } = {
	{ -- quem não bateu a saída
		id = "turno",
		steps = { "ponto", "escala", "objeto", "vulto", "fita", "vizinho", "chaves", "triagem" },
		hook = {
			"O livro de ponto daquela noite tem mais entradas do que saídas.",
			"A folha de pagamento daquele mês foi fechada com uma pergunta em vez de um valor.",
		},
	},
	{ -- a última ligação e quem a fez
		id = "ligacao",
		steps = { "escala", "ligacao", "ramal", "cracha", "vulto", "fita", "vizinho", "interdicao" },
		hook = {
			"A última pessoa a falar foi a telefonista, e ela pediu transferência.",
			"Houve uma ligação interna pouco antes. A linha ainda consta como em uso.",
		},
	},
	{ -- números em vez de nomes, portas em vez de testemunhas
		id = "chaves",
		steps = { "quadro", "cracha", "retrato", "chaves", "fita", "testemunho", "triagem", "ronda" },
		hook = {
			"Faltou uma chave no claviculário e um crachá no quadro. Os dois voltaram; quem os usava, não.",
			"Interessam-nos as portas: quais foram trancadas, e por qual lado.",
		},
	},
	{ -- quem ainda tomou café depois
		id = "cafe",
		steps = { "escala", "conducao", "objeto", "vulto", "cafe", "testemunho", "interdicao", "vizinho" },
		hook = {
			"A copa serviu café a madrugada toda. Uma xícara ficou por retirar.",
			"O pessoal da noite bebeu café junto, depois. Pedimos atenção a quem não bebeu.",
		},
	},
	{ -- tudo o que se tem é som
		id = "escuta",
		steps = { "ponto", "ligacao", "ramal", "fita", "objeto", "bilhete", "chaves" },
		hook = {
			"Não há imagem do ocorrido. Há uma fita, um telefone e a boa vontade de quem ouviu.",
			"O caso foi arquivado como “ruído”. Pedimos que o ouçam outra vez.",
		},
	},
	{ -- tudo o que se tem é imagem
		id = "retrato",
		steps = { "retrato", "quadro", "vulto", "cafe", "ronda", "testemunho", "triagem" },
		hook = {
			"Existem duas fotografias da mesma hora. Elas não combinam, e nenhuma está errada.",
			"O fotógrafo do Instituto entregou o filme e pediu para não ver as cópias.",
		},
	},
	{ -- restos: um crachá, um sapato, uma lista
		id = "restos",
		steps = { "cracha", "objeto", "conducao", "escala", "ligacao", "ramal", "testemunho", "bilhete" },
		hook = {
			"Restaram um crachá, alguns pertences e uma divergência entre colegas.",
			"O armário da pessoa foi esvaziado por colegas gentis demais para fazer perguntas.",
		},
	},
	{ -- duas testemunhas e o que uma não sabe da outra
		id = "testemunhas",
		steps = { "ponto", "retrato", "vulto", "testemunho", "vizinho", "ronda", "bilhete" },
		hook = {
			"Há mais de uma testemunha. Todas concordam, o que nos preocupa.",
			"Os depoimentos foram tomados em salas separadas e saíram com a mesma vírgula.",
		},
	},
}
CaseMaker.StructureCount = #STRUCTURES

-- ===== garantia =====
-- Cada alternativa errada precisa cair mesmo que se perca uma evidência qualquer (e as que dependem dela).
local function solid(w: World, drafts: { Draft }): boolean
	for _, field in FIELDS do
		for _, wrong in wrongOf(w, field :: Field) do
			for scenario = 1, #drafts + 1 do
				local lost = scenario - 1 -- 0: nada se perdeu
				local found = false
				for index, draft in drafts do
					if index == lost then
						continue
					end
					if draft.needs and field == "where" and lost > 0 and drafts[lost].kind == draft.needs then
						continue
					end
					local excluded = (draft :: any)[field] :: { string }?
					if excluded and table.find(excluded, wrong) then
						found = true
						break
					end
				end
				if not found then
					return false
				end
			end
		end
	end
	return true
end

local function pickSome(rng: Rng, pool: { any }, count: number): { any }
	local copy = rng:shuffle(table.clone(pool))
	local out = {}
	for index = 1, math.min(count, #copy) do
		out[index] = copy[index]
	end
	return out
end

local function newWorld(rng: Rng, facilityId: string, places: { string }, weights: { [string]: number }): World
	local staff = Staff[facilityId]
	assert(staff, "CaseMaker: instalação sem quadro de pessoal: " .. facilityId)
	local shuffled = rng:shuffle(table.clone(staff)) :: { Person }
	local people, witnesses, byId = {}, {}, {}
	for index, person in shuffled do
		if index <= CANDIDATES then
			table.insert(people, person)
			byId[person.id] = person
		else
			table.insert(witnesses, person)
		end
	end
	local who = people[rng:int(1, #people)].id
	local presence: { [string]: Presence }, leftAt, offReason = {}, {}, {}
	local reasons = rng:shuffle({ 1, 2, 3, 4, 5 }) :: { number }
	local fates = rng:shuffle({ "off", "left", "stayed", rng:pick({ "off", "left", "stayed" }) }) :: { any }
	for index, id in
		without(
			(function()
				local ids = {}
				for _, p in people do
					table.insert(ids, p.id)
				end
				return ids
			end)(),
			who
		)
	do
		presence[id] = fates[index]
		leftAt[id] = rng:int(LEFT_FROM, LEFT_TO)
		offReason[id] = reasons[index]
	end
	presence[who] = "stayed"

	local what = rng:weighted(weights) :: string
	local rest = table.clone(weights)
	rest[what] = nil
	local entities = { what }
	while #entities < ENTITIES do
		local other = rng:weighted(rest)
		if not other then
			break
		end
		rest[other] = nil
		table.insert(entities, other)
	end
	rng:shuffle(entities)

	-- o ano não pode denunciar nada: todas as hipóteses já existiam
	local first = 0
	for _, id in entities do
		first = math.max(first, Clues.FirstYear[id])
	end
	local year = rng:int(first, LAST_YEAR)
	local month = rng:int(1, if year == LAST_YEAR then LAST_YEAR_MONTHS else 12)
	local day = rng:int(2, 28)
	local time = rng:int(HOUR_FROM, HOUR_TO)
	local fact = {}
	for _, id in entities do
		fact[id] = rng:pick(Clues.Filled[id])
	end
	return {
		rng = rng,
		facility = facilityId,
		people = people,
		byId = byId,
		who = who,
		presence = presence,
		leftAt = leftAt,
		offReason = offReason,
		refuge = rng:pick(Clues.Refuges),
		witnesses = witnesses,
		places = places,
		where = rng:pick(places),
		entities = entities,
		what = what,
		time = time,
		hour = clock(time),
		date = string.format("%d de %s de %d", day, MONTHS[month], year),
		night = string.format("noite de %d para %d de %s de %d", day - 1, day, MONTHS[month], year),
		fact = fact,
		wall = {},
		cover = { who = {}, where = {}, what = {} },
		spoken = {},
		symptomTold = false,
	}
end

local function compose(w: World, structure: Structure): { Draft }?
	local drafts = {}
	for _, step in structure.steps do
		local draft = Compose[step](w)
		if not draft then
			return nil
		end
		for _, field in { "who", "where", "what" } do
			for _, id in (draft :: any)[field] or {} do
				w.cover[field][id] = (w.cover[field][id] or 0) + 1
			end
		end
		table.insert(drafts, draft)
	end
	return if w.symptomTold and solid(w, drafts) then drafts else nil
end

local OPENINGS = {
	"Boa noite. Ocorrência %s, %s, %s.",
	"Aqui é a Curadoria. Tratamos hoje da ocorrência %s: %s, %s.",
	"Obrigado por terem vindo. Ocorrência %s. Local: %s. Data: %s.",
}
local QUESTIONS = {
	"Preencham as três lacunas: quem não saiu, onde foi visto pela última vez e o que ficou no lugar.",
	"Queremos três coisas por escrito: o nome, o setor e o que ocupou a falta.",
	"O formulário tem três espaços em branco. Espaço em branco, como sabem, não se deixa.",
}
local FAREWELLS = {
	"Nenhum papel basta sozinho. Confrontem. E não voltem de mãos vazias.",
	"As pessoas mentem por gentileza; os papéis, por descuido. Usem uns contra os outros. Boa descida.",
	"Se uma folha se perder, as outras hão de bastar. Se uma pessoa se perder, avisem.",
	"Levem o tempo que for preciso, desde que não seja muito. Desejamos uma noite completa.",
}

local function briefing(w: World, structure: Structure, number: string): string
	local facility = Facilities[w.facility]
	return table.concat({
		string.format(w.rng:pick(OPENINGS), number, facility.name, w.date),
		string.format(
			w.rng:pick({
				"Às %s, uma pessoa do turno deixou de constar.",
				"O ocorrido se deu às %s. Os relógios de lá concordam.",
				"Até as %s a contagem do turno estava certa.",
			}),
			w.hour
		),
		w.rng:pick(structure.hook),
		w.rng:pick(QUESTIONS),
		w.rng:pick(FAREWELLS),
	}, " ")
end

export type Audit = { structure: string, needs: { [string]: string }, attempts: number }

-- Aceita a lista do contrato ({ "surdina", ... }, com pesos da instalação) ou um mapa criatura -> peso.
local function weightsFrom(facilityId: string, creatures: any): { [string]: number }
	local base = Facilities[facilityId].creatures
	local weights: { [string]: number } = {}
	for key, value in creatures or base do
		if type(key) == "string" and type(value) == "number" then
			weights[key] = value
		elseif type(value) == "string" and Creatures[value] then
			weights[value] = base[value] or 1
		end
	end
	return if next(weights) then weights else table.clone(base)
end

-- Igual a make, mas devolve também como o caso foi montado (para testes e para o validador do gerador).
function CaseMaker.build(rng: Rng, facilityId: string, sectors: { string }, creatures: any): (Types.Case, Audit)
	local pool = {}
	for _, id in PLACE_POOL do -- ordem fixa: o resultado não depende da ordem em que o gerador lista os setores
		if table.find(sectors, id) then
			table.insert(pool, id)
		end
	end
	assert(#pool >= 3, "CaseMaker: são precisos ao menos três setores no mapa")
	local weights = weightsFrom(facilityId, creatures)

	for attempt = 1, MAX_ATTEMPTS do
		local places = pickSome(rng, pool, PLACES) :: { string }
		local w = newWorld(rng, facilityId, places, weights)
		local structure = rng:pick(STRUCTURES) :: Structure
		local drafts = compose(w, structure)
		if drafts then
			local number = string.format("%s/%03d", w.date:sub(-4), rng:int(3, 212))
			local evidence: { Types.Evidence } = {}
			local needs = {}
			for _, draft in rng:shuffle(drafts) :: { Draft } do
				local speaks = {}
				for _, field in { "who", "where", "what" } do
					if (draft :: any)[field] or (draft.kind == "ramal" and field == "where") then
						table.insert(speaks, field)
					end
				end
				local id = string.format("ev%d_%s", #evidence + 1, draft.kind)
				if draft.needs then
					needs[id] = draft.needs
				end
				table.insert(evidence, {
					id = id,
					kind = draft.kind,
					title = draft.title,
					body = draft.body,
					speaks = speaks,
					style = draft.style,
					excludesWho = draft.who,
					excludesWhere = draft.where,
					excludesWhat = draft.what,
				})
			end
			for id, kind in needs do
				for _, item in evidence do
					if item.kind == kind then
						needs[id] = item.id
					end
				end
			end
			local candidates: { Types.Staff } = {}
			for _, person in w.people do
				table.insert(candidates, {
					id = person.id,
					name = person.name,
					role = person.role,
					badge = person.badge,
					traits = table.clone(person.traits),
					extension = person.extension,
				})
			end
			return {
				id = "caso_" .. facilityId .. "_" .. number:gsub("/", "_"),
				number = "OCORRÊNCIA " .. number,
				briefing = briefing(w, structure, number),
				candidates = candidates,
				places = w.places,
				entities = w.entities,
				time = w.hour,
				answer = { who = w.who, where = w.where, what = w.what },
				evidence = evidence,
			}, { structure = structure.id, needs = needs, attempts = attempt }
		end
	end
	error("CaseMaker: nenhum caso sólido em " .. MAX_ATTEMPTS .. " tentativas (" .. facilityId .. ")")
end

function CaseMaker.make(rng: Rng, facilityId: string, sectors: { string }, creatures: any): Types.Case
	local case = CaseMaker.build(rng, facilityId, sectors, creatures)
	return case
end

return CaseMaker
