--!strict
-- Galerias, cisterna e depósito subterrâneo.
type Def = { w: number, d: number, h: number, solid: boolean, top: number?, wall: boolean? }
local defs: { [string]: Def } = {
	registro_valvula = { w = 2.6, d = 1.8, h = 4.4, solid = true },
	trilho_vagonete = { w = 3, d = 10, h = 0.35, solid = false },
	vagonete = { w = 3.2, d = 4.6, h = 3.8, solid = true },
	escora_madeira = { w = 1, d = 1, h = 10.4, solid = true },
	viga_madeira = { w = 10, d = 1, h = 1.1, solid = false },
	tanque_agua = { w = 6, d = 6, h = 8.4, solid = true },
	manilha = { w = 3.6, d = 4.4, h = 3.6, solid = true },
	pilha_manilhas = { w = 7.4, d = 4.4, h = 6.6, solid = true },
	bomba_agua = { w = 4.4, d = 2.4, h = 3.4, solid = true },
	reservatorio = { w = 12, d = 9, h = 1.7, solid = true },
	reservatorio_menor = { w = 9, d = 7, h = 1.7, solid = true },
	poca_dagua = { w = 4.6, d = 3.6, h = 0.08, solid = false },
	palete_caixas = { w = 4.2, d = 4, h = 4.6, solid = true },
	engradado = { w = 3, d = 2.4, h = 2.3, solid = true, top = 2.3 },
	cabide_capacetes = { w = 4.6, d = 0.8, h = 1.8, solid = false, wall = true },
	entulho = { w = 4.4, d = 3.4, h = 2, solid = true },
	regua_nivel = { w = 1, d = 0.25, h = 6, solid = false, wall = true },
}

return defs
