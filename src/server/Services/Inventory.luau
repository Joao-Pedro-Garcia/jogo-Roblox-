--!strict
--[[
	Inventory — bolsos, mãos e peso. Fonte única de "quem está com o quê".
	Cada objeto tem um uid e UM dono: `_owner` impede que o mesmo objeto entre em dois inventários.
	Mãos: `carry` (objeto grande) ocupa as duas; senão vale o espaço selecionado; 0 = mãos vazias.
	Além do contrato: extractedItems, valueOf, weightOf, drain, refund.
]]
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Artifacts = require(Shared.Config.Artifacts)
local Balance = require(Shared.Config.Balance)
local Items = require(Shared.Config.Items)
local Net = require(Shared.Net)
local Progress = require(Shared.Config.Progress)
local Signal = require(Shared.Util.Signal)
local Types = require(Shared.Types)
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)
local Sfx = require(script.Parent.Parent.Sfx)

type ItemStack = Types.ItemStack

local DEFAULT_LOADOUT = { "lanterna", "radio", "bandagem" }
local OVERLOAD = 1.5 -- dá para passar do peso máximo (andando devagar) até este limite
local GIVE_DISTANCE = 7
local DROP_AHEAD = 2.5 -- studs à frente dos pés
local CHARGE_STEP = 0.01 -- resolução do atributo Battery
local SYNC_STEP = 0.05 -- a cada 5% de carga o inventário completo é reenviado
local HEAVIER_GAIN = 1.5 -- a Pedra Morna chega a 2,5x o peso e o valor
local ENFERMARIA_BONUS = 1 -- bandagem extra por equipe com a expansão

type Bag = {
	slots: { ItemStack | false },
	selected: number,
	carry: ItemStack?,
	maxWeight: number,
	expId: string,
	lastHand: string,
	lastPosition: Vector3?,
}

local Inventory = {
	rate = 0.5,
	HandChanged = Signal.new(),
	_bags = {} :: { [Player]: Bag },
	_owner = {} :: { [string]: Player },
	_extracted = {} :: { [Player]: { ItemStack } },
	_giveHandles = {} :: { [Player]: { root: BasePart, handle: Api.InteractHandle, label: string } },
}

local function toast(player: Player, text: string, style: string?)
	Net.fire(player, "Toast", text, style or "info")
end

local function nameOf(id: string): string
	local def: any = Items[id] or Artifacts[id]
	return if def then def.name else id
end

local function isBig(id: string): boolean
	local artifact = Artifacts[id]
	if artifact then
		return artifact.big
	end
	local item = Items[id]
	return item ~= nil and item.hand == "two"
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

local function isActive(player: Player): boolean
	local member = S.Crew:member(player)
	return member ~= nil and member.status == "active"
end

-- ===== consulta =====
function Inventory:weightOf(stack: ItemStack): number
	local artifact = Artifacts[stack.id]
	if artifact then
		if artifact.effect == "heavier" then
			return artifact.weight * (1 + HEAVIER_GAIN * (stack.charge or 0))
		end
		return artifact.weight
	end
	local item = Items[stack.id]
	return if item then item.weight else 0
end

-- Valor em vales; a Pedra Morna vale na proporção do que pesa.
function Inventory:valueOf(stack: ItemStack): number
	local artifact = Artifacts[stack.id]
	if not artifact then
		return 0
	end
	if artifact.effect == "heavier" then
		return math.round(artifact.value * (1 + HEAVIER_GAIN * (stack.charge or 0)))
	end
	return artifact.value
end

function Inventory:hand(player: Player): ItemStack?
	local bag = self._bags[player]
	if not bag then
		return nil
	end
	if bag.carry then
		return bag.carry
	end
	local slot = if bag.selected > 0 then bag.slots[bag.selected] else nil
	return if slot then slot else nil
end

function Inventory:emptyHanded(player: Player): boolean
	return self:hand(player) == nil
end

function Inventory:items(player: Player): { ItemStack }
	local out: { ItemStack } = {}
	local bag = self._bags[player]
	if bag then
		for _, slot in bag.slots do
			if slot then
				table.insert(out, slot)
			end
		end
		if bag.carry then
			table.insert(out, bag.carry)
		end
	end
	return out
end

-- Havendo mais de um, prefere o que está na mão.
function Inventory:has(player: Player, id: string): ItemStack?
	local hand = self:hand(player)
	if hand and hand.id == id then
		return hand
	end
	for _, stack in self:items(player) do
		if stack.id == id then
			return stack
		end
	end
	return nil
