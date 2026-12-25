--!strict
-- Progressão: melhorias permanentes, expansões da base, cosméticos, títulos, troféus e níveis. Nada disso é pago com Robux.
local P = {}

-- Níveis de "tempo de casa" (xp acumulado)
P.Ranks = {
	{ xp = 0, name = "Avulso" },
	{ xp = 120, name = "Contratado" },
	{ xp = 320, name = "Auxiliar de Acervo" },
	{ xp = 650, name = "Recolhedor" },
	{ xp = 1100, name = "Recolhedor Pleno" },
	{ xp = 1800, name = "Conferente" },
	{ xp = 2800, name = "Encarregado" },
	{ xp = 4200, name = "Fiel de Depósito" },
	{ xp = 6200, name = "Curador Adjunto" },
}

-- Melhorias: efeito pequeno e com teto. `step` é o ganho por nível.
P.Upgrades = {
	mochila = {
		id = "mochila",
		name = "Mochila reforçada",
		desc = "+1,5 kg por nível",
		max = 4,
		step = 1.5,
		cost = { 80, 140, 220, 340 },
	},
	bolsos = { id = "bolsos", name = "Bolsos extras", desc = "+1 espaço por nível", max = 2, step = 1, cost = { 200, 420 } },
	baterias = {
		id = "baterias",
		name = "Pilhas alcalinas",
		desc = "+8% de bateria por nível",
		max = 4,
		step = 0.08,
		cost = { 70, 120, 190, 280 },
	},
	solado = {
		id = "solado",
		name = "Solado de feltro",
		desc = "-7% de ruído ao andar por nível",
		max = 3,
		step = 0.07,
		cost = { 90, 170, 290 },
	},
	folego = { id = "folego", name = "Fôlego", desc = "+8% de fôlego por nível", max = 3, step = 0.08, cost = { 90, 170, 290 } },
	maos_firmes = {
		id = "maos_firmes",
		name = "Mãos firmes",
		desc = "Resgates 8% mais rápidos por nível",
		max = 3,
		step = 0.08,
		cost = { 100, 190, 320 },
	},
	olho_clinico = {
		id = "olho_clinico",
		name = "Olho clínico",
		desc = "Mostra peso e valor ao examinar um objeto",
		max = 1,
		step = 1,
		cost = { 160 },
	},
}

-- Expansões da base (mudam o galpão e trazem função)
P.Expansions = {
	enfermaria = { id = "enfermaria", name = "Enfermaria", desc = "Uma bandagem a mais na requisição da equipe.", cost = 260, xp = 200 },
	sala_radio = {
		id = "sala_radio",
		name = "Sala de Rádio",
		desc = "A Curadoria avisa qual saída oficial está de pé antes da descida.",
		cost = 320,
		xp = 300,
	},
	arquivo = {
		id = "arquivo",
		name = "Arquivo Próprio",
		desc = "Mural de investigação: liga documentos e mostra o que falta em cada dossiê.",
		cost = 380,
		xp = 450,
	},
	trofeus = { id = "trofeus", name = "Estante de Troféus", desc = "Expõe a coleção da equipe.", cost = 220, xp = 150 },
	jardim = {
		id = "jardim",
		name = "Jardim de Inverno",
		desc = "Um lugar que não é escuro. Samambaias, rádio baixo, chuva no telhado.",
		cost = 500,
		xp = 800,
	},
}
P.ExpansionOrder = { "trofeus", "enfermaria", "sala_radio", "arquivo", "jardim" }

