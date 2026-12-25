--!strict
--[[
	Doors — batente, folha(s), placa e passagens secretas.
	Espaço da porta: X ao longo da parede, frente (-Z) para o lado de FORA (corredor ou sala anfitriã).
	A "Folha" é o corpo ancorado que colide; painel, visor e maçaneta vão soldados nela (Weld), então basta mover a folha.
	  Hinge: Vector3 = eixo de giro, relativo ao centro da folha.   Slide: Vector3 = deslocamento local ao abrir (correr, portão).
]]
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Secrets = require(Shared.Config.Secrets)
local Sectors = require(Shared.Config.Sectors)
local Types = require(Shared.Types)
local Make = require(script.Parent.Make)

local WALL = Balance.WALL
local GAP = 0.05 -- folga entre folha e batente
local LEAF = 0.26
local JAMB, JAMB_OUT = 0.3, 0.12
local EYE = 5.5
local PLATE_Y = 5.1
local PLATE_SIZE = Vector3.new(1.1, 0.66, 0.14)
local FREE_GREEN, BUSY_RED = Color3.fromRGB(64, 104, 78), Color3.fromRGB(150, 48, 38)
local PLATE_BACK = Color3.fromRGB(46, 44, 40)
local CREAM = { 232, 224, 200 }
local GLASS = Color3.fromRGB(128, 150, 146)
local BRASS = Color3.fromRGB(158, 126, 68)
local IRON = Color3.fromRGB(62, 64, 64)

type Look = { material: string, color: { number }, kick: boolean?, visor: string } -- visor: "alto" | "fresta" | "nenhum"
local LOOKS: { [string]: Look } = {
	laboratorio = { material = "Metal", color = { 156, 172, 174 }, kick = true, visor = "alto" },
	enfermaria = { material = "SmoothPlastic", color = { 186, 198, 180 }, kick = true, visor = "alto" },
	observacao = { material = "Wood", color = { 66, 48, 40 }, visor = "nenhum" },
	contencao = { material = "DiamondPlate", color = { 112, 114, 112 }, visor = "fresta" },
	maquinas = { material = "Metal", color = { 118, 96, 72 }, visor = "fresta" },
	subsolo = { material = "CorrodedMetal", color = { 116, 82, 64 }, visor = "fresta" },
	arquivo = { material = "Wood", color = { 104, 74, 48 }, visor = "alto" },
	escritorio = { material = "Wood", color = { 122, 90, 58 }, visor = "alto" },
	administracao = { material = "Wood", color = { 76, 48, 34 }, visor = "nenhum" },
	manutencao = { material = "Metal", color = { 96, 108, 112 }, kick = true, visor = "alto" },
	saida = { material = "Metal", color = { 134, 52, 44 }, kick = true, visor = "fresta" },
	entrada = { material = "Wood", color = { 98, 70, 46 }, visor = "alto" },
	circulacao = { material = "SmoothPlastic", color = { 130, 146, 132 }, kick = true, visor = "alto" },
}

local Doors = {}

