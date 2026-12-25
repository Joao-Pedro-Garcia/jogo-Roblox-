--!strict
--[[
	Medidas dos objetos da contenção.
	As celas fechadas são um volume só; a cela aberta é o vão entre duas vizinhas, com `frente_cela` na boca.
]]
return {
	cela_fechada = { w = 8, d = 7.6, h = 10, solid = true },
	frente_cela = { w = 8, d = 0.8, h = 10, solid = false },
	catre = { w = 3, d = 6.4, h = 1.9, solid = true, top = 1.6 },
	riscos_parede = { w = 4.4, d = 0.1, h = 3, solid = false, wall = true },
	marcacao_chao = { w = 8, d = 2.2, h = 0.06, solid = false },
	camera_vigilancia = { w = 0.9, d = 1.7, h = 1.4, solid = false, wall = true },

	vitrine_contencao = { w = 7, d = 6, h = 11, solid = true, top = 3.4 },
	pedal_seguranca = { w = 2.8, d = 2.8, h = 0.5, solid = false, top = 0.5 },
	painel_contencao = { w = 5.4, d = 2.2, h = 4.8, solid = true, top = 3 },
	vitrine_peca = { w = 3, d = 3, h = 6.4, solid = true, top = 3.2 },
	tambores = { w = 4.8, d = 2.5, h = 3.3, solid = true, top = 3.2 },
	guarda_corpo = { w = 6, d = 0.6, h = 3.4, solid = true },

	esteira_triagem = { w = 8, d = 2.8, h = 3.3, solid = true, top = 3.1 },
	gaiola_objetos = { w = 5, d = 2, h = 7.4, solid = true, top = 3.2 },
	cabide_trajes = { w = 4.4, d = 1.8, h = 7.2, solid = true },
	chuveiro_emergencia = { w = 2.8, d = 2.8, h = 8.6, solid = true },
	carrinho_carga = { w = 2.6, d = 4.6, h = 3.8, solid = true, top = 0.9 },
	guiche_triagem = { w = 5.4, d = 2.4, h = 7.6, solid = true, top = 3.2 },
}
