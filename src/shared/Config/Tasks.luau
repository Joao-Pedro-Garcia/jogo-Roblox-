--!strict
--[[
	Tarefas. Todas são possíveis para UMA pessoa; em dupla ficam mais rápidas ou mais seguras.
	`roles`: pontos necessários — cada um é um Spot kind = "task" com `tag` igual ao papel. `count` = quantos (min).
	`distinctRooms`: os pontos precisam ficar em salas diferentes.
]]
export type TaskDef = {
	id: string,
	name: string,
	brief: string, -- o que aparece na prancheta
	coop: string, -- por que ajuda ter mais alguém
	roles: { { role: string, count: number, distinctRooms: boolean } },
	supplies: { string }?, -- colocações extras obrigatórias (ex.: fusíveis)
	needsDoc: boolean, -- depende de pista escrita (gerada junto)
}

local Tasks: { [string]: TaskDef } = {
	energia = {
		id = "energia",
		name = "Restabelecer a energia",
		brief = "Achar 2 fusíveis, repor no gerador e armar os dois disjuntores em sequência.",
		coop = "Com duas pessoas, cada uma cuida de um disjuntor.",
		roles = { { role = "fusebox", count = 1, distinctRooms = true }, { role = "breaker", count = 2, distinctRooms = true } },
		supplies = { "fusivel", "fusivel" },
		needsDoc = false,
	},
	relogios = {
		id = "relogios",
		name = "Acertar os relógios",
		brief = "Três relógios pararam em horas diferentes. Deixe todos na hora do ocorrido.",
		coop = "Um lê a hora no documento, os outros acertam.",
		roles = { { role = "clock", count = 3, distinctRooms = true } },
		needsDoc = true,
	},
	transmissao = {
		id = "transmissao",
		name = "Restabelecer a transmissão",
		brief = "Ler a frequência no medidor e sintonizar o console. Ela muda a cada 45 segundos.",
		coop = "Um fica no medidor e dita pelo rádio.",
		roles = { { role = "console", count = 1, distinctRooms = true }, { role = "meter", count = 1, distinctRooms = true } },
		needsDoc = false,
	},
	valvulas = {
		id = "valvulas",
		name = "Drenar a galeria",
		brief = "Abrir três registros na ordem da ordem de serviço.",
		coop = "Um lê a ordem de serviço, os outros esperam nos registros.",
		roles = { { role = "valve", count = 3, distinctRooms = false } },
		needsDoc = true,
	},
	amostra = {
		id = "amostra",
		name = "Recolher a amostra da contenção",
		brief = "A câmara só fica aberta enquanto o pedal de segurança estiver pressionado.",
		coop = "Um segura o pedal, outro entra. Sozinho: deixe um objeto pesado no pedal.",
		roles = { { role = "deadman", count = 1, distinctRooms = false }, { role = "sample", count = 1, distinctRooms = false } },
		needsDoc = false,
	},
	inventario = {
		id = "inventario",
		name = "Fechar o inventário",
		brief = "Conferir cinco etiquetas de patrimônio. Uma delas não consta na lista. Dê baixa nela.",
		coop = "Dividam as salas e ditem os números pelo rádio.",
		roles = { { role = "item", count = 5, distinctRooms = false } },
		needsDoc = true,
	},
}

return Tasks
