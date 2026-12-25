--!strict
-- Objetos de corredor, túnel e escada. Nada passa de 2.6 studs de profundidade: sobra faixa livre num corredor de 9.
return {
	circ_maca = { w = 6.4, d = 2.5, h = 3.2, solid = true, top = 2.55 }, -- encostada de lado na parede
	circ_banco = { w = 6, d = 1.9, h = 3, solid = true, top = 1.62 },
	circ_carrinho = { w = 3, d = 1.8, h = 3.3, solid = true, top = 3.02 },
	circ_cadeiras = { w = 1.9, d = 2, h = 4.8, solid = true },
	circ_cadeira = { w = 1.8, d = 1.9, h = 3.2, solid = true, top = 1.72 },
	circ_cadeira_rodas = { w = 2.3, d = 2.6, h = 3.4, solid = true, top = 1.85 },
	circ_bebedouro = { w = 1.5, d = 1.4, h = 3.7, solid = true },
	circ_lixeira = { w = 1.3, d = 1.3, h = 2.3, solid = true },
	circ_vaso = { w = 1.8, d = 1.8, h = 4.4, solid = true },
	circ_caixas = { w = 3.2, d = 2.2, h = 3.6, solid = true, top = 1.7 },
	circ_balde = { w = 1.6, d = 1.6, h = 4.4, solid = true },
	circ_tambor = { w = 2, d = 2, h = 3, solid = true, top = 3 },
	circ_entulho = { w = 4, d = 2.4, h = 1.8, solid = true },
	circ_tabuas = { w = 5.4, d = 1.4, h = 1.1, solid = true, top = 1.02 },
	circ_poca = { w = 4.4, d = 3.2, h = 0.08, solid = false },
	circ_papeis = { w = 4.4, d = 3.4, h = 0.08, solid = false },
	circ_marcas = { w = 6, d = 1.9, h = 0.06, solid = false }, -- rastro de rodas de maca
	circ_extintor = { w = 1.1, d = 0.75, h = 2.7, solid = false, wall = true },
	circ_hidrante = { w = 2.2, d = 0.6, h = 2.8, solid = false, wall = true },
	circ_telefone = { w = 1.4, d = 0.6, h = 2.2, solid = false, wall = true },
	circ_avisos = { w = 4.6, d = 0.2, h = 3, solid = false, wall = true },
	circ_cartaz = { w = 1.9, d = 0.06, h = 2.6, solid = false, wall = true },
	circ_relogio = { w = 1.6, d = 0.35, h = 1.6, solid = false, wall = true },
	circ_medidor = { w = 1.7, d = 0.45, h = 2.1, solid = false, wall = true },
	circ_canos = { w = 5, d = 0.55, h = 5.6, solid = false, wall = true },
}
