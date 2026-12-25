--!strict
--[[
	Surdina — preenche o silêncio. Não vê ninguém: escuta. Escolhe quem está quieto há mais tempo e recua de quem faz barulho.
	Adaptação: do terceiro metrônomo em diante ela não foge mais; dá a volta, fica no limite do tique-taque e espera a corda acabar.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Api = require(script.Parent.Parent.Parent.Api)
local S = require(script.Parent.Parent.Parent.Services)
local Sfx = require(script.Parent.Parent.Parent.Sfx)
local Brain = require(script.Parent.Parent.Brain)

local Surdina = Brain.extend("surdina")
Surdina.start = "drift"
Surdina.busy = { stalk = true, capture = true }
Surdina.danger = {
	drift = { 0.35, 60 },
	listen = { 0.55, 60 },
	stalk = { 1, 58 },
	recoil = { 0.3, 34 },
	capture = { 1, 60 },
}
Surdina.on = {}
Surdina.states = {}

local LISTEN_EVERY = 0.5
local LISTEN_TIME = 2 -- para, inclina a cabeça, escuta
local LISTEN_PATIENCE = 12
local CREEP_DISTANCE = 26 -- enquanto escuta, chega até aqui
local BROKEN_SILENCE = 0.8 -- segundos de barulho do alvo que a fazem desistir
local HABIT_WEIGHT = 5 -- quem costuma ser quieto pesa mais na escolha
local DISTANCE_WEIGHT = 1 / 18
local JAR_WEIGHT = 1.6 -- Pote de Silêncio: interessa muito mais
local RECOIL_BASE, RECOIL_PER_NOISE = 4, 0.08
local RECOIL_AFTER_RESCUE = 14
local WANDER_ROOMS = 6
local METRONOME_LEARN = 2 -- quantos metrônomos ela respeita antes de aprender
local METRONOME_MARGIN = 6 -- studs além do alcance do tique-taque
local SHOUT = 46 -- grito perto dela: ruído forte, e o Plantonista ouve
local SHOUT_HOLD = 1.2
local SHOUT_GAP = 2.2 -- fôlego entre dois gritos da mesma pessoa
local SEQUENCE_WINDOW = 14 -- os três ruídos precisam vir perto um do outro

function Surdina:setup()
	self.nextListen = 0
	self.dwell = 0
	self.broken = 0
	self.metronomes = 0
	self.metronome = nil :: Vector3? -- o que está tocando agora
	self.noiseFrom = self.c.position
	self.recoilTime = RECOIL_BASE
end

-- ===== escolher pelo silêncio =====
function Surdina:score(member: Api.CrewMember): number
	local quiet = S.Noise:silence(member.player)
	if quiet < self.p.silenceToNotice then
		return -math.huge
	end
	local entry = self:about(member.player)
	local value = quiet
	if S.Inventory:hasEffect(member.player, "silence") then
		value *= JAR_WEIGHT
	end
	return value + (entry.habit or 0) * HABIT_WEIGHT - self:distance(member) * DISTANCE_WEIGHT
end

function Surdina:sense(dt: number)
	self.nextListen -= dt
	if self.nextListen > 0 then
		return
	end
	self.nextListen = LISTEN_EVERY
	local best, bestScore = nil, -math.huge
	for _, member in self:prey() do
		local entry = self:about(member.player)
		local hush = math.min(1, S.Noise:silence(member.player) / self.p.silenceToHunt)
		entry.habit = (entry.habit or 0) * 0.985 + hush * 0.015
		local score = self:score(member)
		if score > bestScore then
			best, bestScore = member, score
		end
	end
	self.quietest = best
end

-- ===== estados =====
Surdina.states.drift = function(self: any, dt: number)
	local member = self.quietest
	if member and self:reachable(member.player) then
		self:target(member.player)
		self:set("listen")
		self:say("surdina_inspira", { volume = 0.5 })
		return
	end
	if self.nav:step(dt) == "idle" then
		-- sem silêncio para preencher, vagueia perto das pessoas, onde ele pode aparecer
		local near = self:nearestPrey(math.huge)
		local from = if near then near.roomId else self:roomOf(self.c.position)
		local rooms = {}
		for id, room in self.exp.layout.rooms do
			if room.kind ~= "secret" and id ~= from and (self:roomCenter(id) - self:roomCenter(math.max(from, 1))).Magnitude < 70 then
				table.insert(rooms, id)
			end
		end
		table.sort(rooms)
		for _ = 1, math.min(WANDER_ROOMS, #rooms) do
			if self.nav:go(self:roomCenter(self.rng:pick(rooms)), self.def.walk) then
				break
			end
		end
	end
end

-- espera a corda do metrônomo acabar, no limite em que ele ainda incomoda
function Surdina:_lurk(dt: number)
	local at = self.metronome :: Vector3
	local ring = (Balance.Noise.metronome - self.p.safeNoise) * Balance.Noise.reach + METRONOME_MARGIN
	local away = Brain.flat(self.c.position - at)
	if away.Magnitude < ring then
		local direction = if away.Magnitude > 0.5 then away.Unit else self.c.facing
		local place = self:walkableNear(at + direction * (ring + 4))
		if place then
			self.nav:go(place, self.def.walk)
		end
		self.nav:step(dt)
	else
		self.nav:stop()
		self.nav:face(at, dt)
	end
end

Surdina.states.listen = function(self: any, dt: number)
	if self.metronome and self.metronomes > METRONOME_LEARN then
		self:_lurk(dt)
		return
	end
	local player = self.aim
	local member = if player then S.Crew:member(player) else nil
	if not member or not self:reachable(player) or self.t > LISTEN_PATIENCE then
		self:target(nil)
		self.quietest = nil
		self:set("drift")
		return
	end
	local quiet = S.Noise:silence(player)
	if quiet <= 0 and self.t > LISTEN_TIME then
		self:target(nil)
		self:set("drift")
		return
	end
	if self:distance(member) > CREEP_DISTANCE then
		if not self.nav:go(member.position, self.def.walk) then
			self.quietest = nil
			self:spare(player, 10)
			self:set("drift")
			return
		end
		self.nav:step(dt)
	else
		self.nav:stop()
		self.nav:face(member.position, dt)
	end
	local needed = if self.eager then self.p.silenceToNotice else self.p.silenceToHunt
	if self.t >= LISTEN_TIME and quiet >= needed and self:grant(player) then
		self.dwell = 0
		self.broken = 0
		self.eager = false
		self:set("stalk")
	end
end

Surdina.states.stalk = function(self: any, dt: number)
	local player = self.aim
	local member = if player then S.Crew:member(player) else nil
	if not member or not self:reachable(player) then
		self:set("drift")
		return
	end
	local quiet = S.Noise:silence(player)
	self.broken = if quiet <= 0 then self.broken + dt else 0
	if self.broken >= BROKEN_SILENCE then
		-- a pessoa quebrou o silêncio: não há mais o que preencher
		self:escaped(player)
		self:recoil(member.position, S.Noise:level(member.position))
		return
	end
	local distance = self:distance(member)
	if self.t > self.p.loseInterest and distance > CREEP_DISTANCE then
		self:set("drift")
		return
	end
	-- quanto mais fundo o silêncio, mais depressa ela vem
	local depth = math.clamp((quiet - self.p.silenceToNotice) / self.p.silenceToHunt, 0, 1)
	local speed = self.def.walk + (self.def.chase - self.def.walk) * depth
	if distance <= self.p.attackRange and self:clear(self.c.position, member.position) then
		self.nav:stop()
		self.nav:face(member.position, dt)
		self.dwell += dt
		if self.dwell >= self.p.attackDwell then
			self:_seize(member)
		end
		return
	end
	self.dwell = math.max(0, self.dwell - dt)
	if not self.nav:chase(member.position, speed) then
		self:spare(player, 8)
		self:set("drift")
		return
	end
	self.nav:step(dt)
end

function Surdina:recoil(from: Vector3, loudness: number)
	self.noiseFrom = from
	self.recoilTime = RECOIL_BASE + loudness * RECOIL_PER_NOISE
	self.nav:stop()
	self.fleeing = false
	self:set("recoil")
	self:say("surdina_solta", { volume = 0.6 })
end

Surdina.states.recoil = function(self: any, dt: number)
	if not self.fleeing then
		self.fleeing = true
		local best, bestDistance = nil, -math.huge
		for _, doorId in self.exp.nav:doorsOf(math.max(1, self:roomOf(self.c.position))) do
			local door = self.exp.layout.doors[doorId]
			for _, id in { door.a, door.b } do
				local center = self:roomCenter(id)
				local distance = (center - self.noiseFrom).Magnitude
				if distance > bestDistance then
					best, bestDistance = center, distance
				end
			end
		end
		if best then
			self.nav:go(best, self.def.chase)
		end
	end
	self.nav:step(dt)
	if self.t >= self.recoilTime then
		if self.aim then
			self:spare(self.aim, 6)
		end
		self:target(nil)
		self.quietest = nil
		self:set(if self.metronome and self.metronomes > METRONOME_LEARN then "listen" else "drift")
	end
end

-- ===== sons =====
function Surdina:hear(noise: any)
	local held = (S.Capture :: any):heldBy(self.c.id)
	if held then
		self:_rescueNoise(held, noise)
		return
	end
	local state = self.c.state
	if state == "capture" or state == "leave" or state == "spawn" or noise.kind == "step" then
		return
	end
	local distance = (noise.position - self.c.position).Magnitude
	if noise.loudness < self.p.repelNoise or distance > self.p.repelRadius then
		return
	end
	if noise.kind == "metronome" and self.metronomes > METRONOME_LEARN then
		if state ~= "listen" then
			self.metronome = noise.position
			self:set("listen")
		end
		return
	end
	if state ~= "recoil" then
		if state == "stalk" and self.aim then
			self:escaped(self.aim)
		end
		self:recoil(noise.position, noise.loudness)
	end
end

function Surdina.on.metronome(self: any, data: any)
	if data.on then
		if not self.metronome or (self.metronome - data.position).Magnitude > 4 then
			self.metronomes += 1
		end
		self.metronome = data.position
	else
		self.metronome = nil
		if self.metronomes > METRONOME_LEARN then
			self.eager = true -- esperou por isto: não precisa de tanto silêncio para começar
			self.quietest = nil
			if self.c.state == "listen" then
				self:set("drift")
			end
		end
	end
end

-- ===== captura: "Emudecer" =====
function Surdina:_seize(member: Api.CrewMember)
	local ground = self:ground(member.position)
	local toward = Brain.flat(self.c.position - ground)
	local look = if toward.Magnitude > 0.1 then toward.Unit else -self.c.facing
	self:capture(member, {
		cframe = CFrame.lookAt(ground, ground + look),
		grabData = {},
		onHold = function(state: any)
			self:_hold(state)
		end,
		onEnd = function(state: any, outcome: string)
			if not self.c.alive then
				return
			end
			if outcome == "rescued" then
				state.player:SetAttribute("MutedUntil", Brain.now() + self.p.mutedAfter)
				self:recoil(state.cframe.Position, SHOUT)
				self.recoilTime = RECOIL_AFTER_RESCUE
			else
				self:target(nil)
				self:set("drift")
			end
		end,
	})
end

function Surdina:_hold(state: any)
	state.data.noises = 0
	state.data.lastAt = 0
	local breath: { [Player]: number } = {}
	local anchor = Instance.new("Part")
	anchor.Name = "Grito"
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CFrame = state.cframe + Vector3.new(0, 4, 0)
	anchor.Parent = self.c.root.Parent
	state.trove:add(anchor)
	local handle = S.Interact:add(anchor, {
		action = "GRITAR",
		object = "o nome de quem ela segura",
		hold = SHOUT_HOLD,
		distance = 13,
		lineOfSight = false,
		can = function(player: Player): (boolean, string?)
			if (breath[player] or 0) > Brain.now() then
				return false, "Recupere o fôlego."
			end
			return true
		end,
		run = function(player: Player)
			breath[player] = Brain.now() + SHOUT_GAP
			local helper = S.Crew:member(player)
			S.Noise:emit(if helper then helper.position else state.cframe.Position, SHOUT, "shout", player)
		end,
	})
	state.trove:add(function()
		handle:destroy()
	end)
end

function Surdina:_rescueNoise(state: any, noise: any)
	-- ruído contínuo não conta: são três golpes, um depois do outro
	if state.phase ~= "hold" or noise.continuous or noise.kind == "step" or noise.kind == "metronome" then
		return
	end
	if noise.loudness < self.p.repelNoise or (noise.position - state.cframe.Position).Magnitude > self.p.rescueRadius then
		return
	end
	local data = state.data
	local clock = Brain.now()
	if clock - (data.lastAt or 0) > SEQUENCE_WINDOW then
		data.noises = 0
	end
	data.lastAt = clock
	data.noises = (data.noises or 0) + 1
	if noise.source then
		state.helpers[noise.source] = true
	end
	Sfx.at("surdina_abafa", state.cframe.Position, { volume = 0.4 + 0.2 * data.noises })
	if data.noises >= self.p.rescueNoises then
		local by = {}
		for player in state.helpers do
			table.insert(by, player)
		end
		S.Capture:rescue(state.player, by)
	end
end

return Surdina
