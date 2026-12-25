--!strict
--[[
	Extraction — as duas saídas do mapa. locked → ready → calling → open → departing → (volta | gone).
	A saída que sobra nunca some: ninguém fica preso por causa de quem foi embora.
	Na catraca, cada pessoa é avaliada pelo que tem NAS MÃOS (Norma nº 1); no ato final, a regra se inverte (Norma nº 10).
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Exits = require(Shared.Config.Exits)
local Lines: any = require(Shared.Content.Lines)
local Net = require(Shared.Net)
local Types = require(Shared.Types)
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)
local Sfx = require(script.Parent.Parent.Sfx)
local Common = require(script.Parent.Parent.Expedition.Common)

local ZONE = 7.5
local DEPART_COUNT = 8
local CRANK_NEEDED = 9 -- segundos de manivela somados (trava a cada volta: soltar não perde)
local HAND_CRANK_SCALE = 2 -- elevador sem energia: o dobro do tempo
local FORCE_CHAIN = 12
local BAND3_DELAY = 1.3
local AMBULANCE_KEY = "chave_ambulancia"
local LOOPS: { [string]: string } =
	{ elevador = "elevador_loop", doca = "ambulancia_loop", trilhos = "vagonete_loop", escada = "alarme_loop" }
-- objetos da sala de saída que se abrem quando a condução chega
local GATES = { elev_porta = true, portao_doca = true, porta_corta_fogo = true }

type Exit = {
	plan: Types.ExitPlan,
	def: any,
	state: string,
	eta: number,
	needs: { [string]: boolean },
	crank: number,
	cranking: { [Player]: boolean },
	trips: number,
	charged: boolean,
	known: boolean,
	zone: Vector3,
	spots: { [string]: Types.Spot },
	handles: { [string]: Api.InteractHandle },
	stopNoise: (() -> ())?,
	loopAt: number,
	slow: number,
}

local Extraction: any = { rate = 0.25, _exits = {} :: { Exit }, _exp = nil :: Api.Expedition? }

function Extraction:exits(): { any }
	local out = {}
	for _, exit: Exit in self._exits do
		table.insert(out, {
			id = exit.plan.id,
			roomId = exit.plan.roomId,
			official = exit.plan.official,
			state = exit.state,
			known = exit.known,
			eta = if exit.eta > 0 then math.max(0, exit.eta - Common.now()) else nil,
		})
	end
	return out
end

local function props(exp: Api.Expedition, exit: Exit, test: (kind: string) -> boolean): { Model }
	local out = {}
	for _, prop in exp.layout.props do
		if prop.roomId == exit.plan.roomId and test(prop.kind) then
			table.insert(out, exp.world.props[prop.id])
		end
	end
	return out
end

function Extraction:_gates(exit: Exit, open: boolean)
	for _, model in
		props(self._exp, exit, function(kind)
			return GATES[kind] == true
		end)
	do
		Common.mechanism(model, open)
	end
end

function Extraction:_label(exit: Exit, text: string)
	for _, model in
		props(self._exp, exit, function()
			return true
		end)
	do
		Common.setLabel(model, "Estado", text)
	end
end

function Extraction:_set(exit: Exit, state: string)
	exit.state = state
	S.Investigation:sync()
	self:_refresh(exit)
end

function Extraction:_other(exit: Exit): Exit?
	for _, other: Exit in self._exits do
		if other ~= exit then
			return other
		end
	end
	return nil
end

local function met(exit: Exit): boolean
	for _, need in exit.def.needs do
		if need ~= "power" and not exit.needs[need] then
			return false
		end
	end
	return true
end

-- textos e disponibilidade de cada peça conforme o estado
function Extraction:_refresh(exit: Exit)
	local id, state = exit.plan.id, exit.state
	local waiting = state == "locked" or state == "ready"
	local panel = exit.handles.panel
	if panel then
		if id == "elevador" then
			panel:setText("CHAMAR O ELEVADOR", if S.Power:isOn("B") then "Painel" else "Painel apagado")
			panel:setEnabled(waiting)
		elseif id == "doca" then
			panel:setText(if exit.needs.key then "DAR PARTIDA" else "USAR A CHAVE", "Ambulância")
			panel:setEnabled(waiting)
		elseif id == "trilhos" then
			panel:setText("SOLTAR O FREIO", "Vagonete")
			panel:setEnabled(waiting)
		else
			panel:setText("FORÇAR A CORRENTE", "Porta corta-fogo")
			panel:setEnabled(waiting)
		end
	end
	for _, tag in { "crank", "switch" } do
		local handle = exit.handles[tag]
		if handle then
			handle:setEnabled(waiting and not exit.needs[tag])
		end
	end
	if exit.handles.depart then
		exit.handles.depart:setEnabled(state == "open")
	end
end

-- ===== chamar =====
-- A oficial é da Curadoria, e ela não assina formulário em branco. A de emergência não pergunta nada (e cobra caro).
function Extraction:_owed(exit: Exit): string?
	if not exit.plan.official then
		return nil
	end
	for _, value in S.Investigation.report do
		if value then
			return nil
		end
	end
	for _, plan in (self._exp :: Api.Expedition).layout.tasks do
		if S.Tasks:isDone(plan.id) then
			return nil
		end
	end
	return "A Curadoria não assina formulário em branco. Preencham uma lacuna ou concluam uma tarefa."
end

function Extraction:_call(exit: Exit, slow: number, player: Player?)
	local exp = self._exp
	if not exp or (exit.state ~= "locked" and exit.state ~= "ready") then
		return
	end
	local seconds = exit.def.callTime * slow
	if exit.plan.official and S.Vacancy:band() == 3 then
		seconds *= BAND3_DELAY
	end
	exit.slow = slow
	exit.eta = Common.now() + seconds
	exit.known = true
	if not exit.charged then
		exit.charged = true
		S.Vacancy:add(exit.def.vacancy, "extração", player)
	end
	self:_noise(exit, true)
	S.Creatures:event("extraction", { roomId = exit.plan.roomId })
	S.Radio:curator(Lines.Exit[exit.plan.id] or `Saída acionada: {exit.def.name}.`, 1)
	if exit.plan.id == "escada" then
		S.Power:alarm(true)
	end
	self:_set(exit, "calling")
end

function Extraction:_noise(exit: Exit, on: boolean)
	if exit.stopNoise then
		exit.stopNoise()
		exit.stopNoise = nil
	end
	if on then
		exit.stopNoise = S.Noise:continuous(function()
			return exit.zone
		end, exit.def.noise, "extraction", nil)
	end
end

function Extraction:_arrive(exit: Exit)
	exit.eta = Common.now() + exit.def.openTime
	self:_noise(exit, exit.plan.id == "escada")
	self:_gates(exit, true)
	self:_label(exit, "ABERTO")
	Sfx.at("portao_ferro", exit.zone)
	S.Radio:curator(
		if exit.plan.id == "escada"
			then "A escada está livre. Um de cada vez, sem carga demais."
			else `{exit.def.name} no lugar. Confiram as mãos.`
	)
	self:_set(exit, "open")
end

function Extraction:_inZone(exit: Exit): { Api.CrewMember }
	local out = {}
	for _, member in S.Crew:active() do
		if Common.flat(member.position, exit.zone) <= ZONE then
			table.insert(out, member)
		end
	end
	return out
end

-- a pessoa pode passar na catraca? (peso na escada; mãos vazias no ato final)
function Extraction:_refuses(exit: Exit, player: Player): string?
	local limit = exit.def.maxWeight
	if limit then
		local weight = S.Inventory:weight(player)
		if weight > limit then
			return string.format("Peso demais para a escada: %.1f kg, o limite é %d kg.", weight, limit)
		end
	end
	if self:_finaleOn() and not S.Inventory:emptyHanded(player) then
		return "Está tudo no lugar. Agora, de mãos vazias."
	end
	return nil
end

function Extraction:_finaleOn(): boolean
	return self._exp ~= nil and self._exp.finale and (S.Secrets :: any):returned() == true
end

function Extraction:_board(exit: Exit, member: Api.CrewMember)
	local player = member.player
	local outcome = "extracted"
	if (player:GetAttribute("HeldBy") or "") ~= "" then
		outcome = "accompanied"
	elseif S.Inventory:emptyHanded(player) then
		outcome = "emptyHanded"
	end
	member.outcome = outcome
	local finale = self:_finaleOn()
	Sfx.at("catraca", exit.zone)
	for _, model in
		props(self._exp, exit, function(kind)
			return kind == "catraca_saida"
		end)
	do
		Common.mechanism(model, true)
	end
	Net.fire(
		player,
		"Cutscene",
		if finale then "finale" else "extract",
		{ exit = exit.plan.id, outcome = outcome, official = exit.plan.official }
	)
	S.Crew:setStatus(player, "extracted")
end

function Extraction:_depart(exit: Exit)
	local left = {}
	for _, member in self:_inZone(exit) do
		local reason = self:_refuses(exit, member.player)
		if reason then
			Common.toast(member.player, reason, "bad")
		else
			table.insert(left, member)
		end
	end
	self:_gates(exit, false)
	self:_noise(exit, false)
	for _, member in left do
		self:_board(exit, member)
	end
	exit.trips -= 1
	local remaining = #S.Crew:active()
	if remaining == 0 then
		self:_set(exit, "gone")
		return
	end
	for _, member in S.Crew:all() do
		if member.status == "captured" then
			S.Radio:curator(`Ainda falta gente lá dentro: {member.name}.`, 2)
			break
		end
	end
	local other = self:_other(exit)
	if exit.trips <= 0 and other and other.state ~= "gone" then
		exit.eta = 0
		self:_label(exit, "FORA DE SERVIÇO")
		self:_set(exit, "gone")
	else
		-- volta para buscar quem ficou
		exit.eta = Common.now() + math.max(exit.def.returnTime, 25)
		self:_noise(exit, true)
		self:_set(exit, "calling")
	end
end

-- ===== peças da sala =====
function Extraction:_wire(exp: Api.Expedition, exit: Exit)
	local id = exit.plan.id
	local function at(tag: string): BasePart?
		local spot = exit.spots[tag]
		return if spot then Common.anchor(exp, spot.id, "Saida_" .. tag) else nil
	end
	local function here(player: Player): (boolean, string?)
		local inside, reason = Common.sameRoom(exp, player, exit.plan.roomId)
		if not inside then
			return false, reason
		end
		local owed = if exit.state == "locked" or exit.state == "ready" then self:_owed(exit) else nil
		return owed == nil, owed
	end
	local panel = at("panel")
	if panel then
		local spec: Api.InteractSpec
		if id == "elevador" then
			spec = {
				action = "CHAMAR O ELEVADOR",
				object = "Painel",
				hold = 0.6,
				can = here,
				lineOfSight = false,
				run = function(player)
					if S.Power:isOn("B") then
						self:_call(exit, 1, player)
					else
						Common.toast(player, "Sem energia. Religuem o gerador ou subam na manivela.", "bad")
					end
				end,
			}
		elseif id == "doca" then
			spec = {
				action = "USAR A CHAVE",
				object = "Ambulância",
				hold = 0.8,
				can = here,
				lineOfSight = false,
				run = function(player)
					if not exit.needs.key then
						local key = S.Inventory:has(player, AMBULANCE_KEY)
						if not key then
							Common.toast(player, "Falta a chave da ambulância. Alguém a tirou do claviculário.", "bad")
							return
						end
						S.Inventory:remove(player, key.uid)
						exit.needs.key = true
						Sfx.at("chaves", exit.zone)
						self:_progress(exit)
					elseif not exit.needs.crank then
						Common.toast(player, "O portão ainda está fechado. Girem a manivela.", "bad")
					else
						self:_call(exit, 1, player)
					end
				end,
			}
		elseif id == "trilhos" then
			spec = {
				action = "SOLTAR O FREIO",
				object = "Vagonete",
				hold = 1.2,
				can = here,
				lineOfSight = false,
				run = function(player)
					if exit.needs.switch then
						self:_call(exit, 1, player)
					else
						Common.toast(player, "A agulha está virada para o desvio morto.", "bad")
					end
				end,
			}
		else
			spec = {
				action = "FORÇAR A CORRENTE",
				object = "Porta corta-fogo",
				hold = FORCE_CHAIN,
				can = here,
				lineOfSight = false,
				run = function(player)
					self:_break(exit, player)
				end,
			}
			Common.registerTarget(panel, {
				alicate = function(player: Player)
					if exit.needs.chain then
						return false
					end
					S.Noise:emit(exit.zone, Balance.Noise.cut, "cut", player)
					self:_break(exit, player)
					return true
				end,
				pe_de_cabra = function(player: Player)
					if exit.needs.chain then
						return false
					end
					S.Noise:emit(exit.zone, Balance.Noise.crowbar, "crowbar", player)
					self:_break(exit, player)
					return true
				end,
			})
		end
		exit.handles.panel = S.Interact:add(panel, spec)
	end
	local crank = at("crank")
	if crank then
		local model = Common.propOf(exp, exit.spots.crank.id)
		exit.handles.crank = S.Interact:add(crank, {
			action = "GIRAR A MANIVELA",
			object = if id == "elevador" then "Subir sem energia" else "Portão",
			can = here,
			lineOfSight = false,
			holding = function(player: Player, on: boolean)
				exit.cranking[player] = on or nil
				Common.mechanism(model, next(exit.cranking) ~= nil)
			end,
		})
	end
	local switch = at("switch")
	if switch then
		local model = Common.propOf(exp, exit.spots.switch.id)
		exit.handles.switch = S.Interact:add(switch, {
			action = "VIRAR A AGULHA",
			object = "Alavanca dos trilhos",
			hold = 1.8,
			can = here,
			lineOfSight = false,
			run = function()
				exit.needs.switch = true
				Common.mechanism(model, true)
				Sfx.at("portao_ferro", exit.zone)
				self:_progress(exit)
			end,
		})
	end
	local gate = at("turnstile")
	if gate then
		exit.handles.depart = S.Interact:add(gate, {
			action = if id == "escada" then "SUBIR" else "PARTIR",
			object = "Mostre as mãos",
			hold = 1.2,
			distance = 13,
			lineOfSight = false,
			enabled = false,
			can = here,
			run = function(player: Player)
				local reason = self:_refuses(exit, player)
				if reason then
					Common.toast(player, reason, "bad")
					return
				end
				if id == "escada" then
					local member = S.Crew:member(player)
					if member then
						self:_board(exit, member)
					end
				elseif exit.state == "open" then
					exit.eta = Common.now() + DEPART_COUNT
					Common.toastCrew(`Partida em {DEPART_COUNT} segundos.`, "bad")
					self:_set(exit, "departing")
				end
			end,
		})
	end
end

function Extraction:_break(exit: Exit, player: Player)
	exit.needs.chain = true
	Sfx.at("corrente", exit.zone)
	self:_call(exit, 1, player)
end

function Extraction:_progress(exit: Exit)
	if exit.state == "locked" and met(exit) then
		self:_set(exit, "ready")
	else
		self:_refresh(exit)
	end
end

-- ===== ciclo =====
function Extraction:tick(exp: Api.Expedition, dt: number)
	local now = Common.now()
	for _, exit: Exit in self._exits do
		if not exit.known then
			for _, member in S.Crew:active() do
				if member.roomId == exit.plan.roomId then
					exit.known = true
					self:_refresh(exit)
					S.Investigation:sync()
					break
				end
			end
		end
		local hands = 0
		for player in exit.cranking do
			if S.Crew:member(player) and Common.isActive(player) then
				hands += 1
			else
				exit.cranking[player] = nil
			end
		end
		if hands > 0 and (exit.state == "locked" or exit.state == "ready") then
			exit.crank += dt * (1 + (hands - 1) * 0.6)
			if now >= exit.loopAt then
				exit.loopAt = now + 1.5
				Sfx.at("manivela", exit.zone)
				S.Noise:emit(exit.zone, Balance.Noise.crowbar * 0.6, "crank", nil)
			end
			if exit.crank >= CRANK_NEEDED then
				exit.needs.crank = true
				if exit.plan.id == "elevador" then
					self:_call(exit, HAND_CRANK_SCALE, nil)
				else
					self:_gates(exit, true)
					self:_progress(exit)
				end
			end
		end
		if (exit.state == "calling" or (exit.state == "open" and exit.plan.id == "escada")) and now >= exit.loopAt then
			exit.loopAt = now + 6
			Sfx.at(LOOPS[exit.plan.id], exit.zone, { range = 140 })
		end
		if exit.state == "calling" then
			self:_label(exit, tostring(math.max(0, math.ceil(exit.eta - now))))
			if now >= exit.eta then
				self:_arrive(exit)
			end
		elseif exit.state == "open" and exit.plan.id ~= "escada" then
			local aboard, active = self:_inZone(exit), S.Crew:active()
			if #aboard > 0 and #aboard == #active then
				-- equipe inteira a bordo: não há por que esperar
				exit.eta = math.min(exit.eta, now + DEPART_COUNT)
				self:_set(exit, "departing")
			elseif now >= exit.eta then
				if #aboard > 0 then
					self:_depart(exit)
				else
					exit.eta = now + exit.def.openTime -- ninguém embarcou: espera mais uma vez
				end
			end
		elseif exit.state == "departing" and now >= exit.eta then
			if #self:_inZone(exit) == 0 then
				exit.eta = now + exit.def.openTime
				self:_set(exit, "open")
			else
				self:_depart(exit)
			end
		end
	end
	-- a chave saiu do mapa com alguém: a Curadoria manda outra
	self._keyCheck = (self._keyCheck or 0) - dt
	if self._keyCheck <= 0 then
		self._keyCheck = 5
		for _, exit: Exit in self._exits do
			if exit.plan.id == "doca" and not exit.needs.key and exit.state == "locked" then
				Common.ensureItem(exp, AMBULANCE_KEY, 1, "Deixamos uma cópia da chave da ambulância na recepção.")
			end
		end
	end
end

function Extraction:onExpedition(exp: Api.Expedition)
	self._exp = exp
	self._exits = {}
	for _, plan in exp.layout.exits do
		local spots: { [string]: Types.Spot } = {}
		for _, spot in exp.layout.spots do
			if spot.kind == "exit" and spot.roomId == plan.roomId and spot.tag then
				spots[spot.tag] = spot
			end
		end
		local def = Exits[plan.id]
		local exit: Exit = {
			plan = plan,
			def = def,
			state = "locked",
			eta = 0,
			needs = {},
			crank = 0,
			cranking = {},
			trips = def.trips,
			charged = false,
			known = false,
			zone = exp.world:spotCFrame(spots.zone.id).Position,
			spots = spots,
			handles = {},
			stopNoise = nil,
			loopAt = 0,
			slow = 1,
		}
		table.insert(self._exits, exit)
		self:_wire(exp, exit)
	end
	for _, exit: Exit in self._exits do
		if exit.plan.id == "elevador" then
			exit.state = "ready"
		end
		self:_refresh(exit)
	end
end

-- expansão "Sala de Rádio": a equipe já desce sabendo qual é a saída oficial
function Extraction:onBegin(exp: Api.Expedition)
	local host = S.Base:host()
	local profile = if host then S.Profiles:get(host) else nil
	if profile and profile.expansions.sala_radio then
		for _, exit: Exit in self._exits do
			if exit.plan.official then
				exit.known = true
				local room = exp.layout.rooms[exit.plan.roomId]
				S.Radio:curator(`Saída oficial de pé: {exit.def.name}, sala {room.number}.`, 9)
			end
		end
	end
end

function Extraction:onFinish(_exp: Api.Expedition)
	for _, exit: Exit in self._exits do
		self:_noise(exit, false)
	end
end

function Extraction:onCleanup(_exp: Api.Expedition)
	self._exits = {}
	self._exp = nil
end

return Extraction
