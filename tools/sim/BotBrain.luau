--!nocheck
--[[
	BotBrain — jogador-robô que joga de verdade: anda pela malha, abre portas, lê, recolhe, faz tarefa, foge, resgata e extrai.
	Regra: só AGE por meios legítimos (andar, prompts, remotes), como um cliente faria. Só a navegação enxerga o mapa,
	porque um robô não tem olhos. A investigação usa apenas as evidências que a equipe realmente coletou.

	Uso:
	    local crew = BotBrain.crew(sim, bots, { skill = 0.8, seed = 1 })
	    repeat sim:run(0.25); crew:update() until crew:finished()
]]
local roblox = require("@lune/roblox")
local Vector3 = roblox.Vector3

local Load = require("./Load")
local Rng = Load.shared("Util/Rng")

local BotBrain = {}
BotBrain.__index = BotBrain

local Crew = {}
Crew.__index = Crew

local ARRIVE = 3.2

function BotBrain.crew(sim, bots, options)
	local crew = setmetatable({
		sim = sim,
		S = sim.server.S,
		brains = {},
		options = options or {},
		rng = Rng.new((options and options.seed) or 1),
		claimed = {}, -- alvo -> robô responsável
		finishedTasks = {},
		log = {},
		counters = { documents = 0, loot = 0, rescues = 0, tasks = 0, evaded = 0, named = 0, stuck = 0, failedPrompts = 0 },
	}, Crew)
	for index, bot in bots do
		table.insert(crew.brains, BotBrain.new(crew, bot, index))
	end
	return crew
end

function Crew:note(text)
	table.insert(self.log, string.format("%6.1f %s", self.sim.clock or 0, text))
end

function Crew:update()
	for _, brain in self.brains do
		brain:update()
	end
end

function Crew:finished()
	return self.S.Session.exp == nil or self.S.Session.exp.over
end

function BotBrain.new(crew, bot, index)
	local self = setmetatable({
		crew = crew,
		bot = bot,
		index = index,
		S = crew.S,
		rng = crew.rng:fork("bot" .. index),
		wake = 0,
		blocked = {}, -- alvos que falharam: tenta mais tarde
		state = "início",
	}, BotBrain)
	return self
end

-- ===== tempo cooperativo =====
function BotBrain:clock()
	return self.crew.sim.clock
end

function BotBrain:wait(seconds)
	self.wake = self:clock() + seconds
	coroutine.yield()
end

function BotBrain:update()
	-- preso e sem ninguém: debate-se (com a pressa de cada um)
	local cage = self.S.Capture:of(self:player())
	if cage and cage.solo and cage.phase == "hold" and self.rng:chance(0.55 + 0.45 * (self.crew.options.skill or 0.8)) then
		local mode, t = cage.spec.creature, self:clock() - (self.freed or 0)
		local gap = ({ surdina = 0.9, arquivista = 0.45, observado = 2.4, acompanhante = 99 })[mode] or 0
		if t >= gap then
			self.freed = self:clock()
			self.bot:send("Struggle")
		end
	end
	if self:clock() < self.wake then
		return
	end
	if not self.thread or coroutine.status(self.thread) == "dead" then
		self.thread = coroutine.create(function()
			self:live()
		end)
	end
	local ok, err = coroutine.resume(self.thread)
	if not ok then
		self.crew:note(self.bot.name .. " ERRO DO ROBÔ: " .. tostring(err) .. "\n" .. debug.traceback(self.thread))
		self.brainErrors = (self.brainErrors or 0) + 1
		self.thread = nil
		self.wake = self:clock() + 1
	end
end

-- ===== percepção =====
function BotBrain:player()
	return self.bot.player
end

function BotBrain:member()
	return self.S.Crew:member(self.bot.player)
end

function BotBrain:active()
	local member = self:member()
	return member ~= nil and member.status == "active"
end

function BotBrain:position()
	local character = self.bot.player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root and root.Position
end

function BotBrain:exp()
	return self.S.Session.exp
end

function BotBrain:localOf(position)
	return self:exp().world:toLocal(position)
end

function BotBrain:distanceTo(position)
	local here = self:position()
	if not here then
		return math.huge
	end
	local delta = position - here
	return Vector3.new(delta.X, 0, delta.Z).Magnitude
end

-- ===== movimento =====
function BotBrain:doorBlocked()
	return function(id)
		return self.S.Doors:isLocked(id)
	end
end

function BotBrain:reachable(position)
	local exp, here = self:exp(), self:position()
	if not exp or not here then
		return false
	end
	local a, b = self:localOf(here), self:localOf(position)
	return exp.nav:distance(a.X, a.Z, b.X, b.Z, self:doorBlocked()) < 1e6
