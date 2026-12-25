--!strict
-- Móveis comuns de repartição: usados por todos os setores.
type Def = { w: number, d: number, h: number, solid: boolean, top: number?, wall: boolean? }
local defs: { [string]: Def } = {
	mesa_escritorio = { w = 5, d = 2.6, h = 2.6, solid = true, top = 2.6 },
	cadeira = { w = 1.6, d = 1.7, h = 3.2, solid = true, top = 1.6 },
	cadeira_giratoria = { w = 1.9, d = 1.9, h = 3.4, solid = true, top = 1.7 },
	-- top da estante = prateleira da altura do peito, que o construtor deixa livre no meio
	estante_metal = { w = 4, d = 1.5, h = 7.2, solid = true, top = 3.1 },
	arquivo_aco = { w = 1.7, d = 2.2, h = 4.7, solid = true, top = 4.7 },
	armario_aco = { w = 2.2, d = 2, h = 7, solid = true, top = 7 },
	lixeira = { w = 1, d = 1, h = 1.4, solid = false },
	relogio_parede = { w = 1.7, d = 0.35, h = 1.7, solid = false, wall = true },
	quadro_aviso = { w = 4, d = 0.25, h = 2.8, solid = false, wall = true },
	garrafa_cafe = { w = 0.7, d = 0.7, h = 1.2, solid = false },
	telefone = { w = 1, d = 0.9, h = 0.6, solid = false },
	luminaria_mesa = { w = 0.9, d = 1.2, h = 1.6, solid = false },
	caixa_papelao = { w = 1.8, d = 1.5, h = 1.3, solid = true, top = 1.3 },
	banco_madeira = { w = 5, d = 1.4, h = 1.6, solid = true, top = 1.6 },
	bebedouro = { w = 1.4, d = 1.3, h = 3.7, solid = true },
	ventilador_teto = { w = 5, d = 5, h = 1.7, solid = false },
	planta_morta = { w = 1.6, d = 1.6, h = 3.8, solid = true },
	extintor = { w = 0.8, d = 0.8, h = 2, solid = false, wall = true },
	medidor_vacancia = { w = 2.4, d = 0.5, h = 2.8, solid = false, wall = true },
	-- escritório e administração
	maquina_escrever = { w = 1.6, d = 1.5, h = 1.3, solid = false },
	mesa_pabx = { w = 4.8, d = 2.4, h = 4.9, solid = true, top = 2.6 },
	mesa_diretoria = { w = 6.6, d = 3.2, h = 2.7, solid = true, top = 2.7 },
	poltrona = { w = 2.6, d = 2.6, h = 3.3, solid = true, top = 1.5 },
	sofa_couro = { w = 5.8, d = 2.6, h = 2.9, solid = true, top = 1.5 },
	mesa_centro = { w = 3.4, d = 2, h = 1.3, solid = true, top = 1.3 },
	mesa_reuniao = { w = 11, d = 4.2, h = 2.6, solid = true, top = 2.6 },
	mesa_reuniao_curta = { w = 7.5, d = 4, h = 2.6, solid = true, top = 2.6 },
	aparador = { w = 5, d = 1.6, h = 3, solid = true, top = 3 },
	cofre = { w = 2.4, d = 2.2, h = 3.4, solid = true, top = 3.4 },
	retrato_parede = { w = 2.2, d = 0.2, h = 2.8, solid = false, wall = true },
	tapete = { w = 9, d = 7, h = 0.1, solid = false },
	lousa = { w = 7, d = 0.4, h = 3.6, solid = false, wall = true },
	bandeira_mastro = { w = 1.4, d = 1.4, h = 7.4, solid = true },
	relogio_ponto = { w = 1.7, d = 1, h = 2.4, solid = false, wall = true },
	porta_cartoes = { w = 3.6, d = 0.4, h = 3.8, solid = false, wall = true },
	placar_ramais = { w = 2.8, d = 0.2, h = 2.6, solid = false, wall = true },
	medidor_linha = { w = 1.8, d = 0.7, h = 2.2, solid = false, wall = true },
	escaninho = { w = 4.4, d = 1.4, h = 5, solid = true, top = 2.7 },
	cabide_pe = { w = 1.5, d = 1.5, h = 6, solid = true },
}

return defs
