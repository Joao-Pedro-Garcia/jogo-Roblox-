--!strict
-- Medidas dos objetos dos laboratórios. Em bancadas, `top` = 3.2 (altura de trabalho em pé).
return {
	bancada_lab = { w = 7, d = 2.8, h = 3.6, solid = true, top = 3.2 },
	bancada_pia = { w = 5, d = 2.8, h = 5, solid = true, top = 3.2 },
	ilha_lab = { w = 8, d = 4.4, h = 5.6, solid = true, top = 3.2 },
	capela_exaustao = { w = 5, d = 3, h = 9.4, solid = true, top = 3.4 },
	estante_amostras = { w = 5, d = 1.5, h = 7.4, solid = true, top = 3.4 },
	banqueta = { w = 1.4, d = 1.4, h = 2.3, solid = true, top = 2.3 },
	microscopio = { w = 0.9, d = 1.2, h = 1.5, solid = false },
	vidraria = { w = 1.8, d = 0.9, h = 1.4, solid = false },
	balanca_precisao = { w = 1.4, d = 1, h = 1.3, solid = false },
	quadro_negro = { w = 7, d = 0.4, h = 4, solid = false, wall = true },
	cilindros_gas = { w = 3, d = 1.4, h = 5.8, solid = true },

	-- Vácuo
	campanula_vacuo = { w = 4.4, d = 4.4, h = 7.6, solid = true, top = 3.1 },
	bomba_vacuo = { w = 3.6, d = 2.4, h = 3.2, solid = true },
	painel_vacuo = { w = 4.2, d = 1.7, h = 7, solid = true, top = 3 },
	tanque_dewar = { w = 2, d = 2, h = 4.6, solid = true },
	piso_raspado = { w = 11, d = 11, h = 0.06, solid = false },

	-- Câmara do silêncio
	painel_anecoico = { w = 4, d = 1, h = 11, solid = true },
	cadeira_escuta = { w = 2.8, d = 3, h = 4.6, solid = true, top = 1.8 },
	microfone_pedestal = { w = 1.4, d = 1.4, h = 5.2, solid = true },
	mesa_gravacao = { w = 5, d = 2.2, h = 4.6, solid = true, top = 2.7 },
	pedestal_peca = { w = 2.2, d = 2.2, h = 3.4, solid = true, top = 3.4 },
	ninho_espuma = { w = 5, d = 4, h = 2.2, solid = true },
}
