--!strict
-- Casa de máquinas, oficina, lavanderia, copa e sanitários.
type Def = { w: number, d: number, h: number, solid: boolean, top: number?, wall: boolean? }
local defs: { [string]: Def } = {
	gerador_diesel = { w = 9, d = 4.2, h = 6.4, solid = true },
	tanque_diesel = { w = 6, d = 3, h = 5, solid = true },
	quadro_eletrico = { w = 4.4, d = 1.4, h = 7.4, solid = true },
	quadro_fusiveis = { w = 2.4, d = 0.6, h = 3, solid = false, wall = true },
	disjuntor = { w = 1.5, d = 0.9, h = 2.4, solid = false, wall = true },
	console_transmissao = { w = 6.4, d = 2.8, h = 4.8, solid = true, top = 2.7 },
	rack_transmissor = { w = 2.4, d = 2, h = 7.2, solid = true },
	transformador = { w = 3.6, d = 3.2, h = 5.4, solid = true },
	bobina_cabo = { w = 2.8, d = 1.9, h = 2.8, solid = true },
	tambor_oleo = { w = 2, d = 2, h = 3, solid = true, top = 3 },
	tubulacao_parede = { w = 6, d = 0.9, h = 2, solid = false, wall = true },
	-- oficina
	bancada_morsa = { w = 7, d = 2.5, h = 2.9, solid = true, top = 2.9 },
	painel_ferramentas = { w = 6, d = 0.35, h = 3.2, solid = false, wall = true },
	caixa_ferramentas = { w = 1.6, d = 0.8, h = 1, solid = false },
	furadeira_coluna = { w = 1.8, d = 2.4, h = 6, solid = true },
	cavalete_tabuas = { w = 5, d = 2, h = 2.6, solid = true, top = 2.6 },
	-- lavanderia
	maquina_lavar = { w = 4, d = 3.6, h = 5.8, solid = true },
	calandra = { w = 7, d = 2.8, h = 3.8, solid = true },
	tanque_lavar = { w = 4, d = 2.1, h = 3.2, solid = true },
	carrinho_roupa = { w = 3.2, d = 2.2, h = 3.2, solid = true },
	trouxa_lencois = { w = 1.8, d = 1.8, h = 1.2, solid = false },
	mesa_dobrar = { w = 5.5, d = 2.6, h = 2.8, solid = true, top = 2.8 },
	-- copa
	pia_copa = { w = 5, d = 2.2, h = 3.8, solid = true, top = 2.9 },
	fogao = { w = 2.2, d = 2.1, h = 3.8, solid = true, top = 2.9 },
	geladeira = { w = 2.5, d = 2.4, h = 5.6, solid = true, top = 5.6 },
	filtro_barro = { w = 1.1, d = 1.1, h = 2, solid = false },
	jogo_xicaras = { w = 2.4, d = 1.1, h = 0.5, solid = false },
	mesa_formica = { w = 3.8, d = 2.6, h = 2.6, solid = true, top = 2.6 },
	-- sanitários
	cabine_sanitaria = { w = 3.8, d = 5, h = 7.2, solid = true },
	lavatorio = { w = 2.4, d = 1.7, h = 3, solid = true, top = 2.9 },
	espelho_parede = { w = 2.4, d = 0.2, h = 2.6, solid = false, wall = true },
	mictorio = { w = 1.6, d = 1.2, h = 2.8, solid = false, wall = true },
}

return defs
