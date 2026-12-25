--!strict
-- Mensagens rápidas. O servidor acrescenta “ câmbio.” às verdadeiras quando saem pelo rádio. As falsas nunca têm (Norma 8).
export type Line = { id: string, text: string, group: string, order: number, targeted: boolean? }
local Radio = {}
Radio.Lines = {
	achei_documento = { id = "achei_documento", text = "Achei um documento.", group = "achado", order = 1 },
	achei_peca = { id = "achei_peca", text = "Achei uma peça.", group = "achado", order = 2 },
	achei_tarefa = { id = "achei_tarefa", text = "O painel está aqui.", group = "achado", order = 3 },
	achei_saida = { id = "achei_saida", text = "Achei uma saída.", group = "achado", order = 4 },
	preciso_ajuda = { id = "preciso_ajuda", text = "Preciso de ajuda.", group = "pedido", order = 5 },
	venham = { id = "venham", text = "Venham até mim.", group = "pedido", order = 6 },
	esperem = { id = "esperem", text = "Esperem por mim.", group = "pedido", order = 7 },
	fiquem_longe = { id = "fiquem_longe", text = "Não venham.", group = "aviso", order = 8 },
	facam_barulho = { id = "facam_barulho", text = "Façam barulho!", group = "aviso", order = 9 },
	silencio = { id = "silencio", text = "Silêncio.", group = "aviso", order = 10 },
	nao_olhem = { id = "nao_olhem", text = "Não olhem.", group = "aviso", order = 11 },
	olhe_as_maos = { id = "olhe_as_maos", text = "Olhe para as suas mãos.", group = "aviso", order = 12 },
	quantos = { id = "quantos", text = "Quantos somos?", group = "chamada", order = 13 },
	presente = { id = "presente", text = "Presente.", group = "chamada", order = 14 },
	vamos_sair = { id = "vamos_sair", text = "Hora de sair.", group = "chamada", order = 15 },
	sim = { id = "sim", text = "Certo.", group = "chamada", order = 16 },
	nao = { id = "nao", text = "Negativo.", group = "chamada", order = 17 },
	chamar_nome = { id = "chamar_nome", text = "%s! %s, responda.", group = "nome", order = 18, targeted = true },
} :: { [string]: Line }
Radio.SignOff = " Câmbio."
return Radio
