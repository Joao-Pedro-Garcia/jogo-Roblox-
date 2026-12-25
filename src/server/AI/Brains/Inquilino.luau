--!strict
--[[
	Inquilino — preenche o quarto. Muda-se pelo forro para salas saqueadas e sem ninguém. A placa diz a verdade: OCUPADO.
	Avisa (estalo, pó) antes de pegar. Aceita objeto deixado na sala ou na soleira.
	Adaptação: com a Vacância alta, prefere salas que são passagem.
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

local Inquilino = Brain.extend("inquilino")
Inquilino.start = "hidden"
Inquilino.busy = { tell = true, reach = true, capture = true }
Inquilino.danger = { settled = { 0.55, 34 }, tell = { 1, 30 }, reach = { 1, 30 }, travel = { 0.35, 45 }, capture = { 1, 45 } }
Inquilino.on = {}
Inquilino.states = {}

local SEARCH_EVERY = 2
local THUMP_EVERY = 1.6
local SNAP_TIME = 0.5 -- o braço chega: ainda dá para sair neste meio segundo
local REST = 12 -- depois de devolvido, fica no forro
local ESCAPED_RANGE = 24

function Inquilino:setup()
	self.search = 0
	self.vacantSince = {} :: { [number]: number }
	self.restUntil = Brain.now() + 4
end

-- sala saqueada, sem gente e sem objeto que a segure
function Inquilino:_suits(id: number): number?
	local room = self.exp.layout.rooms[id]
	if room.kind ~= "room" or room.sector == "saida" or room.sector == "entrada" or id == self.room then
		return nil
	end
	if S.Loot:taken(id) < self.p.minLooted or (S.Equipment :: any):roomHas(id, "seat") then
		return nil
	end
	local center = self:roomCenter(id)
	for _, member in S.Crew:all() do
		if
			(member.status == "active" or member.status == "captured")
			and (member.roomId == id or (member.position - center).Magnitude < 16)
		then
			self.vacantSince[id] = nil
			return nil
		end
	end
	self.vacantSince[id] = self.vacantSince[id] or Brain.now()
	if Brain.now() - self.vacantSince[id] < self.p.emptyFor then
		return nil
	end
	local passage = if S.Vacancy:band() >= 2 then #room.doors * 3 else 0
	return S.Loot:taken(id) * 2 + passage + self.rng:range(0, 3)
end

function Inquilino:_pick(): number?
	local best, bestScore = nil, -math.huge
	for id in self.exp.layout.rooms do
		local score = self:_suits(id)
		if score and score > bestScore then
			best, bestScore = id, score
		end
	end
	return best
end

function Inquilino:_vacate()
	if self.room then
		S.Doors:setOccupied(self.room, false)
		self.room = nil
	end
end

function Inquilino:_move(id: number)
	self:_vacate()
	self.next = id
	self.thump = 0
	self:set("travel")
end

local function look(self: any, dt: number)
	self.search -= dt
	if self.search <= 0 and Brain.now() >= self.restUntil then
		self.search = SEARCH_EVERY
		local id = self:_pick()
		if id then
			self:_move(id)
		end
	end
end
Inquilino.states.hidden = look

-- móveis arrastando no andar de cima, andando na direção da próxima sala
Inquilino.states.travel = function(self: any, dt: number)
	local target = self:roomCenter(self.next)
	local from = self.c.position
	local alpha = math.min(1, dt / math.max(0.1, self.p.travelTime - self.t))
	local at = from:Lerp(target, alpha)
	self.nav.at = self.exp.world:toLocal(at)
	self.nav:_apply()
	self.thump -= dt
	if self.thump <= 0 then
		self.thump = THUMP_EVERY
		self:say("inquilino_arrasta", { range = 70 })
		self:fx("dust", at + Vector3.new(0, 10, 0))
	end
	if self.t < self.p.travelTime then
		return
	end
	-- alguém entrou na sala enquanto ele vinha: volta para o forro
	for _, member in S.Crew:active() do
		if member.roomId == self.next then
			self.restUntil = Brain.now() + 5
			self:set("hidden")
			return
		end
	end
	self.room = self.next
	self.c.root:SetAttribute("Data", self.room)
	self.nav:place(target, self.c.facing)
	for _, doorId in self.exp.nav:doorsOf(self.room) do
		S.Doors:close(doorId, nil, false)
	end
	S.Doors:setOccupied(self.room, true)
	S.Power:setRoom(self.room, false)
	self:set("settled")
	self:say("inquilino_muda", { volume = 0.7 })
end

-- ao alcance: dentro da sala, ou no vão de uma porta aberta
function Inquilino:_within(member: Api.CrewMember): boolean
	if S.Crew:hidden(member.player) then
		return false
	end
	if member.roomId == self.room then
		return true
	end
	for _, doorId in self.exp.nav:doorsOf(self.room) do
		if S.Doors:isOpen(doorId) then
			local door = self.exp.layout.doors[doorId]
			local at = self.exp.world:toWorld(Vector3.new(door.x, door.floorY, door.z))
			if Brain.flat(member.position - at).Magnitude < self.p.reachOutside * 0.55 then
				return true
			end
		end
	end
	return false
end

function Inquilino:_gift(): boolean
	return #(S.Loot :: any):droppedIn(self.room) > 0 or (S.Equipment :: any):roomHas(self.room, "seat")
end

function Inquilino:_leaveContent()
	for _, member in S.Crew:active() do
		if self:distance(member) < ESCAPED_RANGE then
			self:escaped(member.player)
		end
	end
	self:say("inquilino_devolve")
	self:_vacate()
	self.restUntil = Brain.now() + REST
	self:target(nil)
	self:set("hidden")
end

Inquilino.states.settled = function(self: any, _dt: number)
	if self:_gift() then
		self:_leaveContent()
		return
	end
	-- com alguém nos braços ele não pega mais ninguém: a soleira é segura para quem veio devolver
	if (S.Capture :: any):heldBy(self.c.id) then
		return
	end
	for _, member in self:prey() do
		if self:_within(member) then
			self:target(member.player)
			self:set("tell")
			self:say("inquilino_estalo")
			self:fx("dust", self.c.position + Vector3.new(0, 10, 0))
			return
		end
	end
	if self.t > self.p.moveEvery then
		local id = self:_pick()
		if id then
			self:_move(id)
		else
			self.t = 0
		end
	end
end

Inquilino.states.tell = function(self: any, _dt: number)
	if self.t >= self.p.tellTime then
		self:set("reach")
		self:say("inquilino_braco")
	end
end

Inquilino.states.reach = function(self: any, _dt: number)
	if self.t < SNAP_TIME then
		return
	end
	-- pega o alvo, ou quem mais ainda estiver ao alcance
	local caught = nil
	for _, member in self:prey() do
		if self:_within(member) and (not caught or member.player == self.aim) then
			caught = member
		end
	end
	if caught then
		self:_pull(caught)
	else
		if self.aim and self:reachable(self.aim) then
			self:escaped(self.aim)
		end
		self:target(nil)
		self:set("settled")
	end
end

function Inquilino.on.itemReturned(self: any, data: any)
	if data.roomId == self.room and (self.c.state == "settled" or self.c.state == "tell") then
		self:_leaveContent()
	end
end

-- ===== captura: "Mudança" =====
function Inquilino:_pull(member: Api.CrewMember)
	local roomId = self.room
	local center = self:roomCenter(roomId)
	local room = self.exp.layout.rooms[roomId]
	local ceiling = center + Vector3.new(0, room.height - 3, 0)
	local ground = self:ground(member.position)
	local doorId, nearest = nil :: number?, math.huge
	for _, id in self.exp.nav:doorsOf(roomId) do
		local door = self.exp.layout.doors[id]
		local distance = (self.exp.world:toWorld(Vector3.new(door.x, door.floorY, door.z)) - ground).Magnitude
		if distance < nearest then
			doorId, nearest = id, distance
		end
	end
	local door = self.exp.layout.doors[doorId :: number]
	local threshold = self.exp.world:toWorld(Vector3.new(door.x, door.floorY, door.z))
	local toward = Brain.flat(center - threshold)
	local doorFrame = CFrame.lookAt(threshold, threshold + (if toward.Magnitude > 0.1 then toward.Unit else Vector3.zAxis))
	self:capture(member, {
		cframe = CFrame.lookAt(ground, ground + (if toward.Magnitude > 0.1 then toward.Unit else Vector3.zAxis)),
		grabData = { door = doorFrame, ceiling = ceiling },
		onHold = function(state: any)
			S.Capture:hold(state.player, CFrame.new(center), { door = doorFrame, ceiling = ceiling })
			for _, id in self.exp.nav:doorsOf(roomId) do
				S.Doors:close(id, nil, true)
				local d = self.exp.layout.doors[id]
				local at = self.exp.world:toWorld(Vector3.new(d.x, d.floorY + 2.4, d.z))
				Anchor.add(state, at, {
					action = "DEVOLVER UM OBJETO",
					object = "na soleira",
					hold = self.p.giveTime,
					holdFor = self:rescueTime(self.p.giveTime),
					distance = 9,
					can = function(player: Player): (boolean, string?)
						local stack = S.Inventory:hand(player)
						if not stack or not (S.Loot :: any):returnable(stack) then
							return false, "Ele quer de volta algo que vocês recolheram. Segure na mão."
						end
						return true
					end,
					run = function(player: Player)
						local stack = S.Inventory:hand(player)
						if stack and S.Loot:giveBack(player, stack, roomId) then
							S.Doors:open(id, player)
							S.Capture:rescue(state.player, { player })
						end
					end,
				})
			end
			if self.c.alive then
				self:set("settled")
			end
		end,
		onEnd = function(state: any, outcome: string)
			self:spare(state.player, 40)
			if not self.c.alive then
				return
			end
			if outcome == "rescued" then
				self:_leaveContent()
			else
				-- silêncio; a placa volta para LIVRE; lá dentro, um móvel a mais
				self:_vacate()
				self.restUntil = Brain.now() + REST
				self:target(nil)
				self:set("hidden")
			end
		end,
	})
end

function Inquilino:destroy()
	self:_vacate()
end

return Inquilino