end

function Inventory:hasEffect(player: Player, effect: string): boolean
	for _, stack in self:items(player) do
		local artifact = Artifacts[stack.id]
		if artifact and artifact.effect == effect then
			return true
		end
	end
	return false
end

function Inventory:weight(player: Player): (number, number)
	local bag = self._bags[player]
	if not bag then
		return 0, Balance.Inventory.maxWeight
	end
	local total = 0
	for _, stack in self:items(player) do
		total += self:weightOf(stack)
	end
	return total, bag.maxWeight
end

function Inventory:snapshot(player: Player): Types.InventorySnapshot
	local bag = self._bags[player]
	local weight, maxWeight = self:weight(player)
	if not bag then
		return { slots = table.create(Balance.Inventory.slots, false) :: any, selected = 0, weight = 0, maxWeight = maxWeight }
	end
	return {
		slots = table.clone(bag.slots),
		selected = bag.selected,
		carry = bag.carry,
		weight = math.round(weight * 10) / 10,
		maxWeight = maxWeight,
	}
end

-- Saque de quem já saiu, guardado até os resultados serem pagos.
function Inventory:extractedItems(player: Player): { ItemStack }
	return self._extracted[player] or {}
end

-- ===== atributos e envio =====
function Inventory:_attributes(player: Player)
	local stack = self:hand(player)
	local uid = if stack then stack.uid else ""
	player:SetAttribute("Hand", if stack then stack.id else "")
	player:SetAttribute("HandUid", uid)
	player:SetAttribute("HandOn", stack ~= nil and stack.on == true)
	local charge = if stack then stack.charge else nil
	player:SetAttribute("Battery", if charge then math.floor(charge / CHARGE_STEP + 0.5) * CHARGE_STEP else 1)
	local bag = self._bags[player]
	if bag and bag.lastHand ~= uid then
		bag.lastHand = uid
		self.HandChanged:Fire(player, stack)
	end
end

function Inventory:sync(player: Player)
	if player.Parent ~= Players then
		return
	end
	self:_attributes(player)
	Net.fire(player, "Inventory", self:snapshot(player))
end

-- ===== entrada e saída de objetos =====
function Inventory:newStack(id: string): ItemStack
	local item = Items[id]
	assert(item or Artifacts[id], "Inventory:newStack: id desconhecido " .. tostring(id))
	local stack: ItemStack = { uid = HttpService:GenerateGUID(false), id = id }
	if item then
		stack.uses = item.uses
		if item.battery then
			stack.charge = 1
			stack.on = false
		end
	elseif Artifacts[id].effect == "heavier" then
		stack.charge = 0
	end
	return stack
end

function Inventory:_freeSlot(bag: Bag): number?
	if bag.selected > 0 and bag.slots[bag.selected] == false then
		return bag.selected
	end
	for index, slot in bag.slots do
		if slot == false then
			return index
		end
	end
	return nil
end

-- Cabe? Usado por quem mostra o motivo antes de tentar.
function Inventory:fits(player: Player, stack: ItemStack): (boolean, string?)
	local bag = self._bags[player]
	if not bag then
		return false, "Você não está em expedição."
	end
	if isBig(stack.id) then
		if bag.carry then
			return false, "Suas duas mãos já estão ocupadas."
		end
	elseif not self:_freeSlot(bag) then
		return false, "Seus bolsos estão cheios. Largue alguma coisa."
	end
	local weight, maxWeight = self:weight(player)
	if weight + self:weightOf(stack) > maxWeight * OVERLOAD then
		return false, "Peso demais. Largue alguma coisa."
	end
	return true, nil
end

function Inventory:_insert(player: Player, bag: Bag, stack: ItemStack, intoHand: boolean)
	self._owner[stack.uid] = player
	if isBig(stack.id) then
		bag.carry = stack
	else
		local index = self:_freeSlot(bag) :: number
		-- quem pega com a mão vazia fica segurando o que pegou
		local empty = self:hand(player) == nil
		bag.slots[index] = stack
		if empty or intoHand then
			bag.selected = index
		end
	end
end

function Inventory:give(player: Player, stack: ItemStack): (boolean, string?)
	local bag = self._bags[player]
	if not bag then
		return false, "Você não está em expedição."
	end
	if self._owner[stack.uid] then
		return false, "Isso já está com alguém."
	end
	local ok, reason = self:fits(player, stack)
	if not ok then
		return false, reason
	end
	self:_insert(player, bag, stack, false)
	self:sync(player)
	return true, nil
