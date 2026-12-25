--!strict
-- Pedaços que se repetem entre os objetos: pés, gavetas, rodízios, almofadas, vidros. Economia de peças é regra.
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Kitbash = require(Shared.Models.Kitbash)
type B = Kitbash.Builder
type T = Kitbash.Triple

local Kit = {}
Kit.INK = { 32, 29, 25 } :: T
Kit.IVORY = { 220, 212, 188 } :: T
Kit.BONE = { 198, 196, 180 } :: T
Kit.RED = { 158, 50, 40 } :: T
Kit.GREEN = { 62, 92, 76 } :: T
Kit.SCREEN = { 22, 30, 28 } :: T
Kit.AMBER = { 232, 163, 61 } :: T
Kit.LINEN = { 204, 200, 184 } :: T
Kit.BLANKET = { 104, 116, 108 } :: T
Kit.STAIN = { 66, 40, 32 } :: T
Kit.QUIET = { shadow = false } :: Kitbash.Extra

-- quatro pés num retângulo
function Kit.legs(b: B, w: number, d: number, h: number, thick: number, material: string, color: T, y: number?)
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			b:box({ thick, h, thick }, { x * (w / 2 - thick / 2), (y or 0) + h / 2, z * (d / 2 - thick / 2) }, material, color, Kit.QUIET)
		end
	end
end
function Kit.casters(b: B, w: number, d: number)
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			b:cyl(0.5, 0.18, { x * w / 2, 0.25, z * d / 2 }, "SmoothPlastic", b.palette.rubber, { axis = "x", shadow = false })
		end
	end
end
-- frente de gavetas: `rows` linhas a partir de y0, com puxador
function Kit.drawers(b: B, x: number, y0: number, z: number, w: number, h: number, rows: number, material: string, color: T, open: number?)
	local each = h / rows
	for row = 1, rows do
		local out = if open == row then 0.55 else 0
		local y = y0 + each * (row - 0.5)
		b:box({ w - 0.1, each - 0.09, 0.09 + out }, { x, y, z - out / 2 }, material, b:wear(color), Kit.QUIET)
		b:box({ w * 0.28, 0.08, 0.1 }, { x, y, z - out - 0.09 }, "Metal", b.palette.brass, Kit.QUIET)
	end
end
function Kit.shelves(b: B, w: number, d: number, heights: { number }, material: string, color: T)
	for _, y in heights do
		b:box({ w, 0.1, d }, { 0, y, 0 }, material, color, Kit.QUIET)
	end
end
-- fila de frascos/caixas sobre uma prateleira
function Kit.row(b: B, y: number, w: number, z: number, count: number, make: (x: number, index: number) -> ())
	for index = 1, count do
		make(-w / 2 + w * (index - 0.5) / count, index)
	end
	local _ = { y, z }
end
function Kit.bottle(b: B, x: number, y: number, z: number, size: number, tone: T, sealed: boolean?)
	b:cyl(size * 0.62, size, { x, y + size / 2, z }, "Glass", tone, { transparency = 0.25, shadow = false })
	if sealed ~= false then
		b:cyl(size * 0.36, size * 0.22, { x, y + size * 1.1, z }, "SmoothPlastic", Kit.INK, Kit.QUIET)
	end
end
-- colchão com lençol, travesseiro e, conforme o caso, manta
function Kit.bedding(b: B, w: number, d: number, top: number, state: string?)
	b:box({ w, 0.5, d }, { 0, top - 0.27, 0 }, "Fabric", if state == "nu" then b:wear({ 164, 152, 124 }, 0.2) else Kit.LINEN)
	if state == "nu" then
		b:ball({ w * 0.5, 0.04, d * 0.2 }, { 0.2, top - 0.01, 0.4 }, "Fabric", Kit.STAIN, { transparency = 0.45, shadow = false })
		return
	end
	b:box({ w * 0.72, 0.32, 0.95 }, { 0, top + 0.1, d / 2 - 0.65 }, "Fabric", Kit.BONE, { rot = { -6, 0, 0 } })
	if state == "revirado" then
		b:box({ w * 0.9, 0.24, d * 0.3 }, { 0.3, top + 0.08, -d * 0.2 }, "Fabric", Kit.BLANKET, { rot = { 4, 24, 6 } })
		b:box({ w * 0.6, 1.2, 0.12 }, { w * 0.42, top - 0.6, -d * 0.24 }, "Fabric", Kit.BLANKET, { rot = { 0, 90, 8 } })
	elseif state == "coberto" then
		-- há um volume embaixo do lençol. não é preciso saber de quê
		b:ball({ w * 0.62, 1.15, d * 0.62 }, { 0, top + 0.1, -0.1 }, "Fabric", Kit.LINEN)
		b:ball({ 0.95, 0.9, 1 }, { 0, top + 0.28, d * 0.32 }, "Fabric", Kit.LINEN)
		b:box({ w + 0.12, 0.6, d * 0.9 }, { 0, top - 0.2, -0.1 }, "Fabric", Kit.LINEN)
	elseif state == "correias" then
		for _, z in { -1.6, 1.1 } do
			b:box({ w + 0.14, 0.16, 0.34 }, { 0, top + 0.02, z }, "Leather", b.palette.leather, Kit.QUIET)
		end
	else
		b:box({ w + 0.06, 0.18, d * 0.56 }, { 0, top + 0.02, -d * 0.2 }, "Fabric", Kit.BLANKET)
		b:box({ w + 0.07, 0.2, 0.5 }, { 0, top + 0.04, d * 0.1 }, "Fabric", Kit.LINEN, Kit.QUIET)
	end
end
-- caixa aberta na frente (armário, estante): fundo, lados, topo e base
function Kit.carcass(b: B, w: number, h: number, d: number, material: string, color: T, y: number?)
	local at = y or 0
	b:box({ w, h, 0.12 }, { 0, at + h / 2, d / 2 - 0.06 }, material, color)
	for _, x in { -1, 1 } do
		b:box({ 0.14, h, d }, { x * (w / 2 - 0.07), at + h / 2, 0 }, material, color)
	end
	b:box({ w, 0.14, d }, { 0, at + h - 0.07, 0 }, material, color, Kit.QUIET)
	b:box({ w, 0.16, d }, { 0, at + 0.08, 0 }, material, color, Kit.QUIET)
end
function Kit.padded(b: B, size: T, at: T, color: T, rot: T?)
	b:box(size, at, "Leather", color, { rot = rot })
end
return Kit