end

-- Vai até um ponto do mundo abrindo as portas do caminho. Devolve false se não deu (interrompido, preso, sem rota).
function BotBrain:goto(position, options)
	options = options or {}
	local started = self:clock()
	local limit = options.timeout or 45
	local arrive = options.arrive or ARRIVE
	while self:active() do
		local exp, here = self:exp(), self:position()
		if not exp or exp.over or not here then
			return false
		end
		if self:distanceTo(position) <= arrive then
			self.bot:stop()
			return true
		end
		if self:clock() - started > limit then
			self.crew.counters.stuck += 1
			self.crew:note(string.format("%s não chegou em %.0f s (faltam %.0f studs)", self.bot.name, limit, self:distanceTo(position)))
			self.bot:stop()
			return false
		end
		if options.interrupt and options.interrupt() then
			self.bot:stop()
			return false
		end
		if not options.brave and self:react() then
			started = self:clock() - math.min(self:clock() - started, limit * 0.6)
			continue
		end
		local a, b = self:localOf(here), self:localOf(position)
		local path = exp.nav:path(a.X, a.Z, b.X, b.Z, self:doorBlocked())
		if not path then
			self.bot:stop()
			return false
		end
		-- porta fechada logo à frente: abrir como um jogador abriria
		self:openDoorsAhead(path)
		local points = {}
		for _, point in path do
			table.insert(points, exp.world:toWorld(point))
		end
		self.bot:followPath(points, { run = options.run })
		self:wait(0.35)
	end
	return false
end

function BotBrain:openDoorsAhead(path)
	local exp, here = self:exp(), self:position()
	local at = self:localOf(here)
	local travelled, previous = 0, at
	for _, point in path do
		travelled += (Vector3.new(point.X, 0, point.Z) - Vector3.new(previous.X, 0, previous.Z)).Magnitude
		previous = point
		if travelled > 14 then
			break
		end
		for _, door in exp.layout.doors do
			if
				door.kind ~= "open"
				and math.abs(door.x - point.X) < 3
				and math.abs(door.z - point.Z) < 3
				and not self.S.Doors:isOpen(door.id)
				and not self.S.Doors:isLocked(door.id)
			then
				local model = exp.world.doors[door.id]
				local center = exp.world:toWorld(Vector3.new(door.x, door.floorY + 3, door.z))
				if model and self:distanceTo(center) < 8.5 then
					self:usePrompt(function(prompt)
						return prompt:IsDescendantOf(model)
					end, 10, true)
				end
			end
		end
	end
end

-- ===== interação =====
-- Aciona o prompt habilitado mais próximo que satisfaz o filtro.
function BotBrain:usePrompt(filter, radius, quiet)
	local best, bestDistance
	for _, prompt in self.bot:prompts(radius or 9) do
		if prompt.ActionText ~= "ESCONDER-SE" and not prompt:IsDescendantOf(self:player().Character or prompt) and filter(prompt) then
			local parent = prompt.Parent
			local where = if parent:IsA("Attachment")
				then parent.WorldPosition
				elseif parent:IsA("Model") then parent:GetPivot().Position
				else parent.Position
			local distance = self:distanceTo(where)
			if not best or distance < bestDistance then
				best, bestDistance = prompt, distance
			end
		end
	end
	if not best then
		return false, "nenhum prompt"
	end
	local ok, reason
	if best:GetAttribute("Sustain") then
		ok, reason = self.bot:hold(best, 10)
		self:wait(10.2)
	elseif best.HoldDuration > 0 then
		ok, reason = self.bot:hold(best, best.HoldDuration + 0.1)
		self:wait(best.HoldDuration + 0.2)
	else
		ok, reason = self.bot:trigger(best)
		self:wait(0.15)
	end
	if ok == false and not quiet then
		self.crew.counters.failedPrompts += 1
		self.crew:note(
			self.bot.name .. " prompt recusado: " .. tostring(reason) .. " (" .. best.ActionText .. " " .. best.ObjectText .. ")"
		)
	end
	return ok ~= false, reason, best
end

function BotBrain:claim(key)
	local owner = self.crew.claimed[key]
	if owner and owner ~= self and owner:active() then
		return false
	end
	if self.blocked[key] and self.blocked[key] > self:clock() then
		return false
	end
	self.crew.claimed[key] = self
	return true
end

function BotBrain:postpone(key, seconds)
	self.blocked[key] = self:clock() + (seconds or 60)
	self.crew.claimed[key] = nil
end

function BotBrain:freeSlot()
	local snapshot = self.S.Inventory:snapshot(self:player())
	for index, slot in snapshot.slots do
		if slot == false then
			return index
		end
	end
	return nil
