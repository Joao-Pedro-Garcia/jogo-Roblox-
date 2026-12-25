--!strict
-- Arquivo morto, leitura e microfilmagem.
type Def = { w: number, d: number, h: number, solid: boolean, top: number?, wall: boolean? }
local defs: { [string]: Def } = {
	-- top = vão livre da estante de caixas, na altura do peito
	estante_arquivo = { w = 6, d = 1.7, h = 8, solid = true, top = 3.15 },
	arquivo_aberto = { w = 1.7, d = 3.4, h = 4.7, solid = true, top = 4.7 }, -- gaveta puxada; fica em Props/Mobiliario por ser o mesmo móvel
	fichario_madeira = { w = 3.4, d = 1.8, h = 4.6, solid = true, top = 4.6 },
	armario_rolos = { w = 3, d = 1.7, h = 5.4, solid = true, top = 5.4 },
	mesa_leitura = { w = 7, d = 3.4, h = 2.6, solid = true, top = 2.6 },
	leitor_microfilme = { w = 2.2, d = 2.1, h = 2.9, solid = false },
	filmadora_microfilme = { w = 3.4, d = 2.8, h = 6.4, solid = true },
	escada_biblioteca = { w = 1.7, d = 2.4, h = 6.2, solid = true },
	carrinho_livros = { w = 3, d = 1.6, h = 3.4, solid = true, top = 3.4 },
	fichas_leque = { w = 3, d = 2.6, h = 0.1, solid = false },
	pilha_pastas = { w = 1.2, d = 1, h = 0.9, solid = false },
	balcao_consulta = { w = 6, d = 1.8, h = 3.5, solid = true, top = 3.5 },
}

return defs
