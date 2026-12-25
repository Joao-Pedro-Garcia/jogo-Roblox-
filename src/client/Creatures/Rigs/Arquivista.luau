--!strict
--[[
	ARQUIVISTA — 7,5 studs, baixa e larga: o tronco é um fichário de seis gavetas; seis braços finos; pescoço comprido; rosto de fichas.
	Convenções dos rigs: ver Surdina.luau.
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

local WOOD: V3 = { 96, 68, 44 }
local WOOD_DARK: V3 = { 62, 42, 28 }
local BRASS: V3 = { 164, 132, 72 }
local CARD: V3 = { 222, 210, 178 }
local CARD_OLD: V3 = { 196, 178, 138 }
local SLEEVE: V3 = { 58, 62, 74 }
local SKIN: V3 = { 158, 144, 122 }
local INK: V3 = { 34, 30, 28 }
local VISOR: V3 = { 46, 92, 66 }

local joints: { Joint } = {
	{ name = "root", offset = { 0, 0, 0 } },
	{ name = "base", parent = "root", offset = { 0, 0.75, 0 } },
	{ name = "trunk", parent = "base", offset = { 0, 0.1, 0 }, limit = 30 },
	{ name = "collar", parent = "trunk", offset = { 0, 3.55, 0 }, limit = 40 },
	{ name = "neck1", parent = "collar", offset = { 0, 0.3, 0 }, rot = { -16, 0, 0 }, limit = 50 },
	{ name = "neck2", parent = "neck1", offset = { 0, 0.85, 0 }, rot = { -14, 0, 0 }, limit = 50 },
	{ name = "neck3", parent = "neck2", offset = { 0, 0.8, 0 }, rot = { 14, 0, 0 }, limit = 50 },
	{ name = "head", parent = "neck3", offset = { 0, 0.65, 0 }, rot = { 14, 0, 0 }, limit = 60 },
	{ name = "jaw", parent = "head", offset = { 0, 0.12, -0.34 }, limit = 40 },
}
local segments: { Segment } = {
	{ joint = "trunk", name = "movel", size = { 3.7, 3.5, 2 }, offset = { 0, 1.75, 0.15 }, shape = "box", material = "Wood", color = WOOD },
	{
		joint = "trunk",
		name = "tampo",
		size = { 4.05, 0.26, 2.5 },
		offset = { 0, 3.6, 0.1 },
		shape = "box",
		material = "Wood",
		color = WOOD_DARK,
	},
	{
		joint = "trunk",
		name = "rodape",
		size = { 3.95, 0.34, 2.35 },
		offset = { 0, 0.1, 0.1 },
		shape = "box",
		material = "Wood",
		color = WOOD_DARK,
	},
	{
		joint = "trunk",
		name = "corcunda",
		size = { 3.2, 2.6, 1.9 },
		offset = { 0, 2.6, 1.05 },
		shape = "ball",
		material = "Fabric",
		color = SLEEVE,
	},
	{
		joint = "collar",
		name = "gola",
		size = { 2.1, 0.8, 1.7 },
		offset = { 0, 0.15, 0.1 },
		shape = "ball",
		material = "Fabric",
		color = SLEEVE,
	},
	{
		joint = "neck1",
		name = "pescoco1",
		size = { 0.62, 1.25, 0.62 },
		offset = { 0, 0.4, 0 },
		shape = "ball",
		material = "Leather",
		color = SKIN,
	},
	{
		joint = "neck2",
		name = "pescoco2",
		size = { 0.5, 1.15, 0.5 },
		offset = { 0, 0.4, 0 },
		shape = "ball",
		material = "Leather",
		color = SKIN,
	},
	{
		joint = "neck3",
		name = "pescoco3",
		size = { 0.44, 1, 0.44 },
		offset = { 0, 0.34, 0 },
		shape = "ball",
		material = "Leather",
		color = SKIN,
	},
	{
		joint = "head",
		name = "nuca",
		size = { 0.95, 1.05, 0.9 },
		offset = { 0, 0.42, 0.12 },
		shape = "ball",
		material = "Leather",
		color = SKIN,
	},
	{
		joint = "head",
		name = "ficha1",
		size = { 1.25, 0.8, 0.05 },
		offset = { 0.02, 0.66, -0.4 },
		rot = { -6, 0, 5 },
		shape = "box",
		material = "Cardboard",
		color = CARD_OLD,
	},
	{
		joint = "head",
		name = "ficha2",
		size = { 1.2, 0.8, 0.05 },
		offset = { -0.06, 0.4, -0.46 },
		rot = { 2, 0, -8 },
		shape = "box",
		material = "Cardboard",
		color = CARD,
	},
	{
		joint = "head",
		name = "olhos",
		size = { 0.86, 0.09, 0.05 },
		offset = { -0.02, 0.62, -0.485 },
		rot = { -4, 0, 3 },
		shape = "box",
		material = "SmoothPlastic",
		color = INK,
	},
	{
		joint = "jaw",
		name = "ficha3",
		size = { 1.12, 0.72, 0.05 },
		offset = { 0.05, -0.06, -0.14 },
		rot = { 8, 0, 4 },
		shape = "box",
		material = "Cardboard",
		color = CARD_OLD,
	},
	{
		joint = "head",
		name = "viseira",
		size = { 1.35, 0.34, 0.85 },
		offset = { 0, 1.02, -0.5 },
		rot = { 0, 0, 0 },
		shape = "wedge",
		material = "SmoothPlastic",
		color = VISOR,
	},
}
local function joint(name: string, parent: string, x: number, y: number, z: number, rot: V3?, limit: number?)
	table.insert(joints, { name = name, parent = parent, offset = { x, y, z }, rot = rot, limit = limit })
end
local function segment(at: string, name: string, size: V3, offset: V3, shape: string, material: string, color: V3, rot: V3?)
	table.insert(
		segments,
		{ joint = at, name = name, size = size, offset = offset, rot = rot, shape = shape, material = material, color = color }
	)
end

-- gavetas: a junta desliza em -Z quando abre
for index = 1, 6 do
	local column, row = (index - 1) % 2, math.floor((index - 1) / 2)
	local name = "drawer" .. index
	joint(name, "trunk", if column == 0 then -0.9 else 0.9, 2.95 - row * 1.08, -0.86)
	segment(name, "gaveta" .. index, { 1.68, 0.94, 0.34 }, { 0, 0, -0.1 }, "box", "Wood", if (index % 3) == 0 then WOOD_DARK else WOOD)
	segment(name, "puxador" .. index, { 0.6, 0.3, 0.12 }, { 0, 0.02, -0.3 }, "box", "Metal", BRASS)
	segment(name, "miolo" .. index, { 1.45, 0.62, 1.5 }, { 0, 0.02, 0.84 }, "box", "Cardboard", if column == 0 then CARD else CARD_OLD)
end
-- seis braços: 1 e 2 altos, 3 e 4 no meio, 5 e 6 baixos (ímpar = esquerda)
for index = 1, 6 do
	local s = if index % 2 == 1 then -1 else 1
	local level = math.floor((index - 1) / 2)
	joint("arm" .. index, "trunk", (1.72 + (if level == 1 then 0.2 else 0)) * s, 3.25 - level * 0.95, 0.1)
	joint("fore" .. index, "arm" .. index, 0, -2.15, 0)
	joint("hand" .. index, "fore" .. index, 0, -2.25, 0)
	joint("fingers" .. index, "hand" .. index, 0, -0.42, 0)
	segment("arm" .. index, "braco" .. index, { 0.46, 2.5, 0.46 }, { 0, -1.02, 0 }, "ball", "Fabric", SLEEVE)
	segment("fore" .. index, "antebraco" .. index, { 0.27, 2.5, 0.27 }, { 0, -1.08, 0 }, "ball", "Leather", SKIN)
	segment("hand" .. index, "mao" .. index, { 0.46, 0.62, 0.2 }, { 0, -0.2, 0 }, "ball", "Leather", SKIN)
	segment("fingers" .. index, "dedos" .. index, { 0.36, 0.85, 0.13 }, { 0, -0.34, 0 }, "ball", "Leather", SKIN)
end
-- pés de móvel antigo, em passinhos curtos
for index, at in { { -1.45, -0.7 }, { 1.45, -0.7 }, { -1.45, 0.95 }, { 1.45, 0.95 } } do
	joint("leg" .. index, "base", at[1], 0, at[2])
	segment("leg" .. index, "pe" .. index, { 0.5, 0.95, 0.5 }, { 0, -0.3, 0 }, "ball", "Wood", WOOD_DARK)
end

return { height = 7.5, joints = joints, segments = segments }
