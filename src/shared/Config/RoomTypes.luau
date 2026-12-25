--!strict
--[[
	Tipos de sala. Tamanhos em ladrilhos (5 studs), sempre medidos na planta (largura x profundidade; o gerador pode girar 90°).
	`kit` = "Arquivo.funcao" em Shared/Gen/Kits: quem mobilia a sala.
	`provides` = pontos que o kit PRECISA criar (o validador confere).
	`max` = quantas por mapa. `weight` = chance relativa dentro do setor.
]]

export type RoomType = {
	id: string,
	name: string,
	sector: string,
	minW: number,
	maxW: number,
	minD: number,
	maxD: number,
	height: number?, -- pé-direito; padrão Balance.CEILING
	weight: number,
	max: number,
	kit: string,
	provides: { [string]: number }, -- SpotKind (ou "task:papel") -> mínimo
	tags: { string }?,
}

local RoomTypes: { [string]: RoomType } = {}

local function add(t: RoomType)
	RoomTypes[t.id] = t
end

-- Entrada
add({
	id = "recepcao",
	name = "RECEPÇÃO",
	sector = "entrada",
	minW = 7,
	maxW = 9,
	minD = 6,
	maxD = 8,
	height = 15,
	weight = 1,
	max = 1,
	kit = "Entrada.recepcao",
	provides = { spawn = 6, paper = 2, poster = 1, gauge = 1 },
})

-- Laboratórios
add({
	id = "lab_quimica",
	name = "LABORATÓRIO DE AMOSTRAS",
	sector = "laboratorio",
	minW = 5,
	maxW = 7,
	minD = 5,
	maxD = 7,
	weight = 3,
	max = 2,
	kit = "Laboratorio.quimica",
	provides = { paper = 2, loot = 3, supply = 1, ["task:item"] = 1 },
})
add({
	id = "lab_vacuo",
	name = "LABORATÓRIO DE VÁCUO",
	sector = "laboratorio",
	minW = 6,
	maxW = 8,
	minD = 5,
	maxD = 7,
	weight = 2,
	max = 1,
	kit = "Laboratorio.vacuo",
	provides = { paper = 2, loot = 2, artifact = 1, gauge = 1, ["task:item"] = 1 },
})
add({
	id = "lab_acustica",
	name = "CÂMARA DO SILÊNCIO",
	sector = "laboratorio",
	minW = 4,
	maxW = 6,
	minD = 4,
	maxD = 6,
	weight = 2,
	max = 1,
	kit = "Laboratorio.acustica",
	provides = { paper = 1, loot = 1, artifact = 1, corner = 1 },
	tags = { "silencio" },
})

-- Enfermaria
add({
	id = "enf_leitos",
	name = "ENFERMARIA",
	sector = "enfermaria",
	minW = 6,
	maxW = 9,
	minD = 5,
	maxD = 6,
	weight = 3,
	max = 2,
	kit = "Enfermaria.leitos",
	provides = { bed = 3, hide = 1, paper = 1, loot = 1, supply = 1 },
})
add({
	id = "enf_consultorio",
	name = "CONSULTÓRIO",
	sector = "enfermaria",
	minW = 4,
	maxW = 5,
	minD = 4,
	maxD = 5,
	weight = 3,
	max = 2,
	kit = "Enfermaria.consultorio",
	provides = { paper = 2, loot = 2, hide = 1, ["task:clock"] = 1 },
})
add({
	id = "enf_cirurgia",
	name = "SALA DE PROCEDIMENTOS",
	sector = "enfermaria",
	minW = 5,
	maxW = 6,
	minD = 5,
	maxD = 6,
	weight = 2,
	max = 1,
	kit = "Enfermaria.cirurgia",
	provides = { bed = 1, paper = 1, loot = 2, supply = 1, ["task:item"] = 1 },
})
add({
	id = "enf_farmacia",
	name = "FARMÁCIA",
	sector = "enfermaria",
	minW = 3,
	maxW = 5,
	minD = 4,
	maxD = 5,
	weight = 2,
	max = 1,
	kit = "Enfermaria.farmacia",
	provides = { paper = 1, supply = 3, loot = 1 },
})