end

-- Mãos nunca vazias: escolhe um item qualquer (Norma 1).
function BotBrain:holdSomething(preferred)
	local snapshot = self.S.Inventory:snapshot(self:player())
	if snapshot.carry then
		return true
	end
	local fallback
	for index, slot in snapshot.slots do
		if slot then
			if preferred and slot.id == preferred then
				self.bot:send("HandSelect", index)
				return true
			end
			fallback = fallback or index
		end
	end
	if fallback then
		if snapshot.selected == 0 then
			self.bot:send("HandSelect", fallback)
		end
		return true
	end
	return false
end

-- ===== reação a criaturas (com a contramedida que o GDD promete) =====
function BotBrain:react()
	local skill = self.crew.options.skill or 0.8
	local player, here = self:player(), self:position()
	if not here then
		return false
	end
	-- mão segura pelo Acompanhante: segurar um objeto já
	local held = player:GetAttribute("HeldBy")
	if held and held ~= "" and self.rng:chance(skill) then
		self:holdSomething()
		self:wait(0.4)
	end
	-- nome sendo apagado: os outros chamam (feito em help)
	self:help()
	for _, creature in self.S.Creatures:list() do
		local distance = (creature.position - here).Magnitude
		if creature.kind == "surdina" and distance < 34 and self:cool("barulho", 3) and self.rng:chance(skill) then
			self.bot:send("RadioSend", "facam_barulho")
			self.crew.counters.evaded += 1
		elseif creature.kind == "observado" and distance < 90 and self.rng:chance(skill) then
			-- olhar para o lado oposto enquanto anda
			local away = here - creature.position
			if away.Magnitude > 0.1 then
				self.bot:look(Vector3.new(away.X, -6, away.Z).Unit)
			end
		elseif creature.kind == "plantonista" and distance < 26 and creature.state == "chase" and self.rng:chance(skill) then
			local badge = self.S.Inventory:has(player, "cracha")
			if badge and self:cool("cracha", 8) then
				self:holdSomething("cracha")
				self:wait(0.2)
				self.bot:send("UseItem", "primary")
			else
				self:flee(creature.position)
				self.crew.counters.evaded += 1
				return true
			end
		end
	end
	return false
end

function BotBrain:cool(key, seconds)
	self.cooldowns = self.cooldowns or {}
	if (self.cooldowns[key] or -1) > self:clock() then
		return false
	end
	self.cooldowns[key] = self:clock() + seconds
	return true
end

