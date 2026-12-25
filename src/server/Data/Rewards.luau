--!strict
--[[
	Rewards — transforma o fim de uma expedição em: resultado para a tela + concessão (Grant) para cada perfil.
	Puro: recebe números e listas, não toca em serviços. `apply` é idempotente por id de expedição (profile.processed).

	QUEM RECEBE O QUÊ
	  * Voltou: pagamento base + relatório + tarefas (vezes o multiplicador da instalação); o que carregava vai para o depósito.
	  * Voltou de mãos vazias ou acompanhado: metade do pagamento (menos no ato final, em que é essa a instrução).
	  * Não voltou: `lostShare` do pagamento coletivo e do saque médio de quem voltou. Se ninguém voltou, só as tarefas contam:
	    não há quem entregue relatório nem objeto.
	  * Desconectou antes de sair: só o tempo de casa do que fez pessoalmente.
]]
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Types = require(Shared.Types)
local Artifacts = require(Shared.Config.Artifacts)
local Balance = require(Shared.Config.Balance)
local Facilities = require(Shared.Config.Facilities)
local Progress = require(Shared.Config.Progress)
local Shop = require(script.Parent.Shop)
local Template = require(script.Parent.Template)

export type Haul = { uid: string, id: string, value: number }
export type Stats = {
	documents: number,
	artifacts: number,
	value: number,
	rescues: number,
	captures: number,
	tasks: number,
	secrets: number,
	names: number,
	distance: number,
	resourcesUsed: number,
	creaturesEscaped: { [string]: boolean },
	creaturesSeen: { [string]: boolean },
}
export type Member = {
	userId: number,
	name: string,
	status: string,
	outcome: string?,
	erased: boolean,
	stats: Stats,
	haul: { Haul }, -- o que passou pela saída com a pessoa
	captured: { [string]: number }, -- criatura -> vezes
	history: { [string]: number }?, -- estatísticas de antes, para comparar a pessoa com ela mesma
}
export type Input = {
	id: string,
	facility: string,
	duration: number,
	vacancyPeak: number,
	bonus: number?, -- ocorrência do dia
	finale: boolean,
	secretFound: string?,
	report: { who: boolean, where: boolean, what: boolean },
	answer: { who: string, where: string, what: string },
	tasksDone: number,
	tasksTotal: number,
	documents: number,
	docs: { string }, -- documentos de história/gravações achados pela equipe
	rules: { string }, -- "1".."10"
	members: { Member },
}
export type Grant = {
	expeditionId: string,
	pay: number,
	xp: number,
	stash: { Haul },
	stats: { [string]: number },
	docs: { string },
	rules: { string },
	secrets: { string },
	fragments: { string },
	seen: { [string]: boolean },
	escaped: { [string]: boolean },
	captured: { [string]: number },
	finale: boolean,
}
export type Earned = { titles: { string }, trophies: { string }, sold: number, soldValue: number }

local Rewards = {}

Rewards.ERASED = "▇▇▇▇▇"
local FULL_CREW = 4 -- mínimo de pessoas para contar "voltou a equipe inteira"
local METERS_PER_STUD = 0.28
local HISTORY_MIN = 3 -- expedições antes de a média da própria pessoa pesar no elogio

local RETURNED = { extracted = true, emptyHanded = true, accompanied = true }
local EMPTY = { emptyHanded = true, accompanied = true }

function Rewards.outcomeOf(member: Member): string
	if member.outcome and RETURNED[member.outcome] then
		return member.outcome
	elseif member.status == "extracted" then
		return "extracted"
	elseif member.status == "left" then
		return "left"
	end
	return "absent" -- ausente, ainda capturado ou lá dentro quando tudo fechou
end

-- ===== elogio =====
type Praise = {
	key: string, -- chave no histórico
	typical: number, -- o que já é um bom número numa expedição
	value: (member: Member, returned: boolean, loot: number) -> number,
	one: string,
	many: string,
}
local function count(set: { [string]: any }): number
	local total = 0
	for _ in set do
		total += 1
	end
	return total
end