-- Observação
add({
	id = "obs_espelho",
	name = "SALA DE OBSERVAÇÃO",
	sector = "observacao",
	minW = 5,
	maxW = 7,
	minD = 5,
	maxD = 7,
	weight = 3,
	max = 2,
	kit = "Observacao.espelho",
	provides = { vantage = 1, paper = 2, loot = 1, ["task:meter"] = 1 },
})
add({
	id = "obs_projecao",
	name = "SALA DE PROJEÇÃO",
	sector = "observacao",
	minW = 6,
	maxW = 8,
	minD = 5,
	maxD = 7,
	weight = 2,
	max = 1,
	kit = "Observacao.projecao",
	provides = { vantage = 1, paper = 1, loot = 2, hide = 1 },
})

-- Contenção
add({
	id = "cont_celas",
	name = "CELAS DE CONTENÇÃO",
	sector = "contencao",
	minW = 6,
	maxW = 8,
	minD = 5,
	maxD = 7,
	weight = 3,
	max = 1,
	kit = "Contencao.celas",
	provides = { vantage = 1, paper = 1, loot = 2, corner = 1 },
})
add({
	id = "cont_camara",
	name = "CÂMARA DE CONTENÇÃO",
	sector = "contencao",
	minW = 5,
	maxW = 7,
	minD = 5,
	maxD = 7,
	height = 16,
	weight = 3,
	max = 1,
	kit = "Contencao.camara",
	provides = { artifact = 1, paper = 1, gauge = 1, ["task:sample"] = 1, ["task:deadman"] = 1 },
})
add({
	id = "cont_triagem",
	name = "TRIAGEM",
	sector = "contencao",
	minW = 4,
	maxW = 6,
	minD = 4,
	maxD = 5,
	weight = 2,
	max = 1,
	kit = "Contencao.triagem",
	provides = { paper = 2, loot = 2, hide = 1, ["task:item"] = 1 },
})

-- Casa de máquinas (instalações técnicas)
add({
	id = "maq_gerador",
	name = "GERADOR",
	sector = "maquinas",
	minW = 6,
	maxW = 7,
	minD = 5,
	maxD = 7,
	height = 15,
	weight = 3,
	max = 1,
	kit = "Maquinas.gerador",
	provides = { paper = 1, loot = 1, supply = 1, ["task:breaker"] = 1, ["task:fusebox"] = 1 },
})
add({
	id = "maq_eletrica",
	name = "QUADRO ELÉTRICO",
	sector = "maquinas",
	minW = 4,
	maxW = 6,
	minD = 4,
	maxD = 5,
	weight = 3,
	max = 1,
	kit = "Maquinas.eletrica",
	provides = { paper = 1, supply = 1, ["task:breaker"] = 1 },
})
add({
	id = "maq_radio",
	name = "SALA DE TRANSMISSÃO",
	sector = "maquinas",
	minW = 4,
	maxW = 6,
	minD = 4,
	maxD = 6,
	weight = 3,
	max = 1,
	kit = "Maquinas.radio",
	provides = { paper = 2, loot = 2, ["task:console"] = 1 },
})

-- Subsolo
add({
	id = "sub_galeria",
	name = "GALERIA",
	sector = "subsolo",
	minW = 6,
	maxW = 9,
	minD = 4,
	maxD = 6,
	height = 12,
	weight = 3,
	max = 2,
	kit = "Subsolo.galeria",
	provides = { corner = 1, paper = 1, loot = 1, ["task:valve"] = 1 },
})
add({
	id = "sub_cisterna",
	name = "CISTERNA",
	sector = "subsolo",
	minW = 6,
	maxW = 8,
	minD = 6,
	maxD = 8,
	height = 15,
	weight = 2,
	max = 1,
	kit = "Subsolo.cisterna",
	provides = { corner = 1, paper = 1, loot = 1, ["task:valve"] = 1, vantage = 1 },
})
add({
	id = "sub_deposito",
	name = "DEPÓSITO SUBTERRÂNEO",
	sector = "subsolo",
	minW = 5,
	maxW = 7,
	minD = 5,
	maxD = 6,
	height = 12,
	weight = 2,
	max = 1,
	kit = "Subsolo.deposito",
	provides = { loot = 3, bigloot = 1, supply = 1, paper = 1, artifact = 1 },
})

