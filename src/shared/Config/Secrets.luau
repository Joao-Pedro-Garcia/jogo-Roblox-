--!strict
-- Salas secretas. `entrance` = como a passagem se disfarça na sala anfitriã.
export type Secret = {
	id: string,
	roomType: string,
	name: string, -- revelado só ao entrar
	entrance: string, -- "estante" | "armario" | "painel" | "azulejo" | "quadro"
	hostSectors: { string },
	fragment: string?, -- "a" | "b" | "c"
	doc: string, -- documento exclusivo (Content.Documents)
	hint: string, -- indício ambiental que denuncia a passagem
}

local Secrets: { [string]: Secret } = {
	quarto44 = {
		id = "quarto44",
		roomType = "sec_quarto44",
		name = "Quarto 44",
		entrance = "armario",
		hostSectors = { "enfermaria", "manutencao", "administracao" },
		doc = "sec_quarto44",
		hint = "marcas de rodas de cama que entram na parede",
	},
	jantar = {
		id = "jantar",
		roomType = "sec_jantar",
		name = "A Sala de Jantar",
		entrance = "estante",
		hostSectors = { "arquivo", "escritorio", "administracao" },
		fragment = "a",
		doc = "sec_jantar",
		hint = "luz quente por baixo da estante e cheiro de comida (vapor)",
	},
	deposito1983 = {
		id = "deposito1983",
		roomType = "sec_deposito1983",
		name = "Depósito 9",
		entrance = "painel",
		hostSectors = { "maquinas", "manutencao", "contencao", "laboratorio" },
		fragment = "b",
		doc = "sec_deposito1983",
		hint = "o mesmo logotipo da base pintado, desbotado, no painel",
	},
	maquete = {
		id = "maquete",
		roomType = "sec_maquete",
		name = "A Maquete",
		entrance = "quadro",
		hostSectors = { "administracao", "escritorio", "observacao" },
		doc = "sec_maquete",
		hint = "planta baixa emoldurada, torta, com uma sala a mais",
	},
	vao = {
		id = "vao",
		roomType = "sec_vao",
		name = "O Vão",
		entrance = "azulejo",
		hostSectors = { "contencao", "laboratorio", "manutencao" },
		fragment = "c",
		doc = "sec_vao",
		hint = "um trecho de parede que não faz eco: o som some perto dele",
	},
}

return Secrets