end

function Inventory:_take(player: Player, uid: string): ItemStack?
	local bag = self._bags[player]
	if not bag or self._owner[uid] ~= player then
		return nil
	end
	if bag.carry and bag.carry.uid == uid then
		local stack = bag.carry
		bag.carry = nil
		self._owner[uid] = nil
		return stack
	end
	for index, slot in bag.slots do
		if slot and slot.uid == uid then
			bag.slots[index] = false
			if bag.selected == index then
				bag.selected = 0
			end
			self._owner[uid] = nil
			return slot
		end
	end
	return nil
end

function Inventory:remove(player: Player, uid: string): ItemStack?
	local stack = self:_take(player, uid)
	if stack then
		self:sync(player)
	end
	return stack
end

function Inventory:transfer(from: Player, to: Player, uid: string): boolean
	local source, target = self._bags[from], self._bags[to]
	if from == to or not source or not target or self._owner[uid] ~= from or not isActive(from) or not isActive(to) then
		return false
	end
	local stack: ItemStack? = nil
	for _, candidate in self:items(from) do
		if candidate.uid == uid then
			stack = candidate
		end
	end
	if not stack then
		return false
	end
	local ok, reason = self:fits(to, stack)
	if not ok then
		toast(from, `{to.DisplayName} não consegue segurar isso.`, "bad")
		toast(to, reason or "", "bad")
		return false
	end
	self:_take(from, uid)
	self:_insert(to, target, stack, true)
	self:sync(from)
	self:sync(to)
	S.Equipment:_animate(from, "give")
	S.Equipment:_animate(to, "pickup")
	local root = rootOf(to)
	if root then
		Sfx.at("item_trocar", root)
	end
	toast(from, `Você deu {nameOf(stack.id)} para {to.DisplayName}.`, "good")
	toast(to, `{from.DisplayName} pôs {nameOf(stack.id)} na sua mão.`, "good")
	S.Creatures:event("itemGiven", { from = from, to = to, stack = stack })
	return true
end

-- ===== desgaste =====
function Inventory:_find(player: Player, uid: string): ItemStack?
	for _, stack in self:items(player) do
		if stack.uid == uid then
			return stack
		end
	end
	return nil
end

-- Gasta usos (itens com `uses`) ou fração de carga (itens com bateria). O item some quando os usos acabam.
function Inventory:useCharge(player: Player, uid: string, uses: number?): boolean
	local stack = self:_find(player, uid)
	local amount = uses or 1
	if not stack or amount < 0 then
		return false
	end
	if stack.uses then
		if stack.uses < amount then
			return false
		end
		stack.uses -= amount
		S.Crew:stat(player, "resourcesUsed", amount)
		if stack.uses <= 0 then
			self:_take(player, uid)
		end
		self:sync(player)
		return true
	elseif stack.charge and Items[stack.id] then
		return self:drain(player, stack, amount)
	end
	return false
end

-- Tira uma fração (0..1) da carga. Devolve false quando a carga chega a zero.
function Inventory:drain(player: Player, stack: ItemStack, fraction: number): boolean
	local before = stack.charge or 0
	if before <= 0 then
		return false
	end
	local after = math.max(0, before - fraction)
	stack.charge = after
	if after <= 0 or math.floor(before / SYNC_STEP) ~= math.floor(after / SYNC_STEP) then
		self:sync(player)
	elseif math.floor(before / CHARGE_STEP) ~= math.floor(after / CHARGE_STEP) then
		self:_attributes(player)
	end
	return after > 0
end

-- Recolher um aparelho colocado: junta usos com o que a pessoa já tem, ou ocupa um espaço novo.
function Inventory:refund(player: Player, id: string, uses: number): (boolean, string?)
	local limit = Items[id].uses or uses
	for _, stack in self:items(player) do
		if stack.id == id and (stack.uses or limit) + uses <= limit then
			stack.uses = (stack.uses or 0) + uses
			self:sync(player)
			return true, nil
		end
	end
	local fresh = self:newStack(id)
	fresh.uses = math.min(uses, limit)
	return self:give(player, fresh)
end