-- Cosméticos: uniform (colete), lamp (cor da lanterna), patch (emblema), decor (tema da base)
P.Cosmetics = {
	uni_padrao = { id = "uni_padrao", slot = "uniform", name = "Colete cáqui", color = { 138, 118, 82 }, cost = 0, xp = 0 },
	uni_verde = { id = "uni_verde", slot = "uniform", name = "Colete da Enfermagem", color = { 104, 142, 120 }, cost = 90, xp = 60 },
	uni_azul = { id = "uni_azul", slot = "uniform", name = "Macacão do Eco", color = { 62, 88, 118 }, cost = 120, xp = 300 },
	uni_ocre = { id = "uni_ocre", slot = "uniform", name = "Gibão da Sondagem", color = { 156, 94, 52 }, cost = 160, xp = 900 },
	uni_1983 = { id = "uni_1983", slot = "uniform", name = "Uniforme de 1983", color = { 58, 56, 52 }, cost = 300, xp = 1800 },
	lamp_padrao = { id = "lamp_padrao", slot = "lamp", name = "Facho neutro", color = { 255, 240, 214 }, cost = 0, xp = 0 },
	lamp_ambar = { id = "lamp_ambar", slot = "lamp", name = "Facho âmbar", color = { 255, 206, 138 }, cost = 80, xp = 100 },
	lamp_fria = { id = "lamp_fria", slot = "lamp", name = "Facho frio", color = { 214, 232, 255 }, cost = 80, xp = 100 },
	patch_nenhum = { id = "patch_nenhum", slot = "patch", name = "Sem emblema", color = { 0, 0, 0 }, cost = 0, xp = 0 },
	patch_mao = { id = "patch_mao", slot = "patch", name = "Mão aberta", color = { 214, 204, 176 }, cost = 60, xp = 60 },
	patch_44 = { id = "patch_44", slot = "patch", name = "44", color = { 166, 58, 43 }, cost = 150, xp = 700 },
	decor_padrao = { id = "decor_padrao", slot = "decor", name = "Galpão cru", color = { 150, 140, 122 }, cost = 0, xp = 0 },
	decor_verde = { id = "decor_verde", slot = "decor", name = "Repartição verde", color = { 96, 128, 108 }, cost = 180, xp = 250 },
	decor_festa = {
		id = "decor_festa",
		slot = "decor",
		name = "Festa de fim de ano de 1982",
		color = { 168, 74, 58 },
		cost = 260,
		xp = 600,
	},
}

-- Títulos e troféus: `stat` >= `goal` no perfil
P.Titles = {
	avulso = { id = "avulso", name = "Avulso", stat = "expeditions", goal = 0 },
	maos_cheias = { id = "maos_cheias", name = "Mãos Cheias", stat = "itemsRecovered", goal = 40 },
	quem_volta = { id = "quem_volta", name = "Quem Sempre Volta", stat = "extracted", goal = 20 },
	voz_no_radio = { id = "voz_no_radio", name = "Voz no Rádio", stat = "namesCalled", goal = 60 },
	quem_busca = { id = "quem_busca", name = "Quem Vai Buscar", stat = "rescues", goal = 15 },
	arquivo_vivo = { id = "arquivo_vivo", name = "Arquivo Vivo", stat = "documents", goal = 40 },
	sem_lacunas = { id = "sem_lacunas", name = "Sem Lacunas", stat = "perfectReports", goal = 8 },
	acompanhado = { id = "acompanhado", name = "Acompanhado", stat = "accompanied", goal = 1 },
	maos_vazias = { id = "maos_vazias", name = "De Mãos Vazias", stat = "finales", goal = 1 },
}
P.Trophies = {
	primeira_volta = {
		id = "primeira_volta",
		name = "Primeira volta",
		desc = "Sair vivo de uma expedição.",
		stat = "extracted",
		goal = 1,
	},
	equipe_inteira = {
		id = "equipe_inteira",
		name = "Contaram de novo",
		desc = "Voltar com a equipe inteira (4+).",
		stat = "fullCrewReturns",
		goal = 1,
	},
	relatorio = { id = "relatorio", name = "Nenhuma lacuna", desc = "Preencher certo as três lacunas.", stat = "perfectReports", goal = 1 },
	seis = { id = "seis", name = "Os seis vazios", desc = "Escapar das seis criaturas.", stat = "creaturesEscaped", goal = 6 },
	segredo = { id = "segredo", name = "Não consta", desc = "Achar uma sala que não está na planta.", stat = "secretsFound", goal = 1 },
	resgate = { id = "resgate", name = "Um objeto na mão certa", desc = "Resgatar 10 colegas.", stat = "rescues", goal = 10 },
	peca = { id = "peca", name = "A Primeira Peça", desc = "Reunir os três fragmentos.", stat = "fragments", goal = 3 },
	devolucao = {
		id = "devolucao",
		name = "Devolução",
		desc = "Sair de mãos vazias quando tudo estava no lugar.",
		stat = "finales",
		goal = 1,
	},
}

return P
