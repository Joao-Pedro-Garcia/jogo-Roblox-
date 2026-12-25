--!strict
--[[
	MeshLoader — malhas próprias das criaturas, sem upload. Três fontes, da melhor para o plano B:
	  1. ReplicatedStorage.HD.<Criatura>: Model importado (pivô no chão, pose de repouso), MeshParts com o nome do segmento.
	  2. Client/Creatures/Meshes/<Criatura>.luau: malha compacta, virada EditableMesh aqui no cliente.
	  3. nada: Rig monta as peças nativas.

	FORMATO COMPACTO (version = 1)
	  return { version = 1, segments = { [nomeDoSegmento] = {
	    joint = "head",            -- junta do rig (Creatures/Rigs)
	    offset = { x, y, z },      -- origem da malha em relação à junta, sem giro, na pose de repouso
	    scale = 1.25,              -- studs: posição = int16 / 32767 * scale
	    positions = base64,        -- int16 little-endian: x, y, z por vértice
	    normals = base64,          -- int8: x, y, z por vértice (/ 127)
	    colors = base64,           -- uint8: r, g, b por vértice
	    indices = base64,          -- uint16 little-endian, base 0, três por triângulo (anti-horário visto de fora)
	    material = "Fabric",       -- opcional; sem ele vale o do rig
	  } } }
	  Nome de segmento que não existe no rig entra como detalhe extra da junta. Segmento sem malha continua em peças nativas.
]]
local MeshLoader = {}

export type Decoded = {
	positions: { Vector3 },
	normals: { Vector3 },
	colors: { Color3 },
	faces: { { number } }, -- índices a partir de 1
	center: Vector3,
	size: Vector3,
}
export type Piece = { template: MeshPart, joint: string, offset: CFrame }
export type Set = { [string]: Piece }

local VERSION = 1
local INT16, INT8, UINT8 = 32767, 127, 255
local MIN_SIZE = 0.05 -- menor aresta aceita por uma peça
local FRAME_BUDGET = 0.004 -- s de trabalho por quadro ao montar malhas

local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local DECODE = table.create(256, -1)
for index = 1, #ALPHABET do
	DECODE[string.byte(ALPHABET, index) + 1] = index - 1
end

