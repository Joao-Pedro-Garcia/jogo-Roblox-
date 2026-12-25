--!strict
--[[
	Medidas dos objetos de observação e projeção.
	As divisórias vão até o forro (13) e somam comprimentos exatos: 5 (porta) + 12a + 7b + 5c fecha 24, 29 e 34 studs.
	A frente (-Z) das divisórias é o lado do paciente (espelho); as costas são a cabine.
]]
return {
	divisoria_espelho = { w = 12, d = 0.8, h = 13, solid = true },
	divisoria_vidro = { w = 7, d = 0.8, h = 13, solid = true },
	divisoria_cega = { w = 5, d = 0.8, h = 13, solid = true },
	divisoria_porta = { w = 5, d = 0.8, h = 13, solid = false },
	poltrona_observador = { w = 3.3, d = 3.3, h = 3.8, solid = true, top = 1.7 },
	console_observacao = { w = 6, d = 2.5, h = 4.2, solid = true, top = 2.8 },
	medidor_frequencia = { w = 2.6, d = 2, h = 5.4, solid = true },
	camera_tripe = { w = 2, d = 2.2, h = 5.6, solid = true },
	luminaria_pe = { w = 1.6, d = 1.6, h = 6, solid = true },
	monitor_crt = { w = 1.7, d = 1.6, h = 1.6, solid = false },
	mesa_entrevista = { w = 5, d = 3, h = 2.6, solid = true, top = 2.6 },
	mural_retratos = { w = 5, d = 0.3, h = 3.4, solid = false, wall = true },

	fileira_poltronas = { w = 7.4, d = 2.7, h = 3.5, solid = true },
	tela_projecao = { w = 12, d = 0.5, h = 7, solid = false, wall = true },
	projetor = { w = 2.6, d = 3.4, h = 5.6, solid = true },
	estante_rolos = { w = 4.2, d = 1.5, h = 6.6, solid = true, top = 3.3 },
	cortina_pesada = { w = 5, d = 1.6, h = 10, solid = true },
}
