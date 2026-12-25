--!strict
-- Medidas dos objetos das salas que não constam na planta.
return {
	-- Quarto 44
	cama_arrumada = { w = 2.8, d = 6, h = 3.2, solid = true, top = 2 },
	-- A Sala de Jantar
	mesa_jantar = { w = 8, d = 4, h = 2.6, solid = true, top = 2.6 },
	cadeira_jantar = { w = 1.7, d = 1.8, h = 3.6, solid = true, top = 1.7 },
	jogo_jantar = { w = 7.4, d = 3.4, h = 0.9, solid = false },
	televisor_pe = { w = 3.2, d = 2, h = 4.4, solid = true, top = 4.2 },
	cristaleira = { w = 4.6, d = 1.6, h = 6.8, solid = true, top = 3.1 },
	abajur_pe = { w = 1.8, d = 1.8, h = 6, solid = true },
	janela_falsa = { w = 4, d = 0.3, h = 4.4, solid = false, wall = true },
	-- Depósito 9 (1983)
	mesa_mapa_velha = { w = 7, d = 4.4, h = 3, solid = true, top = 3 },
	balcao_velho = { w = 8, d = 2.4, h = 7, solid = true, top = 3.4 },
	armarios_equipe = { w = 9, d = 1.8, h = 7, solid = true },
	quadro_equipe = { w = 5, d = 0.3, h = 4, solid = false, wall = true },
	trilho_parede = { w = 4, d = 9, h = 0.4, solid = false },
	-- A Maquete
	maquete_base = { w = 10, d = 8, h = 2.9, solid = true, top = 2.9 },
	bancada_modelista = { w = 5.4, d = 2.2, h = 3.2, solid = true, top = 2.9 },
	planta_parede = { w = 6, d = 0.2, h = 4, solid = false, wall = true },
	-- O Vão
	abismo = { w = 1, d = 1, h = 0.9, solid = true },
	guarda_corpo_vao = { w = 5, d = 0.4, h = 3.4, solid = true },
	pedestal_vazio = { w = 2.4, d = 2.4, h = 3.3, solid = true, top = 3.3 },
}
