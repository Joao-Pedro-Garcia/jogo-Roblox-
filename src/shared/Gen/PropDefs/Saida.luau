--!strict
-- Peças das quatro saídas. O que o jogador atravessa (catraca, portões, cabine) não é sólido na planta: quem barra são os painéis ao lado.
return {
	-- comum
	catraca_saida = { w = 7.4, d = 1.6, h = 12.8, solid = false },
	catraca_gabinete = { w = 1.2, d = 1.6, h = 3.4, solid = true, top = 3.4 },
	grade_saida_4 = { w = 4, d = 0.4, h = 3.6, solid = true },
	grade_saida_2 = { w = 2, d = 0.4, h = 3.6, solid = true },
	grade_saida_1 = { w = 1, d = 0.4, h = 3.6, solid = true },
	zona_embarque = { w = 12, d = 10, h = 0.06, solid = false },
	zona_embarque_menor = { w = 9, d = 7, h = 0.06, solid = false },
	-- elevador de carga
	elev_cabine = { w = 14.8, d = 13.5, h = 14.6, solid = false },
	elev_lateral = { w = 13.1, d = 0.4, h = 11, solid = true },
	elev_fundo = { w = 14.8, d = 0.4, h = 11, solid = true },
	elev_frente = { w = 3.9, d = 0.5, h = 11, solid = true },
	elev_porta = { w = 7, d = 0.5, h = 10, solid = false },
	elev_painel = { w = 1.7, d = 0.4, h = 2.6, solid = false, wall = true },
	elev_manivela = { w = 2.4, d = 1, h = 3, solid = false, wall = true },
	-- doca
	ambulancia = { w = 6.6, d = 11, h = 7.8, solid = true },
	portao_doca = { w = 12, d = 0.7, h = 12.6, solid = false, wall = true },
	manivela_doca = { w = 2.2, d = 1.2, h = 5.4, solid = false, wall = true },
	claviculario = { w = 2.8, d = 0.5, h = 2.8, solid = false, wall = true },
	-- trilhos
	boca_tunel = { w = 7.6, d = 1.3, h = 10, solid = false, wall = true },
	trilho_saida = { w = 5, d = 3.6, h = 0.45, solid = false },
	agulha_saida = { w = 5, d = 7, h = 4, solid = false },
	vagonete_saida = { w = 6.4, d = 3.8, h = 4.4, solid = true },
	freio_saida = { w = 1.4, d = 1.4, h = 4, solid = true },
	-- escada
	escada_ferro = { w = 12, d = 3.2, h = 14.4, solid = true },
	gaiola_escada_4 = { w = 4, d = 0.3, h = 11, solid = true },
	gaiola_escada_2 = { w = 2, d = 0.3, h = 11, solid = true },
	gaiola_escada_1 = { w = 1, d = 0.3, h = 11, solid = true },
	porta_corta_fogo = { w = 5, d = 1, h = 11, solid = false },
}
