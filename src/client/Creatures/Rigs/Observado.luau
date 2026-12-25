--!strict
--[[
	OBSERVADO — 9,5 studs, largo de frente e SEM espessura: de lado é só um risco. Rosto côncavo de lente.
	Nada aqui passa de FLAT studs em Z. Convenções dos rigs: ver Surdina.luau.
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

local FLAT = 0.07
local BLACK: V3 = { 22, 22, 24 }
local COAT: V3 = { 38, 38, 42 }
local SILVER: V3 = { 146, 148, 150 }
local GREY: V3 = { 92, 94, 98 }

local joints: { Joint } = {
	{ name = "root", offset = { 0, 0, 0 } },
	{ name = "hips", parent = "root", offset = { 0, 4.1, 0 } },
	{ name = "spine", parent = "hips", offset = { 0, 1, 0 }, limit = 30 },
	{ name = "chest", parent = "spine", offset = { 0, 1.35, 0 }, limit = 30 },
	{ name = "neck", parent = "chest", offset = { 0, 0.75, 0 }, limit = 40 },
	{ name = "head", parent = "neck", offset = { 0, 0.45, 0 }, limit = 60 },
	{ name = "iris", parent = "head", offset = { 0, 0.85, 0.02 } },
}
local segments: { Segment } = {
	{ joint = "hips", name = "quadril", size = { 2, 1.7, FLAT }, offset = { 0, 0, 0 }, shape = "ball", material = "Fabric", color = COAT },
	{
		joint = "spine",
		name = "tronco",
		size = { 2.5, 2.9, FLAT },
		offset = { 0, 0.35, 0.01 },
		shape = "ball",
		material = "Fabric",
		color = COAT,
	},
	{
		joint = "chest",
		name = "ombros",
		size = { 5.1, 1.5, FLAT },
		offset = { 0, 0.05, 0 },
		shape = "ball",
		material = "Fabric",
		color = COAT,
	},
	{
		joint = "chest",
		name = "peito",
		size = { 3.6, 2.4, FLAT },
		offset = { 0, -0.5, 0.012 },
		shape = "ball",
		material = "Fabric",
		color = BLACK,
	},
	{
		joint = "chest",
		name = "camisa",
		size = { 0.7, 2.2, FLAT },
		offset = { 0, -0.55, -0.02 },
		shape = "ball",
		material = "Fabric",
		color = SILVER,
	},
	{
		joint = "chest",
		name = "gravata",
		size = { 0.24, 1.9, FLAT },
		offset = { 0, -0.6, -0.035 },
		shape = "ball",
		material = "Fabric",
		color = BLACK,
	},
	{
		joint = "neck",
		name = "pescoco",
		size = { 0.62, 1, FLAT },
		offset = { 0, 0.15, 0 },
		shape = "box",
		material = "SmoothPlastic",
		color = GREY,
	},
	-- discos cada vez mais escuros e menores: de frente leem como um poço de lente, de perfil continuam sendo um risco
	{
		joint = "head",
		name = "aro",
		size = { 2.35, 2.75, FLAT },
		offset = { 0, 0.85, -0.03 },
		shape = "ball",
		material = "SmoothPlastic",
		color = SILVER,
	},
	{
		joint = "head",
		name = "anel1",
		size = { 2.05, 2.4, FLAT },
		offset = { 0, 0.85, -0.036 },
		shape = "ball",
		material = "SmoothPlastic",
		color = GREY,
	},
	{
		joint = "head",
		name = "anel2",
		size = { 1.6, 1.9, FLAT },
		offset = { 0, 0.85, -0.042 },
		shape = "ball",
		material = "SmoothPlastic",
		color = { 60, 62, 66 },
	},
	{
		joint = "iris",
		name = "vidro",
		size = { 1.12, 1.35, FLAT },
		offset = { 0, 0, -0.068 },
		shape = "ball",
		material = "Glass",
		color = { 14, 15, 18 },
	},
	{
		joint = "iris",
		name = "ponto",
		size = { 0.2, 0.24, FLAT },
		offset = { 0.2, 0.26, -0.075 },
		shape = "ball",
		material = "Neon",
		color = { 214, 220, 226 },
	},
	{
		joint = "hips",
		name = "abaL",
		size = { 1.5, 3.7, FLAT },
		offset = { -0.55, -1.35, 0.016 },
		rot = { 0, 0, -7 },
		shape = "ball",
		material = "Fabric",
		color = COAT,
	},
	{
		joint = "hips",
		name = "abaR",
		size = { 1.35, 3.3, FLAT },
		offset = { 0.6, -1.2, 0.02 },
		rot = { 0, 0, 9 },
		shape = "ball",
		material = "Fabric",
		color = COAT,
	},
}
local function joint(name: string, parent: string, x: number, y: number, rot: V3?)
	table.insert(joints, { name = name, parent = parent, offset = { x, y, 0 }, rot = rot })
end
local function segment(at: string, name: string, w: number, h: number, y: number, z: number, material: string, color: V3)
	table.insert(
		segments,
		{ joint = at, name = name, size = { w, h, FLAT }, offset = { 0, y, z }, shape = "ball", material = material, color = color }
	)
end
for _, side in { "L", "R" } do
	local s = if side == "L" then -1 else 1
	joint("arm" .. side, "chest", 2.15 * s, 0.05)
	joint("fore" .. side, "arm" .. side, 0, -2.35)
	joint("hand" .. side, "fore" .. side, 0, -2.25)
	segment("arm" .. side, "braco" .. side, 0.95, 2.85, -1.05, 0.006, "Fabric", COAT)
	segment("fore" .. side, "antebraco" .. side, 0.68, 2.6, -1.05, 0.002, "Fabric", BLACK)
	segment("hand" .. side, "mao" .. side, 0.72, 0.85, -0.3, -0.004, "SmoothPlastic", GREY)
	for index = 1, 4 do
		joint("finger" .. side .. index, "hand" .. side, (index - 2.5) * 0.17, -0.55, { 0, 0, (index - 2.5) * 13 })
		segment("finger" .. side .. index, "dedo" .. side .. index, 0.15, 1.15, -0.5, -0.002, "SmoothPlastic", GREY)
	end
	joint("thigh" .. side, "hips", 0.55 * s, -0.25)
	joint("shin" .. side, "thigh" .. side, 0, -1.95)
	joint("foot" .. side, "shin" .. side, 0, -1.75)
	segment("thigh" .. side, "coxa" .. side, 0.85, 2.35, -0.9, 0.004, "Fabric", BLACK)
	segment("shin" .. side, "canela" .. side, 0.55, 2.15, -0.85, 0.002, "Fabric", BLACK)
	segment("foot" .. side, "sapato" .. side, 0.75, 0.3, 0, -0.004, "SmoothPlastic", BLACK)
end

return { height = 9.5, joints = joints, segments = segments }
