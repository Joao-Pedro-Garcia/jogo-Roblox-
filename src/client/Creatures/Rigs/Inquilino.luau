--!strict
--[[
	INQUILINO — massa dobrada contra o teto: coluna no forro, cabeça pendurada ao contrário, sete membros longos, móveis embutidos nas costas.
	A altura do rig (9) é a do repouso; em jogo a junta "core" sobe até encostar no forro real. Convenções dos rigs: ver Surdina.luau.
]]
type V3 = { number }
type Joint = { name: string, parent: string?, offset: V3, rot: V3?, limit: number? }
type Segment = {
	joint: string,
	name: string,
	size: V3,
	offset: V3,
	rot: V3?,
	shape: string,
	material: string,
	color: V3,
	transparency: number?,
}

local HIDE: V3 = { 138, 126, 108 }
local HIDE_DARK: V3 = { 98, 88, 76 }
local HIDE_PALE: V3 = { 172, 160, 138 }
local WOOD: V3 = { 110, 76, 48 }
local WOOD_DARK: V3 = { 66, 44, 30 }
local FABRIC: V3 = { 118, 58, 48 }
local SHADE: V3 = { 190, 168, 118 }
local IRON: V3 = { 92, 94, 92 }

local joints: { Joint } = {
	{ name = "root", offset = { 0, 0, 0 } },
	{ name = "core", parent = "root", offset = { 0, 7.1, 0 } },
	{ name = "spineF", parent = "core", offset = { 0, 0, -1.6 }, rot = { 8, 0, 0 }, limit = 40 },
	{ name = "spineB", parent = "core", offset = { 0, 0, 1.6 }, rot = { -8, 0, 0 }, limit = 40 },
	-- a partir daqui o pescoço desce e a cabeça fica de ponta-cabeça
	{ name = "neck1", parent = "spineF", offset = { 0, -0.5, -1.7 }, rot = { 150, 0, 0 }, limit = 60 },
	{ name = "neck2", parent = "neck1", offset = { 0, 1.15, 0 }, rot = { 18, 0, 0 }, limit = 60 },
	{ name = "head", parent = "neck2", offset = { 0, 1.1, 0 }, rot = { 14, 180, 0 }, limit = 80 },
	{ name = "shell", parent = "core", offset = { 0, 0.9, 0.1 }, limit = 20 },
	{ name = "lamp", parent = "shell", offset = { 1.9, 0.1, 2.3 }, limit = 60 },
}
local segments: { Segment } = {
	{ joint = "core", name = "tronco", size = { 4.6, 2.4, 4.4 }, offset = { 0, 0, 0 }, shape = "ball", material = "Leather", color = HIDE },
	{
		joint = "spineF",
		name = "espadua",
		size = { 4.9, 2.3, 3.3 },
		offset = { 0, 0.05, -0.5 },
		shape = "ball",
		material = "Leather",
		color = HIDE,
	},
	{
		joint = "spineB",
		name = "anca",
		size = { 4.2, 2.5, 3.6 },
		offset = { 0, -0.1, 0.6 },
		shape = "ball",
		material = "Leather",
		color = HIDE_DARK,
	},
	{
		joint = "core",
		name = "ventre",
		size = { 2.9, 1.9, 4.6 },
		offset = { 0, -0.75, 0 },
		shape = "ball",
		material = "Leather",
		color = HIDE_PALE,
	},
	{
		joint = "neck1",
		name = "pescoco1",
		size = { 1.05, 1.8, 1.05 },
		offset = { 0, 0.5, 0 },
		shape = "ball",
		material = "Leather",
		color = HIDE,
	},
	{
		joint = "neck2",
		name = "pescoco2",
		size = { 0.85, 1.6, 0.85 },
		offset = { 0, 0.5, 0 },
		shape = "ball",
		material = "Leather",
		color = HIDE,
	},
	{
		joint = "head",
		name = "cranio",
		size = { 1.45, 1.95, 1.55 },
		offset = { 0, 0.7, 0 },
		shape = "ball",
		material = "Leather",
		color = HIDE_PALE,
	},
	{
		joint = "head",
		name = "testa",
		size = { 1.25, 0.55, 0.6 },
		offset = { 0, 0.95, -0.5 },
		shape = "ball",
		material = "Leather",
		color = HIDE,
	},
	{
		joint = "head",
		name = "olheiraL",
		size = { 0.38, 0.3, 0.2 },
		offset = { -0.32, 0.72, -0.7 },
		shape = "ball",
		material = "SmoothPlastic",
		color = { 16, 14, 14 },
	},
	{
		joint = "head",
		name = "olheiraR",
		size = { 0.38, 0.3, 0.2 },
		offset = { 0.32, 0.72, -0.7 },
		shape = "ball",
		material = "SmoothPlastic",
		color = { 16, 14, 14 },
	},
	{
		joint = "head",
		name = "boca",
		size = { 0.6, 0.12, 0.2 },
		offset = { 0.03, 0.18, -0.66 },
		rot = { 0, 0, 5 },
		shape = "ball",
		material = "SmoothPlastic",
		color = { 30, 22, 20 },
	},
	-- carapaça de móveis
	{
		joint = "shell",
		name = "comoda",
		size = { 2.7, 1.5, 1.9 },
		offset = { -0.75, 0.25, -1.2 },
		rot = { 6, 14, 9 },
		shape = "box",
		material = "Wood",
		color = WOOD,
	},
	{
		joint = "shell",
		name = "gavetaSolta",
		size = { 1.15, 0.5, 1.2 },
		offset = { -1.1, 0.35, -2.4 },
		rot = { 18, 14, 9 },
		shape = "box",
		material = "Wood",
		color = WOOD_DARK,
	},
	{
		joint = "shell",
		name = "cabeceira",
		size = { 3.3, 1.9, 0.26 },
		offset = { 0.2, 0.05, 2.7 },
		rot = { -38, -6, 4 },
		shape = "box",
		material = "Wood",
		color = WOOD_DARK,
	},
	{
		joint = "shell",
		name = "assento",
		size = { 1.6, 0.22, 1.6 },
		offset = { 1.5, 0.3, -0.5 },
		rot = { 168, 24, -14 },
		shape = "box",
		material = "Wood",
		color = WOOD,
	},
	{
		joint = "shell",
		name = "encosto",
		size = { 1.5, 1.7, 0.18 },
		offset = { 1.95, -0.15, 0.35 },
		rot = { 150, 24, -14 },
		shape = "box",
		material = "Fabric",
		color = FABRIC,
	},
	{
		joint = "shell",
		name = "peCadeira1",
		size = { 0.18, 1.5, 0.18 },
		offset = { 1, 0.75, -1.2 },
		rot = { 20, 0, 22 },
		shape = "box",
		material = "Wood",
		color = WOOD_DARK,
	},
	{
		joint = "shell",
		name = "peCadeira2",
		size = { 0.18, 1.5, 0.18 },
		offset = { 2.3, 0.6, -1.1 },
		rot = { 16, 0, -34 },
		shape = "box",
		material = "Wood",
		color = WOOD_DARK,
	},
	{
		joint = "shell",
		name = "ferroCama",
		size = { 0.16, 4.2, 0.16 },
		offset = { -1.7, 0.2, 1.1 },
		rot = { 82, 12, 0 },
		shape = "cyl",
		material = "CorrodedMetal",
		color = IRON,
	},
	{
		joint = "shell",
		name = "colchao",
		size = { 2.5, 0.6, 2.7 },
		offset = { -0.5, 0.05, 1.2 },
		rot = { -10, 8, 6 },
		shape = "box",
		material = "Fabric",
		color = SHADE,
	},
	{
		joint = "lamp",
		name = "cupula",
		size = { 0.95, 0.85, 0.95 },
		offset = { 0, -0.55, 0 },
		shape = "ball",
		material = "Fabric",
		color = SHADE,
	},
}
local function joint(name: string, parent: string, x: number, y: number, z: number, rot: V3?, limit: number?)
	table.insert(joints, { name = name, parent = parent, offset = { x, y, z }, rot = rot, limit = limit })