-- Arquivo
add({
	id = "arq_estantes",
	name = "ARQUIVO MORTO",
	sector = "arquivo",
	minW = 6,
	maxW = 9,
	minD = 5,
	maxD = 8,
	weight = 3,
	max = 2,
	kit = "Arquivo.estantes",
	provides = { cabinet = 4, paper = 3, loot = 1, corner = 1 },
})
add({
	id = "arq_leitura",
	name = "SALA DE LEITURA",
	sector = "arquivo",
	minW = 5,
	maxW = 7,
	minD = 4,
	maxD = 6,
	weight = 2,
	max = 1,
	kit = "Arquivo.leitura",
	provides = { cabinet = 1, paper = 3, loot = 2, ["task:clock"] = 1 },
})
add({
	id = "arq_microfilme",
	name = "MICROFILMAGEM",
	sector = "arquivo",
	minW = 4,
	maxW = 5,
	minD = 4,
	maxD = 5,
	weight = 2,
	max = 1,
	kit = "Arquivo.microfilme",
	provides = { cabinet = 2, paper = 2, loot = 2 },
})

-- Escritórios
add({
	id = "esc_datilografia",
	name = "DATILOGRAFIA",
	sector = "escritorio",
	minW = 6,
	maxW = 9,
	minD = 5,
	maxD = 7,
	weight = 3,
	max = 1,
	kit = "Escritorio.datilografia",
	provides = { paper = 3, loot = 2, cabinet = 1, bigloot = 1, ["task:item"] = 1 },
})
add({
	id = "esc_sala",
	name = "ESCRITÓRIO",
	sector = "escritorio",
	minW = 4,
	maxW = 5,
	minD = 4,
	maxD = 5,
	weight = 4,
	max = 3,
	kit = "Escritorio.sala",
	provides = { paper = 2, loot = 2, cabinet = 1, hide = 1, ["task:clock"] = 1 },
})
add({
	id = "esc_telefonia",
	name = "MESA TELEFÔNICA",
	sector = "escritorio",
	minW = 4,
	maxW = 6,
	minD = 4,
	maxD = 5,
	weight = 2,
	max = 1,
	kit = "Escritorio.telefonia",
	provides = { paper = 2, loot = 1, ["task:meter"] = 1 },
})

-- Administração
add({
	id = "adm_diretoria",
	name = "DIRETORIA",
	sector = "administracao",
	minW = 5,
	maxW = 7,
	minD = 5,
	maxD = 7,
	weight = 3,
	max = 1,
	kit = "Administracao.diretoria",
	provides = { paper = 2, loot = 3, bigloot = 1, ["task:clock"] = 1 },
})
add({
	id = "adm_reuniao",
	name = "SALA DE REUNIÕES",
	sector = "administracao",
	minW = 6,
	maxW = 8,
	minD = 5,
	maxD = 6,
	weight = 2,
	max = 1,
	kit = "Administracao.reuniao",
	provides = { paper = 2, loot = 1, poster = 1, ["task:clock"] = 1 },
})
add({
	id = "adm_ponto",
	name = "RELÓGIO DE PONTO",
	sector = "administracao",
	minW = 4,
	maxW = 5,
	minD = 4,
	maxD = 5,
	weight = 3,
	max = 1,
	kit = "Administracao.ponto",
	provides = { paper = 2, cabinet = 1, poster = 1, loot = 1 },
})

-- Manutenção
add({
	id = "man_oficina",
	name = "OFICINA",
	sector = "manutencao",
	minW = 5,
	maxW = 7,
	minD = 5,
	maxD = 6,
	weight = 3,
	max = 1,
	kit = "Manutencao.oficina",
	provides = { supply = 2, loot = 2, paper = 1, bigloot = 1, ["task:breaker"] = 1, ["task:item"] = 1 },
})
add({
	id = "man_lavanderia",
	name = "LAVANDERIA",
	sector = "manutencao",
	minW = 5,
	maxW = 7,
	minD = 4,
	maxD = 6,
	weight = 2,
	max = 1,
	kit = "Manutencao.lavanderia",
	provides = { hide = 2, loot = 1, paper = 1, ["task:valve"] = 1 },
})
add({
	id = "man_vestiario",
	name = "VESTIÁRIO",
	sector = "manutencao",
	minW = 4,
	maxW = 6,
	minD = 4,
	maxD = 5,
	weight = 2,
	max = 1,
	kit = "Manutencao.vestiario",
	provides = { hide = 2, loot = 2, paper = 1, supply = 1, poster = 1 },
})
add({
	id = "man_copa",
	name = "COPA",
	sector = "manutencao",
	minW = 3,
	maxW = 5,
	minD = 4,
	maxD = 5,
	weight = 3,
	max = 1,
	kit = "Manutencao.copa",
	provides = { loot = 2, paper = 1, supply = 1, poster = 1 },
})
add({
	id = "banheiro",
	name = "SANITÁRIO",
	sector = "manutencao",
	minW = 3,
	maxW = 4,
	minD = 4,
	maxD = 5,
	weight = 3,
	max = 2,
	kit = "Manutencao.banheiro",
	provides = { hide = 1, paper = 1 },
})