-- ===== largar =====
function Inventory:drop(player: Player, slot: number)
	local bag = self._bags[player]
	local root = rootOf(player)
	if not bag or not root or not S.Session.exp or not isActive(player) then
		return
	end
	local stack: any = if slot == 0 then bag.carry else bag.slots[slot]
	if not stack then
		return
	end
	stack.on = if stack.on ~= nil then false else nil
	self:_take(player, stack.uid)
	self:sync(player)
	local look = root.CFrame.LookVector
	S.Loot:dropAt(stack, root.Position + Vector3.new(look.X, 0, look.Z) * DROP_AHEAD, player)
end

function Inventory:dropAll(player: Player, position: Vector3)
	if not S.Session.exp then
		self:clear(player)
		return
	end
	for _, stack in self:items(player) do
		self:_take(player, stack.uid)
		if stack.on ~= nil then
			stack.on = false
		end
		S.Loot:dropAt(stack, position, player)
	end
	self:sync(player)
end

function Inventory:clear(player: Player)
	local bag = self._bags[player]
	if not bag then
		return
	end
	for _, stack in self:items(player) do
		self._owner[stack.uid] = nil
	end
	for index in bag.slots do
		bag.slots[index] = false
	end
	bag.carry = nil
	bag.selected = 0
	self:sync(player)
end

-- ===== requisição =====
-- Quantos deste item a equipe já levou nesta expedição.
function Inventory:_crewCount(id: string): number
	local count = 0
	for other in self._bags do
		for _, stack in self:items(other) do
			if stack.id == id then
				count += 1
			end
		end
	end
	return count
end

function Inventory:_crewLimit(id: string): number
	local limit = Items[id].maxPerCrew or math.huge
	if id == "bandagem" then
		for _, member in S.Crew:all() do
			local profile = S.Profiles:get(member.player)
			if profile and profile.expansions.enfermaria then
				return limit + ENFERMARIA_BONUS
			end
		end
	end
	return limit
end

function Inventory:equipLoadout(player: Player)
	local exp = S.Session.exp
	local expId = if exp then exp.id else ""
	local existing = self._bags[player]
	if existing and existing.expId == expId then
		return -- já equipado: chamar de novo não pode duplicar equipamento
	end
	if existing then
		self:clear(player)
	end
	local slots = math.min(Balance.Inventory.slots + S.Profiles:upgrade(player, "bolsos"), Balance.Inventory.maxSlots)
	local bag: Bag = {
		slots = table.create(slots, false) :: any,
		selected = 0,
		maxWeight = Balance.Inventory.maxWeight + S.Profiles:upgrade(player, "mochila") * Progress.Upgrades.mochila.step,
		expId = expId,
		lastHand = "",
	}
	self._bags[player] = bag
	self._extracted[player] = nil

	local profile = S.Profiles:get(player)
	local wanted = if profile and #profile.loadout > 0 then profile.loadout else DEFAULT_LOADOUT
	for _, id in wanted do
		local item = Items[id]
		local owned = item and item.requisition and (item.price == 0 or (profile ~= nil and profile.unlocked[id] == true))
		if owned then
			if self:_crewCount(id) >= self:_crewLimit(id) then
				toast(player, `A equipe já levou todas as unidades: {item.name}.`)
			else
				local stack = self:newStack(id)
				if self:fits(player, stack) then
					self:_insert(player, bag, stack, false)
				end
			end
		end
	end
	self:sync(player)
end

-- ===== destino dos objetos conforme a situação =====
function Inventory:_spill(player: Player)
	local bag = self._bags[player]
	if not bag then
		return
	end
	local member = S.Crew:member(player)
	local position = bag.lastPosition or (if member then member.position else nil)
	if position and S.Session.exp and not S.Session.exp.over then
		self:dropAll(player, position)
	else
		self:clear(player)
	end
end

function Inventory:_onStatus(member: Api.CrewMember, status: string)
	local player = member.player
	local bag = self._bags[player]
	if not bag then
		return
	end
	S.Equipment:turnOff(player)
	if status == "captured" then
		-- as mãos se abrem: o objeto grande cai ali; o resto fica nos bolsos até o resgate
		local carry = bag.carry
		if carry then
			self:_take(player, carry.uid)
			S.Loot:dropAt(carry, bag.lastPosition or member.position, player)
		end
		bag.selected = 0
		self:sync(player)
	elseif status == "extracted" then
		self._extracted[player] = self:items(player)
		self:clear(player)
	elseif status == "absent" or status == "left" then
		self:_spill(player)
	end
end

