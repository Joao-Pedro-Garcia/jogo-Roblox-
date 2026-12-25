--!strict
--[[
	DoorView — anima portas (tag Porta) e mecanismos (tag Mecanismo). O servidor só troca atributos e a colisão da folha.
	Folha: Hinge (Vector3, dobradiça relativa ao centro) ou Slide (Vector3 local). Mecanismo: Slide/Turn/Pivot/Spin/Time/Level.
	Só trabalha no que está em movimento: porta parada não custa nada.
]]
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")
local C = require(script.Parent.Parent.Registry)

local OPEN_ANGLE = 96
local OPEN_TIME, CLOSE_TIME, SLAM_TIME, SLIDE_TIME = 0.75, 0.6, 0.16, 1.1
local SPIN_RANGE = 90

type Leaf = { part: BasePart, rest: CFrame, hinge: Vector3?, slide: Vector3?, sign: number }
type Door =
	{ model: Model, leaves: { Leaf }, now: number, from: number, goal: number, at: number, time: number, dir: number, shut: boolean }
type Piece = {
	part: BasePart,
	rest: CFrame,
	slide: Vector3?,
	turn: Vector3?,
	spin: Vector3?,
	pivot: Vector3,
	time: number,
	now: number,
	angle: number,
}
type Machine = { model: Model, pieces: { Piece }, spinning: boolean }

local DoorView: any = {
	_doors = {} :: { [Instance]: Door },
	_machines = {} :: { [Instance]: Machine },
	_moving = {} :: { [any]: boolean },
}

local function vector(value: any): Vector3?
	return if typeof(value) == "Vector3" and value.Magnitude > 1e-4 then value else nil
end

-- ===== portas =====
-- passa um pouco do ponto e volta: porta pesada, dobradiça velha
local function swing(x: number): number
	local u = math.clamp(x, 0, 1)
	local base = 1 - (1 - u) ^ 3
	return base + 0.045 * math.sin(u * math.pi * 2) * (1 - u)
end

local function placeDoor(door: Door)
	for _, leaf in door.leaves do
		if leaf.slide then
			leaf.part.CFrame = leaf.rest * CFrame.new(leaf.slide * door.now)
		elseif leaf.hinge then
			local pivot = CFrame.new(leaf.hinge)
			leaf.part.CFrame = leaf.rest
				* pivot
				* CFrame.Angles(0, math.rad(OPEN_ANGLE) * door.now * door.dir * leaf.sign, 0)
				* pivot:Inverse()
		end
	end
end

local function setGoal(door: Door, instant: boolean?)
	local wedge = door.model:GetAttribute("Wedge")
	local open = door.model:GetAttribute("Open") == true
		or (type(wedge) == "number" and wedge > 0 and door.model:GetAttribute("Open") ~= false)
	local dir = door.model:GetAttribute("Dir")
	if open and door.now < 0.05 then
		door.dir = if dir == -1 then -1 else 1
	end
	local goal = if open then 1 else 0
	if goal == door.goal and not instant then
		return
	end
	door.goal, door.from, door.at = goal, door.now, os.clock()
	local sliding = door.leaves[1] and door.leaves[1].slide ~= nil
	door.time = if sliding then SLIDE_TIME elseif open then OPEN_TIME elseif door.model:GetAttribute("Slam") then SLAM_TIME else CLOSE_TIME
	if instant then
		door.now = goal
		placeDoor(door)
	else
		DoorView._moving[door] = true
	end
end

local function addDoor(model: Instance)
	if not model:IsA("Model") or DoorView._doors[model] then
		return
	end
	local door: Door = { model = model, leaves = {}, now = 0, from = 0, goal = 0, at = 0, time = OPEN_TIME, dir = 1, shut = true }
	local function leaf(part: Instance)
		if not part:IsA("BasePart") or (part.Name ~= "Folha" and part.Name ~= "Folha2") then
			return
		end
		for _, known in door.leaves do
			if known.part == part then
				-- a mesma folha voltou pelo streaming, na posição fechada do servidor: repõe a abertura atual
				placeDoor(door)
				return
			end
		end
		-- o streaming pode entregar a folha já na posição do servidor, que é sempre a fechada
		local hinge = vector(part:GetAttribute("Hinge"))
		table.insert(door.leaves, {
			part = part,
			rest = part.CFrame,
			hinge = hinge,
			slide = vector(part:GetAttribute("Slide")),
			sign = if hinge and hinge.X > 0 then -1 else 1,
		})
		setGoal(door, true)
	end
	DoorView._doors[model] = door
	for _, part in model:GetChildren() do
		leaf(part)
	end
	model.ChildAdded:Connect(leaf)
	model:GetAttributeChangedSignal("Open"):Connect(function()
		setGoal(door)
	end)
	setGoal(door, true)
