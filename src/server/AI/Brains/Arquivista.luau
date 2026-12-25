--!strict
--[[
	Arquivista — preenche o nome. Nunca persegue: viaja por dentro dos fichários e datilografa o nome de quem está no domínio dela.
	Cada tecla apaga uma letra. Perto dela, placas e indicadores mentem.
	Adaptação: quem é chamado o tempo todo deixa de interessar; ela passa ao colega de quem ninguém lembra.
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

local Arquivista = Brain.extend("arquivista")
Arquivista.start = "hidden"
Arquivista.busy = { capture = true }
Arquivista.danger = { type = { 0.9, 60 }, sort = { 0.4, 50 }, capture = { 1, 60 } }
Arquivista.on = {}
Arquivista.states = {}

local TRAVEL_TIME = 2.4
local HIDE_TIME = 5
local DRAWERS = 4
local KNOCK_EVERY = 2.6
local WRONG_DRAWER_NOISE = 20
local LIES = 3
local READER_BONUS = 25
local RANGES = { "A – C", "D – F", "G – J", "L – N", "O – R", "S – V", "X – Z" }

function Arquivista:setup()
	self.cabinets = {}
	for _, spot in Brain.spotsIn(self.exp, "cabinet") do
		table.insert(self.cabinets, spot)
	end
	self.erased = {} :: { [Player]: number }
	self.regen = {} :: { [Player]: number }
	self.nextKey = 0
	self.lying = {} :: { [number]: boolean }
	self.told = {} :: { [Player]: boolean }
	self.nextRegen = 0
end

local function letters(self: any, player: Player): number
	return math.max(self.p.minLetters, utf8.len(player.DisplayName) or self.p.minLetters)
end

function Arquivista:_mask(player: Player)
	player:SetAttribute("NameMask", math.clamp((self.erased[player] or 0) / letters(self, player), 0, 1))
end

function Arquivista:_restore(player: Player, amount: number)
	local before = self.erased[player] or 0
	if before <= 0 then
		return
	end
	self.erased[player] = math.max(0, before - amount)
	self:_mask(player)
	if self.erased[player] == 0 then
		self.erased[player] = nil
		if before >= 2 then
			self:escaped(player)
		end
	end
end

function Arquivista:sense(dt: number)
	self.nextRegen -= dt
	if self.nextRegen <= 0 then
		self.nextRegen = self.p.regen
		for player in table.clone(self.erased) do
			if player ~= self.aim then
				self:_restore(player, 1)
			end
		end
	end
	local present = self.c.state == "sort" or self.c.state == "type"
	for _, member in S.Crew:active() do
		local near = present and self:distance(member) <= self.p.lieRadius
		if near ~= (self.told[member.player] == true) then
			self.told[member.player] = near or nil
			(S.Vacancy :: any):lie(member.player, "arquivista", if near then self.p.lieRadius else nil)
		end
	end
end

function Arquivista:_lie(on: boolean)
	if on then
		local here = self:roomOf(self.c.position)
		for id, room in self.exp.layout.rooms do
			if
				#self.exp.nav:doorsOf(id) > 0
				and room.kind == "room"
				and id ~= here
				and (self:roomCenter(id) - self.c.position).Magnitude < self.p.lieRadius
			then
				local count = 0
				for _ in self.lying do
					count += 1
				end
				if count >= LIES then
					break
				end
				if self.rng:chance(0.4) then
					self.lying[id] = true
					S.Doors:setOccupied(id, not (S.Doors :: any):occupied(id), false)
				end
			end
		end
	else
		for id in self.lying do
			S.Doors:setOccupied(id, (S.Doors :: any):occupied(id))
		end
		table.clear(self.lying)
	end
end

-- fichário perto de quem está sozinho com papéis; nunca aparece na frente de alguém
function Arquivista:_cabinet(): any
	local best, bestScore = nil, -math.huge
	for _, spot in self.cabinets do
		local at = self.exp.world:spotCFrame(spot.id).Position
		if spot ~= self.spot and self:unseen(at) then
			local score = self.rng:range(0, 10)
			for _, member in self:prey() do
				local distance = Brain.flat(member.position - at).Magnitude
				if distance < self.p.domain and distance > 7 then
					score += 30 + (self:about(member.player).read or 0) * 6 - (self:about(member.player).called or 0) * 8
				end
			end
			if score > bestScore then
				best, bestScore = spot, score
			end
		end
	end
	return best
end

function Arquivista:_goInside(seconds: number)
	self:_lie(false)
	self:target(nil)
	self.wait = seconds
	self:say("arquivista_gaveta", { volume = 0.6 })
	self:set("travel")
end

Arquivista.states.travel = function(self: any, _dt: number)
	if self.t >= TRAVEL_TIME then
		self:set("hidden")
	end
end

Arquivista.states.hidden = function(self: any, _dt: number)
	if self.t < (self.wait or 1) then
		return
	end
	local spot = self:_cabinet()
	if not spot then
		self.wait = self.t + 3
		return
	end
	self.spot = spot
	local at = self.exp.world:spotCFrame(spot.id)
	self.nav:place(self:walkableNear(at.Position, 5) or at.Position, at.LookVector)
	self:set("sort")
	self:say("arquivista_gaveta", { volume = 0.5 })
	self:_lie(true)
end

function Arquivista:_candidate(): Api.CrewMember?
	local best, bestScore = nil, -math.huge
	for _, member in self:prey() do
		local distance = self:distance(member)
		if distance <= self.p.domain and S.Equipment:stampedUntil(member.player) <= Brain.now() then
			local entry = self:about(member.player)
			local score = -distance
				+ (entry.read or 0) * READER_BONUS / 5
				- (entry.called or 0) * 6
				+ (self.erased[member.player] or 0) * 10
			if score > bestScore then
				best, bestScore = member, score
			end
		end
	end
	return best
end

Arquivista.states.sort = function(self: any, dt: number)
	local member = self:_candidate()
	if member then
		self.nav:face(member.position, dt)
		if self.t >= self.p.startDelay and self:grant(member.player) then
			self:target(member.player)
			self.nextKey = self.p.letterTime * 0.5
			self:set("type")
			return
		end
	end
	if self.t > self.p.moveEvery then
		self:_goInside(HIDE_TIME)
	end
end

Arquivista.states.type = function(self: any, dt: number)
	local player = self.aim
	local member = if player then S.Crew:member(player) else nil
	if
		not member
		or not self:reachable(player)
		or self:distance(member) > self.p.domain
		or S.Equipment:stampedUntil(player) > Brain.now()
	then
		if member and self:reachable(player) then
			self:escaped(player)
			self:spare(player, 12)
		end
		self:target(nil)
		self:set("sort")
		return
	end
	self.nav:face(member.position, dt)
	self.nextKey -= dt
	if self.nextKey > 0 then
		return
	end
	self.nextKey = self.p.letterTime
	self.erased[player] = (self.erased[player] or 0) + 1
	self:_mask(player)
	self:say("arquivista_tecla")
	Sfx.to(player, "arquivista_tecla", { volume = 0.5 })
	if self.erased[player] >= letters(self, player) then
		self:say("arquivista_plim")
		self:_file(member)
	end
end

function Arquivista.on.nameCalled(self: any, data: any)
	local entry = self:about(data.target)
	entry.called = math.min(5, (entry.called or 0) + 1)
	self:_restore(data.target, self.p.callRestores)
	if self.aim == data.target then
		self.nextKey = self.p.letterTime * 1.5 -- perdeu a linha
	end
end
function Arquivista.on.stamped(self: any, data: any)
	self:_restore(data.player, 99)
end
function Arquivista.on.documentRead(self: any, data: any)
	local entry = self:about(data.player)
	entry.read = math.min(6, (entry.read or 0) + 1)
end

-- ===== captura: "Arquivamento" =====
function Arquivista:_file(member: Api.CrewMember)
	local ground = self:ground(member.position)
	-- as gavetas mais próximas da vítima; uma delas é a dela
	local near = table.clone(self.cabinets)
	table.sort(near, function(a, b)
		local pa, pb = self.exp.world:spotCFrame(a.id).Position, self.exp.world:spotCFrame(b.id).Position
		return (pa - ground).Magnitude < (pb - ground).Magnitude
	end)
	local drawers = {}
	for index = 1, math.min(DRAWERS, #near) do
		table.insert(drawers, near[index])
	end
	local answer = self.rng:pick(drawers)
	local cframe = self.exp.world:spotCFrame(answer.id)
	local initial = string.upper(string.match(member.name, "[%w\128-\255][\128-\191]*") or "?")
	self:capture(member, {
		cframe = CFrame.lookAt(ground, ground + Brain.flat(cframe.Position - ground + Vector3.new(0, 0, 0.01)).Unit),
		grabData = { drawer = cframe, initials = initial },
		onHold = function(state: any)
			S.Capture:hold(state.player, cframe, { drawer = cframe, initials = initial })
			for index, spot in drawers do
				local at = self.exp.world:spotCFrame(spot.id).Position
				Anchor.add(state, at + Vector3.new(0, 2.8, 0), {
					action = "ABRIR A GAVETA",
					freeHands = true,
					object = if spot == answer
						then `{initial}. ▇▇▇▇▇`
						else RANGES[(index * 2 + self.rng:int(0, 2)) % #RANGES + 1],
					hold = self.p.drawerTime,
					holdFor = self:rescueTime(self.p.drawerTime),
					distance = 8,
					run = function(player: Player)
						if spot == answer then
							S.Capture:rescue(state.player, { player })
						else
							Sfx.at("arquivista_gaveta", at)
							S.Noise:emit(at, WRONG_DRAWER_NOISE, "drawer", player)
							Net.fire(player, "Toast", "Fichas de gente que você não conhece. Todas em branco.", "info")
						end
					end,
				})
			end
			state.trove:spawn(function()
				while state.phase == "hold" do
					Sfx.at("arquivista_batidas_loop", cframe.Position + Vector3.new(0, 2.5, 0), { range = 70 })
					task.wait(KNOCK_EVERY)
				end
			end)
			if self.c.alive then
				self:_goInside(HIDE_TIME * 2)
			end
		end,
		onEnd = function(state: any, outcome: string)
			self.erased[state.player] = nil
			if state.player.Parent then
				state.player:SetAttribute("NameMask", 0)
			end
			if outcome == "death" then
				state.member.erased = true
			end
			self:spare(state.player, 40)
			if self.c.alive and self.c.state == "capture" then
				self:_goInside(HIDE_TIME)
			end
		end,
	})
end

function Arquivista:destroy()
	self:_lie(false)
	for player in self.erased do
		if player.Parent then
			player:SetAttribute("NameMask", 0)
		end
	end
	for player in self.told do
		if player.Parent then
			(S.Vacancy :: any):lie(player, "arquivista", nil)
		end
	end
end

return Arquivista