local PRAISES: { Praise } = {
	{
		key = "rescues",
		typical = 1,
		value = function(member)
			return member.stats.rescues
		end,
		one = "Voltou para buscar alguém.",
		many = "Voltou %d vezes para buscar alguém.",
	},
	{
		key = "secretsFound",
		typical = 1,
		value = function(member)
			return member.stats.secrets
		end,
		one = "Achou uma porta que não está na planta.",
		many = "Achou %d portas que não estão na planta.",
	},
	{
		key = "namesCalled",
		typical = 3,
		value = function(member)
			return member.stats.names
		end,
		one = "Chamou um nome no escuro.",
		many = "Chamou %d nomes no escuro.",
	},
	{
		key = "tasks",
		typical = 1.2,
		value = function(member)
			return member.stats.tasks
		end,
		one = "Deixou um serviço terminado.",
		many = "Deixou %d serviços terminados.",
	},
	{
		key = "documents",
		typical = 3,
		value = function(member)
			return member.stats.documents
		end,
		one = "Leu um papel que estava esperando leitor.",
		many = "Leu %d papéis que estavam esperando leitor.",
	},
	{
		key = "itemsRecovered",
		typical = 3,
		value = function(_, returned, loot)
			return if returned then loot else 0
		end,
		one = "Trouxe uma peça até a saída.",
		many = "Trouxe %d peças até a saída.",
	},
	{
		key = "creaturesMet",
		typical = 2,
		value = function(member)
			return count(member.stats.creaturesEscaped)
		end,
		one = "Encontrou algo no corredor e soube sair de perto.",
		many = "Encontrou %d presenças e soube sair de perto de todas.",
	},
	{
		key = "resourcesUsed",
		typical = 6,
		value = function(member)
			return member.stats.resourcesUsed
		end,
		one = "Usou o material na hora em que fez falta.",
		many = "Usou o material %d vezes, na hora em que fez falta.",
	},
	{
		key = "meters",
		typical = 550,
		value = function(member)
			return math.floor(member.stats.distance * METERS_PER_STUD)
		end,
		one = "Andou um metro a mais do que precisava.",
		many = "Andou %d metros sem perder o caminho.",
	},
}

-- Escolhe o feito que mais se destaca para ESTA pessoa: contra um valor típico e contra a própria média.
function Rewards.commendation(member: Member, returned: boolean, loot: number): string
	local history: { [string]: number } = member.history or {}
	local past = history.expeditions or 0
	local best, bestScore, bestValue = nil :: Praise?, 0, 0
	for _, praise in PRAISES do
		local value = praise.value(member, returned, loot)
		local baseline = praise.typical
		if past >= HISTORY_MIN then
			baseline = (baseline + (history[praise.key] or 0) / past) / 2
		end
		local score = value / baseline
		if value >= 1 and score > bestScore then
			best, bestScore, bestValue = praise, score, value
		end
	end
	if best then
		return if bestValue == 1 then best.one else string.format(best.many, bestValue)
	end
	if returned then
		return "Entrou, contou as pessoas e voltou."
	end
	return if member.status == "left" then "Bateu o ponto antes do fim do turno." else "Ficou até o fim do turno."
end

-- ===== cálculo =====
local function round(value: number): number
	return math.floor(value + 0.5)
end