end

-- ===== mecanismos =====
local function placePiece(piece: Piece)
	local pivot = CFrame.new(piece.pivot)
	local move = CFrame.new((piece.slide or Vector3.zero) * piece.now)
	local turn = CFrame.new()
	if piece.turn then
		local angle = piece.turn * piece.now
		-- giro pelo caminho completo (340° não pode virar -20°): soma dos eixos em ângulo, não interpolação
		turn = CFrame.fromEulerAnglesXYZ(math.rad(angle.X), math.rad(angle.Y), math.rad(angle.Z))
	end
	if piece.spin then
		local angle = piece.spin * piece.angle
		turn *= CFrame.fromEulerAnglesXYZ(math.rad(angle.X % 360), math.rad(angle.Y % 360), math.rad(angle.Z % 360))
	end
	piece.part.CFrame = piece.rest * move * pivot * turn * pivot:Inverse()
end

local function levelOf(model: Model): number
	local level = model:GetAttribute("Level")
	if type(level) == "number" then
		return math.clamp(level, 0, 1)
	end
	return if model:GetAttribute("Active") == true then 1 else 0
end

local function addMachine(model: Instance)
	if not model:IsA("Model") or DoorView._machines[model] then
		return
	end
	local machine: Machine = { model = model, pieces = {}, spinning = false }
	local function piece(part: Instance)
		if not part:IsA("BasePart") then
			return
		end
		for _, known in machine.pieces do
			if known.part == part then
				placePiece(known)
				return
			end
		end
		local slide, turn, spin = vector(part:GetAttribute("Slide")), vector(part:GetAttribute("Turn")), vector(part:GetAttribute("Spin"))
		if not slide and not turn and not spin then
			return
		end
		local pivot = part:GetAttribute("Pivot")
		local seconds = part:GetAttribute("Time")
		local entry: Piece = {
			part = part,
			rest = part.CFrame,
			slide = slide,
			turn = turn,
			spin = spin,
			pivot = if typeof(pivot) == "Vector3" then pivot else Vector3.zero,
			time = if type(seconds) == "number" then math.max(seconds, 0.05) else 0.4,
			now = levelOf(model),
			angle = 0,
		}
		machine.spinning = machine.spinning or spin ~= nil
		table.insert(machine.pieces, entry)
		if entry.now > 0 then
			placePiece(entry)
		end
	end
	DoorView._machines[model] = machine
	for _, item in model:GetDescendants() do
		piece(item)
	end
	model.DescendantAdded:Connect(piece)
	local function wake()
		DoorView._moving[machine] = true
	end
	model:GetAttributeChangedSignal("Active"):Connect(wake)
	model:GetAttributeChangedSignal("Level"):Connect(wake)
	if machine.spinning then
		wake()
	end
end

local function stepMachine(machine: Machine, dt: number, camera: Vector3): boolean
	local goal = levelOf(machine.model)
	local running = false
	for _, piece in machine.pieces do
		if piece.now ~= goal then
			local step = dt / piece.time
			piece.now += math.clamp(goal - piece.now, -step, step)
			running = true
			placePiece(piece)
		elseif piece.spin and goal > 0 then
			running = true
			if (piece.rest.Position - camera).Magnitude < SPIN_RANGE then
				piece.angle += dt * goal
				placePiece(piece)
			end
		end
	end
	return running
end

function DoorView:render(dt: number)
	if not next(self._moving) then
		return
	end
	local camera = Workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	local now = os.clock()
	for item in self._moving do
		if not item.model.Parent then
			self._moving[item] = nil
		elseif item.leaves then
			local door: Door = item
			local x = (now - door.at) / door.time
			door.now = door.from + (door.goal - door.from) * swing(x)
			if x >= 1 then
				door.now = door.goal
				self._moving[door] = nil
			end
			placeDoor(door)
		elseif not stepMachine(item, dt, eye) then
			self._moving[item] = nil
		end
	end
end

function DoorView:start()
	local function bind(tag: string, add: (Instance) -> (), store: { [Instance]: any })
		CollectionService:GetInstanceAddedSignal(tag):Connect(add)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(model: Instance)
			local entry = store[model]
			if entry then
				store[model] = nil
				self._moving[entry] = nil
			end
		end)
		for _, model in CollectionService:GetTagged(tag) do
			add(model)
		end
	end
	bind("Porta", addDoor, self._doors)
	bind("Mecanismo", addMachine, self._machines)
	-- espiar pela fresta: nada a fazer aqui, o visor é vazado na própria folha
	local _ = C
end

return DoorView
