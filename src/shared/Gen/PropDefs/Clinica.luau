--!strict
-- Medidas dos objetos da recepção e da ala médica.
-- `top` dos armários abertos é a prateleira ao alcance da mão, não o tampo do móvel.
return {
	-- Recepção
	balcao_recepcao = { w = 12, d = 3.2, h = 4.4, solid = true, top = 3.5 },
	sofa_espera = { w = 6.6, d = 2.8, h = 2.9, solid = true, top = 1.5 },
	cobogo_biombo = { w = 8, d = 0.9, h = 9, solid = true },
	jardineira = { w = 7, d = 2.6, h = 4.6, solid = true },
	pilar_curvo = { w = 2.6, d = 2.6, h = 15, solid = true },
	malas_empilhadas = { w = 3.4, d = 2.2, h = 3, solid = true, top = 2.2 },
	mala = { w = 2.1, d = 0.9, h = 1.7, solid = false },
	tapete_norma = { w = 7, d = 4.2, h = 0.1, solid = false },
	letreiro_instituto = { w = 14, d = 0.4, h = 2.8, solid = false, wall = true },
	quadro_chaves = { w = 3.4, d = 0.3, h = 2.6, solid = false, wall = true },
	moldura_norma = { w = 2.6, d = 0.16, h = 3.5, solid = false, wall = true },
	livro_saida = { w = 1.5, d = 1.1, h = 0.24, solid = false },

	-- Ala médica
	leito_ferro = { w = 3.4, d = 7, h = 4, solid = true, top = 2.2 },
	criado_mudo = { w = 1.7, d = 1.6, h = 2.4, solid = true, top = 2.4 },
	suporte_soro = { w = 1.4, d = 1.4, h = 6.6, solid = true },
	biombo = { w = 5.2, d = 1.2, h = 5.8, solid = true },
	armario_remedios = { w = 3.4, d = 1.5, h = 6.4, solid = true, top = 3.2 },
	pia_clinica = { w = 3, d = 1.9, h = 5.8, solid = true },
	mesa_exame = { w = 2.5, d = 6.4, h = 3.4, solid = true, top = 2.9 },
	maca_rodas = { w = 2.6, d = 6.8, h = 3.6, solid = true, top = 2.8 },
	mesa_cirurgica = { w = 2.6, d = 6.8, h = 3.4, solid = true, top = 3.2 },
	foco_cirurgico = { w = 4.4, d = 4.4, h = 4, solid = false },
	autoclave = { w = 2.8, d = 2.8, h = 5.2, solid = true },
	mesa_instrumental = { w = 2.8, d = 1.7, h = 3.1, solid = true, top = 3 },
	balanca_clinica = { w = 1.6, d = 2.2, h = 5.2, solid = true },
	negatoscopio = { w = 3.4, d = 0.4, h = 2.2, solid = false, wall = true },
	quadro_anatomia = { w = 2.6, d = 0.2, h = 4, solid = false, wall = true },
	balcao_farmacia = { w = 6, d = 2.2, h = 3.5, solid = true, top = 3.4 },
	prateleira_frascos = { w = 4.4, d = 1.5, h = 7.2, solid = true, top = 3.4 },
	geladeira_vacinas = { w = 2.7, d = 2.5, h = 5.4, solid = true },
	cadeira_rodas = { w = 2.4, d = 3.2, h = 3.3, solid = true },
	frascos = { w = 1.1, d = 0.7, h = 0.8, solid = false },
	prontuario = { w = 0.9, d = 1.2, h = 0.14, solid = false },
	etiqueta_patrimonio = { w = 0.8, d = 0.34, h = 0.36, solid = false },
}
