--!strict
--[[
	Observado — preenche o olhar. Só cresce enquanto alguém o encara; muda de lugar no instante em que ninguém está vendo.
	Memória: prefere reaparecer na frente de quem mais o encarou.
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

local Observado = Brain.extend("observado")
Observado.start = "hidden"
Observado.busy = { rush = true, capture = true }
Observado.danger = { pose = { 0.55, 90 }, closer = { 0.75, 80 }, rush = { 1, 60 }, capture = { 1, 60 } }
Observado.on = {}
Observado.states = {}

local FULL = 100
local BLINK = 0.2 -- ninguém olhando por este tempo = pode mudar de lugar
local FIRST_WAIT = 4
local HIDE_WAIT = { 6, 14 }
local MIN_PLACE, MAX_PLACE = 34, 115
local RUSH_GRAB = 4.5
local RUSH_LIMIT = 3.5
local AFTER_CAPTURE = 25
local FLARE_REACH, FLARE_GAIN = 28, 22
local FLASH_REACH, FLASH_COS = 70, 0.35
local WALL_INSET = 0.7

function Observado:setup()
	self.exposure = 0
	self.unseenFor = 0
	self.quarter = 0
	self.wait = FIRST_WAIT
	self.c.data.exposure = 0
end

function Observado:_watchers(): { Player }
	local out = {}
	for _, player in S.Crew:anyoneSees(self.c.position + Vector3.new(0, 5, 0), self.p.viewAngle, self.p.viewRange) do
		if not S.Capture:of(player) and not S.Inventory:hasEffect(player, "unseen") and not S.Crew:hidden(player) then
			table.insert(out, player)
		end
	end
	return out
end

function Observado:sense(dt: number)
	local state = self.c.state
	if state ~= "pose" and state ~= "closer" then
		return
	end
	local watchers = self:_watchers()
	if #watchers > 0 then
		self.unseenFor = 0
		self.exposure = math.min(FULL, self.exposure + self.p.fillPerObserver * #watchers * dt)
		for _, player in watchers do
			local entry = self:about(player)
			entry.gaze = (entry.gaze or 0) + dt
		end
	else
		self.unseenFor += dt
		self.exposure = math.max(self.quarter * FULL / self.p.steps * 0.5, self.exposure - self.p.decay * dt)
	end
	self.c.root:SetAttribute("Data", math.round(self.exposure))
	-- quem mais o encarou é quem interessa
	local best, most = nil, -1
	for _, member in self:prey() do
		local value = (self:about(member.player).gaze or 0) - self:distance(member) / 100
		if value > most then
			best, most = member, value
		end
	end
	self:target(if best then best.player else nil)
end

-- lugar de onde alguém pode vir a olhar, mas ninguém está olhando agora
function Observado:_choose(member: Api.CrewMember, near: number, far: number): (Vector3?, Vector3?)
	local best: Vector3?, bestScore = nil, -math.huge
	for _, kind in { "vantage", "ambush" } do
		for _, spot in Brain.spotsIn(self.exp, kind) do
			if self.exp.layout.rooms[spot.roomId].kind ~= "secret" then
				local at = self.exp.world:spotCFrame(spot.id).Position
				local distance = Brain.flat(at - member.position).Magnitude
				if distance >= near and distance <= far and self:unseen(at) then
					local ahead = Brain.flat(member.look):Dot(Brain.flat(at - member.position).Unit)
					local score = ahead * 14 - math.abs(distance - (near + far) / 2) * 0.2 + self.rng:range(0, 8)
					score += if self:clear(member.position, at) then 25 else 0
					score += if kind == "vantage" then 6 else 0
					if score > bestScore then
						best, bestScore = at, score
					end
				end
			end
		end
	end
	return best, if best then member.position - best else nil
end

function Observado:_vanish(state: string, seconds: number)
	self.wait = seconds
	self.exposure, self.quarter, self.unseenFor = 0, 0, 0
	self.c.root:SetAttribute("Data", 0)
	self:set(state)
end

Observado.states.hidden = function(self: any, _dt: number)
	if self.t < self.wait then
		return
	end
	local best, most = nil, -math.huge
	for _, member in self:prey() do
		local value = (self:about(member.player).gaze or 0) + self.rng:range(0, 4)
		if value > most then
			best, most = member, value
		end
	end
	if best then
		local at, facing = self:_choose(best, MIN_PLACE, MAX_PLACE)
		if at then
			self.nav:place(at, facing)
			self.exposure, self.quarter, self.unseenFor = 0, 0, 0
			self:set("pose")
			self:say("observado_obturador", { volume = 0.35, range = 60 })
			return
		end
	end
	self.wait = self.t + 3
end
Observado.states.burned = function(self: any, dt: number)
	Observado.states.hidden(self, dt)
end

-- um corte: some daqui e está mais perto, sempre na linha de quem olhava
function Observado:_cut(): boolean
	local member = if self.aim then S.Crew:member(self.aim) else nil
	if not member then
		return false
	end
	local delta = Brain.flat(self.c.position - member.position)
	local wanted = math.max(self.p.minDistance, delta.Magnitude * (1 - 1 / self.p.steps))
	if delta.Magnitude < 1 then
		return false
	end
	for _, turn in { 0, 12, -12, 26, -26 } do
		local direction = CFrame.Angles(0, math.rad(turn), 0):VectorToWorldSpace(delta.Unit)
		local place = self:walkableNear(member.position + direction * wanted, 5)
		if place and self:unseen(place) and self:clear(member.position, place) then
			self.nav:place(place, member.position - place)
			self:say("observado_obturador")
			return true
		end
	end
	return false
end

local function stare(self: any, _dt: number)
	local member = if self.aim then S.Crew:member(self.aim) else nil
	if member and self.unseenFor > 0 then
		self.nav:place(self.c.position, member.position - self.c.position)
	end
	if self.exposure >= FULL and member and self:reachable(member.player) and self:grant(member.player) then
		if self:distance(member) <= self.p.rushRange and self:clear(self.c.position, member.position) then
			self:set("rush")
			self:say("observado_investida")
			return
		end
	end
	local quarter = math.min(self.p.steps - 1, math.floor(self.exposure / (FULL / self.p.steps)))
	if quarter > self.quarter and self.unseenFor >= BLINK then
		if self:_cut() then
			self.quarter = quarter
			self:set(if quarter >= 2 then "closer" else "pose")
		end
	end
	if self.unseenFor > self.p.relocateUnseen then
		-- perdeu a plateia: quem passou sem encarar escapou dele
		for _, other in self:prey() do
			if (self:about(other.player).gaze or 0) > 1 and self:distance(other) < 60 then
				self:escaped(other.player)
			end
		end
		self:_vanish("hidden", self.rng:range(HIDE_WAIT[1], HIDE_WAIT[2]))
	end
end
Observado.states.pose = stare
Observado.states.closer = stare

Observado.states.rush = function(self: any, dt: number)
	local member = if self.aim then S.Crew:member(self.aim) else nil
	if not member or not self:reachable(member.player) or self.t > RUSH_LIMIT then
		self:_vanish("hidden", HIDE_WAIT[2])
		return
	end
	if self:distance(member) <= RUSH_GRAB then
		self:_develop(member)
		return
	end
	self.nav:chase(member.position, self.def.chase)
	self.nav:step(dt)
end

function Observado.on.flash(self: any, data: any)
	local state = self.c.state
	if state == "hidden" or state == "burned" or state == "capture" or state == "spawn" then
		return
	end
	local delta = self.c.position - data.position
	if
		delta.Magnitude < FLASH_REACH and (delta.Magnitude < 6 or Brain.flat(delta).Unit:Dot(Brain.flat(data.direction).Unit) > FLASH_COS)
	then
		if self:clear(data.position, self.c.position) then
			self:say("observado_queima")
			self:escaped(data.player)
			self:_vanish("burned", self.p.flashBanish)
		end
	end
end
function Observado.on.flare(self: any, data: any)
	if (self.c.state == "pose" or self.c.state == "closer") and (data.position - self.c.position).Magnitude < FLARE_REACH then
		self.exposure = math.min(FULL, self.exposure + FLARE_GAIN)
	end
end

-- ===== captura: "Revelação" =====
-- parede mais próxima da vítima, longe de vão de porta; a imagem olha para dentro da sala
function Observado:_wall(member: Api.CrewMember): CFrame
	local exp = self.exp
	local at = exp.world:toLocal(member.position)
	local room = exp.layout.rooms[math.max(1, exp.nav:roomAt(at.X, at.Z))]
	local tile = Navigator.TILE
	local x0, x1, z0, z1 =
		(room.rect.x0 - 1) * tile + WALL_INSET,
		room.rect.x1 * tile - WALL_INSET,
		(room.rect.z0 - 1) * tile + WALL_INSET,
		room.rect.z1 * tile - WALL_INSET
	local best, bestScore = nil :: { any }?, math.huge
	for _, side in
		{
			{ x0, nil, Vector3.new(1, 0, 0) },
			{ x1, nil, Vector3.new(-1, 0, 0) },
			{ nil, z0, Vector3.new(0, 0, 1) },
			{ nil, z1, Vector3.new(0, 0, -1) },
		} :: { any }
	do
		for _, slide in { 0, 4, -4, 8, -8 } do
			local x = side[1] or math.clamp(at.X + slide, x0 + 1.5, x1 - 1.5)
			local z = side[2] or math.clamp(at.Z + slide, z0 + 1.5, z1 - 1.5)
			local score = math.abs(x - at.X) + math.abs(z - at.Z)
			for _, doorId in room.doors do
				local door = exp.layout.doors[doorId]
				if math.abs(door.x - x) + math.abs(door.z - z) < door.width / 2 + 2.5 then
					score += 100
				end
			end
			if not exp.nav:nearestWalkable(x, z, 5) then
				score += 40
			end
			if score < bestScore then
				best, bestScore = { Vector3.new(x, exp.nav:floorAt(at.X, at.Z), z), side[3] }, score
			end
		end
	end
	local found = best :: { any }
	local position = exp.world:toWorld(found[1])
	return CFrame.lookAt(position, exp.world:toWorld(found[1] + found[2]))
end

function Observado:_develop(member: Api.CrewMember)
	local ground = self:ground(member.position)
	local wall = self:_wall(member)
	local look = Brain.flat(self.c.position - ground)
	self:capture(member, {
		cframe = CFrame.lookAt(ground, ground + (if look.Magnitude > 0.1 then look.Unit else -self.c.facing)),
		grabData = { wall = wall },
		onHold = function(state: any)
			S.Capture:hold(state.player, wall, { wall = wall })
			Anchor.add(state, (wall * CFrame.new(0, 3.2, -0.6)).Position, {
				action = "PUXAR PARA FORA",
				freeHands = true,
				object = "a pessoa na fotografia",
				hold = self.p.pullTime,
				holdFor = self:rescueTime(self.p.pullTime),
				distance = 9,
				can = function(): (boolean, string?)
					if S.Equipment:lightsNear(wall.Position, self.p.darkRadius) > 0 then
						return false, "A imagem é sensível à luz. Apaguem as lanternas."
					end
					return true
				end,
				run = function(player: Player)
					S.Capture:rescue(state.player, { player })
				end,
			})
			if self.c.alive then
				self:_vanish("hidden", AFTER_CAPTURE)
			end
		end,
		onEnd = function(_state: any, outcome: string)
			if outcome == "death" then
				Sfx.at("observado_queima", wall.Position)
			end
			if self.c.alive and self.c.state == "capture" then
				self:_vanish("hidden", AFTER_CAPTURE)
			end
		end,
	})
end

return Observado
