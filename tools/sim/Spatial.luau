--!nocheck
--[[
	Spatial — geometria: CFrame/Position das peças, juntas (sem física: a peça presa segue a outra), pivôs de Model e consultas do Workspace.
	Cada contexto de cliente tem um espaço próprio com as peças locais e as do servidor que ele deslocou; o servidor tem o espaço base.
	Peça livre não cai: não há simulação de corpo rígido, e Touched nunca dispara.
]]
local roblox = require("@lune/roblox")
local CFrame, Vector3, Enum = roblox.CFrame, roblox.Vector3, roblox.Enum

local CELL = 16 -- studs por célula da malha (X e Z)
local BIG_CELLS = 100 -- peça que cobriria mais células que isso vai para a lista de grandes
local KEY = 65536
local floor, abs, max, min, sqrt, huge = math.floor, math.abs, math.max, math.min, math.sqrt, math.huge

return function(K, Values)
	local methods, getters, setters, afters = K.methods, K.getters, K.setters, K.afters
	local NIL = K.NIL
	local ZERO = Vector3.zero

	-- ================= espaços =================
	local function newSpace()
		return { cells = {}, big = {}, records = {}, dirty = {}, groups = {}, replaced = {}, version = 0 }
	end
	K.server.space = newSpace()
	function K.prepareSpace(ctx)
		ctx.space = newSpace()
	end

	local function rawCF(part)
		return part.__props.CFrame or CFrame.identity
	end

	local cfOf
	-- Posição de uma peça presa: segue a peça motriz pela junta.
	local function jointCF(joint, part)
		local state = joint.__state
		local driver = state.driver
		local base = cfOf(driver)
		if state.offset then
			return base * state.offset
		end
		local transform = K.get(joint, "C0")
		if joint.__info.is.Motor6D then
			transform = transform * K.get(joint, "Transform")
		end
		local relative = transform * K.get(joint, "C1"):Inverse()
		return base * (if state.reversed then relative:Inverse() else relative)
	end
	function cfOf(part)
		local ctx = K.ctx
		if ctx.ov then
			local over = ctx.ov[part]
			if over then
				local value = over.CFrame
				if value ~= nil and value ~= NIL then
					return value
				end
			end
		end
		local joint = part.__joint
		if joint and not part.__props.Anchored then
			return jointCF(joint, part)
		end
		return part.__props.CFrame or CFrame.identity
	end
	K.cfOf = cfOf

	local function spaceOf(part, ctx)
		return if part.__owner then part.__owner.space elseif ctx and not ctx.isServer then ctx.space else K.server.space
	end

	-- Marca a peça para ser reposicionada na malha antes da próxima consulta.
	local function touch(part, ctx)
		local root = part.__root
		if root ~= K.workspace then
			return
		end
		local space = spaceOf(part, ctx)
		if ctx and not part.__owner then
			space.replaced[part] = true
		end
		space.dirty[part] = true
		local group = part.__group
		if group then
			group.version += 1
		end
	end
	K.touchPart = touch

	local function ownsNetwork(ctx, part)
		local player = ctx.player
		local character = player and player.__character
		return character and part:IsDescendantOf(character)
	end

	local function writeCF(part, value)
		local ctx = K.ctx
		if not ctx.isServer and part.__owner ~= ctx then
			if ownsNetwork(ctx, part) and not part.Anchored then
				-- o dono de rede do personagem é o próprio jogador: o movimento chega ao servidor
				K.ctx = K.server
				writeCF(part, value)
				K.ctx = ctx
				return
			end
			ctx.ov[part] = ctx.ov[part] or {}
			ctx.ov[part].CFrame = value
			touch(part, ctx)
			K.notify(part, "CFrame", ctx)
			K.notify(part, "Position", ctx)
			return
		end
		local joint = part.__joint
		if joint and not part.__props.Anchored then
			if joint.__info.is.WeldConstraint then
				joint.__state.offset = cfOf(joint.__state.driver):Inverse() * value
			else
				-- mover um membro move a montagem inteira
				local driver = joint.__state.driver
				writeCF(driver, value * cfOf(part):Inverse() * cfOf(driver))
				return
			end
		end
		part.__props.CFrame = value
		touch(part, nil)
		if next(part.__signals) then
			K.notify(part, "CFrame", nil)
			K.notify(part, "Position", nil)
		end
	end
	K.writeCF = writeCF

	-- ================= propriedades de BasePart =================
	local function get(class, name, fn)
		getters[class] = getters[class] or {}
		getters[class][name] = fn
	end
	local function set(class, name, fn)
		setters[class] = setters[class] or {}
		setters[class][name] = fn
	end
	local function after(class, name, fn)
		afters[class] = afters[class] or {}
		afters[class][name] = fn
	end

	get("BasePart", "CFrame", cfOf)
	set("BasePart", "CFrame", function(self, value)
		local position = value.Position
		if position ~= position then
			error("sim: CFrame com NaN em " .. K.fullName(self), 3)
		end
		writeCF(self, value)
	end)
	get("BasePart", "Position", function(self)
		return cfOf(self).Position
	end)
	set("BasePart", "Position", function(self, value)
		if value ~= value then
			error("sim: Position com NaN em " .. K.fullName(self), 3)
		end
		local cf = cfOf(self)
		writeCF(self, cf - cf.Position + value)
	end)
	local function orientation(self)
		local x, y, z = cfOf(self):ToOrientation()
		return Vector3.new(math.deg(x), math.deg(y), math.deg(z))
	end
	get("BasePart", "Orientation", orientation)
	get("BasePart", "Rotation", orientation)
	local function setOrientation(self, value)
		writeCF(self, CFrame.new(cfOf(self).Position) * CFrame.fromOrientation(math.rad(value.X), math.rad(value.Y), math.rad(value.Z)))
	end
	set("BasePart", "Orientation", setOrientation)
	set("BasePart", "Rotation", setOrientation)
	local MIN_SIZE, MAX_SIZE = 0.001, 2048
	set("BasePart", "Size", function(self, value, member)
		if value ~= value then
			error("sim: Size com NaN em " .. K.fullName(self), 3)
		end
		value = Vector3.new(math.clamp(value.X, MIN_SIZE, MAX_SIZE), math.clamp(value.Y, MIN_SIZE, MAX_SIZE), math.clamp(value.Z, MIN_SIZE, MAX_SIZE))
		K.store(self, member, value)
	end)
	for _, name in { "Size", "CanQuery", "CanCollide", "Anchored" } do
		after("BasePart", name, function(self, _, _, ctx)
			touch(self, ctx)
		end)
	end
	after("Part", "Shape", function(self, _, _, ctx)
		touch(self, ctx)
	end)
	get("BasePart", "ExtentsCFrame", cfOf)
	get("BasePart", "ExtentsSize", function(self)
		return self.Size
	end)
	local WATER_DENSITY_PLASTIC = 0.7 -- densidade padrão do plástico; o jogo não depende de massa por material
	local function mass(self)
		if self.Massless then
			return 0
		end
		local size = self.Size
		return size.X * size.Y * size.Z * WATER_DENSITY_PLASTIC
	end
	get("BasePart", "Mass", mass)
	get("BasePart", "AssemblyMass", mass)
	get("BasePart", "CenterOfMass", function()
		return ZERO
	end)
	local function assemblyRoot(part)
		while part.__joint and not part.Anchored do
			part = part.__joint.__state.driver
		end
		return part
	end
	K.assemblyRoot = assemblyRoot
	get("BasePart", "AssemblyRootPart", assemblyRoot)
	get("BasePart", "AssemblyCenterOfMass", function(self)
		return cfOf(assemblyRoot(self)).Position
	end)
	for _, name in { "AssemblyLinearVelocity", "AssemblyAngularVelocity" } do
		get("BasePart", name, function(self)
			local root = assemblyRoot(self)
			return if root.Anchored then ZERO else K.get(root, name)
		end)
		set("BasePart", name, function(self, value, member)
			K.store(assemblyRoot(self), member, value)
		end)
	end
	get("BasePart", "Velocity", function(self)
		return self.AssemblyLinearVelocity
	end)
	set("BasePart", "Velocity", function(self, value)
		self.AssemblyLinearVelocity = value
	end)

	methods.BasePart = {
		GetMass = mass,
		GetRootPart = assemblyRoot,
		IsGrounded = function(self)
			return assemblyRoot(self).Anchored
		end,
		GetTouchingParts = function()
			return {}
		end,
		GetJoints = function(self)
			return if self.__joint then { self.__joint } else {}
		end,
		GetConnectedParts = function(self)
			return if self.__joint then { self, self.__joint.__state.driver } else { self }
		end,
		SetNetworkOwner = function(self, player)
			if not K.ctx.isServer then
				error("Network Ownership API can only be called from the Server", 2)
			end
			if assemblyRoot(self).Anchored then
				error("Can only call Network Ownership API on unanchored parts", 2)
			end
			self.__state = { owner = player }
		end,
		GetNetworkOwner = function(self)
			return self.__state and self.__state.owner or nil
		end,
		SetNetworkOwnershipAuto = function(self)
			self.__state = false
		end,
		CanSetNetworkOwnership = function(self)
			return not self.Anchored
		end,
		ApplyImpulse = function(self, impulse)
			local root = assemblyRoot(self)
			if not root.Anchored then
				root.AssemblyLinearVelocity += impulse / max(mass(root), 1e-3)
			end
		end,
		ApplyAngularImpulse = function() end,
		ApplyImpulseAtPosition = function(self, impulse)
			self:ApplyImpulse(impulse)
		end,
		GetVelocityAtPosition = function(self)
			return self.AssemblyLinearVelocity
		end,
		GetClosestPointOnSurface = function(self, point)
			local cf, half = cfOf(self), self.Size / 2
			local p = cf:PointToObjectSpace(point)
			return cf:PointToWorldSpace(Vector3.new(math.clamp(p.X, -half.X, half.X), math.clamp(p.Y, -half.Y, half.Y), math.clamp(p.Z, -half.Z, half.Z)))
		end,
		GetNoCollisionConstraints = function()
			return {}
		end,
		CanCollideWith = function(self, other)
			return self.CanCollide and other.CanCollide
		end,
	}

	-- ================= juntas =================
	local function unjoin(joint)
		local state = joint.__state
		if state then
			joint.__state = false
			local part = state.follower
			if part.__joint == joint then
				local cf = part.__props.Anchored and rawCF(part) or nil
				if not cf then
					joint.__state = state
					cf = jointCF(joint, part)
					joint.__state = false
				end
				part.__joint = false
				part.__group = false
				part.__props.CFrame = cf
				touch(part, nil)
				K.server.space.groupsStale = true
				if part.__owner then
					part.__owner.space.groupsStale = true
				end
			end
		end
	end
	local function drives(part, target) -- target está acima de part na cadeia?
		local current = part
		while current do
			if current == target then
				return true
			end
			current = current.__joint and current.__joint.__state and current.__joint.__state.driver
		end
		return false
	end
	local function join(joint)
		unjoin(joint)
		if joint.__root ~= K.workspace then
			return
		end
		if joint.__info.is.WeldConstraint and not joint.Enabled or joint.__info.is.JointInstance and not joint.Enabled then
			return
		end
		local a, b = joint.__props.Part0, joint.__props.Part1
		if not a or not b or a == NIL or b == NIL or a == b then
			return
		end
		local driver, follower, reversed = a, b, false
		if b.__props.Anchored or b.__joint or b.__name == "HumanoidRootPart" then
			driver, follower, reversed = b, a, true
		end
		if follower.__props.Anchored or follower.__joint or drives(driver, follower) then
			return
		end
		local state = { driver = driver, follower = follower, reversed = reversed }
		if joint.__info.is.WeldConstraint then
			state.offset = cfOf(driver):Inverse() * cfOf(follower)
		end
		joint.__state = state
		follower.__joint = joint
		touch(follower, nil)
		local space = spaceOf(follower)
		space.groupsStale = true
	end
	for _, class in { "JointInstance", "WeldConstraint" } do
		for _, name in { "Part0", "Part1", "Enabled" } do
			after(class, name, join)
		end
	end
	local function jointMoved(joint)
		local state = joint.__state
		if state and state.follower.__group then
			state.follower.__group.version += 1
		end
	end
	after("JointInstance", "C0", jointMoved)
	after("JointInstance", "C1", jointMoved)
	after("Motor6D", "Transform", jointMoved)
	for _, class in { "Weld", "Motor6D", "Motor", "ManualWeld", "WeldConstraint", "Snap" } do
		K.rootHooks[class] = join
	end

	-- ================= malha espacial =================
	local SHAPE_BLOCK, SHAPE_BALL, SHAPE_CYLINDER, SHAPE_WEDGE = 0, 1, 2, 3
	local function shapeOf(part)
		local class = part.__class
		if class == "WedgePart" then
			return SHAPE_WEDGE
		elseif class == "Part" then
			local shape = part.__props.Shape
			if shape then
				local name = shape.Name
				return if name == "Ball" then SHAPE_BALL elseif name == "Cylinder" then SHAPE_CYLINDER elseif name == "Wedge" then SHAPE_WEDGE else SHAPE_BLOCK
			end
		end
		return SHAPE_BLOCK
	end

	local function measure(record, part)
		local x, y, z, a, b, c, d, e, f, g, h, i = cfOf(part):GetComponents()
		local size = part.Size
		record.x, record.y, record.z = x, y, z
		record.a, record.b, record.c = a, b, c
		record.d, record.e, record.f = d, e, f
		record.g, record.h, record.i = g, h, i
		local hx, hy, hz = size.X / 2, size.Y / 2, size.Z / 2
		record.hx, record.hy, record.hz = hx, hy, hz
		-- meia-caixa alinhada aos eixos
		record.ax = abs(a) * hx + abs(b) * hy + abs(c) * hz
		record.ay = abs(d) * hx + abs(e) * hy + abs(f) * hz
		record.az = abs(g) * hx + abs(h) * hy + abs(i) * hz
		record.shape = shapeOf(part)
		record.collide = part.CanCollide
		-- o motor só respeita CanQuery=false quando a peça também não colide
		record.query = part.CanQuery or record.collide
	end

	local function remove(space, record)
		if record.keys then
			for _, key in record.keys do
				local cell = space.cells[key]
				local at = table.find(cell, record)
				if at then
					cell[at] = cell[#cell]
					cell[#cell] = nil
				end
			end
			record.keys = nil
		elseif record.big then
			space.big[record] = nil
			record.big = nil
		end
	end

	local function insert(space, part)
		local record = space.records[part]
		if record then
			remove(space, record)
		else
			record = { part = part, stamp = 0 }
			space.records[part] = record
		end
		measure(record, part)
		if not record.query then
			return -- invisível para consultas: nem entra na malha
		end
		local x1, x2 = floor((record.x - record.ax) / CELL), floor((record.x + record.ax) / CELL)
		local z1, z2 = floor((record.z - record.az) / CELL), floor((record.z + record.az) / CELL)
		if (x2 - x1 + 1) * (z2 - z1 + 1) > BIG_CELLS then
			record.big = true
			space.big[record] = true
			return
		end
		local keys = {}
		for cx = x1, x2 do
			for cz = z1, z2 do
				local key = cx * KEY + cz
				local cell = space.cells[key]
				if not cell then
					cell = {}
					space.cells[key] = cell
				end
				table.insert(cell, record)
				table.insert(keys, key)
			end
		end
		record.keys = keys
	end

	local function drop(space, part)
		local record = space.records[part]
		if record then
			remove(space, record)
			space.records[part] = nil
		end
		space.dirty[part] = nil
		space.replaced[part] = nil
	end

	K.spatialRoot = function(part, root)
		if root == K.workspace then
			touch(part, nil)
		else
			local owner = part.__owner
			if owner then
				drop(owner.space, part)
			else
				drop(K.server.space, part)
				for _, ctx in K.clients do
					drop(ctx.space, part)
				end
			end
			local group = part.__group
			if group then
				part.__group = false
				local space = spaceOf(part)
				space.groupsStale = true
			end
		end
	end

	local function rebuildGroups(space)
		space.groupsStale = false
		space.groups = {}
		for part in space.jointed or {} do
			if part.__joint and part.__root == K.workspace then
				local root = assemblyRoot(part)
				local group = space.groups[root]
				if not group then
					group = { root = root, members = {}, version = 1, measured = 0, radius = 0 }
					space.groups[root] = group
				end
				table.insert(group.members, { part = part, stamp = 0 })
				part.__group = group
			else
				space.jointed[part] = nil
			end
		end
	end

	local function flush(space)
		if next(space.dirty) then
			for part in space.dirty do
				if part.__joint and not part.__props.Anchored then
					space.jointed = space.jointed or {}
					if not space.jointed[part] then
						space.jointed[part] = true
						space.groupsStale = true
					end
					local record = space.records[part]
					if record then
						remove(space, record)
						space.records[part] = nil
					end
				else
					insert(space, part)
				end
			end
			table.clear(space.dirty)
		end
		if space.groupsStale then
			rebuildGroups(space)
		end
	end

	-- Mede os membros de uma montagem móvel; devolve o raio em volta da raiz.
	local function measureGroup(group)
		local root = group.root
		local position = cfOf(root).Position
		if group.measured ~= group.version or group.at ~= position or group.cf ~= cfOf(root) then
			group.measured = group.version
			group.at = position
			group.cf = cfOf(root)
			local radius = 0
			for _, record in group.members do
				measure(record, record.part)
				local dx, dy, dz = record.x - position.X, record.y - position.Y, record.z - position.Z
				local reach = sqrt(record.ax ^ 2 + record.ay ^ 2 + record.az ^ 2)
				radius = max(radius, sqrt(dx * dx + dy * dy + dz * dz) + reach)
			end
			group.radius = radius
		end
	end

	-- ================= filtros =================
	local function makeFilter(params)
		local ctx = K.ctx
		local fields = params and params.__fields
		local respect = fields ~= nil and fields.RespectCanCollide
		local listed = fields and fields.FilterDescendantsInstances or {}
		local include = fields ~= nil and fields.FilterType == Enum.RaycastFilterType.Include
		local set = {}
		for _, inst in listed do
			set[inst] = true
		end
		local any = #listed > 0
		local memo = {}
		local function inSet(inst)
			local known = memo[inst]
			if known ~= nil then
				return known
			end
			local result
			if set[inst] then
				result = true
			else
				local parent = K.parentOf(inst)
				result = if parent then inSet(parent) else false
			end
			memo[inst] = result
			return result
		end
		return function(record)
			if respect and not record.collide then
				return false
			end
			local part = record.part
			if not ctx.isServer and ctx.moved > 0 and not part.__owner and not part:IsDescendantOf(K.workspace) then
				return false
			end
			if not any then
				return not include
			end
			return inSet(part) == include
		end
	end

	-- ================= raio contra peça =================
	-- Devolve distância (em múltiplos de dir) e normal local, ou nil. Raio que nasce dentro da peça a ignora, como no motor.
	local function hitBlock(ox, oy, oz, dx, dy, dz, hx, hy, hz)
		local near, far, axis, sign = -huge, huge, 0, 0
		for index = 1, 3 do
			local o, d, h
			if index == 1 then
				o, d, h = ox, dx, hx
			elseif index == 2 then
				o, d, h = oy, dy, hy
			else
				o, d, h = oz, dz, hz
			end
			if abs(d) < 1e-12 then
				if o < -h or o > h then
					return nil
				end
			else
				local t1, t2, s = (-h - o) / d, (h - o) / d, -1
				if t1 > t2 then
					t1, t2, s = t2, t1, 1
				end
				if t1 > near then
					near, axis, sign = t1, index, s
				end
				if t2 < far then
					far = t2
				end
				if near > far then
					return nil
				end
			end
		end
		if near < 0 or near > 1 then
			return nil
		end
		return near, if axis == 1 then sign else 0, if axis == 2 then sign else 0, if axis == 3 then sign else 0
	end
	local function hitBall(ox, oy, oz, dx, dy, dz, radius)
		local a = dx * dx + dy * dy + dz * dz
		local b = ox * dx + oy * dy + oz * dz
		local c = ox * ox + oy * oy + oz * oz - radius * radius
		local disc = b * b - a * c
		if c < 0 or disc < 0 or a == 0 then
			return nil
		end
		local t = (-b - sqrt(disc)) / a
		if t < 0 or t > 1 then
			return nil
		end
		return t, (ox + dx * t) / radius, (oy + dy * t) / radius, (oz + dz * t) / radius
	end
	local function hitCylinder(ox, oy, oz, dx, dy, dz, half, radius) -- eixo X
		if abs(ox) <= half and oy * oy + oz * oz <= radius * radius then
			return nil
		end
		local best, nx, ny, nz
		local a = dy * dy + dz * dz
		if a > 1e-12 then
			local b = oy * dy + oz * dz
			local disc = b * b - a * (oy * oy + oz * oz - radius * radius)
			if disc >= 0 then
				local t = (-b - sqrt(disc)) / a
				if t >= 0 and t <= 1 and abs(ox + dx * t) <= half then
					best, nx, ny, nz = t, 0, (oy + dy * t) / radius, (oz + dz * t) / radius
				end
			end
		end
		if abs(dx) > 1e-12 then
			local side = if dx > 0 then -1 else 1
			local t = (side * half - ox) / dx
			if t >= 0 and t <= 1 and (not best or t < best) then
				local y, z = oy + dy * t, oz + dz * t
				if y * y + z * z <= radius * radius then
					best, nx, ny, nz = t, side, 0, 0
				end
			end
		end
		return best, nx, ny, nz
	end
	local function hitWedge(ox, oy, oz, dx, dy, dz, hx, hy, hz)
		-- rampa: base em -Y, parede alta em +Z; sólido onde y/hy <= z/hz. Recorta o bloco pelo plano da rampa.
		local len = sqrt(hy * hy + hz * hz)
		local py, pz = hz / len, -hy / len
		local start = oy * py + oz * pz
		local slope = dy * py + dz * pz
		local near, nx, ny, nz = hitBlock(ox, oy, oz, dx, dy, dz, hx, hy, hz)
		if near then
			local y, z = oy + dy * near, oz + dz * near
			if y * py + z * pz <= 1e-9 then
				return near, nx, ny, nz
			end
		elseif abs(ox) > hx or abs(oy) > hy or abs(oz) > hz then
			return nil
		end
		if start > 0 and slope < 0 then
			local t = -start / slope
			local x, y, z = ox + dx * t, oy + dy * t, oz + dz * t
			if t <= 1 and abs(x) <= hx and abs(y) <= hy + 1e-6 and abs(z) <= hz + 1e-6 then
				return t, 0, py, pz
			end
		end
		return nil
	end

	local function castAt(record, ox, oy, oz, dx, dy, dz, gx, gy, gz)
		local rx, ry, rz = ox - record.x, oy - record.y, oz - record.z
		local a, b, c, d, e, f, g, h, i = record.a, record.b, record.c, record.d, record.e, record.f, record.g, record.h, record.i
		-- para o espaço da peça (rotação transposta)
		local lox, loy, loz = a * rx + d * ry + g * rz, b * rx + e * ry + h * rz, c * rx + f * ry + i * rz
		local ldx, ldy, ldz = a * dx + d * dy + g * dz, b * dx + e * dy + h * dz, c * dx + f * dy + i * dz
		local hx, hy, hz = record.hx, record.hy, record.hz
		local t, nx, ny, nz
		if gx then
			-- lançamento de volume: soma a projeção do volume nos eixos da peça
			local ex = if gy then abs(a) * gx + abs(d) * gy + abs(g) * gz else gx
			local ey = if gy then abs(b) * gx + abs(e) * gy + abs(h) * gz else gx
			local ez = if gy then abs(c) * gx + abs(f) * gy + abs(i) * gz else gx
			t, nx, ny, nz = hitBlock(lox, loy, loz, ldx, ldy, ldz, hx + ex, hy + ey, hz + ez)
		elseif record.shape == SHAPE_BLOCK then
			t, nx, ny, nz = hitBlock(lox, loy, loz, ldx, ldy, ldz, hx, hy, hz)
		elseif record.shape == SHAPE_BALL then
			t, nx, ny, nz = hitBall(lox, loy, loz, ldx, ldy, ldz, min(hx, hy, hz))
		elseif record.shape == SHAPE_CYLINDER then
			t, nx, ny, nz = hitCylinder(lox, loy, loz, ldx, ldy, ldz, hx, min(hy, hz))
		else
			t, nx, ny, nz = hitWedge(lox, loy, loz, ldx, ldy, ldz, hx, hy, hz)
		end
		if t then
			return t, a * nx + b * ny + c * nz, d * nx + e * ny + f * nz, g * nx + h * ny + i * nz
		end
		return nil
	end

	-- ================= varredura =================
	local stamp = 0

	-- Lança um raio (ou volume, com gx/gy/gz) por um espaço. `skip` = peças que o cliente deslocou.
	local function castSpace(space, skip, accept, ox, oy, oz, dx, dy, dz, gx, gy, gz, best)
		flush(space)
		stamp += 1
		local mark = stamp
		local margin = if gx then sqrt(gx * gx + (gy or 0) ^ 2 + (gz or 0) ^ 2) else 0
		local bestT = if best then best.t else huge
		local function test(record)
			if record.stamp == mark then
				return
			end
			record.stamp = mark
			if not record.query then
				return
			end
			local t, nx, ny, nz = castAt(record, ox, oy, oz, dx, dy, dz, gx, gy, gz)
			if t and t < bestT and not (skip and skip[record.part]) and accept(record) then
				bestT = t
				best = { t = t, record = record, nx = nx, ny = ny, nz = nz }
			end
		end
		for record in space.big do
			test(record)
		end
		local cells = space.cells
		if margin > 0 then
			local x1, x2 = floor((min(ox, ox + dx) - margin) / CELL), floor((max(ox, ox + dx) + margin) / CELL)
			local z1, z2 = floor((min(oz, oz + dz) - margin) / CELL), floor((max(oz, oz + dz) + margin) / CELL)
			for cx = x1, x2 do
				for cz = z1, z2 do
					local cell = cells[cx * KEY + cz]
					if cell then
						for _, record in cell do
							test(record)
						end
					end
				end
			end
		else
			-- anda célula a célula e para quando o acerto já está mais perto que a próxima célula
			local cx, cz = floor(ox / CELL), floor(oz / CELL)
			local stepX, stepZ = if dx > 0 then 1 else -1, if dz > 0 then 1 else -1
			local nextX = if dx ~= 0 then ((cx + (if dx > 0 then 1 else 0)) * CELL - ox) / dx else huge
			local nextZ = if dz ~= 0 then ((cz + (if dz > 0 then 1 else 0)) * CELL - oz) / dz else huge
			local deltaX = if dx ~= 0 then CELL / abs(dx) else huge
			local deltaZ = if dz ~= 0 then CELL / abs(dz) else huge
			while true do
				local cell = cells[cx * KEY + cz]
				if cell then
					for _, record in cell do
						test(record)
					end
				end
				local exit = min(nextX, nextZ)
				if exit > 1 or bestT <= exit then
					break
				end
				if nextX < nextZ then
					nextX += deltaX
					cx += stepX
				else
					nextZ += deltaZ
					cz += stepZ
				end
			end
		end
		-- montagens móveis (personagens): descarta pela esfera envolvente antes de medir membro a membro
		local length2 = dx * dx + dy * dy + dz * dz
		for _, group in space.groups do
			local at = cfOf(group.root).Position
			local px, py, pz = at.X - ox, at.Y - oy, at.Z - oz
			local along = if length2 > 0 then math.clamp((px * dx + py * dy + pz * dz) / length2, 0, 1) else 0
			local qx, qy, qz = px - dx * along, py - dy * along, pz - dz * along
			local reach = (if group.radius > 0 then group.radius + 1 else 12) + margin
			if qx * qx + qy * qy + qz * qz <= reach * reach then
				measureGroup(group)
				for _, record in group.members do
					test(record)
				end
			end
		end
		return best
	end

	local function castAll(origin, direction, params, gx, gy, gz)
		K.stats.raycasts += 1
		local accept = makeFilter(params)
		local ox, oy, oz, dx, dy, dz = origin.X, origin.Y, origin.Z, direction.X, direction.Y, direction.Z
		if ox ~= ox or oy ~= oy or oz ~= oz or dx ~= dx or dy ~= dy or dz ~= dz then
			return nil
		end
		local ctx = K.ctx
		local best
		if ctx.isServer then
			best = castSpace(K.server.space, nil, accept, ox, oy, oz, dx, dy, dz, gx, gy, gz, nil)
		else
			-- a malha base é medida com os olhos do servidor
			K.ctx = K.server
			flush(K.server.space)
			K.ctx = ctx
			best = castSpace(K.server.space, ctx.space.replaced, accept, ox, oy, oz, dx, dy, dz, gx, gy, gz, nil)
			best = castSpace(ctx.space, nil, accept, ox, oy, oz, dx, dy, dz, gx, gy, gz, best)
		end
		if not best then
			return nil
		end
		local part = best.record.part
		local normal = Vector3.new(best.nx, best.ny, best.nz)
		local position = origin + direction * best.t
		if gx then
			-- ponto de contato aproximado: recua o volume ao longo da normal
			local reach = if gy then abs(best.nx) * gx + abs(best.ny) * gy + abs(best.nz) * gz else gx
			position -= normal * reach
		end
		return Values.RaycastResult({
			Instance = part,
			Position = position,
			Normal = normal,
			Distance = direction.Magnitude * best.t,
			Material = part.Material,
		})
	end

	-- Todas as peças de um espaço cuja caixa alinhada cruza a região; `precise` decide.
	local function overlap(params, cx, cy, cz, ex, ey, ez, precise)
		local accept = makeFilter(params)
		local limit = params and params.__fields.MaxParts or 0
		local out = {}
		local ctx = K.ctx
		local function scan(space, skip)
			stamp += 1
			local mark = stamp
			local function test(record)
				if record.stamp == mark then
					return
				end
				record.stamp = mark
				if
					record.query
					and abs(record.x - cx) <= record.ax + ex
					and abs(record.y - cy) <= record.ay + ey
					and abs(record.z - cz) <= record.az + ez
					and not (skip and skip[record.part])
					and precise(record)
					and accept(record)
				then
					table.insert(out, record.part)
				end
			end
			for record in space.big do
				test(record)
			end
			for ix = floor((cx - ex) / CELL), floor((cx + ex) / CELL) do
				for iz = floor((cz - ez) / CELL), floor((cz + ez) / CELL) do
					local cell = space.cells[ix * KEY + iz]
					if cell then
						for _, record in cell do
							test(record)
						end
					end
				end
			end
			for _, group in space.groups do
				local at = cfOf(group.root).Position
				local reach = if group.radius > 0 then group.radius + 1 else 12
				if abs(at.X - cx) <= reach + ex and abs(at.Y - cy) <= reach + ey and abs(at.Z - cz) <= reach + ez then
					measureGroup(group)
					for _, record in group.members do
						test(record)
					end
				end
			end
		end
		K.ctx = K.server
		flush(K.server.space)
		K.ctx = ctx
		if ctx.isServer then
			scan(K.server.space, nil)
		else
			scan(K.server.space, ctx.space.replaced)
			flush(ctx.space)
			scan(ctx.space, nil)
		end
		if limit > 0 and #out > limit then
			out = table.move(out, 1, limit, 1, {})
		end
		return out
	end

	-- Eixos separadores entre a caixa orientada `box` e a peça.
	local function boxesTouch(p, q)
		local tx, ty, tz = q.x - p.x, q.y - p.y, q.z - p.z
		local pu = { { p.a, p.d, p.g }, { p.b, p.e, p.h }, { p.c, p.f, p.i } }
		local qu = { { q.a, q.d, q.g }, { q.b, q.e, q.h }, { q.c, q.f, q.i } }
		local ph, qh = { p.hx, p.hy, p.hz }, { q.hx, q.hy, q.hz }
		local function separated(x, y, z)
			local size = x * x + y * y + z * z
			if size < 1e-9 then
				return false
			end
			local reach = 0
			for k = 1, 3 do
				local u, v = pu[k], qu[k]
				reach += ph[k] * abs(u[1] * x + u[2] * y + u[3] * z) + qh[k] * abs(v[1] * x + v[2] * y + v[3] * z)
			end
			return abs(tx * x + ty * y + tz * z) > reach
		end
		for k = 1, 3 do
			if separated(pu[k][1], pu[k][2], pu[k][3]) or separated(qu[k][1], qu[k][2], qu[k][3]) then
				return false
			end
		end
		for k = 1, 3 do
			for l = 1, 3 do
				local u, v = pu[k], qu[l]
				if separated(u[2] * v[3] - u[3] * v[2], u[3] * v[1] - u[1] * v[3], u[1] * v[2] - u[2] * v[1]) then
					return false
				end
			end
		end
		return true
	end

	local function checkParams(params, kind, index)
		if params ~= nil and K.typeof(params) ~= kind then
			error("Unable to cast " .. K.typeof(params) .. " to " .. kind .. " (argumento " .. index .. ")", 3)
		end
	end
	local function checkVector(value, index)
		if K.typeof(value) ~= "Vector3" then
			error(if value == nil then "Argument " .. index .. " missing or nil" else "Unable to cast " .. K.typeof(value) .. " to Vector3", 3)
		end
	end

	local function inBox(cf, size, params, except)
		local box = {}
		local x, y, z, a, b, c, d, e, f, g, h, i = cf:GetComponents()
		box.x, box.y, box.z, box.a, box.b, box.c, box.d, box.e, box.f, box.g, box.h, box.i = x, y, z, a, b, c, d, e, f, g, h, i
		box.hx, box.hy, box.hz = size.X / 2, size.Y / 2, size.Z / 2
		local ex = abs(a) * box.hx + abs(b) * box.hy + abs(c) * box.hz
		local ey = abs(d) * box.hx + abs(e) * box.hy + abs(f) * box.hz
		local ez = abs(g) * box.hx + abs(h) * box.hy + abs(i) * box.hz
		return overlap(params, x, y, z, ex, ey, ez, function(record)
			return record.part ~= except and boxesTouch(box, record)
		end)
	end

	local MAX_CAST = 15000 -- limite do motor para o comprimento do raio
	methods.WorldRoot = {
		Raycast = function(_, origin, direction, params)
			checkVector(origin, 1)
			checkVector(direction, 2)
			checkParams(params, "RaycastParams", 3)
			if direction.Magnitude > MAX_CAST then
				K.record("warn", "Raycast com mais de 15000 studs: o motor corta a distância")
				direction = direction.Unit * MAX_CAST
			end
			return castAll(origin, direction, params)
		end,
		Spherecast = function(_, origin, radius, direction, params)
			checkParams(params, "RaycastParams", 4)
			return castAll(origin, direction, params, radius)
		end,
		Blockcast = function(_, cf, size, direction, params)
			checkParams(params, "RaycastParams", 4)
			local _, _, _, a, b, c, d, e, f, g, h, i = cf:GetComponents()
			local hx, hy, hz = size.X / 2, size.Y / 2, size.Z / 2
			return castAll(
				cf.Position,
				direction,
				params,
				abs(a) * hx + abs(b) * hy + abs(c) * hz,
				abs(d) * hx + abs(e) * hy + abs(f) * hz,
				abs(g) * hx + abs(h) * hy + abs(i) * hz
			)
		end,
		GetPartBoundsInBox = function(_, cf, size, params)
			checkParams(params, "OverlapParams", 3)
			return inBox(cf, size, params)
		end,
		GetPartBoundsInRadius = function(_, position, radius, params)
			checkParams(params, "OverlapParams", 3)
			local px, py, pz = position.X, position.Y, position.Z
			return overlap(params, px, py, pz, radius, radius, radius, function(record)
				local rx, ry, rz = px - record.x, py - record.y, pz - record.z
				local lx = record.a * rx + record.d * ry + record.g * rz
				local ly = record.b * rx + record.e * ry + record.h * rz
				local lz = record.c * rx + record.f * ry + record.i * rz
				local qx = max(abs(lx) - record.hx, 0)
				local qy = max(abs(ly) - record.hy, 0)
				local qz = max(abs(lz) - record.hz, 0)
				return qx * qx + qy * qy + qz * qz <= radius * radius
			end)
		end,
		GetPartsInPart = function(_, part, params)
			checkParams(params, "OverlapParams", 2)
			return inBox(cfOf(part), part.Size, params, part)
		end,
		BulkMoveTo = function(_, parts, cframes)
			for index, part in parts do
				writeCF(part, cframes[index])
			end
		end,
	}
	local groups = { Default = true }
	methods.PhysicsService = {
		RegisterCollisionGroup = function(_, name)
			groups[name] = true
		end,
		UnregisterCollisionGroup = function(_, name)
			groups[name] = nil
		end,
		IsCollisionGroupRegistered = function(_, name)
			return groups[name] == true
		end,
		CollisionGroupSetCollidable = function(_, a, b)
			if not groups[a] or not groups[b] then
				error("Both collision groups must be valid.", 3)
			end
		end,
		CollisionGroupsAreCollidable = function()
			return true
		end,
		GetMaxCollisionGroups = function()
			return 32
		end,
	}

	-- ================= modelos e pivôs =================
	local function parts(model)
		local out = {}
		K.eachDescendant(model, function(each)
			if each.__info.is.BasePart then
				table.insert(out, each)
			end
		end)
		return out
	end

	local function boundingBox(model)
		local list = parts(model)
		if #list == 0 then
			return CFrame.identity, ZERO
		end
		local primary = model.__info.is.Model and model.PrimaryPart
		local frame = if primary then cfOf(primary) else CFrame.identity
		local inverse = frame:Inverse()
		local x1, y1, z1, x2, y2, z2 = huge, huge, huge, -huge, -huge, -huge
		for _, part in list do
			local x, y, z, a, b, c, d, e, f, g, h, i = (inverse * cfOf(part)):GetComponents()
			local size = part.Size
			local hx, hy, hz = size.X / 2, size.Y / 2, size.Z / 2
			local ax = abs(a) * hx + abs(b) * hy + abs(c) * hz
			local ay = abs(d) * hx + abs(e) * hy + abs(f) * hz
			local az = abs(g) * hx + abs(h) * hy + abs(i) * hz
			x1, y1, z1 = min(x1, x - ax), min(y1, y - ay), min(z1, z - az)
			x2, y2, z2 = max(x2, x + ax), max(y2, y + ay), max(z2, z + az)
		end
		return frame * CFrame.new((x1 + x2) / 2, (y1 + y2) / 2, (z1 + z2) / 2), Vector3.new(x2 - x1, y2 - y1, z2 - z1)
	end

	local function pivotOf(inst)
		if inst.__info.is.BasePart then
			return cfOf(inst) * inst.PivotOffset
		elseif inst.__info.is.Camera then
			return inst.CFrame
		end
		local primary = inst.PrimaryPart
		if primary then
			return cfOf(primary) * primary.PivotOffset
		end
		local stored = inst.__props.WorldPivot
		if stored then
			return stored
		end
		return (boundingBox(inst))
	end
	K.pivotOf = pivotOf

	local function pivotTo(inst, target)
		if inst.__info.is.BasePart then
			writeCF(inst, target * inst.PivotOffset:Inverse())
			return
		elseif inst.__info.is.Camera then
			inst.CFrame = target
			return
		end
		local delta = target * pivotOf(inst):Inverse()
		local list = parts(inst)
		local inside = {}
		for _, part in list do
			inside[part] = true
		end
		local moves = {}
		for _, part in list do
			local joint = part.__joint
			-- peça presa a outra do mesmo modelo vai junto quando a motriz anda
			if not (joint and not part.Anchored and inside[joint.__state.driver]) then
				table.insert(moves, { part, delta * cfOf(part) })
			end
		end
		for _, move in moves do
			writeCF(move[1], move[2])
		end
		K.eachDescendant(inst, function(each)
			if each.__info.is.Model and (each == inst or each.__props.WorldPivot) then
				each.__props.WorldPivot = if each == inst then target else delta * each.__props.WorldPivot
			end
		end)
	end

	methods.PVInstance = {
		GetPivot = pivotOf,
		PivotTo = function(self, target)
			if K.typeof(target) ~= "CFrame" then
				error(if target == nil then "Argument 1 missing or nil" else "Unable to cast " .. K.typeof(target) .. " to CoordinateFrame", 2)
			end
			pivotTo(self, target)
		end,
	}
	getters.Model = { WorldPivot = pivotOf }
	setters.Model = {
		WorldPivot = function(self, value)
			self.__props.WorldPivot = value
			K.notify(self, "WorldPivot", nil)
		end,
		PrimaryPart = function(self, value, member)
			if value and not value:IsDescendantOf(self) then
				-- o motor aceita a escrita e descarta em seguida
				value = nil
			end
			K.store(self, member, value)
		end,
	}
	getters.Model.PrimaryPart = function(self, member)
		local part = K.get(self, "PrimaryPart")
		-- peça que saiu do modelo deixa de ser a principal
		return if part and part:IsDescendantOf(self) then part else nil
	end
	methods.Model = {
		GetBoundingBox = boundingBox,
		GetExtentsSize = function(self)
			local _, size = boundingBox(self)
			return size
		end,
		MoveTo = function(self, position)
			local pivot = pivotOf(self)
			pivotTo(self, pivot - pivot.Position + position)
		end,
		SetPrimaryPartCFrame = function(self, cf)
			if not self.PrimaryPart then
				error("Model:SetPrimaryPartCFrame() failed because no PrimaryPart has been set", 3)
			end
			pivotTo(self, cf * self.PrimaryPart.PivotOffset)
		end,
		GetPrimaryPartCFrame = function(self)
			return self.PrimaryPart.CFrame
		end,
		TranslateBy = function(self, offset)
			pivotTo(self, pivotOf(self) + offset)
		end,
		GetScale = function(self)
			return self.__state and self.__state.scale or 1
		end,
		ScaleTo = function(self, scale)
			if scale <= 0 then
				error("Scale must be greater than zero", 3)
			end
			local factor = scale / (self.__state and self.__state.scale or 1)
			local pivot = pivotOf(self)
			local inverse = pivot:Inverse()
			local moves = {}
			K.eachDescendant(self, function(each)
				if each.__info.is.BasePart then
					local relative = inverse * cfOf(each)
					table.insert(moves, { each, pivot * (relative - relative.Position + relative.Position * factor) })
				elseif each.__info.is.Attachment then
					each.Position *= factor
				elseif each.__info.is.JointInstance then
					local c0, c1 = each.C0, each.C1
					each.C0 = c0 - c0.Position + c0.Position * factor
					each.C1 = c1 - c1.Position + c1.Position * factor
				end
			end)
			for _, move in moves do
				move[1].Size *= factor
				if not move[1].__joint then
					writeCF(move[1], move[2])
				end
			end
			self.__state = { scale = scale }
		end,
		BreakJoints = function(self)
			K.eachDescendant(self, function(each)
				if each.__info.is.JointInstance then
					unjoin(each)
				end
			end)
		end,
		MakeJoints = function() end,
		GetPersistentPlayers = function()
			return {}
		end,
		AddPersistentPlayer = function() end,
		RemovePersistentPlayer = function() end,
	}

	-- ================= Attachment =================
	local function attachmentBase(self)
		local parent = K.parentOf(self)
		if parent and parent.__info.is.BasePart then
			return cfOf(parent)
		elseif parent and parent.__info.is.Attachment then
			return parent.WorldCFrame
		end
		return CFrame.identity
	end
	getters.Attachment = {
		Position = function(self)
			return K.get(self, "CFrame").Position
		end,
		Orientation = function(self)
			local x, y, z = K.get(self, "CFrame"):ToOrientation()
			return Vector3.new(math.deg(x), math.deg(y), math.deg(z))
		end,
		WorldCFrame = function(self)
			return attachmentBase(self) * K.get(self, "CFrame")
		end,
		WorldPosition = function(self)
			return (attachmentBase(self) * K.get(self, "CFrame")).Position
		end,
		WorldOrientation = function(self)
			local x, y, z = (attachmentBase(self) * K.get(self, "CFrame")):ToOrientation()
			return Vector3.new(math.deg(x), math.deg(y), math.deg(z))
		end,
		Axis = function(self)
			return K.get(self, "CFrame").RightVector
		end,
		SecondaryAxis = function(self)
			return K.get(self, "CFrame").UpVector
		end,
		WorldAxis = function(self)
			return self.WorldCFrame.RightVector
		end,
		WorldSecondaryAxis = function(self)
			return self.WorldCFrame.UpVector
		end,
	}
	setters.Attachment = {
		Position = function(self, value)
			local cf = K.get(self, "CFrame")
			self.CFrame = cf - cf.Position + value
		end,
		Orientation = function(self, value)
			self.CFrame = CFrame.new(K.get(self, "CFrame").Position) * CFrame.fromOrientation(math.rad(value.X), math.rad(value.Y), math.rad(value.Z))
		end,
		WorldCFrame = function(self, value)
			self.CFrame = attachmentBase(self):Inverse() * value
		end,
		WorldPosition = function(self, value)
			self.Position = attachmentBase(self):PointToObjectSpace(value)
		end,
		Axis = function(self, value)
			local cf = K.get(self, "CFrame")
			local up = cf.UpVector
			if abs(value.Unit:Dot(up)) > 0.99 then
				up = cf.LookVector
			end
			local right = value.Unit
			local back = right:Cross(up).Unit
			self.CFrame = CFrame.fromMatrix(cf.Position, right, back:Cross(right), back)
		end,
	}

	-- ================= câmera =================
	local function project(self, point, inset)
		local cf = self.CFrame
		local view = self.ViewportSize
		local p = cf:PointToObjectSpace(point)
		local depth = -p.Z
		local scale = view.Y / 2 / math.tan(math.rad(self.FieldOfView) / 2)
		local z = if abs(depth) < 1e-6 then 1e-6 else depth
		local x, y = view.X / 2 + p.X / z * scale, view.Y / 2 - p.Y / z * scale - inset
		return Vector3.new(x, y, depth), depth > 0 and x >= 0 and x <= view.X and y >= 0 and y <= view.Y
	end
	local function unproject(self, x, y, depth, inset)
		local view = self.ViewportSize
		local scale = view.Y / 2 / math.tan(math.rad(self.FieldOfView) / 2)
		local direction = self.CFrame:VectorToWorldSpace(Vector3.new((x - view.X / 2) / scale, (view.Y / 2 - y - inset) / scale, -1)).Unit
		return roblox.Ray.new(self.CFrame.Position + direction * (depth or 0), direction)
	end
	K.GUI_INSET = 58 -- altura da barra superior atual
	methods.Camera = {
		WorldToViewportPoint = function(self, point)
			return project(self, point, 0)
		end,
		WorldToScreenPoint = function(self, point)
			return project(self, point, K.GUI_INSET)
		end,
		ViewportPointToRay = function(self, x, y, depth)
			return unproject(self, x, y, depth, 0)
		end,
		ScreenPointToRay = function(self, x, y, depth)
			return unproject(self, x, y, depth, K.GUI_INSET)
		end,
		GetRenderCFrame = function(self)
			return self.CFrame
		end,
		GetPartsObscuringTarget = function(self, points, ignore)
			local params = Values.RaycastParams.new()
			params.FilterDescendantsInstances = ignore
			local out = {}
			for _, point in points do
				local origin = self.CFrame.Position
				local hit = castAll(origin, point - origin, params)
				if hit then
					table.insert(out, hit.Instance)
				end
			end
			return out
		end,
	}

	K.raycast = function(origin, direction, params)
		return castAll(origin, direction, params)
	end
end
