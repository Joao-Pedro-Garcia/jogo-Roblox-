--!strict
--[[
	Acompanhante — preenche a mão vazia. Chega perto de quem está sem nada nas mãos e longe dos outros, e segura.
	A vítima só vê a mão; os colegas veem quem está ali. Puxa cada vez mais para o canto mais fundo.
	Adaptação: se a equipe nunca larga os objetos, imita um colega no rádio até alguém guardar o que tem na mão.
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

local Acompanhante = Brain.extend("acompanhante")
Acompanhante.start = "follow"
Acompanhante.busy = { hold = true, lead = true, capture = true }
Acompanhante.danger = { follow = { 0.3, 40 }, hold = { 0.6, 30 }, lead = { 0.85, 40 }, capture = { 1, 50 } }
Acompanhante.on = {}
Acompanhante.states = {}

local APPROACH_AT = 0.35 -- fração do tempo de mão vazia em que ele começa a se aproximar
local RUN_SPEED = 13
local GRIP_STEP = 0.12 -- correr de mão dada: ele aperta
local BORED = 150 -- segundos sem ninguém de mão vazia até começar a imitar
local MIMIC_TIME = 22
local DEATH_TUG = 1.1 -- depois do puxão que solta o braço
local SIDE = 2.1
local SOLO_FREE = 2
local DECAY = 0.4
local LURES = {
	"Guarda isso. Preciso das suas duas mãos aqui.",
	"Pode largar. Eu seguro para você.",
	"Vem cá sem nada na mão, é rapidinho.",
	"Achei. Guarda tudo e me ajuda a puxar.",
	"Me dá a mão que o chão aqui está ruim.",
}

function Acompanhante:setup()
	self.empty = {} :: { [number]: number }
	self.lastEmpty = Brain.now()
	self.cooldownUntil = 0
	self.pull = 0
end

function Acompanhante:sense(dt: number)
	for _, member in self:prey() do
		local id = member.userId
		local vacant = S.Inventory:emptyHanded(member.player) and not S.Crew:hidden(member.player)
		if vacant and S.Crew:alone(member.player, self.p.aloneRadius) then
			self.empty[id] = (self.empty[id] or 0) + dt * (if S.Inventory:hasEffect(member.player, "unseen") then 1.6 else 1)
			self.lastEmpty = Brain.now()
		else
			self.empty[id] = math.max(0, (self.empty[id] or 0) - dt * DECAY)
		end
	end
end

local function emptiest(self: any): Api.CrewMember?
	local best, most = nil, self.p.emptyTime * APPROACH_AT
	for _, member in self:prey() do
		local value = self.empty[member.userId] or 0
		if value > most then
			best, most = member, value
		end
	end
	return best
end

Acompanhante.states.follow = function(self: any, dt: number)
	if Brain.now() < self.cooldownUntil then
		self.nav:step(dt)
		return
	end
	local member = emptiest(self)
	if member then
		self:target(member.player)
		local distance = self:distance(member)
		if distance <= self.p.attachRange then
			self.nav:face(member.position, dt)
			if
				(self.empty[member.userId] or 0) >= self.p.emptyTime
				and S.Inventory:emptyHanded(member.player)
				and self:grant(member.player)
			then
				self:_attach(member)
			end
			return
		end
		-- vem por trás, no passo da pessoa
		local behind = member.position - Brain.flat(member.look) * 3
		local place = self:walkableNear(behind, 6) or member.position
		self.nav:go(place, math.max(self.def.walk, member.speed * 0.9))
		self.nav:step(dt)
		return
	end
	self:target(nil)
	if Brain.now() - self.lastEmpty > BORED and #S.Crew:active() >= 2 then
		self:_mimic()
		return
	end
	-- acompanha de longe quem está mais só
	if self.nav:step(dt) == "idle" then
		local near = self:nearestPrey(math.huge)
		if near then
			local x, z = self.exp.nav:randomPoint(math.max(1, near.roomId), self.rng)
			self.nav:go(self.exp.world:toWorld(Vector3.new(x, self.exp.nav:floorAt(x, z), z)), self.def.walk * 0.7)
		end
	end
end

function Acompanhante:_mimic()
	self.lastEmpty = Brain.now()
	local crew = S.Crew:active()
	local listener = self.rng:pick(crew)
	local other: any = nil
	for _, member in crew do
		if
			member ~= listener
			and (not other or (member.position - listener.position).Magnitude > (other.position - listener.position).Magnitude)
		then
			other = member
		end
	end
	if other and not listener.player:GetAttribute("Hidden") then
		S.Radio:fake(listener.player, other.player, self.rng:pick(LURES))
		self:target(listener.player)
		self:set("mimic")
	end
end

-- parado no limite da vista, de braço estendido, com a altura de um colega
Acompanhante.states.mimic = function(self: any, dt: number)
	local member = if self.aim then S.Crew:member(self.aim) else nil
	if not member or not self:reachable(member.player) or self.t > MIMIC_TIME then
		self:target(nil)
		self:set("follow")
		return
	end
	if S.Inventory:emptyHanded(member.player) then
		self.empty[member.userId] = math.max(self.empty[member.userId] or 0, self.p.emptyTime * 0.7)
		self:set("follow")
		return
	end
	if self:distance(member) > 26 then
		self.nav:go(member.position, self.def.walk)
		self.nav:step(dt)
	else
		self.nav:stop()
		self.nav:face(member.position, dt)
	end
end

-- ===== de mãos dadas =====
function Acompanhante:_attach(member: Api.CrewMember)
	self.nav:stop()
	self.pull = 0
	self.held = member
	self.since = 0
	local corner = self:_corner(member.position)
	self.corner = corner
	self.route = if corner then Navigator.route(self.exp, member.position, corner.Position, self.nav.blocked) else nil
	member.player:SetAttribute("HeldBy", self.c.id)
	member.player:SetAttribute("PullStrength", 0)
	self:target(member.player)
	self:set("hold")
	Sfx.to(member.player, "acompanhante_mao")
end

-- o canto mais fundo que se alcança a pé, de preferência apagado
function Acompanhante:_corner(from: Vector3): CFrame?
	local best, bestScore = nil, -math.huge
	for _, spot in Brain.spotsIn(self.exp, "corner") do
		local room = self.exp.layout.rooms[spot.roomId]
		if room.kind ~= "secret" then
			local at = self.exp.world:spotCFrame(spot.id)
			local score = room.depth * 4
				- math.abs((at.Position - from).Magnitude - 90) * 0.15
				+ (if S.Power:roomLit(spot.roomId) then 0 else 8)
			if score > bestScore and self.nav:distanceTo(at.Position) < math.huge then
				best, bestScore = at, score
			end
		end
	end
	return best
end

function Acompanhante:_release(kind: string)
	local member = self.held
	self.held = nil
	if member and member.player.Parent then
		member.player:SetAttribute("HeldBy", "")
		member.player:SetAttribute("PullStrength", 0)
		self.empty[member.userId] = 0
		if kind == "escaped" then
			self:spare(member.player, 30)
			self:escaped(member.player)
			Sfx.at("acompanhante_solta", member.position)
		end
	end
	self.cooldownUntil = Brain.now() + self.p.cooldown
	self:target(nil)
	self:set("follow")
end

local function together(self: any, dt: number)
	local member = self.held
	if not member or not self:reachable(member.player) then
		self:_release("lost")
		return
	end
	self.since += dt
	-- anda ao lado, meio passo atrás
	local look = Brain.flat(member.look)
	local facing = if look.Magnitude > 0.05 then look.Unit else self.c.facing
	local side = facing:Cross(Vector3.yAxis)
	self.nav:place(self:ground(member.position - side * SIDE - facing * 0.7), facing)

	local holding = not S.Inventory:emptyHanded(member.player)
	local solo = #S.Crew:active() <= 1
	if holding and (self.since <= self.p.graceTime or (solo and self.since >= SOLO_FREE)) then
		self:_release("escaped")
		return
	end
	if member.speed > RUN_SPEED then
		self.pull = math.min(1, self.pull + GRIP_STEP * dt)
		if self:about(member.player).grip ~= math.floor(self.since) then
			self:about(member.player).grip = math.floor(self.since)
			Sfx.to(member.player, "acompanhante_aperta", { volume = 0.6 })
		end
	end
	local progress = math.clamp((self.since - self.p.graceTime) / self.p.leadTime + self.pull, 0, 1)
	local direction = Vector3.zero
	if self.route then
		-- próximo ponto da rota ainda à frente
		while #self.route > 1 and Brain.flat(self.route[1] - member.position).Magnitude < 5 do
			table.remove(self.route, 1)
		end
		local delta = Brain.flat(self.route[1] - member.position)
		direction = if delta.Magnitude > 0.5 then delta.Unit else Vector3.zero
	end
	member.player:SetAttribute("PullDir", direction)
	member.player:SetAttribute("PullStrength", self.p.pullMax * progress)
	if self.c.state == "hold" and self.since > self.p.freeTime then
		self:set("lead")
	end
	if progress >= 1 then
		self:_lead(member)
	end
end
Acompanhante.states.hold = together
Acompanhante.states.lead = together

function Acompanhante.on.itemGiven(self: any, data: any)
	if self.held and data.to == self.held.player then
		self:_release("escaped")
	end
end

-- ===== captura: "Levado pela mão" =====
function Acompanhante:_lead(member: Api.CrewMember)
	local ground = self:ground(member.position)
	local corner = self.corner or CFrame.new(ground)
	local route = Navigator.route(self.exp, ground, corner.Position, self.nav.blocked) or { ground, corner.Position }
	member.player:SetAttribute("HeldBy", "")
	member.player:SetAttribute("PullStrength", 0)
	self.held = nil
	local look = Brain.flat(member.look)
	local began = self:capture(member, {
		cframe = CFrame.lookAt(ground, ground + (if look.Magnitude > 0.05 then look.Unit else self.c.facing)),
		grabData = { route = route, speed = self.def.walk, corner = corner },
		onHold = function(state: any)
			self:_walkAway(state, route, corner)
		end,
		-- ele volta pelo caminho que veio, sem pressa, de mãos dadas com o que sobrou (a cena no cliente põe o braço na mão dele)
		onDeath = function(state: any)
			task.wait(DEATH_TUG)
			local back = table.create(#route) :: { Vector3 }
			for index = #route, 1, -1 do
				table.insert(back, route[index])
			end
			local walked = SIDE
			while state.phase == "death" and self.c.alive do
				walked += self.def.walk * task.wait(0.1)
				local at, direction, finished = Navigator.along(back, walked)
				local flatDirection = Brain.flat(direction)
				if finished or flatDirection.Magnitude < 0.01 then
					return
				end
				self.nav:place(at, flatDirection.Unit)
			end
		end,
		onEnd = function(state: any, outcome: string)
			self.empty[state.member.userId] = 0
			self:spare(state.player, 60)
			if outcome == "death" then
				Sfx.at("acompanhante_leva", corner.Position)
			end
			if self.c.alive then
				self.cooldownUntil = Brain.now() + self.p.cooldown
				self:target(nil)
				self:set("follow")
			end
		end,
	})
	if not began then
		self:_release("lost")
	end
end

function Acompanhante:_walkAway(state: any, route: { Vector3 }, corner: CFrame)
	local length = 0
	for index = 2, #route do
		length += (route[index] - route[index - 1]).Magnitude
	end
	state.deadline += length / self.def.walk
	S.Capture:hold(state.player, CFrame.new(route[1]) * state.cframe.Rotation, state.eventData)
	-- quem alcançar os dois no caminho também pode soltar
	local prompt = Anchor.add(state, corner.Position + Vector3.new(0, 3, 0), {
		action = "PÔR UM OBJETO NA MÃO",
		object = "de quem foi levado",
		hold = self.p.giveTime,
		holdFor = self:rescueTime(self.p.giveTime),
		distance = 8,
		can = function(player: Player): (boolean, string?)
			if S.Inventory:emptyHanded(player) then
				return false, "Você também está de mãos vazias."
			end
			return true
		end,
		run = function(player: Player)
			local stack = S.Inventory:hand(player)
			if stack then
				S.Capture:rescue(state.player, { player })
				S.Inventory:transfer(player, state.player, stack.uid)
			end
		end,
	})
	local hand = prompt.prompt.Parent :: BasePart
	state.trove:spawn(function()
		local walked = 0
		while state.phase == "hold" and self.c.alive do
			local dt = task.wait(0.1)
			walked += self.def.walk * dt
			local at, direction, finished = Navigator.along(route, walked)
			local flatDirection = Brain.flat(direction)
			local look = if flatDirection.Magnitude > 0.01 then flatDirection.Unit else self.c.facing
			if state.phase ~= "hold" then
				return
			end
			if finished then
				S.Capture:hold(state.player, corner, { corner = corner })
				hand.CFrame = corner + Vector3.new(0, 3, 0)
				self.nav:place(self:walkableNear(corner.Position + corner.RightVector * SIDE, 5) or corner.Position, corner.LookVector)
				return
			end
			(S.Capture :: any):carry(state.player, CFrame.lookAt(at, at + look))
			hand.CFrame = CFrame.new(at + Vector3.new(0, 3, 0))
			self.nav:place(at + look:Cross(Vector3.yAxis) * -SIDE, look)
			local door = S.Doors:near(at + look * 3, 3)
			if door and not S.Doors:isOpen(door) then
				S.Doors:open(door)
			end
		end
	end)
end

function Acompanhante:destroy()
	if self.held and self.held.player.Parent then
		self.held.player:SetAttribute("HeldBy", "")
		self.held.player:SetAttribute("PullStrength", 0)
	end
end

return Acompanhante