-- ===== "Dar objeto" =====
-- Nome como os colegas o enxergam: a Arquivista apaga letras do fim para o começo.
local function visibleName(player: Player): string
	local mask = player:GetAttribute("NameMask")
	local name = player.DisplayName
	if type(mask) ~= "number" or mask <= 0 then
		return name
	end
	local letters = {}
	for _, code in utf8.codes(name) do
		table.insert(letters, utf8.char(code))
	end
	local kept = math.ceil(#letters * (1 - math.min(mask, 1)))
	for index = kept + 1, #letters do
		letters[index] = "▇"
	end
	return table.concat(letters)
end

function Inventory:_dropGiveHandle(player: Player)
	local entry = self._giveHandles[player]
	if entry then
		self._giveHandles[player] = nil
		entry.handle:destroy()
	end
end

function Inventory:_refreshGiveHandle(member: Api.CrewMember)
	local target = member.player
	local root = if member.status == "active" then rootOf(target) else nil
	local entry = self._giveHandles[target]
	if entry and entry.root ~= root then
		self:_dropGiveHandle(target)
		entry = nil
	end
	if not root then
		return
	end
	local label = visibleName(target)
	if entry then
		if entry.label ~= label then
			entry.label = label
			entry.handle:setText("DAR OBJETO", label)
		end
		return
	end
	local handle = S.Interact:add(root, {
		action = "DAR OBJETO",
		secondary = true, -- a tecla principal continua sendo do que está em volta
		object = label,
		secondary = true,
		distance = GIVE_DISTANCE,
		lineOfSight = false, -- o próprio corpo do colega taparia a visão
		can = function(giver: Player): (boolean, string?)
			if giver == target then
				return false
			end
			if not self:hand(giver) then
				return false, "Não há nada na sua mão para dar."
			end
			return true
		end,
		run = function(giver: Player)
			local stack = self:hand(giver)
			if stack then
				self:transfer(giver, target, stack.uid)
			end
		end,
	})
	-- o cliente usa estes atributos para esconder o próprio prompt e o de quem está sem nada na mão
	handle.prompt:SetAttribute("Owner", target.UserId)
	handle.prompt:SetAttribute("NeedsHand", true)
	self._giveHandles[target] = { root = root, handle = handle, label = label }
end

-- ===== ciclo de vida =====
function Inventory:init()
	Net.on("HandSelect", function(player: Player, slot: number)
		self:_select(player, slot)
	end)
	Net.on("DropItem", function(player: Player, slot: number)
		self:drop(player, slot)
	end)
end

function Inventory:_select(player: Player, slot: number)
	local bag = self._bags[player]
	if not bag or slot > #bag.slots or not isActive(player) then
		return
	end
	if bag.carry then
		if slot > 0 then
			toast(player, "Suas duas mãos estão ocupadas.", "bad")
		end
		return
	end
	local target = if slot > 0 and bag.slots[slot] then slot else 0
	if bag.selected ~= target then
		bag.selected = target
		self:sync(player)
	end
end

function Inventory:start()
	S.Crew.StatusChanged:Connect(function(member: Api.CrewMember, status: string)
		self:_onStatus(member, status)
	end)
end

function Inventory:playerAdded(player: Player)
	self:_attributes(player)
end

function Inventory:playerRemoving(player: Player)
	self:_dropGiveHandle(player)
	self:_spill(player)
	self._bags[player] = nil
end

function Inventory:onExpedition(_exp: Api.Expedition)
	table.clear(self._extracted)
	table.clear(self._owner)
	table.clear(self._bags)
	for _, member in S.Crew:all() do
		self:equipLoadout(member.player)
	end
end

function Inventory:onBegin(exp: Api.Expedition)
	self:tick(exp, 0)
end

function Inventory:tick(_exp: Api.Expedition, _dt: number)
	for _, member in S.Crew:all() do
		local player = member.player
		if member.status == "active" and player.Parent == Players then
			local bag = self._bags[player]
			if not bag then
				self:equipLoadout(player) -- reforço que chegou depois
				bag = self._bags[player]
			end
			local root = rootOf(player)
			if bag and root then
				bag.lastPosition = root.Position
			end
		end
		self:_refreshGiveHandle(member)
	end
end

function Inventory:onCleanup(_exp: Api.Expedition)
	for player in table.clone(self._giveHandles) do
		self:_dropGiveHandle(player)
	end
	for player in table.clone(self._bags) do
		self:clear(player)
		self._bags[player] = nil
	end
	table.clear(self._owner)
	table.clear(self._extracted)
end

return Inventory