end
local function segment(at: string, name: string, size: V3, offset: V3, color: V3)
	table.insert(segments, { joint = at, name = name, size = size, offset = offset, shape = "ball", material = "Leather", color = color })
end
-- sete membros: 1 e 2 são os braços que saem pela porta; os outros escoram chão e paredes
for index, at in
	{
		{ -1.9, -0.1, -2.3 },
		{ 1.9, -0.1, -2.3 },
		{ -2.3, -0.2, -0.5 },
		{ 2.3, -0.2, -0.3 },
		{ -1.9, -0.3, 1.9 },
		{ 1.8, -0.3, 2.1 },
		{ 0.4, -0.6, 2.9 },
	}
do
	local thin = if index == 7 then 0.8 else 1
	joint("arm" .. index, "core", at[1], at[2], at[3])
	joint("fore" .. index, "arm" .. index, 0, -4.4, 0)
	joint("hand" .. index, "fore" .. index, 0, -4.6, 0)
	segment("arm" .. index, "umero" .. index, { 0.95 * thin, 5.1, 0.95 * thin }, { 0, -2.05, 0 }, HIDE)
	segment("fore" .. index, "antebraco" .. index, { 0.66 * thin, 5.1, 0.66 * thin }, { 0, -2.2, 0 }, HIDE_DARK)
	segment("hand" .. index, "palma" .. index, { 0.95, 0.95, 0.36 }, { 0, -0.35, 0 }, HIDE_PALE)
	joint("claw" .. index, "hand" .. index, 0, -0.72, 0)
	segment("claw" .. index, "dedos" .. index .. "A", { 0.3, 1.5, 0.26 }, { -0.24, -0.6, 0 }, HIDE_PALE)
	segment("claw" .. index, "dedos" .. index .. "B", { 0.3, 1.7, 0.26 }, { 0.22, -0.68, 0 }, HIDE_PALE)
end

return { height = 9, joints = joints, segments = segments }