local function v(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
end

-- Quem está de cada lado: `outer` é o lado de onde se lê a placa
function Doors.sides(make: Make.Make, door: Types.Door): (Types.Room, Types.Room, CFrame)
	local rooms = make.layout.rooms
	local a, b = rooms[door.a], rooms[door.b]
	local outer, inner = a, b
	local secret = make.layout.secret
	if secret and secret.doorId == door.id then
		outer = rooms[secret.hostRoomId]
		inner = if outer == a then b else a
	else
		local ca, cb = a.kind ~= "room" and a.kind ~= "secret", b.kind ~= "room" and b.kind ~= "secret"
		if (cb and not ca) or (ca == cb and b.depth < a.depth) then
			outer, inner = b, a
		end
	end
	local nx, nz = if door.axis == "x" then 0 else -1, if door.axis == "x" then -1 else 0
	local back = make:roomAt(door.x + nx, door.z + nz) == outer.id
	local rot = if door.axis == "x" then (if back then 0 else 180) else (if back then 90 else 270)
	return outer, inner, CFrame.new(door.x, door.floorY, door.z) * CFrame.Angles(0, math.rad(rot), 0)
end

local function frame(make: Make.Make, model: Model, door: Types.Door, at: CFrame, skin: Sectors.Sector)
	local color = make:wall(skin.trim.color, 0.9)
	local deep = WALL + JAMB_OUT * 2
	-- o batente fica FORA do vão: a largura livre é exatamente door.width
	for _, side in { -1, 1 } do
		make:box(
			model,
			v(JAMB, door.height, deep),
			at * CFrame.new(side * (door.width + JAMB) / 2, door.height / 2, 0),
			skin.trim.material,
			color,
			{ name = "Batente" }
		)
	end
	return make:box(
		model,
		v(door.width + JAMB * 2, JAMB, deep),
		at * CFrame.new(0, door.height + JAMB / 2, 0),
		skin.trim.material,
		color,
		{ name = "Batente" }
	)
end

local function leafPart(make: Make.Make, model: Model, name: string, size: Vector3, at: CFrame): BasePart
	return make:box(model, size, at, "SmoothPlastic", Color3.fromRGB(128, 128, 128), { name = name, collide = true, transparency = 1 })
end

-- Folha montada em volta de um visor vazado de verdade: dá para espiar pelo vidro
local function dress(make: Make.Make, leaf: BasePart, look: Look, handleSide: number, number: string?)
	local size = leaf.Size
	local w, h = size.X, size.Y
	local color, dark = make:wall(look.color), make:wall(look.color, 0.72)
	local function piece(s: Vector3, x: number, y: number)
		make:weld(leaf, s, CFrame.new(x, y, 0), look.material, color, { name = "Painel", shadow = true })
	end
	local face: BasePart
	if look.visor == "nenhum" then
		face = make:weld(leaf, v(w, h, LEAF), CFrame.new(), look.material, color, { name = "Painel", shadow = true })
		for _, y in { -h * 0.24, h * 0.2 } do
			make:weld(leaf, v(w * 0.66, h * 0.34, LEAF + 0.1), CFrame.new(0, y, 0), look.material, dark, { name = "Almofada" })
		end
	else
		local tall = look.visor == "alto"
		local vw, vh = if tall then math.min(1.5, w * 0.42) else math.min(1.7, w * 0.5), if tall then 2.1 else 0.55
		local vy = EYE - h / 2 -- altura do olho em relação ao centro da folha
		local top, bottom = vy + vh / 2, vy - vh / 2
		piece(v(w, h / 2 - top, LEAF), 0, (h / 2 + top) / 2)
		piece(v((w - vw) / 2, vh, LEAF), -(w + vw) / 4, vy)
		piece(v((w - vw) / 2, vh, LEAF), (w + vw) / 4, vy)
		face = make:weld(
			leaf,
			v(w, bottom + h / 2, LEAF),
			CFrame.new(0, (bottom - h / 2) / 2, 0),
			look.material,
			color,
			{ name = "Painel", shadow = true }
		)
		make:weld(leaf, v(vw, vh, 0.08), CFrame.new(0, vy, 0), "Glass", GLASS, { name = "Visor", transparency = 0.55, reflectance = 0.08 })
	end
	if look.kick then
		make:weld(
			leaf,
			v(w * 0.92, 1, LEAF + 0.04),
			CFrame.new(0, -h / 2 + 0.7, 0),
			"Metal",
			make:wall({ 142, 144, 138 }),
			{ name = "Chapa" }
		)
	end
	-- maçaneta atravessa a folha: uma peça serve aos dois lados
	make:weld(
		leaf,
		v(0.22, 0.22, LEAF + 0.62),
		CFrame.new(handleSide * (w / 2 - 0.42), -h / 2 + 3.5, 0),
		"Metal",
		BRASS,
		{ name = "Macaneta" }
	)
	if number then
		for _, side in { "Front", "Back" } do
			make:text(face, number, {
				face = side,
				font = "Oswald",
				color = CREAM,
				size = UDim2.fromScale(0.5, 0.2),
				at = UDim2.fromScale(0.25, 0.06),
				pixels = 40,
				distance = 45,
				transparency = 0.12,
			})
		end
	end
end

local function gateLeaf(make: Make.Make, leaf: BasePart)
	local w, h = leaf.Size.X, leaf.Size.Y
	local color = make:wall({ 92, 84, 72 })
	local bars = math.max(4, math.round(w / 0.95))
	for index = 0, bars do
		make:weld(
			leaf,
			v(0.18, h, 0.18),
			CFrame.new(-w / 2 + 0.09 + (w - 0.18) * index / bars, 0, 0),
			"CorrodedMetal",
			color,
			{ name = "Barra", shadow = true }
		)
	end
	for _, y in { -h / 2 + 0.3, 0, h / 2 - 0.3 } do
		make:weld(leaf, v(w, 0.32, 0.26), CFrame.new(0, y, 0), "CorrodedMetal", color, { name = "Travessa", shadow = true })
	end
end

-- O que segura a porta. Some sozinho quando o atributo Locked esvazia.
local LockShapes: { [string]: (Make.Make, BasePart, number, number) -> () } = {
	key = function(make, leaf, side)
		make:weld(
			leaf,
			v(0.42, 0.8, LEAF + 0.12),
			CFrame.new(side * (leaf.Size.X / 2 - 0.42), -leaf.Size.Y / 2 + 2.8, 0),
			"Metal",
			BRASS,
			{ name = "Tranca" }
		)
	end,
	chain = function(make, leaf, _side, seam)
		for index, tilt in { 14, -14 } do
			make:weld(
				leaf,
				v(leaf.Size.X * 0.96, 0.22, LEAF + 0.3),
				CFrame.new(seam, -leaf.Size.Y / 2 + 3.7 + (index - 1) * 0.3, 0) * CFrame.Angles(0, 0, math.rad(tilt)),
				"Metal",
				IRON,
				{ name = "Tranca" }
			)
		end
		make:weld(leaf, v(0.6, 0.7, LEAF + 0.5), CFrame.new(seam, -leaf.Size.Y / 2 + 3.5, 0), "Metal", BRASS, { name = "Tranca" })
	end,
	crowbar = function(make, leaf, _side, seam)
		for _, plank in { { 5.8, 7 }, { 3.9, -9 }, { 2.1, 4 } } do
			make:weld(
				leaf,
				v(leaf.Size.X * 1.02, 0.7, 0.16),
				CFrame.new(seam, -leaf.Size.Y / 2 + plank[1], -LEAF / 2 - 0.12) * CFrame.Angles(0, 0, math.rad(plank[2])),
				"WoodPlanks",
				make:wall({ 126, 94, 60 }),
				{ name = "Tranca" }
			)
		end
	end,
	power = function(make, leaf, side)
		local x = side * (leaf.Size.X / 2 - 0.5)
		make:weld(leaf, v(0.6, 0.9, LEAF + 0.24), CFrame.new(x, -leaf.Size.Y / 2 + 4.6, 0), "Metal", IRON, { name = "Tranca" })
		make:weld(
			leaf,
			v(0.18, 0.18, LEAF + 0.3),
			CFrame.new(x, -leaf.Size.Y / 2 + 4.8, 0),
			"Neon",
			Color3.fromRGB(196, 44, 32),
			{ name = "Tranca" }
		)
	end,
	code = function(make, leaf, side)
		local x = side * (leaf.Size.X / 2 - 0.55)
		local pad = make:weld(leaf, v(0.75, 1.1, LEAF + 0.22), CFrame.new(x, -leaf.Size.Y / 2 + 4.6, 0), "Metal", IRON, { name = "Tranca" })
		for _, side2 in { "Front", "Back" } do
			make:text(pad, "1 2 3\n4 5 6\n7 8 9\n* 0 #", { face = side2, font = "RobotoMono", color = CREAM, distance = 30 })
		end
	end,
}

local function plate(make: Make.Make, model: Model, door: Types.Door, at: CFrame, outer: Types.Room)
	-- lado da maçaneta; se ali a parede acaba, o outro lado; se nenhum serve, em cima da verga
	local spot: CFrame? = nil
	for _, side in { 1, -1 } do
		local x = side * (door.width / 2 + JAMB + PLATE_SIZE.X / 2 + 0.1)
		local front = at * CFrame.new(x, PLATE_Y, -WALL)
		local behind = at * CFrame.new(x + side * PLATE_SIZE.X / 2, PLATE_Y, WALL * 0.6)
		local edge = at * CFrame.new(x + side * PLATE_SIZE.X / 2, PLATE_Y, -WALL)
		if
			not spot
			and make:roomAt(front.X, front.Z) == outer.id
			and make:roomAt(edge.X, edge.Z) == outer.id
			and make:roomAt(behind.X, behind.Z) ~= outer.id
		then
			spot = at * CFrame.new(x, PLATE_Y, -WALL / 2 - PLATE_SIZE.Z / 2)
		end
	end
	local part = make:box(
		model,
		PLATE_SIZE,
		spot or at * CFrame.new(0, door.height + JAMB + 0.4, -WALL / 2 - PLATE_SIZE.Z / 2),
		"SmoothPlastic",
		PLATE_BACK,
		{ name = "Placa" }
	)
	local label = make:text(part, "LIVRE", { name = "Estado", font = "Oswald", color = CREAM, pixels = 70, distance = 50, light = 0.6 })
	label.BackgroundTransparency = 0
	label.BackgroundColor3 = FREE_GREEN
	label.Size = UDim2.fromScale(0.9, 0.8)
	label.Position = UDim2.fromScale(0.05, 0.1)
	model:GetAttributeChangedSignal("Occupied"):Connect(function()
		local busy = model:GetAttribute("Occupied") == true
		label.Text = if busy then "OCUPADO" else "LIVRE"
		label.BackgroundColor3 = if busy then BUSY_RED else FREE_GREEN
	end)
end

local function name(make: Make.Make, model: Model, door: Types.Door, at: CFrame, inner: Types.Room)
	if inner.label == "" then
		return
	end
	local width = math.max(door.width, 5)
	local part = make:box(
		model,
		v(width, 0.9, 0.1),
		at * CFrame.new(0, door.height + JAMB + 0.55, -WALL / 2 - 0.05),
		"SmoothPlastic",
		make:wall({ 58, 70, 62 }),
		{ name = "PlacaNome" }
	)
	local sector = Sectors[inner.sector]
	local strip = make:text(part, "", { size = UDim2.fromScale(0.03, 1), distance = 90 })
	strip.BackgroundTransparency = 0
	strip.BackgroundColor3 = Color3.fromRGB(sector.line[1], sector.line[2], sector.line[3])
	local numbered = if inner.number > 0 then inner.number .. "  " .. inner.label else inner.label
	make:text(part, numbered, {
		name = "Nome",
		font = "Highway",
		color = CREAM,
		size = UDim2.fromScale(0.92, 0.76),
		at = UDim2.fromScale(0.05, 0.12),
		alignX = "Left",
		distance = 90,
	})
end

-- ===== Passagens secretas =====
type Disguise = { hinged: boolean, build: (make: Make.Make, leaf: BasePart, host: Types.Room) -> () }

-- A folha repete a parede da sala anfitriã, barrado e friso inclusive
local function wallSkin(make: Make.Make, leaf: BasePart, host: Types.Room, color: number)
	local skin = make:surface(host)
	local w, h = leaf.Size.X, leaf.Size.Y
	local low = math.min(skin.lowerHeight, h)
	make:weld(
		leaf,
		v(w, low, WALL / 2 - 0.02),
		CFrame.new(0, -h / 2 + low / 2, 0),
		skin.wallLower.material,
		make:wall(skin.wallLower.color, color),
		{
			name = "Disfarce",
			shadow = true,
		}
	)
	make:weld(
		leaf,
		v(w, h - low, WALL / 2 - 0.02),
		CFrame.new(0, low / 2, 0),
		skin.wallUpper.material,
		make:wall(skin.wallUpper.color, color),
		{ name = "Disfarce", shadow = true }
	)
end

local BOOKS = { { 112, 48, 40 }, { 58, 78, 66 }, { 134, 108, 66 }, { 52, 58, 78 }, { 92, 66, 48 } }
local Disguises: { [string]: Disguise } = {
	estante = {
		hinged = true,
		build = function(make, leaf, _host)
			local w, h = leaf.Size.X, leaf.Size.Y
			local wood = make:wall({ 84, 58, 38 })
			make:weld(leaf, v(w, h, 0.2), CFrame.new(0, 0, 0.1), "Wood", wood, { name = "Disfarce", shadow = true })
			for _, side in { -1, 1 } do
				make:weld(leaf, v(0.2, h, 1.1), CFrame.new(side * (w / 2 - 0.1), 0, -0.5), "Wood", wood, { name = "Disfarce" })
			end
			for index = 0, 4 do
				local y = -h / 2 + 0.35 + index * (h - 0.6) / 4
				make:weld(leaf, v(w - 0.4, 0.18, 1.05), CFrame.new(0, y, -0.48), "Wood", wood, { name = "Disfarce" })
				if index < 4 then
					local color = BOOKS[index % #BOOKS + 1]
					local width = (w - 0.6) * (0.95 - 0.12 * index)
					make:weld(
						leaf,
						v(width, 1.25, 0.7),
						CFrame.new(-(w - 0.6 - width) / 2, y + 0.72, -0.42),
						"Cardboard",
						make:wall(color),
						{ name = "Disfarce" }
					)
				end
			end
		end,
	},
	armario = {
		hinged = true,
		build = function(make, leaf, _host)
			local w, h = leaf.Size.X, leaf.Size.Y
			local steel = make:wall({ 134, 142, 132 })
			make:weld(leaf, v(w, h, 0.9), CFrame.new(0, 0, -0.35), "Metal", steel, { name = "Disfarce", shadow = true })
			for _, side in { -1, 1 } do
				make:weld(leaf, v(w / 2 - 0.15, h - 0.4, 0.08), CFrame.new(side * w / 4, 0, -0.83), "Metal", make:wall({ 148, 156, 144 }), {
					name = "Disfarce",
				})
				make:weld(leaf, v(0.14, 0.9, 0.2), CFrame.new(side * 0.35, 0, -0.92), "Metal", IRON, { name = "Disfarce" })
				for index = 0, 2 do
					make:weld(
						leaf,
						v(w / 4, 0.08, 0.04),
						CFrame.new(side * w / 4, h / 2 - 1 - index * 0.25, -0.89),
						"SmoothPlastic",
						IRON,
						{ name = "Disfarce" }
					)
				end
			end
		end,
	},
	painel = {
		hinged = false,
		build = function(make, leaf, _host)
			local w, h = leaf.Size.X, leaf.Size.Y
			local panel =
				make:weld(leaf, v(w, h, 0.4), CFrame.new(), "Metal", make:wall({ 104, 108, 100 }), { name = "Disfarce", shadow = true })
			-- o mesmo letreiro da base dos jogadores, quase apagado
			make:text(panel, "DEPÓSITO 9", {
				font = "Oswald",
				color = { 206, 196, 168 },
				transparency = 0.62,
				size = UDim2.fromScale(0.8, 0.2),
				at = UDim2.fromScale(0.1, 0.28),
				light = 1,
			})
			for _, x in { -1, 1 } do
				for _, y in { -1, 1 } do
					make:weld(
						leaf,
						v(0.22, 0.22, 0.5),
						CFrame.new(x * (w / 2 - 0.4), y * (h / 2 - 0.4), 0),
						"Metal",
						IRON,
						{ name = "Disfarce" }
					)
				end
			end
		end,
	},
	azulejo = {
		hinged = false,
		build = function(make, leaf, host)
			-- idêntico à parede, só que limpo demais: nenhuma mancha chegou perto
			wallSkin(make, leaf, host, 1.07)
		end,
	},
	quadro = {
		hinged = true,
		build = function(make, leaf, host)
			wallSkin(make, leaf, host, 1)
			local tilt = CFrame.Angles(0, 0, math.rad(-5))
			local at = CFrame.new(0, EYE - leaf.Size.Y / 2, -WALL / 4 - 0.08) * tilt
			make:weld(leaf, v(3.3, 2.5, 0.14), at, "Wood", make:wall({ 78, 52, 34 }), { name = "Disfarce" })
			local paper = make:weld(leaf, v(2.9, 2.1, 0.18), at, "SmoothPlastic", make:wall({ 186, 196, 190 }), { name = "Planta" })
			make:text(paper, "PLANTA BAIXA — 1961", {
				font = "SpecialElite",
				size = UDim2.fromScale(0.9, 0.12),
				at = UDim2.fromScale(0.05, 0.86),
			})
			-- a planta de verdade do andar, com a sala que não consta desenhada em vermelho
			local layout = make.layout
			local canvas = make:text(paper, "", { name = "Desenho", size = UDim2.fromScale(0.88, 0.78), at = UDim2.fromScale(0.06, 0.05) })
			for _, room in layout.rooms do
				local r = room.rect
				local cell = Instance.new("Frame")
				cell.BorderSizePixel = 1
				cell.BorderColor3 = Color3.fromRGB(42, 52, 66)
				cell.BackgroundColor3 = if room.kind == "secret"
					then Color3.fromRGB(176, 74, 58)
					elseif room.kind == "room" then Color3.fromRGB(164, 178, 178)
					else Color3.fromRGB(206, 210, 200)
				cell.Position = UDim2.fromScale((r.x0 - 1) / layout.width, (r.z0 - 1) / layout.depth)
				cell.Size = UDim2.fromScale((r.x1 - r.x0 + 1) / layout.width, (r.z1 - r.z0 + 1) / layout.depth)
				cell.Parent = canvas
			end
		end,
	},
}

local function hintAt(make: Make.Make, model: Model, at: CFrame, secret: Secrets.Secret, leaf: BasePart, width: number)
	if secret.id == "quarto44" then
		-- rodas de cama que entram na parede
		for _, x in { -width * 0.28, width * 0.28 } do
			make:box(
				model,
				v(0.16, 0.05, 6),
				at * CFrame.new(x, 0.012, -3.4) * CFrame.Angles(0, math.rad(x * 1.4), 0),
				"SmoothPlastic",
				Color3.fromRGB(34, 32, 28),
				{ name = "Indicio", transparency = 0.45 }
			)
		end
	elseif secret.id == "jantar" then
		local strip = make:weld(
			leaf,
			v(width - 0.5, 0.07, 0.1),
			CFrame.new(0, -leaf.Size.Y / 2 + 0.06, -1.06),
			"Neon",
			Color3.fromRGB(255, 178, 92),
			{
				name = "Indicio",
			}
		)
		local steam = Instance.new("ParticleEmitter")
		steam.Name = "Vapor"
		steam.Texture = "rbxasset://textures/particles/smoke_main.dds"
		steam.Color = ColorSequence.new(Color3.fromRGB(255, 226, 190))
		steam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, 0.86),
			NumberSequenceKeypoint.new(1, 1),
		})
		steam.Size = NumberSequence.new(0.5, 2)
		steam.Lifetime = NumberRange.new(2, 3.5)
		steam.Speed = NumberRange.new(0.3, 0.7)
		steam.Acceleration = Vector3.new(0, 0.4, 0)
		steam.SpreadAngle = Vector2.new(18, 18)
		steam.Rate = 3
		steam.LightInfluence = 0.6
		steam.EmissionDirection = Enum.NormalId.Front
		steam.Parent = strip
	elseif secret.id == "vao" then
		-- a poeira do chão para numa linha reta, a um palmo da parede
		make:box(model, v(width + 1.4, 0.05, 1.6), at * CFrame.new(0, 0.01, -1.4), "SmoothPlastic", Color3.fromRGB(8, 8, 10), {
			name = "Indicio",
			transparency = 0.55,
		})
	end
