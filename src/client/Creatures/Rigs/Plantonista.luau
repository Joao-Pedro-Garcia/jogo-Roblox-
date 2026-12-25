--!strict
--[[
	PLANTONISTA — gigante curvado (10,5 studs na corcova), jaleco esticado, máscara costurada com papel de eletrocardiograma.
	A MACA faz parte do rig (junta "gurney"): ele nunca a larga. Convenções dos rigs: ver Surdina.luau.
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

local COAT: V3 = { 188, 184, 166 }
local COAT_SHADE: V3 = { 158, 152, 134 }
local SKIN: V3 = { 150, 134, 116 }
local TROUSER: V3 = { 74, 78, 74 }
local SHOE: V3 = { 38, 34, 32 }
local MASK: V3 = { 204, 212, 206 }
local PAPER: V3 = { 226, 206, 192 }
local CAP: V3 = { 92, 122, 108 }
local STEEL: V3 = { 136, 142, 142 }
local BRASS: V3 = { 164, 132, 72 }
local SHEET: V3 = { 206, 202, 188 }
local MATTRESS: V3 = { 122, 140, 128 }
local RUBBER: V3 = { 36, 36, 36 }

local joints: { Joint } = {
	{ name = "root", offset = { 0, 0, 0 } },
	{ name = "hips", parent = "root", offset = { 0, 5.1, 0.9 } },
	{ name = "spine1", parent = "hips", offset = { 0, 0.8, 0 }, rot = { -14, 0, 0 }, limit = 40 },
	{ name = "spine2", parent = "spine1", offset = { 0, 1.5, 0 }, rot = { -22, 0, 0 }, limit = 40 },
	{ name = "chest", parent = "spine2", offset = { 0, 1.5, 0 }, rot = { -20, 0, 0 }, limit = 40 },
	{ name = "neck", parent = "chest", offset = { 0, 1.15, -0.5 }, rot = { -26, 0, 0 }, limit = 60 },
	{ name = "head", parent = "neck", offset = { 0, 1, 0 }, rot = { 58, 0, 0 }, limit = 70 },
	{ name = "ecgL", parent = "head", offset = { -0.34, -0.42, -0.72 }, limit = 80 },
	{ name = "ecgR", parent = "head", offset = { 0.3, -0.5, -0.7 }, limit = 80 },
	{ name = "keys", parent = "hips", offset = { 1.35, 0.1, -0.3 }, limit = 80 },
	{ name = "gurney", parent = "root", offset = { 0, 0, -4.7 } },
	{ name = "sheetHem", parent = "gurney", offset = { 0, 2.95, 0 }, limit = 30 },
}
local segments: { Segment } = {
	{
		joint = "hips",
		name = "quadril",
		size = { 2.5, 2, 1.9 },
		offset = { 0, 0.1, 0 },
		shape = "ball",
		material = "Fabric",
		color = COAT_SHADE,
	},
	{
		joint = "spine1",
		name = "cintura",
		size = { 2.5, 2.4, 2 },
		offset = { 0, 0.7, 0 },
		shape = "ball",
		material = "Fabric",
		color = COAT,
	},
	{
		joint = "spine2",
		name = "costas",
		size = { 3.3, 2.9, 2.6 },
		offset = { 0, 0.8, 0.25 },
		shape = "ball",
		material = "Fabric",
		color = COAT,
	},
	{
		joint = "chest",
		name = "corcova",
		size = { 4.1, 2.3, 2.7 },
		offset = { 0, 0.35, 0.35 },
		shape = "ball",
		material = "Fabric",
		color = COAT,
	},
	{
		joint = "chest",
		name = "gola",
		size = { 1.9, 0.9, 1.6 },
		offset = { 0, 1, -0.4 },
		rot = { -24, 0, 0 },
		shape = "ball",
		material = "Fabric",
		color = COAT_SHADE,
	},
	{
		joint = "chest",
		name = "bolso",
		size = { 0.9, 0.95, 0.16 },
		offset = { -0.95, -0.35, -1.02 },
		rot = { 6, 14, 4 },
		shape = "box",
		material = "Fabric",
		color = COAT_SHADE,
	},
	{
		joint = "neck",
		name = "pescoco",
		size = { 0.95, 1.5, 0.95 },
		offset = { 0, 0.4, 0 },
		shape = "ball",
		material = "Leather",
		color = SKIN,
	},
	{
		joint = "head",
		name = "cranio",
		size = { 1.35, 1.7, 1.55 },
		offset = { 0, 0.2, -0.1 },
		shape = "ball",
		material = "Leather",
		color = SKIN,
	},
	{
		joint = "head",
		name = "touca",
		size = { 1.5, 0.95, 1.6 },
		offset = { 0, 0.72, 0.02 },
		rot = { 12, 0, 0 },
		shape = "ball",
		material = "Fabric",
		color = CAP,
	},
	{
		joint = "head",
		name = "mascara",
		size = { 1.22, 1.05, 0.7 },
		offset = { 0, -0.18, -0.62 },
		rot = { -8, 0, 0 },
		shape = "ball",
		material = "Fabric",
		color = MASK,
	},
	{
		joint = "head",
		name = "costura",
		size = { 1.3, 0.16, 0.62 },
		offset = { 0.02, -0.02, -0.7 },
		rot = { -6, 0, 9 },
		shape = "box",
		material = "Cardboard",
		color = PAPER,
	},
	{
		joint = "head",
		name = "orbitaL",
		size = { 0.34, 0.26, 0.2 },
		offset = { -0.3, 0.32, -0.8 },
		shape = "ball",
		material = "SmoothPlastic",
		color = { 18, 16, 16 },
	},
	{
		joint = "head",
		name = "orbitaR",
		size = { 0.34, 0.26, 0.2 },
		offset = { 0.3, 0.32, -0.8 },
		shape = "ball",
		material = "SmoothPlastic",
		color = { 18, 16, 16 },
	},
	{
		joint = "ecgL",
		name = "tiraL",
		size = { 0.34, 2.2, 0.05 },
		offset = { 0, -1.05, 0 },
		rot = { 4, 0, 3 },
		shape = "box",
		material = "Cardboard",
		color = PAPER,
	},
	{
		joint = "ecgR",
		name = "tiraR",
		size = { 0.3, 1.45, 0.05 },
		offset = { 0, -0.7, 0 },
		rot = { 3, 8, -5 },
		shape = "box",
		material = "Cardboard",
		color = PAPER,
	},
	{
		joint = "keys",
		name = "argola",
		size = { 0.5, 0.08, 0.5 },
		offset = { 0, -0.25, 0 },
		rot = { 0, 0, 90 },
		shape = "cyl",
		material = "Metal",
		color = BRASS,
	},
	{
		joint = "keys",
		name = "chaves",
		size = { 0.22, 0.75, 0.3 },
		offset = { 0, -0.8, 0 },
		rot = { 8, 0, 6 },
		shape = "box",
		material = "Metal",
		color = BRASS,
	},
	-- maca
	{
		joint = "gurney",
		name = "estrado",
		size = { 2.5, 0.22, 5.6 },
		offset = { 0, 2.3, 0 },
		shape = "box",
		material = "Metal",
		color = STEEL,
	},
	{
		joint = "gurney",
		name = "colchao",
		size = { 2.35, 0.42, 5.4 },
		offset = { 0, 2.6, 0 },
		shape = "box",
		material = "Leather",
		color = MATTRESS,
	},
	{
		joint = "gurney",
		name = "travesseiro",
		size = { 1.6, 0.42, 1 },
		offset = { 0, 2.92, 2.05 },
		rot = { -6, 0, 0 },
		shape = "ball",
		material = "Fabric",
		color = SHEET,
	},
	{
		joint = "gurney",
		name = "barraPuxador",
		size = { 0.18, 2.4, 0.18 },
		offset = { 0, 3.55, 2.95 },
		rot = { 0, 0, 90 },
		shape = "cyl",
		material = "Metal",
		color = STEEL,
	},
	{
		joint = "gurney",
		name = "suporteL",
		size = { 0.16, 1.4, 0.16 },
		offset = { -1.12, 2.95, 2.9 },
		shape = "cyl",
		material = "Metal",
		color = STEEL,
	},
	{
		joint = "gurney",
		name = "suporteR",
		size = { 0.16, 1.4, 0.16 },
		offset = { 1.12, 2.95, 2.9 },
		shape = "cyl",
		material = "Metal",
		color = STEEL,
	},
	{
		joint = "gurney",
		name = "travessaA",
		size = { 0.16, 5, 0.16 },
		offset = { -0.75, 1.3, 0 },
		rot = { 74, 0, 0 },
		shape = "cyl",
		material = "Metal",
		color = STEEL,
	},
	{
		joint = "gurney",
		name = "travessaB",
		size = { 0.16, 5, 0.16 },
		offset = { 0.75, 1.3, 0 },
		rot = { -74, 0, 0 },
		shape = "cyl",
		material = "Metal",
		color = STEEL,
	},
	{
		joint = "sheetHem",
		name = "lencol",
		size = { 2.5, 0.16, 3.3 },
		offset = { 0, -0.04, -0.95 },
		rot = { 0, 0, 1 },
		shape = "box",
		material = "Fabric",
		color = SHEET,
	},
	{
		joint = "sheetHem",
		name = "barraLencol",
		size = { 0.1, 1.05, 2.7 },
		offset = { 1.24, -0.5, -1.05 },
		rot = { 0, 0, -4 },
		shape = "box",
		material = "Fabric",
		color = SHEET,
	},
}
local function joint(name: string, parent: string, x: number, y: number, z: number, rot: V3?, limit: number?)
	table.insert(joints, { name = name, parent = parent, offset = { x, y, z }, rot = rot, limit = limit })
end
local function segment(at: string, name: string, size: V3, offset: V3, rot: V3?, shape: string, material: string, color: V3)
	table.insert(
		segments,
		{ joint = at, name = name, size = size, offset = offset, rot = rot, shape = shape, material = material, color = color }
	)
end

for _, side in { "L", "R" } do
	local s = if side == "L" then -1 else 1
	joint("arm" .. side, "chest", 1.75 * s, 0.35, -0.1)
	joint("fore" .. side, "arm" .. side, 0, -2.7, 0)
	joint("hand" .. side, "fore" .. side, 0, -2.6, 0)
	segment("arm" .. side, "braco" .. side, { 1.2, 3.3, 1.2 }, { 0, -1.25, 0 }, nil, "ball", "Fabric", COAT)
	segment("fore" .. side, "antebraco" .. side, { 0.92, 2.9, 0.9 }, { 0, -1.15, 0 }, nil, "ball", "Fabric", COAT_SHADE)
	segment("hand" .. side, "mao" .. side, { 0.9, 1.05, 0.5 }, { 0, -0.4, 0 }, nil, "ball", "Leather", SKIN)
	joint("grip" .. side, "hand" .. side, 0, -0.8, -0.05)
	segment("grip" .. side, "dedos" .. side, { 0.82, 0.8, 0.34 }, { 0, -0.32, 0 }, nil, "ball", "Leather", SKIN)
	joint("thigh" .. side, "hips", 0.72 * s, -0.3, 0)
	joint("shin" .. side, "thigh" .. side, 0, -2.4, 0)
	joint("foot" .. side, "shin" .. side, 0, -2.35, 0)
	segment("thigh" .. side, "coxa" .. side, { 1.15, 2.95, 1.15 }, { 0, -1.1, 0 }, nil, "ball", "Fabric", TROUSER)
	segment("shin" .. side, "canela" .. side, { 0.85, 2.75, 0.85 }, { 0, -1.1, 0 }, nil, "ball", "Fabric", TROUSER)
	segment("foot" .. side, "sapato" .. side, { 0.85, 0.62, 1.75 }, { 0, -0.1, -0.4 }, nil, "ball", "Leather", SHOE)
	-- abas do jaleco: molas, atrasam em relação ao quadril
	joint("coatF" .. side, "hips", 0.72 * s, 0.35, -0.62, { 4, -8 * s, 3 * s }, 75)
	joint("coatB" .. side, "hips", 0.66 * s, 0.35, 0.62, { -5, 8 * s, 3 * s }, 75)
	segment("coatF" .. side, "abaF" .. side, { 1.35, 3.5, 0.3 }, { 0, -1.55, 0 }, nil, "ball", "Fabric", COAT)
	segment("coatB" .. side, "abaB" .. side, { 1.45, 3.7, 0.32 }, { 0, -1.65, 0 }, nil, "ball", "Fabric", COAT_SHADE)
end
for index, corner in { { -1.05, -2.4 }, { 1.05, -2.4 }, { -1.05, 2.4 }, { 1.05, 2.4 } } do
	-- garfo gira em Y (rodízio), roda gira em X
	joint("fork" .. index, "gurney", corner[1], 0.62, corner[2])
	joint("wheel" .. index, "fork" .. index, 0, -0.3, 0.12)
	segment("wheel" .. index, "roda" .. index, { 0.62, 0.2, 0.62 }, { 0, 0, 0 }, { 0, 0, 90 }, "cyl", "Rubber", RUBBER)
end

return { height = 10.5, joints = joints, segments = segments }
