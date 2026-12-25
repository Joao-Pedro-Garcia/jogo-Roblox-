--!strict
--[[
	SURDINA — 11 studs, magra. As duas mãos enormes ficam em concha atrás de onde seriam as orelhas: os cotovelos abrem um losango.
	Convenções de TODOS os rigs (dados puros; quem lê: Rig.luau, testes, exportador e o Blender):
	  * studs; origem no chão, frente = -Z, direita = +X. L = -X, R = +X.
	  * joints em ordem (pai antes do filho): offset e rot (graus XYZ) em relação ao pai; limit = giro máximo em graus a partir do repouso.
	  * osso de membro aponta para -Y; palma da mão olha para -Z; dedo flexiona com giro positivo em X.
	  * segments: caixa envolvente `size` centrada em `offset`/`rot` na junta. shape: ball | box | cyl (eixo Y) | wedge.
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

local FELT: V3 = { 88, 92, 86 }
local FELT_DARK: V3 = { 58, 62, 58 }
local FELT_PALE: V3 = { 126, 126, 114 }
local SKIN: V3 = { 168, 156, 138 }
local SKIN_DARK: V3 = { 128, 116, 100 }

local joints: { Joint } = {
	{ name = "root", offset = { 0, 0, 0 } },
	{ name = "hips", parent = "root", offset = { 0, 5.2, 0 } },
	{ name = "spine1", parent = "hips", offset = { 0, 0.7, 0 }, limit = 35 },
	{ name = "spine2", parent = "spine1", offset = { 0, 1, 0.05 }, limit = 35 },
	{ name = "chest", parent = "spine2", offset = { 0, 1, 0 }, limit = 35 },
	{ name = "neck", parent = "chest", offset = { 0, 0.9, 0 }, limit = 45 },
	{ name = "head", parent = "neck", offset = { 0, 0.7, -0.08 }, limit = 60 },
}
local segments: { Segment } = {
	{
		joint = "hips",
		name = "pelve",
		size = { 1.35, 1.3, 0.95 },
		offset = { 0, 0, 0 },
		shape = "ball",
		material = "Fabric",
		color = FELT_DARK,
	},
	{
		joint = "spine1",
		name = "ventre",
		size = { 1.05, 1.9, 0.8 },
		offset = { 0, 0.4, 0 },
		shape = "ball",
		material = "Fabric",
		color = FELT,
	},
	{
		joint = "spine2",
		name = "costelas",
		size = { 1.6, 2.1, 1.05 },
		offset = { 0, 0.75, 0 },
		shape = "ball",
		material = "Fabric",
		color = FELT,
	},
	{
		joint = "chest",
		name = "ombros",
		size = { 2.3, 0.85, 0.9 },
		offset = { 0, 0.05, 0 },
		shape = "ball",
		material = "Fabric",
		color = FELT_DARK,
	},
	{
		joint = "neck",
		name = "pescoco",
		size = { 0.42, 1.35, 0.42 },
		offset = { 0, 0.2, 0 },
		shape = "cyl",
		material = "Leather",
		color = SKIN_DARK,
	},
	{
		joint = "head",
		name = "cabeca",
		size = { 1.2, 1.95, 1.35 },
		offset = { 0, 0.65, 0 },
		shape = "ball",
		material = "Fabric",
		color = FELT_PALE,
	},
	{
		joint = "head",
		name = "face",
		size = { 0.92, 1.45, 0.4 },
		offset = { 0, 0.62, -0.55 },
		shape = "ball",
		material = "Leather",
		color = SKIN,
	},
	{
		joint = "head",
		name = "prega1",
		size = { 1.42, 0.34, 1.56 },
		offset = { 0, 1.32, 0.04 },
		rot = { 14, 0, 4 },
		shape = "ball",
		material = "Fabric",
		color = FELT,
	},
	{
		joint = "head",
		name = "prega2",
		size = { 1.5, 0.32, 1.62 },
		offset = { 0, 1.02, 0.1 },
		rot = { 18, 0, -3 },
		shape = "ball",
		material = "Fabric",
		color = FELT_DARK,
	},
	{
		joint = "head",
		name = "prega3",
		size = { 1.44, 0.34, 1.5 },
		offset = { 0, 0.18, 0.12 },
		rot = { -10, 0, 3 },
		shape = "ball",
		material = "Fabric",
		color = FELT,
	},
	{
		joint = "head",
		name = "prega4",
		size = { 1.12, 0.4, 1.2 },
		offset = { 0, -0.12, 0.1 },
		rot = { -14, 0, -4 },
		shape = "ball",
		material = "Fabric",
		color = FELT_DARK,
	},
}
local function joint(name: string, parent: string, x: number, y: number, z: number, rot: V3?, limit: number?)
	table.insert(joints, { name = name, parent = parent, offset = { x, y, z }, rot = rot, limit = limit })
end
local function segment(at: string, name: string, size: V3, offset: V3, rot: V3?, material: string, color: V3)
	table.insert(
		segments,
		{ joint = at, name = name, size = size, offset = offset, rot = rot, shape = "ball", material = material, color = color }
	)
end

for _, side in { "L", "R" } do
	local s = if side == "L" then -1 else 1
	-- braço que segura a concha
	joint("arm" .. side, "chest", 0.95 * s, -0.05, 0)
	joint("fore" .. side, "arm" .. side, 0, -2.5, 0)
	joint("hand" .. side, "fore" .. side, 0, -2.4, 0)
	segment("arm" .. side, "braco" .. side, { 0.6, 2.95, 0.55 }, { 0, -1.2, 0 }, nil, "Fabric", FELT)
	segment("fore" .. side, "antebraco" .. side, { 0.46, 2.75, 0.42 }, { 0, -1.2, 0 }, nil, "Leather", SKIN_DARK)
	segment("hand" .. side, "palma" .. side, { 1.35, 1.5, 0.46 }, { 0, -0.65, 0 }, nil, "Leather", SKIN)
	for index = 1, 4 do
		local x = (index - 2.5) * 0.36
		local long = 1 - math.abs(index - 2.4) * 0.09
		joint("finger" .. side .. index, "hand" .. side, x, -1.2, -0.02, { 0, 0, (index - 2.5) * 9 })
		joint("tip" .. side .. index, "finger" .. side .. index, 0, -0.85 * long, 0)
		segment(
			"finger" .. side .. index,
			"dedo" .. side .. index,
			{ 0.33, 1.15 * long, 0.32 },
			{ 0, -0.42 * long, 0 },
			nil,
			"Leather",
			SKIN
		)
		segment(
			"tip" .. side .. index,
			"ponta" .. side .. index,
			{ 0.27, 1.05 * long, 0.25 },
			{ 0, -0.42 * long, 0 },
			nil,
			"Leather",
			SKIN_DARK
		)
	end
	joint("thumb" .. side, "hand" .. side, -0.55 * s, -0.4, -0.1, { 20, 0, -48 * s })
	segment("thumb" .. side, "polegar" .. side, { 0.36, 1.3, 0.34 }, { 0, -0.55, 0 }, nil, "Leather", SKIN)
	-- segundo par, fino, que tateia à frente
	joint("feel" .. side, "spine2", 0.55 * s, 0.35, -0.3)
	joint("feelFore" .. side, "feel" .. side, 0, -1.9, 0)
	joint("feelHand" .. side, "feelFore" .. side, 0, -2, 0)
	segment("feel" .. side, "tateioA" .. side, { 0.28, 2.1, 0.26 }, { 0, -0.95, 0 }, nil, "Leather", SKIN_DARK)
	segment("feelFore" .. side, "tateioB" .. side, { 0.22, 2.2, 0.2 }, { 0, -1, 0 }, nil, "Leather", SKIN)
	segment("feelHand" .. side, "tateioC" .. side, { 0.3, 0.95, 0.12 }, { 0, -0.42, 0 }, nil, "Leather", SKIN)
	-- pernas longas que quase não aparecem sob o feltro
	joint("thigh" .. side, "hips", 0.42 * s, -0.15, 0)
	joint("shin" .. side, "thigh" .. side, 0, -2.5, 0)
	joint("foot" .. side, "shin" .. side, 0, -2.45, 0)
	segment("thigh" .. side, "coxa" .. side, { 0.62, 2.85, 0.6 }, { 0, -1.2, 0 }, nil, "Fabric", FELT_DARK)
	segment("shin" .. side, "canela" .. side, { 0.4, 2.7, 0.4 }, { 0, -1.2, 0 }, nil, "Leather", SKIN_DARK)
	segment("foot" .. side, "pe" .. side, { 0.5, 0.34, 1.6 }, { 0, -0.17, -0.42 }, nil, "Leather", SKIN)
end
for _, panel in
	{
		{ "skirtFL", -0.36, -0.36, 6 },
		{ "skirtFR", 0.36, -0.36, -7 },
		{ "skirtBL", -0.36, 0.36, 172 },
		{ "skirtBR", 0.38, 0.36, 187 },
	} :: { any }
do
	joint(panel[1], "hips", panel[2], 0.1, panel[3], { 0, panel[4], 0 }, 70)
	segment(
		panel[1],
		"feltro" .. string.sub(panel[1], 6),
		{ 1.05, 3.9, 0.34 },
		{ 0, -1.8, 0 },
		nil,
		"Fabric",
		if panel[3] < 0 then FELT else FELT_DARK
	)
end

return { height = 11, joints = joints, segments = segments }
