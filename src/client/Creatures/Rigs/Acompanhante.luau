--!strict
--[[
	ACOMPANHANTE — 7,2 studs: casaco grande demais, corpo curvo, o braço DIREITO muito mais longo, sempre estendido para uma mão.
	Rosto apagado virado para cima. Convenções dos rigs: ver Surdina.luau.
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

local COAT: V3 = { 84, 72, 62 }
local COAT_DARK: V3 = { 58, 50, 44 }
local COLLAR: V3 = { 104, 88, 70 }
local SKIN: V3 = { 196, 184, 164 }
local SMEAR: V3 = { 176, 164, 146 }
local HAIR: V3 = { 66, 56, 48 }
local SHOE: V3 = { 44, 34, 30 }
local BUTTON: V3 = { 130, 106, 72 }

local joints: { Joint } = {
	{ name = "root", offset = { 0, 0, 0 } },
	{ name = "hips", parent = "root", offset = { 0, 2.5, 0.15 } },
	{ name = "spine1", parent = "hips", offset = { 0, 0.55, 0 }, rot = { -10, 0, 0 }, limit = 40 },
	{ name = "spine2", parent = "spine1", offset = { 0, 1, 0 }, rot = { -14, 0, 0 }, limit = 40 },
	{ name = "chest", parent = "spine2", offset = { 0, 0.95, 0 }, rot = { -12, 0, 0 }, limit = 40 },
	{ name = "neck", parent = "chest", offset = { 0, 0.6, -0.12 }, rot = { 10, 0, 0 }, limit = 50 },
	{ name = "head", parent = "neck", offset = { 0, 0.55, 0 }, rot = { 44, 0, 0 }, limit = 60 },
}
local segments: { Segment } = {
	{
		joint = "hips",
		name = "quadril",
		size = { 2.1, 1.9, 1.75 },
		offset = { 0, 0, 0 },
		shape = "ball",
		material = "Fabric",
		color = COAT,
	},
	{
		joint = "spine1",
		name = "ventre",
		size = { 2.25, 2.1, 1.85 },
		offset = { 0, 0.4, 0 },
		shape = "ball",
		material = "Fabric",
		color = COAT,
	},
	{
		joint = "spine2",
		name = "costas",
		size = { 2.35, 2, 1.9 },
		offset = { 0, 0.55, 0.12 },
		shape = "ball",
		material = "Fabric",
		color = COAT,
	},
	{
		joint = "chest",
		name = "ombros",
		size = { 2.75, 1.25, 1.65 },
		offset = { 0, 0.12, 0.08 },
		shape = "ball",
		material = "Fabric",
		color = COAT_DARK,
	},
	{
		joint = "chest",
		name = "golaL",
		size = { 0.95, 1.5, 0.35 },
		offset = { -0.48, -0.1, -0.78 },
		rot = { 14, 18, -24 },
		shape = "ball",
		material = "Fabric",
		color = COLLAR,
	},
	{
		joint = "chest",
		name = "golaR",
		size = { 0.95, 1.6, 0.35 },
		offset = { 0.48, -0.14, -0.78 },
		rot = { 14, -18, 26 },
		shape = "ball",
		material = "Fabric",
		color = COLLAR,
	},
	{
		joint = "chest",
		name = "golaTras",
		size = { 1.9, 0.75, 0.9 },
		offset = { 0, 0.6, 0.3 },
		shape = "ball",
		material = "Fabric",
		color = COLLAR,
	},
	{
		joint = "spine2",
		name = "botao1",
		size = { 0.26, 0.1, 0.26 },
		offset = { 0.2, 0.2, -0.86 },
		rot = { 80, 0, 0 },
		shape = "cyl",
		material = "Wood",
		color = BUTTON,
	},
	{
		joint = "spine1",
		name = "botao2",
		size = { 0.26, 0.1, 0.26 },
		offset = { 0.22, 0.2, -0.93 },
		rot = { 88, 0, 0 },
		shape = "cyl",
		material = "Wood",
		color = BUTTON,
	},
	{
		joint = "neck",
		name = "pescoco",
		size = { 0.5, 0.95, 0.5 },
		offset = { 0, 0.25, 0 },
		shape = "ball",
		material = "Leather",
		color = SMEAR,
	},
	{
		joint = "head",
		name = "cabeca",
		size = { 1.1, 1.35, 1.2 },
		offset = { 0, 0.42, 0 },
		shape = "ball",
		material = "SmoothPlastic",
		color = SKIN,
	},
	-- rosto apagado: camadas lisas, um pouco fora do lugar, como borracha passada em cima
	{
		joint = "head",
		name = "borrao1",
		size = { 0.92, 1.05, 0.36 },
		offset = { -0.05, 0.42, -0.47 },
		rot = { 0, 0, 14 },
		shape = "ball",
		material = "SmoothPlastic",
		color = SMEAR,
	},
	{
		joint = "head",
		name = "borrao2",
		size = { 0.7, 0.5, 0.3 },
		offset = { 0.1, 0.62, -0.53 },
		rot = { 0, 0, -22 },
		shape = "ball",
		material = "SmoothPlastic",
		color = SKIN,
	},
	{
		joint = "head",
		name = "borrao3",
		size = { 0.62, 0.36, 0.3 },
		offset = { -0.06, 0.16, -0.5 },
		rot = { 0, 0, 9 },
		shape = "ball",
		material = "SmoothPlastic",
		color = SKIN,
	},
	{
		joint = "head",
		name = "cabelo",
		size = { 1.2, 0.95, 1.15 },
		offset = { 0, 0.72, 0.2 },
		rot = { 18, 0, 0 },
		shape = "ball",
		material = "Fabric",
		color = HAIR,
	},
}
local function joint(name: string, parent: string, x: number, y: number, z: number, rot: V3?, limit: number?)
	table.insert(joints, { name = name, parent = parent, offset = { x, y, z }, rot = rot, limit = limit })
end
local function segment(at: string, name: string, size: V3, offset: V3, material: string, color: V3, rot: V3?)
	table.insert(
		segments,
		{ joint = at, name = name, size = size, offset = offset, rot = rot, shape = "ball", material = material, color = color }
	)
end

-- braço longo (direito): osso, punho puído e mão de cinco dedos
joint("armR", "chest", 1.12, 0.12, -0.05)
joint("foreR", "armR", 0, -2.55, 0)
joint("handR", "foreR", 0, -2.6, 0)
segment("armR", "mangaR", { 1, 2.95, 1 }, { 0, -1.2, 0 }, "Fabric", COAT)
segment("foreR", "mangaFimR", { 0.78, 1.9, 0.78 }, { 0, -0.75, 0 }, "Fabric", COAT_DARK)
segment("foreR", "pulsoR", { 0.32, 1.7, 0.32 }, { 0, -1.85, 0 }, "Leather", SKIN)
segment("handR", "palmaR", { 0.52, 0.66, 0.24 }, { 0, -0.28, 0 }, "Leather", SKIN)
for index = 1, 4 do
	joint("fingerR" .. index, "handR", (index - 2.5) * 0.13, -0.54, 0, { 0, 0, (index - 2.5) * 5 })
	segment("fingerR" .. index, "dedoR" .. index, { 0.14, 0.72, 0.14 }, { 0, -0.32, 0 }, "Leather", SKIN)
end
joint("thumbR", "handR", -0.24, -0.2, -0.05, { 16, 0, -46 })
segment("thumbR", "polegarR", { 0.15, 0.55, 0.15 }, { 0, -0.24, 0 }, "Leather", SKIN)
-- braço curto (esquerdo): a manga sobra e pende vazia
joint("armL", "chest", -1.12, 0.1, 0)
joint("foreL", "armL", 0, -1.35, 0)
joint("cuffL", "foreL", 0, -1.05, 0, nil, 80)
segment("armL", "mangaL", { 0.98, 1.8, 0.98 }, { 0, -0.65, 0 }, "Fabric", COAT)
segment("foreL", "mangaFimL", { 0.85, 1.6, 0.85 }, { 0, -0.6, 0 }, "Fabric", COAT_DARK)
segment("cuffL", "mangaVaziaL", { 0.72, 1.1, 0.3 }, { 0, -0.4, 0 }, "Fabric", COAT_DARK)
for _, side in { "L", "R" } do
	local s = if side == "L" then -1 else 1
	joint("thigh" .. side, "hips", 0.42 * s, -0.2, 0)
	joint("shin" .. side, "thigh" .. side, 0, -1.1, 0)
	joint("foot" .. side, "shin" .. side, 0, -1.1, 0)
	segment("thigh" .. side, "coxa" .. side, { 0.62, 1.4, 0.62 }, { 0, -0.5, 0 }, "Fabric", COAT_DARK)
	segment("shin" .. side, "canela" .. side, { 0.42, 1.35, 0.42 }, { 0, -0.5, 0 }, "Leather", SMEAR)
	segment("foot" .. side, "sapato" .. side, { 0.55, 0.4, 1.05 }, { 0, -0.02, -0.22 }, "Leather", SHOE)
	-- barra do casaco, quase arrastando no chão
	joint("coatF" .. side, "hips", 0.55 * s, 0.1, -0.5, { 5, -10 * s, 5 * s }, 70)
	joint("coatB" .. side, "hips", 0.55 * s, 0.1, 0.55, { -7, 10 * s, 5 * s }, 70)
	segment("coatF" .. side, "barraF" .. side, { 1.35, 2.45, 0.55 }, { 0, -1, 0 }, "Fabric", COAT)
	segment("coatB" .. side, "barraB" .. side, { 1.45, 2.65, 0.6 }, { 0, -1.08, 0 }, "Fabric", COAT_DARK)
end

return { height = 7.2, joints = joints, segments = segments }