function MeshLoader.base64(text: string): buffer
	local clean = string.gsub(text, "[%s=]", "")
	local length = #clean
	local out = buffer.create(length * 3 // 4)
	local at, acc, bits = 0, 0, 0
	for index = 1, length do
		local value = DECODE[string.byte(clean, index) + 1]
		if value < 0 then
			error("base64 inválido")
		end
		acc = acc * 64 + value
		bits += 6
		if bits >= 8 then
			bits -= 8
			local unit = 2 ^ bits
			buffer.writeu8(out, at, acc // unit)
			acc %= unit
			at += 1
		end
	end
	return out
end

-- Puro: transforma um segmento compacto em listas prontas para o EditableMesh, já centradas na caixa envolvente.
function MeshLoader.decode(segment: any): Decoded
	local p, n = MeshLoader.base64(segment.positions), MeshLoader.base64(segment.normals)
	local c, f = MeshLoader.base64(segment.colors), MeshLoader.base64(segment.indices)
	local count = buffer.len(p) // 6
	assert(count >= 3 and buffer.len(n) >= count * 3 and buffer.len(c) >= count * 3, "malha incompleta")
	local scale = segment.scale / INT16
	local positions, normals, colors = table.create(count), table.create(count), table.create(count)
	local low, high = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	for index = 0, count - 1 do
		local at = index * 6
		local v = Vector3.new(buffer.readi16(p, at), buffer.readi16(p, at + 2), buffer.readi16(p, at + 4)) * scale
		low = Vector3.new(math.min(low.X, v.X), math.min(low.Y, v.Y), math.min(low.Z, v.Z))
		high = Vector3.new(math.max(high.X, v.X), math.max(high.Y, v.Y), math.max(high.Z, v.Z))
		positions[index + 1] = v
		at = index * 3
		local normal = Vector3.new(buffer.readi8(n, at), buffer.readi8(n, at + 1), buffer.readi8(n, at + 2)) / INT8
		normals[index + 1] = if normal.Magnitude > 0.01 then normal.Unit else Vector3.new(0, 1, 0)
		colors[index + 1] = Color3.new(buffer.readu8(c, at) / UINT8, buffer.readu8(c, at + 1) / UINT8, buffer.readu8(c, at + 2) / UINT8)
	end
	local center = (low + high) / 2
	for index = 1, count do
		positions[index] -= center
	end
	local faces = {}
	for index = 0, buffer.len(f) // 6 - 1 do
		local a, b, d = buffer.readu16(f, index * 6), buffer.readu16(f, index * 6 + 2), buffer.readu16(f, index * 6 + 4)
		assert(a < count and b < count and d < count, "índice de malha fora da faixa")
		if a ~= b and b ~= d and a ~= d then
			table.insert(faces, { a + 1, b + 1, d + 1 })
		end
	end
	local size = high - low
	return {
		positions = positions,
		normals = normals,
		colors = colors,
		faces = faces,
		center = center,
		size = Vector3.new(math.max(size.X, MIN_SIZE), math.max(size.Y, MIN_SIZE), math.max(size.Z, MIN_SIZE)),
	}
end

local function editable(decoded: Decoded): EditableMesh
	local AssetService = game:GetService("AssetService")
	local mesh: any = AssetService:CreateEditableMesh()
	local ok, err = pcall(function()
		local count = #decoded.positions
		local vertices = mesh:BatchAdd(Enum.MeshAttribute.Vertex, decoded.positions)
		local normals = mesh:BatchAdd(Enum.MeshAttribute.Normal, decoded.normals)
		local batched, colors = pcall(function()
			return mesh:BatchAdd(Enum.MeshAttribute.Color, decoded.colors, table.create(count, 1))
		end)
		if not batched then
			-- cliente sem a forma em lote: uma a uma, mais devagar, mesmo resultado
			colors = {}
			for index, color in decoded.colors do
				colors[index] = mesh:AddColor(color, 1)
			end
		end
		local faces, faceNormals, faceColors = {}, {}, {}
		for index, face in decoded.faces do
			local a, b, c = face[1], face[2], face[3]
			faces[index] = { vertices[a], vertices[b], vertices[c] }
			faceNormals[index] = { normals[a], normals[b], normals[c] }
			faceColors[index] = { colors[a], colors[b], colors[c] }
		end
		local ids = mesh:BatchAdd(Enum.MeshAttribute.Face, faces)
		mesh:BatchSetFaceAttributes(ids, faceNormals)
		mesh:BatchSetFaceAttributes(ids, faceColors)
	end)
	if not ok then
		mesh:Destroy()
		error(err)
	end
	return mesh
end

-- Uma MeshPart-modelo por segmento; o editável é destruído e só o conteúdo compartilhado fica na memória.
local function build(segment: any): MeshPart
	local AssetService: any = game:GetService("AssetService")
	local mesh = editable(MeshLoader.decode(segment))
	local shared = false
	local ok, result = pcall(function()
		local content = Content.fromObject(mesh)
		local status, light = AssetService:CreateDataModelContentAsync(content)
		if status == Enum.CreateContentResult.Success then
			content, shared = light, true
		end
		return AssetService:CreateMeshPartAsync(content, {
			CollisionFidelity = Enum.CollisionFidelity.Box,
			RenderFidelity = Enum.RenderFidelity.Precise,
		})
	end)
	-- sem conteúdo compartilhado a MeshPart ainda aponta para o editável: ele precisa continuar vivo
	if shared or not ok then
		mesh:Destroy()
	end
	if not ok then
		error(result)
	end
	return result :: MeshPart
end

local function fromImport(name: string, rest: { [string]: CFrame }, jointOf: { [string]: string }): Set?
	local hd = game:GetService("ReplicatedStorage"):FindFirstChild("HD")
	local model = hd and hd:FindFirstChild(name)
	if not (model and model:IsA("Model")) then
		return nil
	end
	local pivot = model:GetPivot()
	local set: Set = {}
	local found = false
	for _, item in model:GetDescendants() do
		if item:IsA("MeshPart") and jointOf[item.Name] then
			local joint = jointOf[item.Name]
			set[item.Name] = { template = item, joint = joint, offset = rest[joint]:ToObjectSpace(pivot:ToObjectSpace(item.CFrame)) }
			found = true
		end
	end
	return if found then set else nil
end

local cache: { [string]: Set | false } = {}
local waiting: { [string]: { (Set) -> () } } = {}

local function load(name: string, rest: { [string]: CFrame }, jointOf: { [string]: string }): Set?
	local imported = fromImport(name, rest, jointOf)
	if imported then
		return imported
	end
	local folder = script.Parent:FindFirstChild("Meshes")
	local module = folder and folder:FindFirstChild(name)
	if not (module and module:IsA("ModuleScript")) then
		return nil
	end
	local data = (require :: any)(module)
	if type(data) ~= "table" or data.version ~= VERSION then
		error(`malha de {name} em versão desconhecida`)
	end
	local set: Set = {}
	local started = os.clock()
	for segmentName, segment in data.segments do
		if rest[segment.joint] then
			local decoded = MeshLoader.decode(segment)
			local part = build(segment)
			part.Size = decoded.size
			if segment.material then
				part.Material = (Enum.Material :: any)[segment.material]
			end
			local o = segment.offset
			set[segmentName] =
				{ template = part, joint = segment.joint, offset = CFrame.new(Vector3.new(o[1], o[2], o[3]) + decoded.center) }
		end
		if os.clock() - started > FRAME_BUDGET then
			task.wait()
			started = os.clock()
		end
	end
	return if next(set) then set else nil
end

-- Pede a malha de uma criatura. `ready` só é chamado se houver malha de verdade; em qualquer falha as peças nativas permanecem.
function MeshLoader.request(name: string, rest: { [string]: CFrame }, jointOf: { [string]: string }, ready: (Set) -> ())
	local known = cache[name]
	if known then
		ready(known)
		return
	elseif known == false then
		return
	elseif waiting[name] then
		table.insert(waiting[name], ready)
		return
	end
	waiting[name] = { ready }
	task.spawn(function()
		local ok, result = pcall(load, name, rest, jointOf)
		if not ok then
			warn(`[Criaturas] malha de {name} indisponível, usando peças nativas: {result}`)
		end
		local set: Set? = if ok then result :: any else nil
		cache[name] = set or false
		local list = waiting[name]
		waiting[name] = nil :: any
		if set then
			for _, fn in list do
				task.spawn(fn, set)
			end
		end
	end)
end

return MeshLoader
