--!strict
--[[
	Saídas. Cada mapa tem DUAS: a oficial (precisa de condição, segura) e a de emergência (sempre possível, sai cara).
	`exit:panel` inicia; `exit:zone` é a área de embarque; `exit:turnstile` é a catraca com a placa MOSTRE AS MÃOS.
]]
export type ExitDef = {
	id: string,
	name: string,
	roomType: string,
	brief: string,
	callTime: number, -- segundos entre acionar e abrir
	openTime: number, -- segundos aberta antes de partir sozinha
	noise: number, -- ruído contínuo enquanto chama
	trips: number, -- quantas viagens
	returnTime: number,
	maxWeight: number?, -- limite por pessoa (emergência)
	vacancy: number, -- quanto a Vacância sobe ao acionar
	needs: { string }, -- "power" | "key" | "crank" | "switch" | "chain"
	solo: string, -- alternativa para quem está sozinho
}

local Exits: { [string]: ExitDef } = {
	elevador = {
		id = "elevador",
		name = "Elevador de carga",
		roomType = "saida_elevador",
		brief = "Precisa de energia. Sem ela, dá para subir na manivela: mais lento e barulhento.",
		callTime = 45,
		openTime = 40,
		noise = 48,
		trips = 2,
		returnTime = 40,
		vacancy = 4,
		needs = { "power" },
		solo = "manivela: 90 s em vez de 45 s",
	},
	doca = {
		id = "doca",
		name = "Doca de ambulâncias",
		roomType = "saida_doca",
		brief = "Chave da ambulância no claviculário e portão levantado na manivela.",
		callTime = 30,
		openTime = 60,
		noise = 42,
		trips = 1,
		returnTime = 0,
		vacancy = 5,
		needs = { "key", "crank" },
		solo = "a manivela trava a cada volta: dá para soltar e continuar",
	},
	trilhos = {
		id = "trilhos",
		name = "Vagonete da mina",
		roomType = "saida_trilhos",
		brief = "Virar a agulha dos trilhos e soltar o freio.",
		callTime = 35,
		openTime = 60,
		noise = 46,
		trips = 1,
		returnTime = 0,
		vacancy = 5,
		needs = { "switch" },
		solo = "a agulha tem trava: vire e corra",
	},
	escada = {
		id = "escada",
		name = "Escada de emergência",
		roomType = "saida_escada",
		brief = "Sempre possível. Dispara o alarme e ninguém passa carregando muito.",
		callTime = 12,
		openTime = 9999,
		noise = 90,
		trips = 99,
		returnTime = 0,
		maxWeight = 9,
		vacancy = 14,
		needs = { "chain" },
		solo = "a corrente cede em 12 s de força, ou na hora com o alicate",
	},
}

return Exits
