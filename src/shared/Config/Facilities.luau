--!strict
--[[
	As três instalações. O gerador lê tamanho, setores, saídas e tarefas; o servidor lê criaturas e desbloqueio.
	`sectors`: quantas salas de cada setor (min..max). A soma define o tamanho da expedição (24–34 salas).
	`wings`: quais setores ficam vizinhos (ala), para a planta parecer projetada por gente.
	`tint`: multiplica as cores das paredes/pisos para dar clima próprio a cada lugar.
]]

export type Facility = {
	id: string,
	name: string,
	place: string,
	summary: string,
	width: number, -- ladrilhos
	depth: number,
	sectors: { [string]: { number } }, -- {min, max}
	wings: { { string } },
	basement: { chance: number, rooms: { number } }, -- ala subterrânea anexa, ligada por escada
	exits: { official: { string }, emergency: { string } },
	tasks: { string },
	taskCount: { number },
	creatures: { [string]: number }, -- peso de aparição
	secrets: { string },
	secretChance: number,
	unlock: { xp: number, docs: number },
	danger: number, -- 1..3, mostrado no mapa da base
	tint: { wall: { number }, floor: { number }, light: { number } },
	ambientColor: { number },
	fogColor: { number },
	reward: number, -- multiplicador de pagamento
}

local Facilities: { [string]: Facility } = {
	barro_preto = {
		id = "barro_preto",
		name = "Sanatório Barro Preto",
		place = "Barro Preto — ativo de 1962 a 1983",
		summary = "Hospital de repouso para funcionários que voltaram do trabalho acompanhados.",
		width = 38,
		depth = 30,
		sectors = {
			enfermaria = { 4, 5 },
			observacao = { 2, 3 },
			arquivo = { 2, 3 },
			escritorio = { 3, 4 },
			administracao = { 2, 3 },
			manutencao = { 3, 4 },
			laboratorio = { 1, 2 },
			maquinas = { 2, 3 },
			contencao = { 1, 2 },
		},
		wings = {
			{ "enfermaria", "laboratorio", "observacao" },
			{ "administracao", "escritorio", "arquivo" },
			{ "manutencao", "maquinas", "contencao" },
		},
		basement = { chance = 0.55, rooms = { 2, 3 } },
		exits = { official = { "elevador", "doca" }, emergency = { "escada", "doca" } },
		tasks = { "energia", "relogios", "transmissao", "inventario", "amostra", "valvulas" },
		taskCount = { 2, 2 },
		creatures = { plantonista = 5, acompanhante = 4, arquivista = 3, observado = 3, surdina = 2, inquilino = 2 },
		secrets = { "quarto44", "jantar", "maquete" },
		secretChance = 0.5,
		unlock = { xp = 0, docs = 0 },
		danger = 1,
		tint = { wall = { 1, 1, 1 }, floor = { 1, 1, 1 }, light = { 1, 1, 1 } },
		ambientColor = { 26, 30, 29 },
		fogColor = { 30, 36, 34 },
		reward = 1,
	},
	morro_do_eco = {
		id = "morro_do_eco",
		name = "Estação Morro do Eco",
		place = "Morro do Eco — ativa de 1964 a 1983",
		summary = "Onde o Instituto aprendeu a medir o silêncio, e o silêncio aprendeu a medir de volta.",
		width = 40,
		depth = 32,
		sectors = {
			laboratorio = { 4, 5 },
			observacao = { 3, 3 },
			maquinas = { 3, 3 },
			contencao = { 2, 3 },
			escritorio = { 2, 3 },
			administracao = { 1, 2 },
			arquivo = { 1, 2 },
			manutencao = { 2, 3 },
			enfermaria = { 1, 2 },
		},
		wings = {
			{ "laboratorio", "observacao", "contencao" },
			{ "maquinas", "manutencao" },
			{ "escritorio", "administracao", "arquivo", "enfermaria" },
		},
		basement = { chance = 0.7, rooms = { 2, 4 } },
		exits = { official = { "elevador", "trilhos", "doca" }, emergency = { "escada", "doca" } },
		tasks = { "transmissao", "energia", "amostra", "valvulas", "inventario", "relogios" },
		taskCount = { 2, 3 },
		creatures = { surdina = 5, observado = 5, inquilino = 3, plantonista = 2, arquivista = 2, acompanhante = 3 },
		secrets = { "deposito1983", "maquete", "jantar" },
		secretChance = 0.5,
		unlock = { xp = 450, docs = 6 },
		danger = 2,
		tint = { wall = { 0.88, 0.94, 1.0 }, floor = { 0.9, 0.95, 1.0 }, light = { 0.92, 0.98, 1.06 } },
		ambientColor = { 22, 27, 33 },
		fogColor = { 26, 32, 40 },
		reward = 1.3,
	},
	poco_zero = {
		id = "poco_zero",
		name = "Complexo Poço Zero",
		place = "Poço Zero — sondagem iniciada em 1959",
		summary = "O buraco de onde tiraram a primeira coisa. Tudo que veio depois é o mundo pedindo de volta.",
		width = 40,
		depth = 32,
		sectors = {
			contencao = { 3, 3 },
			manutencao = { 4, 5 },
			administracao = { 2, 3 },
			maquinas = { 3, 3 },
			laboratorio = { 2, 3 },
			arquivo = { 1, 2 },
			escritorio = { 1, 2 },
			observacao = { 1, 2 },
			enfermaria = { 1, 2 },
		},
		wings = {
			{ "contencao", "laboratorio", "observacao" },
			{ "manutencao", "maquinas" },
			{ "administracao", "escritorio", "arquivo", "enfermaria" },
		},
		basement = { chance = 1, rooms = { 4, 5 } },
		exits = { official = { "trilhos", "elevador", "doca" }, emergency = { "escada", "doca" } },
		tasks = { "valvulas", "amostra", "energia", "inventario", "transmissao", "relogios" },
		taskCount = { 2, 3 },
		creatures = { inquilino = 5, acompanhante = 4, plantonista = 3, surdina = 3, observado = 3, arquivista = 3 },
		secrets = { "vao", "deposito1983", "quarto44" },
		secretChance = 0.5,
		unlock = { xp = 1200, docs = 16 },
		danger = 3,
		tint = { wall = { 1.08, 1, 0.9 }, floor = { 1.06, 0.98, 0.88 }, light = { 1.05, 0.94, 0.82 } },
		ambientColor = { 31, 28, 25 },
		fogColor = { 40, 31, 24 },
		reward = 1.65,
	},
}

return Facilities