function Rewards.compute(input: Input): (Types.ResultPayload, { [number]: Grant })
	local R = Balance.Rewards
	local facility = Facilities[input.facility]
	local multiplier = (if facility then facility.reward else 1) * (input.bonus or 1)

	local outcomes, loot, values = {} :: { string }, {} :: { { Haul } }, {} :: { number }
	local fragments, fragmentSet, seenUid = {} :: { string }, {} :: { [string]: boolean }, {} :: { [string]: boolean }
	local returned, present, teamValue, followed = 0, 0, 0, false
	for index, member in input.members do
		local outcome = Rewards.outcomeOf(member)
		outcomes[index] = outcome
		loot[index], values[index] = {}, 0
		if outcome ~= "left" then
			present += 1
		end
		if RETURNED[outcome] then
			returned += 1
			followed = followed or EMPTY[outcome] == true
			for _, entry in member.haul do
				local artifact = Artifacts[entry.id]
				-- o mesmo objeto (uid) nunca é pago duas vezes, mesmo que apareça com duas pessoas
				if artifact and not seenUid[entry.uid] then
					seenUid[entry.uid] = true
					if artifact.kind == "fragment" then
						if not fragmentSet[entry.id] then
							fragmentSet[entry.id] = true
							table.insert(fragments, entry.id)
						end
					else
						table.insert(loot[index], entry)
						values[index] += entry.value
					end
				end
			end
			teamValue += values[index]
		end
	end

	local delivered = returned > 0
	local blanks = 0
	for _, right in { input.report.who, input.report.where, input.report.what } do
		blanks += if right and delivered then 1 else 0
	end
	local perfect = blanks == 3
	local finale = input.finale and followed
	local teamPay = (
		blanks * R.payBlank
		+ input.tasksDone * R.payTask
		+ (if perfect then R.payPerfectReport else 0)
		+ R.payHazard * math.clamp(input.vacancyPeak, 0, 100) / 100
	) * multiplier
	local teamXp = blanks * R.xpBlank
		+ input.tasksDone * R.xpTask
		+ input.documents * R.xpDocument
		+ (if input.secretFound then R.xpSecret else 0)
	local averageHaul = teamValue / math.max(1, returned)
	local wholeCrew = returned >= FULL_CREW and returned == #input.members

	local crew, grants = {} :: { Types.PersonalResult }, {} :: { [number]: Grant }
	for index, member in input.members do
		local outcome, stats = outcomes[index], member.stats
		local back = RETURNED[outcome] == true
		local gone = outcome == "left"
		local pay, xp = 0, stats.rescues * R.xpRescue
		if back then
			pay = R.payBase * multiplier + teamPay
			if EMPTY[outcome] and not finale then
				pay *= R.emptyHandedShare
			end
			xp += R.xpExtract + teamXp
		elseif gone then
			xp += stats.tasks * R.xpTask + stats.documents * R.xpDocument
		else
			pay = R.lostShare * (teamPay + averageHaul)
			xp += teamXp
		end
		pay, xp = round(pay), round(xp)

		crew[index] = {
			userId = member.userId,
			name = if member.erased then Rewards.ERASED else member.name,
			outcome = outcome,
			erased = member.erased,
			documents = stats.documents,
			artifacts = #loot[index],
			value = values[index],
			rescues = stats.rescues,
			captures = stats.captures,
			tasks = stats.tasks,
			secrets = stats.secrets,
			names = stats.names,
			distance = round(stats.distance),
			resourcesUsed = stats.resourcesUsed,
			commendation = Rewards.commendation(member, back, #loot[index]),
			pay = pay,
			xp = xp,
		}
		grants[member.userId] = {
			expeditionId = input.id,
			pay = pay,
			xp = xp,
			stash = loot[index],
			stats = {
				expeditions = 1,
				extracted = if back then 1 else 0,
				itemsRecovered = #loot[index],
				valueRecovered = values[index],
				namesCalled = stats.names,
				rescues = stats.rescues,
				documents = stats.documents,
				tasks = stats.tasks,
				captures = stats.captures,
				resourcesUsed = stats.resourcesUsed,
				meters = math.floor(stats.distance * METERS_PER_STUD),
				creaturesMet = count(stats.creaturesEscaped),
				perfectReports = if back and perfect then 1 else 0,
				accompanied = if outcome == "accompanied" then 1 else 0,
				emptyHanded = if outcome == "emptyHanded" then 1 else 0,
				fullCrewReturns = if wholeCrew then 1 else 0,
				secretsFound = if input.secretFound and not gone then 1 else 0,
			},
			docs = if gone then {} else input.docs,
			rules = if gone then {} else input.rules,
			secrets = if input.secretFound and not gone then { input.secretFound } else {},
			fragments = if gone then {} else fragments,
			seen = stats.creaturesSeen,
			escaped = stats.creaturesEscaped,
			captured = member.captured,
			finale = finale and back,
		}
	end

	local payload: Types.ResultPayload = {
		expeditionId = input.id,
		facility = input.facility,
		outcome = if not delivered then "lost" elseif returned == present then "complete" else "partial",
		duration = input.duration,
		vacancyPeak = input.vacancyPeak,
		report = { who = input.report.who, where = input.report.where, what = input.report.what, answer = input.answer },
		tasksDone = input.tasksDone,
		tasksTotal = input.tasksTotal,
		documents = input.documents,
		secretFound = input.secretFound,
		crew = crew,
		teamValue = teamValue,
		-- Norma 9: conte de novo. Quem saiu sem nada nas mãos não saiu sozinho.
		countAtExit = returned + (if followed then 1 else 0),
		finale = finale,
	}
	return payload, grants
end

-- ===== aplicação no perfil =====
-- Estatísticas que são contagem de outra parte do perfil ficam espelhadas em `stats`, para títulos e tela lerem um lugar só.
local function mirror(profile: Types.Profile)
	local escaped, fragments = 0, 0
	for _, record in profile.creatures do
		escaped += if record.escaped > 0 then 1 else 0
	end
	for _, has in profile.fragments do
		fragments += if has then 1 else 0
	end
	profile.stats.creaturesEscaped = escaped
	profile.stats.fragments = fragments
	profile.stats.finales = profile.finale
end

function Rewards.award(profile: Types.Profile, now: number): ({ string }, { string })
	mirror(profile)
	local titles, trophies = {}, {}
	for id, title in Progress.Titles :: { [string]: any } do
		if not profile.titles[id] and (profile.stats[title.stat] or 0) >= title.goal then
			profile.titles[id] = true
			table.insert(titles, id)
		end
	end
	for id, trophy in Progress.Trophies :: { [string]: any } do
		if not profile.trophies[id] and (profile.stats[trophy.stat] or 0) >= trophy.goal then
			profile.trophies[id] = now
			table.insert(trophies, id)
		end
	end
	table.sort(titles)
	table.sort(trophies)
	return titles, trophies
end

function Rewards.alreadyPaid(profile: Types.Profile, expeditionId: string): boolean
	return table.find(profile.processed, expeditionId) ~= nil
end

-- Paga uma vez. nil = esta expedição já tinha sido paga a este perfil.
function Rewards.apply(profile: Types.Profile, grant: Grant, now: number): Earned?
	if Rewards.alreadyPaid(profile, grant.expeditionId) then
		return nil
	end
	table.insert(profile.processed, grant.expeditionId)
	while #profile.processed > Template.MAX_PROCESSED do
		table.remove(profile.processed, 1)
	end
	Shop.earn(profile, grant.pay)
	profile.xp = math.min(Template.MAX_XP, profile.xp + grant.xp)

	local earned: Earned = { titles = {}, trophies = {}, sold = 0, soldValue = 0 }
	for _, entry in grant.stash do
		local artifact = Artifacts[entry.id]
		-- só guarda preço próprio quando difere do catálogo (a Pedra Morna, por exemplo)
		local fixed = if artifact and artifact.value == entry.value then nil else entry.value
		if #profile.stash < Template.MAX_STASH then
			table.insert(profile.stash, { uid = entry.uid, id = entry.id, value = fixed } :: any)
		else
			-- depósito cheio: a Curadoria compra o excedente na porta, nada se perde
			Shop.earn(profile, entry.value)
			earned.sold += 1
			earned.soldValue += entry.value
		end
	end
	for key, amount in grant.stats do
		if amount > 0 then
			profile.stats[key] = (profile.stats[key] or 0) + amount
		end
	end
	for _, id in grant.docs do
		profile.docs[id] = profile.docs[id] or now
	end
	for _, id in grant.rules do
		profile.rules[id] = true
	end
	for _, id in grant.secrets do
		profile.secrets[id] = true
	end
	for _, id in grant.fragments do
		profile.fragments[id] = true
	end
	local kinds = {} :: { [string]: boolean }
	for _, set in { grant.seen, grant.escaped, grant.captured } :: { { [string]: any } } do
		for kind in set do
			kinds[kind] = true
		end
	end
	for kind in kinds do
		local record = profile.creatures[kind] or { seen = 0, captured = 0, escaped = 0 }
		record.seen += 1 -- quem foi pego ou escapou necessariamente encontrou
		record.captured += grant.captured[kind] or 0
		record.escaped += if grant.escaped[kind] then 1 else 0
		profile.creatures[kind] = record
	end
	if grant.finale then
		profile.finale += 1
	end
	earned.titles, earned.trophies = Rewards.award(profile, now)
	return earned
end

return Rewards