function BotBrain:flee(from)
	local exp, here = self:exp(), self:position()
	local a = self:localOf(here)
	local threat = self:localOf(from)
	local best, score
	for _ = 1, 8 do
		local room = exp.layout.rooms[self.rng:int(1, #exp.layout.rooms)]
		if room.kind ~= "secret" then
			local x, z = exp.nav:randomPoint(room.id, self.rng)
			local distance = exp.nav:distance(a.X, a.Z, x, z, self:doorBlocked())
			if distance < 120 and distance > 20 then
				local gain = (Vector3.new(x, 0, z) - Vector3.new(threat.X, 0, threat.Z)).Magnitude - distance * 0.4
				if not score or gain > score then
					best, score = Vector3.new(x, exp.nav:floorAt(x, z), z), gain
				end
			end
		end
	end
	if best then
		self:goto(exp.world:toWorld(best), { run = true, brave = true, timeout = 8 })
	end
end

-- Ajuda de longe: chamar pelo nome quem está sendo apagado.
function BotBrain:help()
	if not self:cool("ajuda", 1.5) then
		return
	end
	for _, member in self.S.Crew:active() do
		if member.player ~= self:player() and (member.player:GetAttribute("NameMask") or 0) > 0.25 and self:cool("chamar", 4.5) then
			self.bot:send("RadioSend", "chamar_nome", member.userId)
			self.crew.counters.named += 1
		end
	end
end

-- ===== vida do robô =====
function BotBrain:live()
	while true do
		local exp = self:exp()
		if not exp or exp.over or not self:active() then
			self.bot:stop()
			self.state = "fora"
			self:wait(0.5)
			continue
		end
		-- distraído esquece a mão vazia por um tempo: é o que o Acompanhante espera
		if self:cool("mao", 5) and self.rng:chance(self.crew.options.skill or 0.8) then
			self:holdSomething()
		end
		if self:react() then
			continue
		end
		if self:player():GetAttribute("Hidden") then
			self.bot:send("Stance", "walk")
		end
		local acted = self:rescueSomeone() or self:deliver() or self:leaveIfTime() or self:workOnTask() or self:collectSomething() or self:fillReport()
		if not acted then
			local elapsed = exp:elapsed()
			if elapsed > (self.crew.options.minStay or 240) and self:tasksLeft() == 0 and self:leave() then
				continue
			end
			self:wander()
		end
	end
end

function BotBrain:wander()
	local exp = self:exp()
	local rooms = exp.layout.rooms
	for _ = 1, 6 do
		local room = rooms[self.rng:int(1, #rooms)]
		if room.kind ~= "secret" then
			local x, z = exp.nav:randomPoint(room.id, self.rng)
			local target = exp.world:toWorld(Vector3.new(x, exp.nav:floorAt(x, z), z))
			if self:reachable(target) then
				self.state = "explorando"
				self:goto(target, { timeout = 20 })
				return
			end
		end
	end
	self:wait(1)
end

-- ===== recolher =====
local PAPERS = { evidence = true, lore = true, rule = true }

function BotBrain:placementDone(placement)
	local taken = self.crew.taken
	return taken ~= nil and taken[placement.id] == true
end

-- bolsos cheios e uma peça essencial por buscar: larga o que valer menos para a tarefa, como qualquer pessoa faria
function BotBrain:makeRoom()
	if self:freeSlot() then
		return
	end
	local essential = { lanterna = true, radio = true, fusivel = true, chave_porta = true }
	for pass = 1, 2 do
		for index, slot in self.S.Inventory:snapshot(self:player()).slots do
			if slot and (not essential[slot.id] or (pass == 2 and slot.id == "radio")) then
				self.bot:send("DropItem", index)
				self:wait(0.5)
				return
			end
		end
	end
end

function BotBrain:collectSomething()
	local exp, here = self:exp(), self:position()
	self.crew.taken = self.crew.taken or {}
	local best, bestCost
	local weight, limit = self.S.Inventory:weight(self:player())
	for _, placement in exp.layout.placements do
		local key = "p" .. placement.id
		if not self:placementDone(placement) and (not self.blocked[key] or self.blocked[key] <= self:clock()) then
			local paper = PAPERS[placement.category]
			local wanted = paper
				or placement.category == "fuse"
				or placement.category == "key"
				or placement.category == "supply"
				or ((self.crew.options.greed or 0.5) > 0 and weight < limit * 0.8)
			if not paper and not self:freeSlot() then
				wanted = false
			end
			local owner = self.crew.claimed[key]
			if wanted and (not owner or owner == self or not owner:active()) then
				local spot = exp.layout.spots[placement.spotId]
				local position = exp.world:toWorld(Vector3.new(spot.x, spot.y, spot.z))
				local bias = if placement.category == "evidence"
					then 0.4
					elseif placement.category == "fuse" or placement.category == "key" then 0.3
					else 1
				local cost = (position - here).Magnitude * bias + self.rng:range(0, 12)
				if not best or cost < bestCost then
					best, bestCost = placement, cost
				end
			end
		end
	end
	if not best then
		return false
	end
	local key = "p" .. best.id
	if not self:claim(key) then
		return false
	end
	local spot = exp.layout.spots[best.spotId]
	local position = exp.world:toWorld(Vector3.new(spot.x, spot.y, spot.z))
	if not self:reachable(position) then
		self:postpone(key, 90)
		return true
	end
	self.state = "buscando " .. best.category
	local stand = self:standFor(spot)
	if not self:goto(stand or position, { arrive = if stand then 3 else 5 }) then
		self:postpone(key, 40)
		return true
	end
	local before = #(self.bot.inbox.Document or {})
	local ok = self:usePrompt(function(prompt)
		local parent = prompt.Parent
		local where = if parent:IsA("Attachment")
			then parent.WorldPosition
			elseif parent:IsA("Model") then parent:GetPivot().Position
			else parent.Position
		return (where - position).Magnitude < 3.5
	end, 10)
	if ok then
		self.crew.taken[best.id] = true
		if PAPERS[best.category] then
			self:wait(0.4)
			if #(self.bot.inbox.Document or {}) > before then
				self.crew.counters.documents += 1
			end
			self:wait(self.rng:range(1.5, 4)) -- lendo
		else
			self.crew.counters.loot += 1
		end
	else
		self:postpone(key, 60)
		self.crew.failed = self.crew.failed or {}
		self.crew.failed[best.id] = (self.crew.failed[best.id] or 0) + 1
		if self.crew.failed[best.id] >= 4 then
			self.crew.taken[best.id] = true
			self.crew:note(string.format("desistiu de %s/%s (spot %d, sala %d)", best.category, best.ref, best.spotId, best.roomId))
			self.crew.counters.unreachable = (self.crew.counters.unreachable or 0) + 1
		end
	end
	return true
end

-- ===== investigação: deduz só com o que foi coletado =====
function BotBrain:deduce()
	local exp = self:exp()
	local case = exp.layout.case
	local board = self.S.Investigation:clipboard()
	local found = {}
	for _, item in board.evidence do
		found[item.id] = true
	end
	local function survivors(options, field)
		local left = {}
		for _, option in options do
			local id = if type(option) == "table" then option.id else option
			local excluded = false
			for _, evidence in case.evidence do
				if found[evidence.id] and evidence[field] and table.find(evidence[field], id) then
					excluded = true
				end
			end
			if not excluded then
				table.insert(left, id)
			end
		end
		return left
	end
	return survivors(case.candidates, "excludesWho"), survivors(case.places, "excludesWhere"), survivors(case.entities, "excludesWhat")
end

function BotBrain:fillReport()
	if not self:cool("relatorio", 6) then
		return false
	end
	local who, where, what = self:deduce()
	local report = self.S.Investigation.report
	for field, options in { who = who, where = where, what = what } do
		if #options == 1 and report[field] ~= options[1] then
			self.bot:send("Report", field, options[1])
			self:wait(0.3)
		end
	end
	return false
end

-- lugar de pé, do lado certo da parede, mais perto do ponto
function BotBrain:standFor(spot)
	local exp = self:exp()
	local best, bx, bz = math.huge, nil, nil
	for dx = -6, 6, 1.25 do
		for dz = -6, 6, 1.25 do
			local x, z = spot.x + dx, spot.z + dz
			local cost = dx * dx + dz * dz
			if cost < best and exp.nav:roomAt(x, z) == spot.roomId and exp.nav:walkable(x, z) then
				best, bx, bz = cost, x, z
			end
		end
	end
	return bx and exp.world:toWorld(Vector3.new(bx, exp.nav:floorAt(bx, bz) + 3, bz))
end

-- ===== tarefas =====
function BotBrain:pointPosition(point)
	local exp = self:exp()
	local spot = exp.layout.spots[point.spotId]
	return exp.world:toWorld(Vector3.new(spot.x, spot.y, spot.z)), spot
end

-- vai direto buscar uma coisa (papel da tarefa, fusível), abrindo lugar no bolso se for preciso
function BotBrain:fetch(match)
	local exp = self:exp()
	for _, placement in exp.layout.placements do
		local key = "f" .. placement.id
		if match(placement) and not self:placementDone(placement) and (self.blocked[key] or 0) < self:clock() then
			self.blocked[key] = self:clock() + 60 -- sala trancada: tenta outro antes de voltar
			if not PAPERS[placement.category] and not self:freeSlot() then
				self.bot:send("DropItem", #self.S.Inventory:snapshot(self:player()).slots)
				self:wait(0.4)
			end
			local spot = exp.layout.spots[placement.spotId]
			local position = exp.world:toWorld(Vector3.new(spot.x, spot.y, spot.z))
			if self:goto(self:standFor(spot) or position, { arrive = 3, timeout = 60 }) then
				self:usePrompt(function(prompt)
					return (self.crew.sim.K.promptPosition(prompt) - position).Magnitude < 2.5
				end, 10)
				self:wait(0.6)
			end
			return true
		end
	end
	return false
end

function BotBrain:atPoint(point, options)
	local position, spot = self:pointPosition(point)
	local stand = self:standFor(spot)
	if not (stand and self:goto(stand, { arrive = 3, timeout = 45 })) and not self:goto(position, { arrive = 5.5, timeout = 30 }) then
		return false
	end
	local exp = self:exp()
	local model = spot.propId and exp.world.props[spot.propId]
	-- primeiro o próprio mecanismo; objeto largado ao lado dele não pode roubar o aperto
	local own = model and self:usePrompt(function(prompt)
		return (not options or not options.match or options.match(prompt)) and (prompt:IsDescendantOf(model) or prompt.Parent == model)
	end, 10)
	if own then
		return true
	end
	return self:usePrompt(function(prompt)
		local parent = prompt.Parent
		if options and options.match and not options.match(prompt) then
			return false
		end
		if model and (prompt:IsDescendantOf(model) or parent == model) then
			return true
		end
		local where = if parent:IsA("Attachment")
			then parent.WorldPosition
			elseif parent:IsA("Model") then parent:GetPivot().Position
			else parent.Position
		return (where - position).Magnitude < 4
	end, 10)
end

function BotBrain:evidenceText(ref)
	for _, item in self.S.Investigation:clipboard().evidence do
		if item.id == ref then
			return item.body
		end
	end
	return nil
end

function BotBrain:workOnTask()
	local exp = self:exp()
	-- modo de teste: só uma tarefa importa
	local focus = self.crew.options.focus
	if focus then
		for _, plan in exp.layout.tasks do
			if plan.id == focus and not self.S.Tasks:isDone(focus) then
				self.taskRole = self.index or 1
				self.state = "tarefa " .. focus
				self["task_" .. focus](self, plan)
				self:wait(0.3)
				return true
			end
		end
	end
	for _, plan in exp.layout.tasks do
		if not self.S.Tasks:isDone(plan.id) and self:claimTask(plan) then
			self.state = "tarefa " .. plan.id
			local handler = self["task_" .. plan.id]
			local ok = handler and handler(self, plan)
			if self.S.Tasks:isDone(plan.id) then
				self.crew.counters.tasks += 1
				self.crew:note(self.bot.name .. " concluiu " .. plan.id)
			elseif not ok then
				self:postpone("t" .. plan.id .. (self.taskRole or ""), 25)
			end
			return true
		end
	end
	return false
end

-- Energia e amostra rendem mais em dupla: até dois robôs por tarefa, os demais seguem explorando.
function BotBrain:claimTask(plan)
	local slots = if #self.S.Crew:active() >= 2 then 2 else 1
	for slot = 1, slots do
		local key = "t" .. plan.id .. slot
		if self.crew.claimed[key] == self or self:claim(key) then
			self.taskRole = slot
			return true
		end
	end
	return false
end

-- Quem achou a peça leva até onde ela serve.
function BotBrain:deliver()
	local player = self:player()
	if self.S.Inventory:has(player, "fusivel") then
		for _, plan in self:exp().layout.tasks do
			if plan.id == "energia" and not self.S.Tasks:isDone("energia") then
				for _, point in plan.points do
					if point.role == "fusebox" and self:cool("fusivel", 5) then
						self.state = "levando fusível"
						self:atPoint(point)
						return true
					end
				end
			end
		end
	end
	return false
end

function BotBrain:taskProgress(id)
	for _, task in self.S.Tasks:list() do
		if task.id == id then
			return task.progress
		end
	end
	return ""
end

function BotBrain:task_energia(plan)
	local player = self:player()
	if self.S.Inventory:has(player, "fusivel") then
		for _, point in plan.points do
			if point.role == "fusebox" then
				self:holdSomething("fusivel")
				return self:atPoint(point)
			end
		end
	end
	-- fusíveis ainda por achar: a busca normal dá prioridade a eles
	for _, placement in self:exp().layout.placements do
		if placement.category == "fuse" and not self:placementDone(placement) then
			self:makeRoom()
			return self:collectSomething()
		end
	end
	if self:taskProgress("energia"):find("fus") then
		if self.crew.options.focus then
			if self:deliver() then return true end
			if self:fetch(function(p) return p.category == "fuse" end) then return true end
		end
		return self:collectSomething() or self:wander() -- espera quem está trazendo
	end
	local breakers = {}
	for _, point in plan.points do
		if point.role == "breaker" then
			table.insert(breakers, point)
		end
	end
	if #self.S.Crew:active() >= 2 then
		return self:atPoint(breakers[self.taskRole] or breakers[1])
	end
	return self:atPoint(breakers[1]) and self:atPoint(breakers[2])
end

function BotBrain:panel(taskId)
	local last = self.bot:last("TaskPanel")
	return if last and last[1] and last[1].taskId == taskId then last[1] else nil
end

function BotBrain:task_relogios(plan)
	if self.taskRole ~= 1 then
		return self:collectSomething() or self:wander()
	end
	for _, point in plan.points do
		if self:atPoint(point) then
			self:wait(0.4)
			local panel = self:panel(plan.id)
			if panel then
				self.bot:send("TaskInput", plan.id, panel.stepId, self:exp().layout.case.time)
				self:wait(0.4)
			end
		end
	end
	return self.S.Tasks:isDone(plan.id)
end

function BotBrain:task_transmissao(plan)
	if self.taskRole ~= 1 then
		return self:collectSomething() or self:wander()
	end
	local console, meter
	for _, point in plan.points do
		if point.role == "console" then
			console = point
		else
			meter = point
		end
	end
	local position, spot = self:pointPosition(meter)
	if not self:goto(position, { arrive = 6, timeout = 60 }) then
		return false
	end
	local model = self:exp().world.props[spot.propId]
	local label = model and model:FindFirstChild("Leitura", true)
	local text = label and label.Text or ""
	local frequency = tonumber((text:gsub(",", "."):match("%d+%.?%d*")))
	if not frequency then
		self:usePrompt(function(prompt)
			return prompt:IsDescendantOf(model)
		end, 10, true)
		return false
	end
	if self:atPoint(console) then
		self:wait(0.3)
		local panel = self:panel(plan.id)
		if panel then
			self.bot:send("TaskInput", plan.id, panel.stepId, frequency)
			self:wait(0.6)
		end
	end
	return self.S.Tasks:isDone(plan.id)
end

function BotBrain:task_valvulas(plan)
	if self.taskRole ~= 1 then
		return self:collectSomething() or self:wander()
	end
	if not self:evidenceText("task_valvulas") then
		if self.crew.options.focus and self:fetch(function(p) return p.ref == "task_valvulas" end) then return true end
		return self:collectSomething()
	end
	for _, color in plan.data.order do
		for index, point in plan.points do
			if plan.data.colors[index] == color then
				self:atPoint(point)
			end
		end
	end
	return self.S.Tasks:isDone(plan.id)
end

function BotBrain:task_inventario(plan)
	if self.taskRole ~= 1 then
		return self:collectSomething() or self:wander()
	end
	if not self:evidenceText("task_inventario") then
		if self.crew.options.focus and self:fetch(function(p) return p.ref == "task_inventario" end) then return true end
		return self:collectSomething()
	end
	local point = plan.points[plan.data.wrong]
	if self:atPoint(point) then
		self:wait(0.3)
		local panel = self:panel(plan.id)
		if panel then
			self.bot:send("TaskInput", plan.id, panel.stepId, "baixa")
			self:wait(0.4)
		end
	end
	return self.S.Tasks:isDone(plan.id)
end

function BotBrain:task_amostra(plan)
	local pedal, sample
	for _, point in plan.points do
		if point.role == "deadman" then
			pedal = point
		else
			sample = point
		end
	end
	local alone = #self.S.Crew:active() < 2
	if self.taskRole == 1 and not alone then
		local position, spot = self:pointPosition(pedal)
		if not self:goto(position, { arrive = 5, timeout = 60 }) then
			return false
		end
		local model = self:exp().world.props[spot.propId]
		for _, prompt in self.bot:prompts(9) do
			if prompt:IsDescendantOf(model) then
				self.bot:hold(prompt, 25)
				for _ = 1, 50 do
					self:wait(0.5)
					if self.S.Tasks:isDone(plan.id) or not self:active() then
						break
					end
				end
				return self.S.Tasks:isDone(plan.id)
			end
		end
		return false
	elseif alone then
		-- sozinho: calço ou objeto pesado no pedal
		local heavy
		for slot, stack in self.S.Inventory:snapshot(self:player()).slots do
			if stack and (stack.id == "calco" or self.S.Inventory:weightOf(stack) >= 2) then heavy = slot end
		end
		if not heavy then
			return self:fetch(function(p) return p.category == "valuable" and self.S.Inventory:weightOf({ id = p.ref }) >= 2 end)
		end
		self.bot:send("HandSelect", heavy)
		self:wait(0.3)
		if not self:atPoint(pedal, { match = function(prompt) return prompt.ActionText == "PRENDER" end }) then
			return false
		end
	end
	return self:atPoint(sample)
end

-- ===== resgate =====
function BotBrain:rescueSomeone()
	for _, member in self.S.Crew:all() do
		if member.status == "captured" and member.player ~= self:player() then
			local state = self.S.Capture:of(member.player)
			if state and state.phase == "hold" then
				local key = "r" .. member.userId
				local helpers = if state.spec.creature == "plantonista" then 2 else 1
				for slot = 1, helpers do
					if self:claim(key .. slot) then
						self.state = "resgatando " .. member.name
						local ok = self:rescue(member, state)
						if ok then
							self.crew.counters.rescues += 1
							self.crew:note(self.bot.name .. " resgatou " .. member.name .. " de " .. state.spec.creature)
						else
							self:postpone(key .. slot, 6)
						end
						return true
					end
				end
			end
		end
	end
	return false
end

function BotBrain:rescue(member, state)
	local kind = state.spec.creature
	local function captive()
		return member.status == "captured" and self.S.Capture:of(member.player) == state
	end
	local position = state.cframe.Position
	if not self:goto(position, { arrive = 6, run = true, brave = true, timeout = 40 }) then
		return false
	end
	for _ = 1, 24 do
		if not captive() then
			return member.status == "active"
		end
		if kind == "surdina" then
			-- três barulhos fortes em sequência
			self.bot:send("RadioSend", "facam_barulho")
			local flash = self.S.Inventory:has(self:player(), "sinalizador") or self.S.Inventory:has(self:player(), "flash")
			if flash and self:cool("barulho_item", 2) then
				self:holdSomething(flash.id)
				self:wait(0.2)
				self.bot:send("UseItem", "primary", Vector3.new(0, 0, -1))
			end
			self:wait(1.4)
		elseif kind == "observado" then
			-- apagar a lanterna antes de puxar
			local hand = self.S.Inventory:hand(self:player())
			if hand and hand.on then
				self.bot:send("UseItem", "primary")
				self:wait(0.3)
			end
		elseif kind == "acompanhante" then
			self:holdSomething()
		end
		self:usePrompt(function()
			return true
		end, 12, true)
		self:wait(0.4)
	end
	return member.status == "active"
end

-- ===== saída =====
function BotBrain:tasksLeft()
	local left = 0
	for _, plan in self:exp().layout.tasks do
		if not self.S.Tasks:isDone(plan.id) then
			left += 1
		end
	end
	return left
end

function BotBrain:leaveIfTime()
	local elapsed = self:exp():elapsed()
	if elapsed > (self.crew.options.leaveAt or 760) then
		return self:leave()
	end
	return false
end

function BotBrain:leave()
	local exits = self.S.Extraction:exits()
	table.sort(exits, function(a, b)
		local function score(exit)
			local base = if exit.state == "open" or exit.state == "departing"
				then 0
				elseif exit.state == "calling" then 1
				elseif exit.state == "ready" then 2
				else 4
			if exit.state == "gone" then
				base = 99
			end
			return base + (if exit.official then 0 else 0.5) + (if self.crew.exitFailed and self.crew.exitFailed[exit.id] then 3 else 0)
		end
		return score(a) < score(b)
	end)
	local exit = exits[1]
	if not exit or exit.state == "gone" then
		return false
	end
	self.state = "saindo por " .. exit.id .. " (" .. exit.state .. ")"
	local exp = self:exp()
	local spots = {}
	for _, spot in exp.layout.spots do
		if spot.kind == "exit" and spot.roomId == exit.roomId then
			spots[spot.tag] = spot
		end
	end
	local function world(spot)
		return exp.world:toWorld(Vector3.new(spot.x, spot.y, spot.z))
	end
	if exit.state == "open" or exit.state == "departing" or exit.state == "calling" then
		self:holdSomething()
		if exit.id == "escada" then
			for slot = 6, 1, -1 do
				if self.S.Inventory:weight(self:player()) > 9 and slot ~= self.S.Inventory:snapshot(self:player()).selected then
					self.bot:send("DropItem", if slot == 6 then 0 else slot)
					self:wait(0.3)
				end
			end
		end
		if self:goto(world(spots.zone), { arrive = 4, run = true, timeout = 60 }) then
			self:wait(1)
			if exit.state == "open" then
				self:usePrompt(function(prompt)
					return prompt.ActionText == "SUBIR" or prompt.ActionText == "PARTIR"
				end, 14, true)
			end
			self:wait(1)
		end
		return true
	end
	-- acionar: chave, manivela, agulha, corrente, painel. Um robô por peça.
	self.crew.exitSince = self.crew.exitSince or {}
	self.crew.exitSince[exit.id] = self.crew.exitSince[exit.id] or self:clock()
	if self:clock() - self.crew.exitSince[exit.id] > 150 then
		self.crew.exitFailed = self.crew.exitFailed or {}
		if not self.crew.exitFailed[exit.id] then
			self.crew.exitFailed[exit.id] = true
			self.crew:note("saída " .. exit.id .. " não abriu em 150 s; tentando a outra")
		end
	end
	local steps = { { "crank", "GIRAR A MANIVELA" }, { "switch", "VIRAR A AGULHA" }, { "panel", nil } }
	for _, step in steps do
		local tag, verb = step[1], step[2]
		local spot = spots[tag]
		-- com energia ninguém precisa da manivela do elevador
		if tag == "crank" and exit.id == "elevador" and self.S.Power:isOn("B") then
			spot = nil
		end
		if spot and self:claim("x" .. exit.id .. tag) then
			local position = world(spot)
			if self:goto(position, { arrive = 5, run = true, timeout = 60 }) then
				self:usePrompt(function(prompt)
					local text = prompt.ActionText
					if verb then
						return text == verb
					end
					return text == "CHAMAR O ELEVADOR" or text == "USAR A CHAVE" or text == "DAR PARTIDA" or text == "SOLTAR O FREIO" or text == "FORÇAR A CORRENTE"
				end, 14, true)
			end
			self.crew.claimed["x" .. exit.id .. tag] = nil
			self.blocked["x" .. exit.id .. tag] = self:clock() + 2
			return true
		end
	end
	if spots.zone then
		self:goto(world(spots.zone), { arrive = 5, timeout = 60 })
	end
	self:wait(1)
	return true
end

return BotBrain