end

-- ===== Montagem =====
local function setHinge(leaf: BasePart, side: number)
	leaf:SetAttribute("Hinge", v(side * leaf.Size.X / 2, 0, 0))
end

function Doors.build(make: Make.Make, door: Types.Door, folder: Instance): Model
	local outer, inner, at = Doors.sides(make, door)
	local model = Instance.new("Model")
	model.Name = "Porta_" .. door.id
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model:SetAttribute("DoorId", door.id)
	model:SetAttribute("Kind", door.kind)
	model:SetAttribute("Open", door.kind == "open")
	model:SetAttribute("Dir", 1)
	model:SetAttribute("Locked", door.lock or "")
	model:SetAttribute("Occupied", false)
	model:SetAttribute("Wedge", false)
	model:SetAttribute("Outer", outer.id)
	model:SetAttribute("Inner", inner.id)

	local skin = make:surface(outer)
	local look = LOOKS[inner.sector] or LOOKS[outer.sector] or LOOKS.circulacao
	local w, h = door.width, door.height
	local primary: BasePart
	if door.kind ~= "hidden" then
		primary = frame(make, model, door, at, skin)
	end
	local number = if inner.kind == "room" and inner.number > 0 then tostring(inner.number) else nil
	local size = v(w - GAP * 2, h - GAP, LEAF)
	local center = at * CFrame.new(0, (h - GAP) / 2, 0)

	if door.kind == "swing" then
		local leaf = leafPart(make, model, "Folha", size, center)
		setHinge(leaf, -1)
		dress(make, leaf, look, 1, number)
		primary = leaf
	elseif door.kind == "double" then
		local half = v((w - GAP * 3) / 2, h - GAP, LEAF)
		for index, side in { -1, 1 } do
			local leaf =
				leafPart(make, model, if index == 1 then "Folha" else "Folha2", half, center * CFrame.new(side * (half.X + GAP) / 2, 0, 0))
			setHinge(leaf, side)
			dress(make, leaf, look, -side, if index == 1 then number else nil)
			if index == 1 then
				primary = leaf
			end
		end
	elseif door.kind == "sliding" then
		-- corre para dentro da parede, que tem 1 stud e esconde a folha
		local leaf = leafPart(make, model, "Folha", size, center)
		leaf:SetAttribute("Slide", v(-(w - 0.35), 0, 0))
		dress(make, leaf, look, 1, number)
		primary = leaf
	elseif door.kind == "gate" then
		local leaf = leafPart(make, model, "Folha", size, center)
		leaf:SetAttribute("Slide", v(0, h - 0.7, 0))
		gateLeaf(make, leaf)
		primary = leaf
	elseif door.kind == "hidden" then
		local plan = make.layout.secret
		local secret = plan and Secrets[plan.id]
		local disguise = Disguises[if secret then secret.entrance else "painel"]
		-- rente à face da sala anfitriã, para não marcar o vão
		local leaf = leafPart(make, model, "Folha", v(w - 0.04, h - 0.02, WALL / 2), at * CFrame.new(0, (h - 0.02) / 2, -WALL / 4))
		if disguise.hinged then
			setHinge(leaf, -1)
		else
			leaf:SetAttribute("Slide", v(-(w - 0.2), 0, 0))
		end
		disguise.build(make, leaf, outer)
		if secret then
			model:SetAttribute("Hint", secret.hint)
			hintAt(make, model, at, secret, leaf, w)
		end
		primary = leaf
	end

	local leaf = model:FindFirstChild("Folha") :: BasePart?
	local shape = door.lock and LockShapes[door.lock]
	if leaf and shape and door.kind ~= "hidden" then
		-- em porta dupla a corrente e as tábuas ficam na emenda das folhas
		shape(make, leaf, 1, if door.kind == "double" then leaf.Size.X / 2 else 0)
		model:GetAttributeChangedSignal("Locked"):Connect(function()
			if model:GetAttribute("Locked") == "" then
				for _, item in leaf:GetChildren() do
					if item.Name == "Tranca" then
						item:Destroy()
					end
				end
			end
		end)
	end
	if door.kind ~= "hidden" and inner.kind == "room" then
		name(make, model, door, at, inner)
		if door.kind ~= "open" then
			plate(make, model, door, at, outer)
		end
	end
	model.PrimaryPart = primary
	CollectionService:AddTag(model, "Porta")
	model.Parent = folder
	return model
end

return Doors
