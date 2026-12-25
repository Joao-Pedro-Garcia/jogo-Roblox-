--!strict
--[[
	Navigator — as pernas das criaturas. Movimento cinemático no servidor (Part ancorada) SEMPRE sobre a linha devolvida pela
	malha, em coordenadas locais do mapa: nunca atravessa parede porque nunca sai do caminho.
	Barato por construção: planeja sob demanda, com orçamento por ciclo dividido entre todas as criaturas.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)

local PLANS_PER_CYCLE = 2 -- caminhos calculados por ciclo de IA, somando todas as criaturas
local REPLAN_MOVE = 3 -- o alvo precisa andar isto para o caminho ser refeito
local REPLAN_EVERY = 0.45
local FAIL_WAIT = 1.2
local SNAP = 9 -- raio de busca do ponto pisável mais próximo do alvo
local CORNER = 1.6 -- corte das quinas, em studs
local TURN_RATE = 5.5 -- rad/s
local CLIMB_RATE = 14 -- studs/s para acompanhar degrau e rampa
local LOOK_AHEAD = 3
local DOOR_REACH = 3.4
local DOOR_PAUSE = 0.45 -- a folha termina de abrir antes de ela passar
local DOOR_TRIES = 3
local DOOR_BAN = 25 -- segundos evitando uma porta que não cedeu
local STUCK_REPLAN = 2.5
local STUCK_MOVE = 8
local DIRECT_RANGE = 45
local DIRECT_EVERY = 0.15
local SAMPLE = 0.9
local UNSEEN_ANGLE, UNSEEN_RANGE = 75, 150

type Crossing = { id: number, s: number }

local Navigator = {} :: any
Navigator.__index = Navigator
Navigator._plans = 0
Navigator.stats = { plans = 0, relocations = 0 }

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- chamado uma vez por ciclo pelo serviço Creatures
function Navigator.newCycle()
	Navigator._plans = 0
end

function Navigator.new(exp: Api.Expedition, creature: Api.Creature, options: { [string]: any }?): any
	local self: any = setmetatable({}, Navigator)
	local config: { [string]: any } = options or {}
	self.exp = exp
	self.creature = creature
	self.force = config.force == true -- força porta trancada ou calçada
	self.forceTime = config.forceTime or 6
	self.at = exp.world:toLocal(creature.position)
	self.heading = Vector3.new(0, 0, -1)
	self.points = nil :: { Vector3 }?
	self.lengths = {} :: { number }
	self.total = 0
	self.s = 0
	self.segment = 1
	self.crossings = {} :: { Crossing }
	self.goal = nil :: Vector3?
	self.speed = 0
	self.nextPlan = 0
	self.pause = 0
	self.forcing = nil :: { id: number, done: boolean, ok: boolean }?
	self.bans = {} :: { [number]: number }
	self.tries = {} :: { [number]: number }
	self.stuck = 0
	self.moved = 0 -- velocidade real do último passo (animação e testes)
	local base = S.Doors:blockedFor(creature.kind)
	self.blocked = function(doorId: number): boolean
		local ban = self.bans[doorId]
		if ban then
			if ban > Workspace:GetServerTimeNow() then
				return true
			end
			self.bans[doorId] = nil
		end
		-- só quem está com pressa força fechadura; na ronda, porta trancada é parede
		if not self.force and not S.Doors:isOpen(doorId) and (S.Doors:isLocked(doorId) or S.Doors:wedged(doorId)) then
			return true
		end
		return base(doorId)
	end
	self:_apply()
	return self
end

function Navigator:_apply()
	local world = self.exp.world
	local position = world:toWorld(self.at)
	local ahead = world:toWorld(self.at + self.heading)
	local creature = self.creature
	creature.position = position
	creature.facing = (ahead - position).Unit
	creature.root.CFrame = CFrame.lookAt(position, ahead)
end

-- corte seco para outro lugar (Observado, Arquivista, forro do Inquilino)
function Navigator:place(position: Vector3, facing: Vector3?)
	self.at = self.exp.world:toLocal(position)
	if facing and flat(facing).Magnitude > 0.01 then
		local origin = self.exp.world:toLocal(position + facing) - self.at
		self.heading = flat(origin).Unit
	end
	self:stop()
	self:_apply()
end

function Navigator:stop()
	self.points = nil
	self.goal = nil
	self.moved = 0
	self.stuck = 0
end

function Navigator:moving(): boolean
	return self.points ~= nil
end

function Navigator:ban(doorId: number, seconds: number?)
	self.bans[doorId] = Workspace:GetServerTimeNow() + (seconds or DOOR_BAN)
end

function Navigator:distanceTo(position: Vector3): number
	local to = self.exp.world:toLocal(position)
	return self.exp.nav:distance(self.at.X, self.at.Z, to.X, to.Z, self.blocked)
end

-- ===== planejamento =====
local function simplify(points: { Vector3 }): { Vector3 }
	local out = { points[1] }
	for index = 2, #points - 1 do
		local previous, here, after = out[#out], points[index], points[index + 1]
		local a, b = flat(here - previous), flat(after - here)
		if a.Magnitude > 0.05 and b.Magnitude > 0.05 and a.Unit:Dot(b.Unit) < 0.9995 then
			table.insert(out, here)
		end
	end
	if #points > 1 then
		table.insert(out, points[#points])
	end
	return out
end

-- arredonda as quinas só onde o corte continua pisável
function Navigator:_round(points: { Vector3 }): { Vector3 }
	local nav = self.exp.nav
	local out = { points[1] }
	for index = 2, #points - 1 do
		local before, here, after = points[index - 1], points[index], points[index + 1]
		local a, b = here - before, after - here
		local cut = math.min(CORNER, a.Magnitude * 0.45, b.Magnitude * 0.45)
		local rounded = false
		if cut > 0.3 then
			local p, q = here - a.Unit * cut, here + b.Unit * cut
			local middle = (p + q) / 2
			local first, last = (p + middle) / 2, (middle + q) / 2
			if nav:walkable(middle.X, middle.Z) and nav:walkable(first.X, first.Z) and nav:walkable(last.X, last.Z) then
				table.insert(out, p)
				table.insert(out, middle:Lerp(here, 0.35))
				table.insert(out, q)
				rounded = true
			end
		end
		if not rounded then
			table.insert(out, here)
		end
	end
	if #points > 1 then
		table.insert(out, points[#points])
	end
	return out
end

-- quais portas esta linha atravessa, em ordem de chegada
function Navigator:_crossings(points: { Vector3 }, lengths: { number }): { Crossing }
	local out: { Crossing } = {}
	for index = 1, #points - 1 do
		local a, b = points[index], points[index + 1]
		local minX, maxX = math.min(a.X, b.X) - 1, math.max(a.X, b.X) + 1
		local minZ, maxZ = math.min(a.Z, b.Z) - 1, math.max(a.Z, b.Z) + 1
		for _, door in self.exp.layout.doors do
			local half = door.width / 2 + 0.6
			local spanX, spanZ = if door.axis == "x" then half else 0, if door.axis == "x" then 0 else half
			if door.x + spanX >= minX and door.x - spanX <= maxX and door.z + spanZ >= minZ and door.z - spanZ <= maxZ then
				local da = if door.axis == "x" then a.Z - door.z else a.X - door.x
				local db = if door.axis == "x" then b.Z - door.z else b.X - door.x
				if (da <= 0 and db > 0) or (da >= 0 and db < 0) then
					local fraction = da / (da - db)
					local along = if door.axis == "x" then a.X + (b.X - a.X) * fraction - door.x else a.Z + (b.Z - a.Z) * fraction - door.z
					if math.abs(along) <= half then
						table.insert(out, { id = door.id, s = lengths[index] + (lengths[index + 1] - lengths[index]) * fraction })
					end
				end
			end
		end
	end
	table.sort(out, function(p, q)
		return p.s < q.s
	end)
	return out
end

function Navigator:_follow(points: { Vector3 })
	local lengths = { 0 }
	for index = 2, #points do
		lengths[index] = lengths[index - 1] + flat(points[index] - points[index - 1]).Magnitude
	end
	self.points = points
	self.lengths = lengths
	self.total = lengths[#lengths]
	self.s = 0
	self.segment = 1
	self.crossings = self:_crossings(points, lengths)
end

function Navigator:plan(target: Vector3): boolean
	Navigator._plans += 1
	Navigator.stats.plans += 1
	local nav = self.exp.nav
	local clock = Workspace:GetServerTimeNow()
	self.nextPlan = clock + REPLAN_EVERY
	local to = self.exp.world:toLocal(target)
	local gx, gz = to.X, to.Z
	if not nav:walkable(gx, gz) then
		local x, z = nav:nearestWalkable(gx, gz, SNAP)
		if not x or not z then
			self.nextPlan = clock + FAIL_WAIT
			return false
		end
		gx, gz = x, z
	end
	local sx, sz = self.at.X, self.at.Z
	if not nav:walkable(sx, sz) then
		local x, z = nav:nearestWalkable(sx, sz, SNAP)
		if x and z then
			sx, sz = x, z
		end
	end
	local path = nav:path(sx, sz, gx, gz, self.blocked)
	if not path or #path == 0 then
		self.nextPlan = clock + FAIL_WAIT
		return false
	end
	local start = Vector3.new(self.at.X, path[1].Y, self.at.Z)
	if flat(path[1] - start).Magnitude > 0.05 then
		table.insert(path, 1, start)
	end
	if #path < 2 then
		table.insert(path, Vector3.new(gx, path[1].Y, gz))
	end
	self:_follow(self:_round(simplify(path)))
	self.goal = target
	return true
end

-- Ir até um ponto. Devolve false se não há rota (o cérebro escolhe outra coisa).
function Navigator:go(target: Vector3, speed: number): boolean
	self.speed = speed
	local goal = self.goal
	if self.points and goal and flat(goal - target).Magnitude < REPLAN_MOVE then
		return true
	end
	if Workspace:GetServerTimeNow() < self.nextPlan or Navigator._plans >= PLANS_PER_CYCLE then
		return self.points ~= nil or self.goal == nil
	end
	return self:plan(target)
end

function Navigator:_straight(to: Vector3): boolean
	local nav = self.exp.nav
	local delta = flat(to - self.at)
	local distance = delta.Magnitude
	local steps = math.max(1, math.ceil(distance / SAMPLE))
	for index = 1, steps do
		local point = self.at + delta * (index / steps)
		if not nav:walkable(point.X, point.Z) then
			return false
		end
	end
	return nav:sees(self.at.X, self.at.Z, to.X, to.Z, S.Doors:closedForSight())
end

-- Perseguição: em linha limpa vai reto (sem planejar); com obstáculo, usa a malha.
function Navigator:chase(target: Vector3, speed: number): boolean
	self.speed = speed
	local clock = Workspace:GetServerTimeNow()
	if clock < (self.nextDirect or 0) then
		return self.points ~= nil
	end
	self.nextDirect = clock + DIRECT_EVERY
	local to = self.exp.world:toLocal(target)
	local distance = flat(to - self.at).Magnitude
	if distance > 0.3 and distance < DIRECT_RANGE and self:_straight(to) then
		self:_follow({ self.at, Vector3.new(to.X, self.at.Y, to.Z) })
		self.goal = target
		return true
	end
	return self:go(target, speed)
end

-- ===== portas =====
function Navigator:_door(crossing: Crossing): string
	local id = crossing.id
	local forcing = self.forcing
	if forcing and forcing.id == id then
		if not forcing.done then
			return "forcing"
		end
		self.forcing = nil
		if forcing.ok then
			self.pause = DOOR_PAUSE
			return "door"
		end
		return self:_giveUp(id)
	end
	if S.Doors:open(id) then
		self.tries[id] = (self.tries[id] or 0) + 1
		if self.tries[id] > DOOR_TRIES then
			return self:_giveUp(id)
		end
		self.pause = DOOR_PAUSE
		return "door"
	end
	if not self.force then
		return self:_giveUp(id)
	end
	local job = { id = id, done = false, ok = false }
	self.forcing = job
	self.creature.trove:spawn(function()
		local ok, yielded = pcall(function()
			return S.Doors:force(id, self.forceTime)
		end)
		job.ok = ok and yielded == true
		job.done = true
	end)
	return "forcing"
end

function Navigator:_giveUp(doorId: number): string
	self:ban(doorId)
	self.tries[doorId] = nil
	local goal = self.goal
	self.points = nil
	if goal and self:plan(goal) then
		return "door"
	end
	self.goal = nil
	return "blocked"
end

-- ===== passo =====
function Navigator:turn(direction: Vector3, dt: number, rate: number?)
	local wanted = flat(direction)
	if wanted.Magnitude < 0.01 then
		return
	end
	wanted = wanted.Unit
	local heading = self.heading
	local angle = math.acos(math.clamp(heading:Dot(wanted), -1, 1))
	if angle < 0.01 then
		self.heading = wanted
		return
	end
	local side = heading.X * wanted.Z - heading.Z * wanted.X
	local step = math.min(angle, (rate or TURN_RATE) * dt) * (if side >= 0 then 1 else -1)
	local c, s = math.cos(step), math.sin(step)
	self.heading = Vector3.new(heading.X * c - heading.Z * s, 0, heading.X * s + heading.Z * c).Unit
end

function Navigator:face(position: Vector3, dt: number, rate: number?)
	self:turn(self.exp.world:toLocal(position) - self.at, dt, rate)
	self:_apply()
end

function Navigator:_pointAt(s: number): Vector3
	local points, lengths = self.points, self.lengths
	local segment = self.segment
	while segment < #points - 1 and lengths[segment + 1] < s do
		segment += 1
	end
	local span = lengths[segment + 1] - lengths[segment]
	local fraction = if span > 0 then math.clamp((s - lengths[segment]) / span, 0, 1) else 1
	return points[segment]:Lerp(points[segment + 1], fraction)
end

-- "idle" parado | "moving" | "arrived" | "door" abrindo | "forcing" | "blocked" sem rota
function Navigator:step(dt: number): string
	self.moved = 0
	if not self.points then
		return "idle"
	end
	if self.pause > 0 then
		self.pause -= dt
		return "door"
	end
	local stop = self.total
	local crossing = self.crossings[1]
	while crossing and crossing.s < self.s - 0.2 do
		self.tries[crossing.id] = nil
		table.remove(self.crossings, 1)
		crossing = self.crossings[1]
	end
	if crossing and crossing.s - self.s <= DOOR_REACH then
		local door = self.exp.layout.doors[crossing.id]
		if door.kind ~= "open" and not S.Doors:isOpen(crossing.id) then
			local result = self:_door(crossing)
			if result == "forcing" then
				self.stuck = 0
			else
				self:_checkStuck(dt)
			end
			return result
		end
	end

	-- curva fechada = passo mais curto: nada desliza de lado
	local ahead = self:_pointAt(math.min(self.total, self.s + LOOK_AHEAD)) - self.at
	self:turn(ahead, dt)
	local alignment = if flat(ahead).Magnitude > 0.05 then self.heading:Dot(flat(ahead).Unit) else 1
	local pace = self.speed * math.clamp(0.5 + 0.5 * alignment, 0.25, 1)
	local before = self.s
	self.s = math.min(stop, self.s + pace * dt)
	while self.segment < #self.points - 1 and self.lengths[self.segment + 1] <= self.s do
		self.segment += 1
	end
	local point = self:_pointAt(self.s)
	local floor = self.exp.nav:floorAt(point.X, point.Z)
	local climb = math.clamp(floor - self.at.Y, -CLIMB_RATE * dt, CLIMB_RATE * dt)
	self.at = Vector3.new(point.X, self.at.Y + climb, point.Z)
	self.moved = if dt > 0 then (self.s - before) / dt else 0
	self:_apply()
	if self.s >= stop - 0.01 then
		self.points = nil
		self.goal = nil
		self.stuck = 0
		return "arrived"
	end
	if self.moved > self.speed * 0.1 then
		self.stuck = 0
	else
		self:_checkStuck(dt)
	end
	return "moving"
end

function Navigator:_checkStuck(dt: number)
	local before = self.stuck
	self.stuck += dt
	if before < STUCK_REPLAN and self.stuck >= STUCK_REPLAN then
		local crossing = self.crossings[1]
		if crossing then
			self:ban(crossing.id)
		end
		local goal = self.goal
		if goal and not self:plan(goal) then
			self.points = nil
		end
	elseif self.stuck >= STUCK_MOVE then
		self:relocate()
	end
end

-- Último recurso: some de onde ninguém vê e reaparece onde ninguém vê, numa sala vizinha.
function Navigator:relocate(): boolean
	local exp = self.exp
	if #S.Crew:anyoneSees(self.creature.position, UNSEEN_ANGLE, UNSEEN_RANGE) > 0 then
		return false
	end
	local here = exp.nav:roomAt(self.at.X, self.at.Z)
	local rooms = {}
	if here ~= 0 then
		table.insert(rooms, here)
		for _, doorId in exp.nav:doorsOf(here) do
			local door = exp.layout.doors[doorId]
			table.insert(rooms, if door.a == here then door.b else door.a)
		end
	else
		table.insert(rooms, exp.layout.entranceRoomId)
	end
	for _ = 1, 10 do
		local x, z = exp.nav:randomPoint(exp.rng:pick(rooms), exp.rng)
		local place = exp.world:toWorld(Vector3.new(x, exp.nav:floorAt(x, z), z))
		if #S.Crew:anyoneSees(place, UNSEEN_ANGLE, UNSEEN_RANGE) == 0 then
			Navigator.stats.relocations += 1
			table.clear(self.bans)
			self:place(place)
			return true
		end
	end
	return false
end

-- Pontos do mundo de uma rota, para a cinemática (maca, passeio de mãos dadas).
function Navigator.route(exp: Api.Expedition, from: Vector3, to: Vector3, blocked: ((number) -> boolean)?): { Vector3 }?
	local a, b = exp.world:toLocal(from), exp.world:toLocal(to)
	local nav = exp.nav
	local ax, az = nav:nearestWalkable(a.X, a.Z, SNAP)
	local bx, bz = nav:nearestWalkable(b.X, b.Z, SNAP)
	if not ax or not az or not bx or not bz then
		return nil
	end
	local path = nav:path(ax, az, bx, bz, blocked)
	if not path or #path == 0 then
		return nil
	end
	local out = {}
	for _, point in simplify(path) do
		table.insert(out, exp.world:toWorld(point))
	end
	return out
end

-- posição ao longo de uma rota do mundo depois de andar `distance` studs
function Navigator.along(route: { Vector3 }, distance: number): (Vector3, Vector3, boolean)
	local left = distance
	for index = 1, #route - 1 do
		local delta = route[index + 1] - route[index]
		local length = delta.Magnitude
		if left <= length then
			local direction = if length > 0 then delta.Unit else Vector3.new(0, 0, -1)
			return route[index] + direction * left, direction, false
		end
		left -= length
	end
	local last = route[#route]
	local before = route[#route - 1] or last
	local direction = if (last - before).Magnitude > 0.01 then (last - before).Unit else Vector3.new(0, 0, -1)
	return last, direction, true
end

Navigator.TILE = Balance.TILE

return Navigator
