--!strict
--[[
	Plantonista — preenche o posto vago. Faz ronda por itinerário, confere salas e esconderijos, apaga a luz de quem não está.
	Não caça: interna. Só corre atrás de quem corre, e respeita crachá.
	Memória: sala onde já achou gente entra na ronda; esconderijo em que viu alguém entrar é conferido.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Api = require(script.Parent.Parent.Parent.Api)
local S = require(script.Parent.Parent.Parent.Services)
local Sfx = require(script.Parent.Parent.Parent.Sfx)
local Anchor = require(script.Parent.Parent.Anchor)
local Brain = require(script.Parent.Parent.Brain)
local Navigator = require(script.Parent.Parent.Navigator)

local Plantonista = Brain.extend("plantonista")
Plantonista.start = "round"
Plantonista.busy = { chase = true, carry = true, admit = true, capture = true }
Plantonista.danger = {
	round = { 0.4, 55 },
	inspect = { 0.4, 45 },
	investigate = { 0.65, 60 },
	chase = { 1, 80 },
	force = { 0.9, 60 },
	badge = { 0.6, 30 },
	carry = { 0.7, 50 },
}
Plantonista.navOptions = { force = false, forceTime = 6 }
Plantonista.on = {}
Plantonista.states = {}

local LOOK_EVERY = 0.25
local TOO_CLOSE = 11 -- mesmo andando, a esta distância ele atende
local ALERT_TIME = 1.5 -- aviso obrigatório antes de investir
local RUNNING = 12.5 -- studs/s
local ITINERARY = 7
local HEARD = 9 -- ruído percebido que o faz desviar da ronda
local WITNESS = 1.6 -- viu há menos que isto: sabe em que armário a pessoa entrou
local BADGE_PEACE = 22
local SPARE_AFTER = 18
local BED_MIN = 22 -- não interna no leito ao lado de onde pegou
local ADMIT_TIME = 3

function Plantonista:setup()
	self.nextLook = 0
	self.stop = 0
	self.known = {} :: { [number]: number } -- sala -> quantas pessoas já achou nela
	self.itinerary = {}
	self:_plan()
end

-- ronda: leitos, salas conhecidas e o resto sorteado, na ordem de quem anda pouco
function Plantonista:_plan()
	local rooms, chosen = {}, {}
	local layout = self.exp.layout
	local function add(id: number)
		if not chosen[id] and layout.rooms[id].kind == "room" and #rooms < ITINERARY then
			chosen[id] = true
			table.insert(rooms, id)
		end
	end
	for id in self.known do
		add(id)
	end
	local beds = Brain.spotsIn(self.exp, "bed")
	if #beds > 0 then
		add(self.rng:pick(beds).roomId)
	end
	-- a ronda passa por onde há gente: visita uma sala perto de alguém
	local near = self:nearestPrey(math.huge)
	if near then
		for _, doorId in self.exp.nav:doorsOf(near.roomId) do
			local door = layout.doors[doorId]
			add(if door.a == near.roomId then door.b else door.a)
		end
	end
	for _ = 1, 30 do
		add(self.rng:int(1, #layout.rooms))
	end
	local ordered, at = {}, self.c.position
	while #rooms > 0 do
		local best, bestDistance = 1, math.huge
		for index, id in rooms do
			local distance = (self:roomCenter(id) - at).Magnitude
			if distance < bestDistance then
				best, bestDistance = index, distance
			end
		end
		at = self:roomCenter(rooms[best])
		table.insert(ordered, table.remove(rooms, best))
	end
	self.itinerary, self.stop = ordered, 1
end

function Plantonista:_notices(member: Api.CrewMember): boolean
	if (member.player:GetAttribute("HeldBy") or "") ~= "" then
		return false -- horário de visita: o paciente está acompanhado
	end
	local running = member.speed > RUNNING
	return self:sees(member, if running then self.p.sightRange else TOO_CLOSE, self.p.sightAngle)
end

function Plantonista:sense(dt: number)
	self.nextLook -= dt
	if self.nextLook > 0 then
		return
	end
	self.nextLook = LOOK_EVERY
	local state = self.c.state
	if state == "capture" or state == "carry" or state == "admit" or state == "badge" or state == "leave" or state == "spawn" then
		return
	end
	for _, member in self:prey() do
		if self:_notices(member) then
			local entry = self:about(member.player)
			entry.seenAt, entry.last = Brain.now(), member.position
			if S.Equipment:showingBadge(member.player) then
				self:_respect(member)
				return
			end
			if state ~= "chase" and state ~= "alert" and self:grant(member.player) then
				-- nunca agarra de surpresa: primeiro para, vira e balança as chaves. É a hora de se afastar andando
				self:target(member.player)
				self.nav:stop()
				self:set("alert")
				self:say("plantonista_chaves")
				return
			end
		end
	end
end

function Plantonista:_respect(member: Api.CrewMember)
	self.nav:stop()
	self:target(member.player)
	self:spare(member.player, BADGE_PEACE)
	self:escaped(member.player)
	self:set("badge")
	self:say("plantonista_anota")
end

function Plantonista:hear(noise: any)
	local state = self.c.state
	if state ~= "round" and state ~= "inspect" and state ~= "investigate" then
		return
	end
	if noise.kind == "step" and noise.loudness < 20 then
		return
	end
	local volume = self:loudness(noise)
	if volume < HEARD or (state == "investigate" and volume < (self.interest or 0)) then
		return
	end
	local place = self:walkableNear(noise.position, 10)
	if place then
		self.interest = volume
		self.lead = place
		self.nav:stop()
		self:set("investigate")
		self:say("plantonista_chaves", { volume = 0.7 })
	end
end

Plantonista.states.round = function(self: any, dt: number)
	local roomId = self.itinerary[self.stop]
	if not roomId then
		self:_plan()
		return
	end
	if not self.nav:go(self:roomCenter(roomId), self.def.walk) then
		self.stop += 1
		return
	end
	local result = self.nav:step(dt)
	if result == "arrived" then
		self:set("inspect")
		self:say("plantonista_anota", { volume = 0.5 })
	elseif result == "blocked" then
		self.stop += 1
	end
end

-- confere a sala: prancheta, luz, armários
Plantonista.states.inspect = function(self: any, _dt: number)
	if self.t < self.p.inspectTime then
		return
	end
	local here = self:roomOf(self.c.position)
	if here > 0 then
		for _, member in self:prey() do
			local spotId = S.Crew:hidden(member.player)
			local spot = spotId and self.exp.layout.spots[spotId]
			if spot and spot.roomId == here then
				local entry = self:about(member.player)
				local chance = if entry.watched == spotId then self.p.hideCheckSeen else self.p.hideCheckChance
				if (self.known[here] or 0) > 0 then
					chance += 0.15 -- já achou gente aqui
				end
				entry.watched = nil
				if self.rng:chance(chance) then
					self.known[here] = (self.known[here] or 0) + 1
					self:_admit(member)
					return
				end
				self:escaped(member.player)
			end
		end
		if self.rng:chance(self.p.lightsOffChance) and self.exp.layout.rooms[here].kind == "room" then
			S.Power:setRoom(here, false)
		end
	end
	self.stop += 1
	self:set("round")
end

Plantonista.states.investigate = function(self: any, dt: number)
	if not self.lead or not self.nav:go(self.lead, self.def.walk * 1.35) then
		self.interest = 0
		self:set("round")
		return
	end
	local result = self.nav:step(dt)
	if result == "arrived" or result == "blocked" or self.t > 25 then
		self.interest = 0
		self:set("inspect")
	end
end

Plantonista.states.alert = function(self: any, dt: number)
	local member = if self.aim then S.Crew:member(self.aim) else nil
	if not member or not self:reachable(self.aim) then
		self:target(nil)
		self:set("round")
		return
	end
	self.nav:face(member.position, dt)
	if self.t < ALERT_TIME then
		return
	end
	local entry = self:about(self.aim)
	if S.Crew:hidden(self.aim) then
		self.lead = entry.last
		self:target(nil)
		self:set("investigate")
	elseif member.speed > RUNNING or (self:distance(member) <= TOO_CLOSE + 1 and self:clear(self.c.position, member.position)) then
		entry.seenAt, entry.last = Brain.now(), member.position
		self.nav.force = true
		self:set("chase")
		self:say("plantonista_investe")
	else
		-- afastou-se sem correr: comportamento exemplar
		self:spare(self.aim, SPARE_AFTER)
		self:escaped(self.aim)
		self:target(nil)
		self:set("round")
	end
end

Plantonista.states.chase = function(self: any, dt: number)
	local player = self.aim
	local member = if player then S.Crew:member(player) else nil
	local entry = if player then self:about(player) else nil
	local function lose()
		self.nav.force = false
		self.nav:stop()
		self.lead = entry and entry.last
		self:target(nil)
		self:set("investigate")
	end
	if not member or not self:reachable(player) then
		lose()
		return
	end
	local clock = Brain.now()
	if not S.Crew:hidden(player) and self:sees(member, self.p.sightRange, 100) then
		entry.seenAt, entry.last = clock, member.position
		if S.Equipment:showingBadge(player) then
			self.nav.force = false
			self:_respect(member)
			return
		end
	end
	if clock - (entry.seenAt or 0) > self.p.loseTime then
		self:spare(player, SPARE_AFTER)
		self:escaped(player)
		lose()
		return
	end
	if not S.Crew:hidden(player) and self:distance(member) <= self.p.grabRange and self:clear(self.c.position, member.position) then
		self.nav.force = false
		self.known[member.roomId] = (self.known[member.roomId] or 0) + 1
		self:_admit(member)
		return
	end
	if not self.nav:chase(entry.last, self.def.chase) and self.t > 2 then
		lose()
		return
	end
	local result = self.nav:step(dt)
	if result == "arrived" and (entry.last - self.c.position).Magnitude < 4 and S.Crew:hidden(player) then
		lose()
	end
end

Plantonista.states.badge = function(self: any, dt: number)
	local member = if self.aim then S.Crew:member(self.aim) else nil
	if member then
		self.nav:face(member.position, dt)
	end
	if self.t >= self.p.badgeTime then
		self:target(nil)
		self.stop += 1
		self:set("round")
	end
end

function Plantonista.on.hid(self: any, data: any)
	local entry = self:about(data.player)
	if Brain.now() - (entry.seenAt or -100) < WITNESS then
		entry.watched = data.spotId
	end
end

function Plantonista.on.extraction(self: any, data: any)
	if self.c.state == "round" or self.c.state == "inspect" then
		self.lead = self:walkableNear(self:roomCenter(data.roomId), 12)
		self:set("investigate")
	end
end

-- ===== captura: "Internação" =====
function Plantonista:_bed(from: Vector3): (any, { Vector3 }?)
	local best, bestRoute, bestScore = nil, nil :: { Vector3 }?, -math.huge
	for _, spot in Brain.spotsIn(self.exp, "bed") do
		if self.exp.layout.rooms[spot.roomId].kind == "room" then
			local at = self.exp.world:spotCFrame(spot.id)
			local distance = (at.Position - from).Magnitude
			local crowd = 0
			for _, member in S.Crew:active() do
				crowd += if member.roomId == spot.roomId then 40 else 0
			end
			local score = -math.abs(distance - 70) - crowd - (if distance < BED_MIN then 60 else 0)
			if score > bestScore then
				local route = Navigator.route(self.exp, from, at.Position, self.nav.blocked)
				if route then
					best, bestRoute, bestScore = spot, route, score
				end
			end
		end
	end
	return best, bestRoute
end

function Plantonista:_admit(member: Api.CrewMember)
	local ground = self:ground(member.position)
	local toward = Brain.flat(self.c.position - ground)
	local look = if toward.Magnitude > 0.1 then toward.Unit else -self.c.facing
	local spot, route = self:_bed(ground)
	local bed = if spot then self.exp.world:spotCFrame(spot.id) else CFrame.lookAt(ground, ground + look)
	self:capture(member, {
		cframe = CFrame.lookAt(ground, ground + look),
		grabData = { route = route or { ground }, speed = self.p.gurneySpeed, bed = bed },
		onHold = function(state: any)
			self:_carry(state, route, bed)
		end,
		onEnd = function(state: any, outcome: string)
			if self.c.alive then
				if outcome == "death" then
					self:say("plantonista_alta")
				end
				if self.c.state == "carry" or self.c.state == "admit" or self.c.state == "capture" then
					self:target(nil)
					self:set("round")
				end
			end
			self:spare(state.player, SPARE_AFTER)
		end,
	})
end

function Plantonista:_carry(state: any, route: { Vector3 }?, bed: CFrame)
	if not route or #route < 2 then
		self:_strap(state, bed)
		self:set("round")
		return
	end
	local length = 0
	for index = 2, #route do
		length += (route[index] - route[index - 1]).Magnitude
	end
	-- o caminho até o leito não gasta o tempo de resgate
	state.deadline += length / self.p.gurneySpeed
	self.ride = { state = state, route = route, bed = bed, s = 0 }
	S.Capture:hold(state.player, CFrame.new(route[1]) * state.cframe.Rotation, state.eventData)
	self:set("carry")
end

Plantonista.states.carry = function(self: any, dt: number)
	local ride = self.ride
	if not ride or S.Capture:of(ride.state.player) ~= ride.state then
		self.ride = nil
		self:set("round")
		return
	end
	ride.s += self.p.gurneySpeed * dt
	local at, direction, finished = Navigator.along(ride.route, ride.s)
	local flatDirection = Brain.flat(direction)
	local look = if flatDirection.Magnitude > 0.01 then flatDirection.Unit else self.c.facing
	local door = S.Doors:near(at + look * 3, 3)
	if door and not S.Doors:isOpen(door) then
		S.Doors:open(door)
	end
	-- ele empurra por trás; a vítima vai deitada à frente
	(S.Capture :: any):carry(ride.state.player, CFrame.lookAt(at, at + look))
	self.nav:place(at - look * 4.6, look)
	if finished then
		self.ride = nil
		self.nav:place(self:walkableNear(at, 8) or at, look)
		self:_strap(ride.state, ride.bed)
		self:set("admit")
		self:say("plantonista_correia")
	end
end

Plantonista.states.admit = function(self: any, _dt: number)
	if self.t >= ADMIT_TIME then
		self:target(nil)
		self:_plan()
		self:set("round")
	end
end

-- duas correias: uma pessoa faz as duas, duas pessoas fazem ao mesmo tempo
function Plantonista:_strap(state: any, bed: CFrame)
	S.Capture:hold(state.player, bed, { bed = bed })
	state.data.straps = 2
	for index, along in { -1.7, 1.7 } do
		local handle: Api.InteractHandle
		handle = Anchor.add(state, (bed * CFrame.new(0, 0.8, along)).Position, {
			action = "SOLTAR CORREIA",
			freeHands = true,
			object = if index == 1 then "dos ombros" else "das pernas",
			hold = self.p.strapTime,
			holdFor = self:rescueTime(self.p.strapTime),
			distance = 8,
			run = function(player: Player)
				if state.phase ~= "hold" then
					return
				end
				handle:setEnabled(false)
				state.helpers[player] = true
				state.data.straps -= 1
				Sfx.at("plantonista_correia", bed.Position)
				if state.data.straps <= 0 then
					local by = {}
					for helper in state.helpers do
						table.insert(by, helper)
					end
					S.Capture:rescue(state.player, by)
				end
			end,
		})
	end
end

return Plantonista