-- Circulação e escada (sem kit de mobília pesada)
add({
	id = "corredor",
	name = "",
	sector = "circulacao",
	minW = 2,
	maxW = 60,
	minD = 2,
	maxD = 60,
	height = 11.5,
	weight = 0,
	max = 99,
	kit = "Circulacao.corredor",
	provides = {},
})
add({
	id = "tunel",
	name = "",
	sector = "subsolo",
	minW = 2,
	maxW = 60,
	minD = 2,
	maxD = 60,
	height = 10,
	weight = 0,
	max = 99,
	kit = "Circulacao.tunel",
	provides = {},
})
add({
	id = "escada",
	name = "SUBSOLO",
	sector = "circulacao",
	minW = 2,
	maxW = 2,
	minD = 6,
	maxD = 7,
	height = 11.5,
	weight = 0,
	max = 2,
	kit = "Circulacao.escada",
	provides = {},
})

-- Saídas
add({
	id = "saida_elevador",
	name = "ELEVADOR DE CARGA",
	sector = "saida",
	minW = 5,
	maxW = 6,
	minD = 5,
	maxD = 6,
	height = 15,
	weight = 0,
	max = 1,
	kit = "Saida.elevador",
	provides = { ["exit:panel"] = 1, ["exit:zone"] = 1, ["exit:turnstile"] = 1, poster = 1 },
})
add({
	id = "saida_doca",
	name = "DOCA DE AMBULÂNCIAS",
	sector = "saida",
	minW = 6,
	maxW = 8,
	minD = 6,
	maxD = 7,
	height = 15,
	weight = 0,
	max = 1,
	kit = "Saida.doca",
	provides = { ["exit:panel"] = 1, ["exit:crank"] = 1, ["exit:zone"] = 1, ["exit:turnstile"] = 1, poster = 1 },
})
add({
	id = "saida_trilhos",
	name = "PLATAFORMA DE VAGONETES",
	sector = "saida",
	minW = 7,
	maxW = 9,
	minD = 5,
	maxD = 6,
	height = 14,
	weight = 0,
	max = 1,
	kit = "Saida.trilhos",
	provides = { ["exit:panel"] = 1, ["exit:switch"] = 1, ["exit:zone"] = 1, ["exit:turnstile"] = 1, poster = 1 },
})
add({
	id = "saida_escada",
	name = "ESCADA DE EMERGÊNCIA",
	sector = "saida",
	minW = 4,
	maxW = 5,
	minD = 4,
	maxD = 5,
	height = 15,
	weight = 0,
	max = 1,
	kit = "Saida.escada",
	provides = { ["exit:panel"] = 1, ["exit:zone"] = 1, ["exit:turnstile"] = 1, poster = 1 },
})

-- Secretas (o gerador escolhe por Config.Secrets, não por peso)
add({
	id = "sec_quarto44",
	name = "",
	sector = "secreta",
	minW = 7,
	maxW = 9,
	minD = 5,
	maxD = 6,
	weight = 0,
	max = 1,
	kit = "Secretas.quarto44",
	provides = { bed = 1, paper = 2, artifact = 1 },
})
add({
	id = "sec_jantar",
	name = "",
	sector = "secreta",
	minW = 5,
	maxW = 6,
	minD = 5,
	maxD = 6,
	height = 11,
	weight = 0,
	max = 1,
	kit = "Secretas.jantar",
	provides = { paper = 2, artifact = 1 },
})
add({
	id = "sec_deposito1983",
	name = "",
	sector = "secreta",
	minW = 7,
	maxW = 8,
	minD = 6,
	maxD = 7,
	height = 15,
	weight = 0,
	max = 1,
	kit = "Secretas.deposito1983",
	provides = { paper = 2, artifact = 1 },
})
add({
	id = "sec_maquete",
	name = "",
	sector = "secreta",
	minW = 5,
	maxW = 6,
	minD = 5,
	maxD = 6,
	weight = 0,
	max = 1,
	kit = "Secretas.maquete",
	provides = { paper = 2, artifact = 1 },
})
add({
	id = "sec_vao",
	name = "",
	sector = "secreta",
	minW = 6,
	maxW = 7,
	minD = 6,
	maxD = 7,
	height = 18,
	weight = 0,
	max = 1,
	kit = "Secretas.vao",
	provides = { paper = 1, artifact = 1 },
})

return RoomTypes
