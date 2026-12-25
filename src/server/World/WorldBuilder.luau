--!strict
--[[
	WorldBuilder — Types.Layout -> mundo de verdade em Workspace.Expedicao.
	Ordem: pastas, pisos e forros, janelas de cobogó, paredes, portas, luzes, sinalização, objetos, poda.
	Tudo em fatias curtas (Make:breathe). Objeto com defeito vira caixote com aviso no log: nunca derruba a descida.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Kitbash: any = require(Shared.Models.Kitbash)
local PropDefs: any = require(Shared.Gen.PropDefs)
local Types = require(Shared.Types)
local Balance = require(Shared.Config.Balance)
local Structure = script.Parent.Structure
local Make = require(Structure.Make)
local Grid = require(Structure.Grid)
local Walls = require(Structure.Walls)
local Floors = require(Structure.Floors)
local Doors = require(Structure.Doors)
local Lamps = require(Structure.Lamps)
local Signs = require(Structure.Signs)

export type Report = { parts: number, structure: number, props: number, missing: { [string]: number }, pruned: number }
export type Warn = (message: string) -> ()

local MIUDEZA = 1.1 -- studs: só detalhe menor que isto pode ser podado
local PART_BUDGET = 12000
local PROP_FALLBACK = { w = 2, d = 2, h = 2 }

local WorldBuilder = {}

local function placeholder(make: Make.Make, prop: Types.Prop, at: CFrame): Model
	local def = PropDefs[prop.kind] or PROP_FALLBACK
	local model = Instance.new("Model")
	model.Name = prop.kind
	local box = make:box(
		model,
		Vector3.new(math.max(def.w, 0.1), math.max(def.h, 0.1), math.max(def.d, 0.1)),
		at * CFrame.new(0, def.h / 2, 0),
		"WoodPlanks",
		make:wall({ 128, 98, 66 }),
		{ name = "Caixote", collide = def.solid == true, query = true, shadow = true }
	)
	model.PrimaryPart = box
	return model
end

local function tinted(tint: { number }): any
	local palette = table.clone(Kitbash.Palette)
	palette.tint = tint
	return palette
end

local function buildProp(make: Make.Make, prop: Types.Prop, builders: any, palette: any, report: Report, warnOnce: Warn): Model
	local at = CFrame.new(prop.x, prop.y, prop.z) * CFrame.Angles(0, math.rad(prop.rot), 0)
	local build = builders[prop.kind]
	local model: Model? = nil
	if build then
		local builder = Kitbash.new(prop.kind, make.origin * at, {
			variant = prop.variant,
			palette = palette,
			prop = prop,
			def = PropDefs[prop.kind],
		})
		local ok, err = pcall(function()
			build(builder)
			local made = builder:finish() :: Model
			if not made.PrimaryPart then
				error("construtor não criou nenhuma peça")
			end
			model = made
		end)
		if not ok then
			builder.model:Destroy()
			model = nil
			warnOnce(`objeto "{prop.kind}" falhou: {err}`)
		end
	else
		warnOnce(`objeto "{prop.kind}" não tem construtor em World/Props`)
	end
	if not model then
		report.missing[prop.kind] = (report.missing[prop.kind] or 0) + 1
		model = placeholder(make, prop, at)
	else
		for _, item in model:GetDescendants() do
			if item:IsA("BasePart") then
				make.count += 1
			end
		end
	end
	local done = model :: Model
	-- chega inteiro ao cliente: porta, manivela e relógio precisam de todas as peças para animar
	done.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	done:SetAttribute("PropId", prop.id)
	done:SetAttribute("Kind", prop.kind)
	return done
end

-- Passou do teto? Sai primeiro o detalhe menor: peça sem nome próprio, sem colisão, sem filho e sem atributo.
local function prune(make: Make.Make, props: { [number]: Model }): number
	local excess = make.count - PART_BUDGET
	if excess <= 0 then
		return 0
	end
	local candidates: { { part: BasePart, bulk: number } } = {}
	for _, model in props do
		for _, item in model:GetDescendants() do
			if
				item:IsA("BasePart")
				and item.Name == "Peca"
				and not item.CanCollide
				and item ~= model.PrimaryPart
				and #item:GetChildren() == 0
				and next(item:GetAttributes()) == nil
			then
				local size = item.Size
				-- mede pelo comprimento: miudeza sai; pé de mesa, haste e trilho ficam (sem eles o móvel flutua)
				local long = math.max(size.X, size.Y, size.Z)
				if long < MIUDEZA then
					table.insert(candidates, { part = item, bulk = long })
				end
			end
		end
		make:breathe()
	end
	table.sort(candidates, function(a, b)
		return a.bulk < b.bulk
	end)
	local removed = math.min(excess, #candidates)
	for index = 1, removed do
		candidates[index].part:Destroy()
	end
	make.count -= removed
	return removed
end

-- `builders` = World/Props (injetado pelo serviço, para um arquivo quebrado não impedir o resto de carregar)
function WorldBuilder.build(layout: Types.Layout, origin: CFrame, builders: any, warnFn: Warn): (any, Report)
	local previous = Workspace:FindFirstChild("Expedicao")
	if previous then
		previous:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "Expedicao"
	root:SetAttribute("Facility", layout.facility)
	root:SetAttribute("Seed", layout.seed)
	root.Parent = Workspace

	local make = Make.new(layout, origin, root)
	local handle: any = {
		layout = layout,
		origin = origin,
		root = root,
		rooms = make.folders,
		doors = {},
		props = {},
		lights = {},
	}
	local report: Report = { parts = 0, structure = 0, props = 0, missing = {}, pruned = 0 }
	local warned: { [string]: boolean } = {}
	local function warnOnce(message: string)
		if not warned[message] then
			warned[message] = true
			warnFn(message)
		end
	end

	for _, room in layout.rooms do
		local folder = make:folder("Sala_" .. room.id)
		folder:SetAttribute("RoomId", room.id)
		folder:SetAttribute("Sector", room.sector)
		folder:SetAttribute("TypeId", room.typeId)
		folder:SetAttribute("Label", room.label)
		local r = room.rect
		folder:SetAttribute("Size", Vector3.new((r.x1 - r.x0 + 1) * Balance.TILE, room.height, (r.z1 - r.z0 + 1) * Balance.TILE))
		-- a planta que o aparelho usa para saber o que está atrás de paredes
		local links = {}
		for _, id in room.doors do
			local door = layout.doors[id]
			table.insert(links, tostring(if door.a == room.id then door.b else door.a))
		end
		folder:SetAttribute("Links", table.concat(links, ","))
		folder:SetAttribute(
			"Center",
			handle.origin:PointToWorldSpace(
				Vector3.new((r.x0 - 1 + r.x1) / 2 * Balance.TILE, room.floorY, (r.z0 - 1 + r.z1) / 2 * Balance.TILE)
			)
		)
		make.folders[room.id] = folder
	end
	local doorFolder = make:folder("Portas")
	make:folder("Itens")

	for _, room in layout.rooms do
		Floors.build(make, room)
	end
	local runs = Grid.runs(make)
	Walls.windows(make, runs)
	Walls.build(make, runs)
	for _, door in layout.doors do
		handle.doors[door.id] = Doors.build(make, door, doorFolder)
	end
	for _, light in layout.lights do
		handle.lights[light.id] = Lamps.build(make, light, layout.rooms[light.roomId])
	end
	Signs.lines(make)
	Signs.plates(make, runs)
	Signs.phrases(make, runs)
	report.structure = make.count

	local palette = tinted(make.facility.tint.wall)
	for _, prop in layout.props do
		local model = buildProp(make, prop, builders, palette, report, warnOnce)
		model.Parent = make.folders[prop.roomId] or root
		handle.props[prop.id] = model
		make:breathe()
	end
	report.props = make.count - report.structure
	report.pruned = prune(make, handle.props)
	report.parts = make.count

	function handle.toWorld(self: any, position: Vector3): Vector3
		return self.origin:PointToWorldSpace(position)
	end
	function handle.toLocal(self: any, position: Vector3): Vector3
		return self.origin:PointToObjectSpace(position)
	end
	function handle.spotCFrame(self: any, spotId: number): CFrame
		local spot = self.layout.spots[spotId]
		if not spot then
			error(`spotCFrame: ponto {spotId} não existe`, 2)
		end
		return self.origin * CFrame.new(spot.x, spot.y, spot.z) * CFrame.Angles(0, math.rad(spot.rot), 0)
	end
	function handle.destroy(self: any)
		self.root:Destroy()
		table.clear(self.rooms)
		table.clear(self.doors)
		table.clear(self.props)
		table.clear(self.lights)
	end
	return handle, report
end

return WorldBuilder
