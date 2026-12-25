--!strict
--[[
	Equipment — o que acontece quando alguém usa o que tem na mão. As regras de cada item ficam em Server/Equipment/<Família>;
	aqui ficam as peças comuns: mira, tempo de execução, aparelhos no chão, som contínuo, bateria e alvos.

	Alvos de outros serviços (corrente, pedal, quadro, câmara):
	    S.Equipment:registerTarget(model, { alicate = function(player, stack) ... return true end }) -> função que desfaz
	Usar o item mirando no alvo chama a função; `true` = funcionou, e então um uso é gasto (`false` = nada mudou).

	Atributos no Player: UseAnim, UseAnimAt, UseTime (duração da ação em curso, 0 = instantânea ou interrompida), RadioOpen,
	NeedleValue, NeedleDir, StampedUntil, HandsFastUntil.
	Consultas para os outros serviços: handSpeed, concealment, roomHas, attached.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Artifacts = require(Shared.Config.Artifacts)
local Balance = require(Shared.Config.Balance)
local Items = require(Shared.Config.Items)
local ItemModels = require(Shared.Models.ItemModels)
local Net = require(Shared.Net)
local Progress = require(Shared.Config.Progress)
local Types = require(Shared.Types)
local Trove = require(Shared.Util.Trove)
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)
local Sfx = require(script.Parent.Parent.Sfx)

type ItemStack = Types.ItemStack

local USE_COOLDOWN = 0.2
local HEAD_HEIGHT = 1.6 -- olhos acima do HumanoidRootPart
local REACH = 9
local CHANNEL_DRIFT = 3.5 -- studs: andar mais que isso interrompe
local LOOP_CHUNK = 4 -- sons contínuos são renovados em trechos: quem chega depois ouve, quem recolhe silencia
local LOOP_OVERLAP = 0.3
local PLACE_REACH = 10
local PLACE_DROP = 14 -- procura o chão abaixo do ponto mirado
local FLOOR_NORMAL = 0.7
local WALL_PULLBACK = 1.2
local DEAD = 0.0001
local INSTANT = 0.05

local DOOR_TOOLS = { pe_de_cabra = true, gazua = true, alicate = true, calco = true }
local FAMILIES = { "Lights", "Comms", "Detectors", "Tools", "Defense", "Supplies", "Anomalies" }

export type Placed = {
	uid: string,
	id: string,
	model: Model,
	position: Vector3,
	stack: ItemStack,
	on: boolean,
	owner: Player?,
	trove: Trove.Trove,
	data: { [string]: any },
}
type Channel = {
	at: number,
	seconds: number,
	from: Vector3,
	uid: string,
	done: () -> (),
	fail: ((reason: string) -> ())?,
}
type Loop = { name: string, part: () -> BasePart?, options: { [string]: any }, nextAt: number }

local Equipment = {
	rate = 0.1,
	_items = {} :: { [string]: any },
	_families = {} :: { any },
	_targets = {} :: { [Instance]: { [string]: (Player, ItemStack) -> boolean } }, -- referência forte: tabela fraca perderia o alvo
	_placed = {} :: { [string]: Placed },
	_channels = {} :: { [Player]: Channel },
	_loops = {} :: { [any]: Loop },
	_lastUse = {} :: { [Player]: number },
	_stamped = {} :: { [Player]: number },
	_haste = {} :: { [Player]: number },
}

-- ===== peças comuns, usadas pelas famílias =====
function Equipment:_toast(player: Player, text: string, style: string?)
	Net.fire(player, "Toast", text, style or "info")
end

function Equipment:_root(player: Player): BasePart?
	local character = player.Character
	return if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

function Equipment:_eye(player: Player): Vector3?
	local root = self:_root(player)
	return if root then root.Position + Vector3.new(0, HEAD_HEIGHT, 0) else nil
end

function Equipment:_look(player: Player, direction: Vector3?): Vector3
	if direction and direction.Magnitude > 0.5 then
		return direction.Unit
	end
	local member = S.Crew:member(player)
	if member and member.look.Magnitude > 0.5 then
		return member.look.Unit
	end
	local root = self:_root(player)
	return if root then root.CFrame.LookVector else Vector3.new(0, 0, -1)
end

-- O dono anima as próprias mãos; os colegas veem pelo mesmo atributo.
function Equipment:_animate(player: Player, animation: string, seconds: number?)
	player:SetAttribute("UseAnim", animation)
	player:SetAttribute("UseTime", seconds or 0)
	player:SetAttribute("UseAnimAt", Workspace:GetServerTimeNow())
end

function Equipment:_params(player: Player?): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	local creatures = Workspace:FindFirstChild("Criaturas")
	if creatures then
		table.insert(ignore, creatures)
	end
	params.FilterDescendantsInstances = ignore
	return params
end

function Equipment:_aim(player: Player, direction: Vector3?, range: number?): RaycastResult?
	local eye = self:_eye(player)
	if not eye then
		return nil
	end
	return Workspace:Raycast(eye, self:_look(player, direction) * (range or REACH), self:_params(player))
end

-- Porta mirada; sem acerto direto (porta aberta sai do caminho do raio), a mais próxima bem à frente.
function Equipment:_aimDoor(player: Player, direction: Vector3?): number?
	local exp = S.Session.exp
	local eye = self:_eye(player)
	if not exp or not eye then
		return nil
	end
	local hit = self:_aim(player, direction)
	local node: Instance? = if hit then hit.Instance else nil
	while node and node ~= Workspace do
		local id = node:GetAttribute("DoorId")
		if type(id) == "number" then
			return id
		end
		node = node.Parent
	end
	local look = self:_look(player, direction)
	local id = S.Doors:near(eye + look * (REACH / 2), REACH / 2)
	if not id then
		return nil
	end
	local door = exp.layout.doors[id]
	local center = exp.world:toWorld(Vector3.new(door.x, door.floorY + door.height / 2, door.z))
	local flat = Vector3.new(center.X - eye.X, 0, center.Z - eye.Z)
	local ahead = Vector3.new(look.X, 0, look.Z)
	local facing = flat.Magnitude < 2 or ahead.Magnitude < 0.05 or flat.Unit:Dot(ahead.Unit) > 0.6
	return if facing and flat.Magnitude <= REACH + door.width / 2 then id else nil
end

-- Colega mirado (cone) ao alcance da mão.
function Equipment:_aimMate(player: Player, direction: Vector3?, range: number, statuses: { [string]: boolean }): Api.CrewMember?
	local eye = self:_eye(player)
	if not eye then
		return nil
	end
	local look = self:_look(player, direction)
	local best, bestDot = nil, 0.75
	for _, member in S.Crew:all() do
		local root = if member.player ~= player and statuses[member.status] then self:_root(member.player) else nil
		if root then
			local offset = root.Position + Vector3.new(0, HEAD_HEIGHT / 2, 0) - eye
			if offset.Magnitude <= range then
				local dot = if offset.Magnitude < 1 then 1 else offset.Unit:Dot(look)
				if dot > bestDot then
					best, bestDot = member, dot
				end
			end
		end
	end
	return best
end

-- Gasta um uso. O texto avisa quando acaba, para ninguém contar com o que não tem mais.
function Equipment:_spend(player: Player, stack: ItemStack): boolean
	local ok = S.Inventory:useCharge(player, stack.uid, 1)
	if ok and stack.uses == 0 then
		self:_toast(player, `{Items[stack.id].name}: acabou.`)
	end
	return ok
end

-- Ação demorada: parar de mirar não importa, mas andar, trocar de item ou ser pego interrompe.
function Equipment:_channel(
	player: Player,
	stack: ItemStack,
	seconds: number,
	animation: string,
	done: () -> (),
	fail: ((string) -> ())?
): boolean
	local root = self:_root(player)
	if self._channels[player] or not root then
		return false
	end
	self._channels[player] =
		{ at = Workspace:GetServerTimeNow(), seconds = seconds, from = root.Position, uid = stack.uid, done = done, fail = fail }
	self:_animate(player, animation, seconds)
	return true
end

function Equipment:_stopChannel(player: Player, reason: string?)
	local channel = self._channels[player]
	if not channel then
		return
	end
	self._channels[player] = nil
	if player.Parent == Players then
		player:SetAttribute("UseTime", 0)
	end
	if reason then
		if channel.fail then
			channel.fail(reason)
		end
		self:_toast(player, reason, "bad")
	end
end

function Equipment:_tickChannels(now: number)
	for player, channel in table.clone(self._channels) do
		local member = S.Crew:member(player)
		local root = self:_root(player)
		local hand = S.Inventory:hand(player)
		if not member or member.status ~= "active" or not root then
			self:_stopChannel(player)
		elseif not hand or hand.uid ~= channel.uid then
			self:_stopChannel(player, "Você parou no meio.")
		elseif (root.Position - channel.from).Magnitude > CHANNEL_DRIFT then
			self:_stopChannel(player, "Você saiu do lugar e parou no meio.")
		elseif now - channel.at >= channel.seconds then
			self:_stopChannel(player)
			channel.done()
		end
	end
end

-- Som contínuo preso a uma peça que pode se mover (a mão de alguém) ou sumir (foi recolhida).
function Equipment:_startLoop(key: any, name: string, part: () -> BasePart?, options: { [string]: any }?)
	if not self._loops[key] then
		self._loops[key] = { name = name, part = part, options = options or {}, nextAt = 0 }
	end
end

function Equipment:_stopLoop(key: any)
	self._loops[key] = nil
end

function Equipment:_tickLoops(now: number)
	for key, loop in self._loops do
		if now >= loop.nextAt then
			local part = loop.part()
			if not part then
				self._loops[key] = nil
			else
				loop.nextAt = now + LOOP_CHUNK
				local options = table.clone(loop.options)
				options.seconds = LOOP_CHUNK + LOOP_OVERLAP
				local range = loop.options.range or 90
				for _, player in Players:GetPlayers() do
					local root = self:_root(player)
					if not root or (root.Position - part.Position).Magnitude <= range then
						Net.fire(player, "Sound", loop.name, part, options)
					end
				end
			end
		end
	end
end

-- Segundos de uso ligado, já com a melhoria de pilhas.
function Equipment:_capacity(player: Player?, id: string): number
	local upgrade = if player and player.Parent == Players then S.Profiles:upgrade(player, "baterias") else 0
	return (Items[id].battery or 1) * (1 + upgrade * Progress.Upgrades.baterias.step)
end

-- Chão mirado: ponto plano, ao alcance, dentro da malha e sem parede no meio.
function Equipment:_floorAim(player: Player, direction: Vector3?): (Vector3?, string?)
	local exp = S.Session.exp
	local eye = self:_eye(player)
	if not exp or not eye then
		return nil, nil
	end
	local look = self:_look(player, direction)
	local params = self:_params(player)
	local hit = Workspace:Raycast(eye, look * PLACE_REACH, params)
	local point = if hit then hit.Position else eye + look * PLACE_REACH
	if not hit or hit.Normal.Y < FLOOR_NORMAL then
		if hit then
			point += hit.Normal * WALL_PULLBACK
		end
		hit = Workspace:Raycast(point + Vector3.new(0, 0.2, 0), Vector3.new(0, -PLACE_DROP, 0), params)
	end
	if not hit or hit.Normal.Y < FLOOR_NORMAL then
		return nil, "Não há onde apoiar aqui."
	end
	local at = exp.world:toLocal(hit.Position)
	local here = exp.world:toLocal(eye)
	if exp.nav:roomAt(at.X, at.Z) == 0 or not exp.nav:sees(here.X, here.Z, at.X, at.Z, S.Doors:closedForSight()) then
		return nil, "Não há onde apoiar aqui."
	end
	return hit.Position, nil
end

-- Põe um aparelho no chão. O objeto sai do inventário (ou é uma unidade dele) e passa a existir em `_placed`.
function Equipment:_place(player: Player, stack: ItemStack, cframe: CFrame): Placed
	local exp = S.Session.exp :: Api.Expedition
	local model = ItemModels.build(stack.id, cframe)
	model:SetAttribute("ItemId", stack.id)
	model:SetAttribute("Uid", stack.uid)
	model:SetAttribute("On", stack.on == true)
	local folder = exp.world.root:FindFirstChild("Itens") or exp.world.root
	model.Parent = folder
	local placed: Placed = {
		uid = stack.uid,
		id = stack.id,
		model = model,
		position = cframe.Position,
		stack = stack,
		on = stack.on == true,
		owner = player,
		trove = exp.trove:extend(),
		data = {},
	}
	placed.trove:add(model)
	self._placed[stack.uid] = placed
	Sfx.at("item_soltar", cframe.Position)
	S.Noise:emit(cframe.Position, Balance.Noise.drop, "drop", player)
	self:_animate(player, "place")
	return placed
end

function Equipment:_unplace(placed: Placed)
	if self._placed[placed.uid] == placed then
		self._placed[placed.uid] = nil
		self:_stopLoop(placed)
		placed.trove:clean()
	end
end

-- "RECOLHER": devolve o aparelho inteiro ao inventário; se não couber, ele continua no chão.
function Equipment:_pickupPrompt(placed: Placed, before: (() -> ())?)
	local handle = S.Interact:add(placed.model, {
		action = "RECOLHER",
		object = Items[placed.id].name,
		lineOfSight = false,
		run = function(player: Player)
			if self._placed[placed.uid] ~= placed then
				return
			end
			local ok, reason = (S.Inventory :: any):fits(player, placed.stack)
			if not ok then
				self:_toast(player, reason or "Não cabe.", "bad")
				return
			end
			if before then
				before()
			end
			self:_unplace(placed)
			S.Inventory:give(player, placed.stack)
			self:_animate(player, "pickup")
			Sfx.at("item_pegar", placed.position)
		end,
	})
	placed.trove:add(function()
		handle:destroy()
	end)
end

-- ===== alvos de outros serviços =====
function Equipment:registerTarget(instance: Instance, handlers: { [string]: (Player, ItemStack) -> boolean }): () -> ()
	local known = self._targets[instance]
	if not known then
		known = {}
		self._targets[instance] = known
	end
	for id, fn in handlers do
		known[id] = fn
	end
	return function()
		if self._targets[instance] == known then
			for id, fn in handlers do
				if known[id] == fn then
					known[id] = nil
				end
			end
		end
	end
end

-- Usa o item da mão neste alvo (ou no ancestral registrado). true = funcionou.
function Equipment:useOn(player: Player, target: Instance): boolean
	local member = S.Crew:member(player)
	local stack = S.Inventory:hand(player)
	if not stack or not member or member.status ~= "active" then
		return false
	end
	local node: Instance? = target
	while node do
		local handlers = self._targets[node]
		local fn = if handlers then handlers[stack.id] else nil
		if fn then
			-- alvos podem demorar (forçar uma porta): a função só volta quando o serviço termina
			local began = os.clock()
			self:_animate(player, "use")
			local ok, worked = pcall(fn, player, stack)
			if not ok then
				S.Log:error("Equipment", `alvo {(node :: Instance).Name} com {stack.id}: {worked}`)
				return false
			end
			if worked ~= true then
				return false
			end
			local item = Items[stack.id]
			if item and item.sound and os.clock() - began < INSTANT then
				Sfx.at(item.sound, self:_eye(player) or member.position) -- quem demora toca o próprio som
			end
			if stack.uses then
				self:_spend(player, stack)
			end
			return true
		end
		node = node.Parent
	end
	return false
end

function Equipment:_aimTarget(player: Player, stack: ItemStack, direction: Vector3?): Instance?
	local hit = self:_aim(player, direction)
	local node: Instance? = if hit then hit.Instance else nil
	while node and node ~= Workspace do
		local handlers = self._targets[node]
		if handlers and handlers[stack.id] then
			return node
		end
		node = node.Parent
	end
	-- peças finas (corrente, pedal) escapam do raio: aceita alvo registrado perto do ponto mirado
	local eye = self:_eye(player)
	if not eye then
		return nil
	end
	local look = self:_look(player, direction)
	local best, bestDot = nil, 0.86
	for instance, handlers in self._targets do
		if handlers[stack.id] and instance:IsDescendantOf(Workspace) and (instance:IsA("PVInstance")) then
			local offset = (instance :: PVInstance):GetPivot().Position - eye
			local wall = Workspace:Raycast(eye, offset, self:_params(player))
			local clear = wall == nil or wall.Instance:IsDescendantOf(instance) or (wall.Position - (eye + offset)).Magnitude < 2
			if offset.Magnitude > 0.1 and offset.Magnitude <= REACH and offset.Unit:Dot(look) > bestDot and clear then
				best, bestDot = instance, offset.Unit:Dot(look)
			end
		end
	end
	return best
end

-- ===== contrato =====
function Equipment:isOn(player: Player, id: string): boolean
	if id == "radio" then
		-- rádio no bolso também recebe; só a carga importa (`on` = canal aberto, chiando)
		for _, stack in S.Inventory:items(player) do
			if stack.id == "radio" and (stack.charge or 0) > DEAD then
				return true
			end
		end
		return false
	end
	local hand = S.Inventory:hand(player)
	return hand ~= nil and hand.id == id and hand.on == true and (hand.charge or 0) > DEAD
end

function Equipment:turnOff(player: Player, id: string?)
	local changed = false
	for _, stack in S.Inventory:items(player) do
		if stack.on and (id == nil or stack.id == id) then
			stack.on = false
			changed = true
		end
	end
	if changed then
		S.Inventory:sync(player)
	end
end

function Equipment:lightsNear(position: Vector3, radius: number): number
	local count = 0
	for _, member in S.Crew:all() do
		local player = member.player
		if
			member.status == "active" and (self:isOn(player, "lanterna") or self:isOn(player, "holofote") or self:isOn(player, "lampiao"))
		then
			local root = self:_root(player)
			if root and (root.Position - position).Magnitude <= radius then
				count += 1
			end
		end
	end
	for _, placed in self._placed do
		if placed.on and placed.data.lit and (placed.position - position).Magnitude <= radius then
			count += 1
		end
	end
	return count
end

function Equipment:placedNear(position: Vector3, id: string, radius: number): Instance?
	local best, bestDistance = nil, radius
	for _, placed in self._placed do
		local distance = (placed.position - position).Magnitude
		if placed.id == id and distance <= bestDistance then
			best, bestDistance = placed.model, distance
		end
	end
	return best
end

function Equipment:showingBadge(player: Player): boolean
	return self:isOn(player, "cracha")
end

function Equipment:stampedUntil(player: Player): number
	return self._stamped[player] or 0
end

-- ===== consultas extras =====
local HASTE_SCALE = 0.5 -- bandagem: metade do tempo nas ações de resgate
local SLOW_SCALE = 1.25 -- Relógio Atrasado: tudo demora mais

function Equipment:handSpeed(player: Player): number
	local scale = 1
	if (self._haste[player] or 0) > Workspace:GetServerTimeNow() then
		scale *= HASTE_SCALE
	end
	if S.Inventory:hasEffect(player, "slowVacancy") then
		scale *= SLOW_SCALE
	end
	return scale
end

-- 0..1: quanto a pessoa está escondida pela Vela que Escurece (na mão, acesa ao contrário)
local CONCEALMENT = 0.6
function Equipment:concealment(player: Player): number
	local hand = S.Inventory:hand(player)
	local artifact = if hand then Artifacts[hand.id] else nil
	return if artifact and artifact.effect == "darkness" then CONCEALMENT else 0
end

-- Há nesta sala um objeto com este efeito, largado ou com alguém? (Cadeira da Visita, Relógio Atrasado)
function Equipment:roomHas(roomId: number, effect: string): boolean
	for _, stack in (S.Loot :: any):droppedIn(roomId) do
		local artifact = Artifacts[stack.id]
		if artifact and artifact.effect == effect then
			return true
		end
	end
	for _, member in S.Crew:active() do
		if member.roomId == roomId and S.Inventory:hasEffect(member.player, effect) then
			return true
		end
	end
	return false
end

-- ===== mensagens =====
function Equipment:_use(player: Player, which: string, direction: Vector3?)
	local exp = S.Session.exp
	local member = S.Crew:member(player)
	if not exp or exp.over or S.Session.phase ~= "expedition" or not member or member.status ~= "active" then
		return
	end
	local stack = S.Inventory:hand(player)
	local now = Workspace:GetServerTimeNow()
	if not stack or now - (self._lastUse[player] or 0) < USE_COOLDOWN then
		return
	end
	self._lastUse[player] = now
	if self._channels[player] then
		self:_stopChannel(player, "Você parou no meio.")
		return
	end
	if S.Crew:hidden(player) then
		self:_toast(player, "Aqui dentro não dá para usar nada.", "bad")
		return
	end
	if which == "primary" then
		local target = self:_aimTarget(player, stack, direction)
		if not target and DOOR_TOOLS[stack.id] then
			-- folha aberta não recebe raio: vale a porta para a qual a pessoa está virada
			local doorId = self:_aimDoor(player, direction)
			local door = if doorId then exp.world.doors[doorId] else nil
			target = if door and self._targets[door] then door else nil
		end
		if target then
			self:useOn(player, target)
			return
		end
	end
	local handler = self._items[stack.id]
	local fn = if handler then handler[which] else nil
	if fn then
		local ok, err = pcall(fn, player, stack, self:_look(player, direction))
		if not ok then
			S.Log:error("Equipment", `{stack.id}/{which}: {err}`)
		end
	end
end

function Equipment:init()
	local folder = script.Parent.Parent:WaitForChild("Equipment")
	for _, name in FAMILIES do
		local family = (require(folder:WaitForChild(name)) :: any)(self)
		table.insert(self._families, family)
		for id, handler in family.items do
			assert(not self._items[id], "Equipment: item tratado duas vezes: " .. id)
			self._items[id] = handler
		end
	end
	Net.on("UseItem", function(player: Player, which: string, direction: Vector3?)
		self:_use(player, which, direction)
	end)
end

function Equipment:start()
	S.Inventory.HandChanged:Connect(function(player: Player, stack: ItemStack?)
		-- o crachá só vale erguido: guardar encerra a apresentação
		for _, other in S.Inventory:items(player) do
			if other.id == "cracha" and other.on and (not stack or stack.uid ~= other.uid) then
				other.on = false
				S.Inventory:sync(player)
			end
		end
	end)
	S.Crew.StatusChanged:Connect(function(member: Api.CrewMember, status: string)
		if status ~= "active" then
			self:_stopChannel(member.player)
			self._haste[member.player] = nil
		end
	end)
end

function Equipment:_eachFamily(method: string, ...: any)
	for _, family in self._families do
		if family[method] then
			local ok, err = pcall(family[method], ...)
			if not ok then
				S.Log:error("Equipment", `{method}: {err}`)
			end
		end
	end
end

function Equipment:tick(exp: Api.Expedition, dt: number)
	local now = Workspace:GetServerTimeNow()
	self:_tickChannels(now)
	self:_tickLoops(now)
	self:_eachFamily("tick", exp, dt, now)
end

function Equipment:_resetPlayer(player: Player)
	self._channels[player] = nil
	self._lastUse[player] = nil
	self._stamped[player] = nil
	self._haste[player] = nil
	self._loops[player] = nil
	if player.Parent == Players then
		player:SetAttribute("RadioOpen", false)
		player:SetAttribute("NeedleValue", 0)
		player:SetAttribute("NeedleDir", 0)
		player:SetAttribute("StampedUntil", 0)
		player:SetAttribute("HandsFastUntil", 0)
		player:SetAttribute("UseTime", 0)
	end
	self:_eachFamily("forget", player)
end

function Equipment:playerAdded(player: Player)
	self:_resetPlayer(player)
end
function Equipment:playerRemoving(player: Player)
	self:_resetPlayer(player)
end

function Equipment:_clear()
	for _, placed in table.clone(self._placed) do
		self:_unplace(placed)
	end
	table.clear(self._loops)
	table.clear(self._channels)
	for _, player in Players:GetPlayers() do
		self:_resetPlayer(player)
	end
end

function Equipment:onExpedition(exp: Api.Expedition)
	self:_clear()
	self:_eachFamily("begin", exp)
end
function Equipment:onFinish(_exp: Api.Expedition)
	table.clear(self._channels)
	table.clear(self._loops)
end
function Equipment:onCleanup(_exp: Api.Expedition)
	self:_clear()
	table.clear(self._targets)
end

return Equipment
