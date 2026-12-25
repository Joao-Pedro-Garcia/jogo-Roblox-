--!strict
--[[
	Loot — tudo o que está no chão ou no lugar e pode ser recolhido. Um registro por uid em `_entries`.
	Tirar do lugar abre um vazio (Vacância, evento itemTaken); repor fecha. Objeto largado não conta de novo.
	Além do contrato: Taken (sinal), droppedIn, near, holds, keyText.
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
local Signal = require(Shared.Util.Signal)
local Types = require(Shared.Types)
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)
local Sfx = require(script.Parent.Parent.Sfx)

type ItemStack = Types.ItemStack

local LOOT = { valuable = true, artifact = true, fragment = true } -- contam como vazio quando saem
local PICKABLE = { valuable = true, artifact = true, fragment = true, supply = true, key = true, fuse = true }
local REFERENCE_VALUE = 40 -- objeto "médio": vale 1x perValuable
local COUNTED_VACANCY = 2 -- ocorrência "inventário em curso"
local VALUE_SCALE = { 0.5, 2 }
local FULL_RETURN_AFTER = 60 -- repor antes disso só desfaz a subida; evita tirar e pôr para baixar a Vacância
local GROUND_RANGE = 12 -- até onde procurar chão livre em volta
local GROUND_UP, GROUND_DOWN = 3, 6
local SCATTER_GAP = 1.6 -- distância mínima entre objetos largados
local SCATTER_TRIES = 12
local GOLDEN_ANGLE = 2.399963
local PICK_DISTANCE = 8
local EYE_HEIGHT = 4.5
local EYE_DISTANCE = 4
local HOLD_BIG = 0.7 -- objeto grande não se levanta num toque

type Entry = {
	stack: ItemStack,
	model: Model,
	position: Vector3,
	roomId: number,
	home: boolean, -- está ocupando um lugar (não foi retirado)
	category: string?,
	placement: Types.Placement?,
	handles: { Api.InteractHandle },
	lineOfSight: boolean,
}
-- memória de cada objeto recolhido: de onde saiu e quanto custou de Vacância
type Origin = { roomId: number, added: number, at: number, placement: Types.Placement?, category: string }

local Loot = {
	Taken = Signal.new(), -- (player, stack, placement)
	_entries = {} :: { [string]: Entry },
	_origins = {} :: { [string]: Origin },
	_remaining = {} :: { [number]: number },
	_taken = {} :: { [number]: number },
	_vacant = {} :: { [number]: { part: BasePart, handle: Api.InteractHandle } }, -- por spotId
	_folder = nil :: Folder?,
}

local function definition(id: string): any
	return Items[id] or Artifacts[id]
end

local function isGrabber(player: Player): boolean
	local member = S.Crew:member(player)
	return member ~= nil and member.status == "active"
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

local function roomOf(exp: Api.Expedition, position: Vector3): number
	local at = exp.world:toLocal(position)
	return exp.nav:roomAt(at.X, at.Z)
end

local function bump(map: { [number]: number }, roomId: number, delta: number)
	map[roomId] = math.max(0, (map[roomId] or 0) + delta)
end

-- ===== consulta =====
function Loot:remaining(roomId: number): number
	return self._remaining[roomId] or 0
end
function Loot:taken(roomId: number): number
	return self._taken[roomId] or 0
end

-- Objetos LARGADOS numa sala (os que ainda estão no lugar de origem não contam).
function Loot:droppedIn(roomId: number): { ItemStack }
	local out = {}
	for _, entry in self._entries do
		if not entry.home and entry.roomId == roomId then
			table.insert(out, entry.stack)
		end
	end
	return out
end

function Loot:near(position: Vector3, radius: number, id: string?): { ItemStack }
	local out = {}
	for _, entry in self._entries do
		if (id == nil or entry.stack.id == id) and (entry.position - position).Magnitude <= radius then
			table.insert(out, entry.stack)
		end
	end
	return out
end

-- Este uid está no mundo (e não com alguém)?
function Loot:holds(uid: string): boolean
	return self._entries[uid] ~= nil
end

-- ===== mundo físico =====
local function buildModel(id: string, cframe: CFrame): Model
	local ok, result = pcall(function(): Model
		return ItemModels.build(id, cframe)
	end)
	if ok and result then
		if not result.PrimaryPart then
			result.PrimaryPart = result:FindFirstChildWhichIsA("BasePart", true)
		end
		if result.PrimaryPart then
			return result
		end
	end
	-- nunca perder um objeto do jogo por falha no visual: cai para uma caixa simples
	S.Log:warn("Loot", `modelo de {id} indisponível: {result}`)
	local model = Instance.new("Model")
	model.Name = id
	local part = Instance.new("Part")
	part.Size = Vector3.new(1, 0.8, 0.8)
	part.CFrame = cframe * CFrame.new(0, 0.4, 0)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.Material = Enum.Material.Cardboard
	part.Color = Color3.fromRGB(138, 112, 78)
	part.Parent = model
	model.PrimaryPart = part
	return model
end

local function sightParams(exp: Api.Expedition, ignore: { Instance }): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local list = table.clone(ignore)
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	local creatures = Workspace:FindFirstChild("Criaturas")
	if creatures then
		table.insert(list, creatures)
	end
	params.FilterDescendantsInstances = list
	return params
end

-- Objeto dentro do volume de uma estante ficaria sem prompt se exigíssemos visão reta: testa de onde um olho alcança.
function Loot:_reachableByEye(exp: Api.Expedition, model: Model, cframe: CFrame): boolean
	local target = (model.PrimaryPart :: BasePart).Position
	local params = sightParams(exp, { model, self._folder :: Instance })
	for _, turn in { 0, 45, -45, 180 } do
		local direction = (CFrame.Angles(0, math.rad(turn), 0) * cframe.LookVector) * EYE_DISTANCE
		local eye = Vector3.new(target.X + direction.X, math.max(target.Y, cframe.Position.Y + EYE_HEIGHT), target.Z + direction.Z)
		if Workspace:Raycast(eye, target - eye, params) == nil then
			return true
		end
	end
	return false
end

-- Ponto de chão válido mais próximo: dentro da malha de navegação, na altura real do piso e longe de outro objeto largado.
function Loot:_ground(exp: Api.Expedition, position: Vector3): Vector3
	local world, nav = exp.world, exp.nav
	local at = world:toLocal(position)
	local x, z = at.X, at.Z
	for try = 0, SCATTER_TRIES do
		local radius = SCATTER_GAP * math.sqrt(try)
		local tx, tz = at.X + math.cos(try * GOLDEN_ANGLE) * radius, at.Z + math.sin(try * GOLDEN_ANGLE) * radius
		local nx, nz = nav:nearestWalkable(tx, tz, GROUND_RANGE)
		if nx and nz then
			x, z = nx, nz
			local spot = world:toWorld(Vector3.new(nx, nav:floorAt(nx, nz), nz))
			local crowded = false
			for _, entry in self._entries do
				if not entry.home and (entry.position - spot).Magnitude < SCATTER_GAP * 0.75 then
					crowded = true
					break
				end
			end
			-- não atravessar parede só para achar espaço
			if not crowded and (try == 0 or nav:roomAt(nx, nz) == nav:roomAt(at.X, at.Z)) then
				break
			end
		end
	end
	local floor = world:toWorld(Vector3.new(x, nav:floorAt(x, z), z))
	local hit = Workspace:Raycast(
		floor + Vector3.new(0, GROUND_UP, 0),
		Vector3.new(0, -(GROUND_UP + GROUND_DOWN), 0),
		sightParams(exp, { self._folder :: Instance })
	)
	return Vector3.new(floor.X, if hit then hit.Position.Y else floor.Y, floor.Z)
end

function Loot:_describe(player: Player, stack: ItemStack)
	local artifact = Artifacts[stack.id]
	local def = definition(stack.id)
	local lines = { def.desc }
	if artifact and artifact.rule then
		table.insert(lines, `Etiqueta: “{artifact.rule}”`)
	end
	if artifact and S.Profiles:upgrade(player, "olho_clinico") > 0 then
		local inventory: any = S.Inventory
		local kilos = string.gsub(string.format("%.1f", inventory:weightOf(stack)), "%.", ",")
		table.insert(lines, `{kilos} kg · {inventory:valueOf(stack)} vales`)
	end
	Net.fire(player, "Toast", table.concat(lines, "\n"), "story")
end

function Loot:_spawn(exp: Api.Expedition, stack: ItemStack, cframe: CFrame, info: { [string]: any }): Entry
	local model = buildModel(stack.id, cframe)
	model:SetAttribute("ItemId", stack.id)
	model:SetAttribute("Uid", stack.uid)
	model.Parent = self._folder
	exp.trove:add(model)
	local entry: Entry = {
		stack = stack,
		model = model,
		position = cframe.Position,
		roomId = info.roomId or roomOf(exp, cframe.Position),
		home = info.home == true,
		category = info.category,
		placement = info.placement,
		handles = {},
		lineOfSight = true,
	}
	entry.lineOfSight = not entry.home or self:_reachableByEye(exp, model, cframe)
	self._entries[stack.uid] = entry
	local def = definition(stack.id)
	local big = Artifacts[stack.id] ~= nil and Artifacts[stack.id].big

	local function can(player: Player): (boolean, string?)
		if self._entries[stack.uid] ~= entry then
			return false, "Alguém pegou primeiro."
		end
		local root = rootOf(player)
		if not root or not self:_sees(exp, root.Position, entry) then
			return false, "Está fora do alcance."
		end
		return (S.Inventory :: any):fits(player, stack)
	end
	table.insert(
		entry.handles,
		S.Interact:add(model, {
			action = if big then "CARREGAR" else "PEGAR",
			object = def.name,
			hold = if big then HOLD_BIG else 0,
			distance = PICK_DISTANCE,
			lineOfSight = entry.lineOfSight,
			can = can,
			run = function(player: Player)
				self:_pick(player, stack.uid)
			end,
		})
	)
	if Artifacts[stack.id] then
		table.insert(
			entry.handles,
			S.Interact:add(model, {
				action = "EXAMINAR",
				object = def.name,
				secondary = true,
				distance = PICK_DISTANCE,
				lineOfSight = entry.lineOfSight,
				run = function(player: Player)
					self:_describe(player, stack)
				end,
			})
		)
	end
	return entry
end

-- Parede entre a pessoa e o objeto? (móveis não contam: a mão alcança a prateleira)
function Loot:_sees(exp: Api.Expedition, from: Vector3, entry: Entry): boolean
	local a, b = exp.world:toLocal(from), exp.world:toLocal(entry.position)
	if exp.nav:roomAt(a.X, a.Z) == entry.roomId then
		return true
	end
	return exp.nav:sees(a.X, a.Z, b.X, b.Z, S.Doors:closedForSight())
end

function Loot:_unspawn(entry: Entry)
	self._entries[entry.stack.uid] = nil
	for _, handle in entry.handles do
		handle:destroy()
	end
	entry.model:Destroy()
end

-- ===== pegar =====
function Loot:_vacancyOf(stack: ItemStack, category: string): number
	if category == "artifact" then
		return Balance.Vacancy.perArtifact
	elseif category == "fragment" then
		return Balance.Vacancy.perFragment
	end
	local artifact = Artifacts[stack.id]
	local scale = if artifact then artifact.value / REFERENCE_VALUE else 1
	local counted = if (S :: any).Occurrence:is("inventario_vivo") then COUNTED_VACANCY else 1
	return Balance.Vacancy.perValuable * math.clamp(scale, VALUE_SCALE[1], VALUE_SCALE[2]) * counted
end

-- quantos destes ainda estão no mundo (no lugar, largados ou reservados)
function Loot:countOf(id: string): number
	local total = 0
	for _, entry in self._entries do
		if entry.stack.id == id then
			total += entry.stack.count or 1
		end
	end
	return total
end

function Loot:_pick(player: Player, uid: string)
	local exp = S.Session.exp
	local entry = self._entries[uid]
	if not exp or not entry or not isGrabber(player) then
		return
	end
	-- sai do mundo ANTES de entrar no inventário: dois pedidos no mesmo quadro nunca acham o mesmo objeto
	self._entries[uid] = nil
	local ok, reason = S.Inventory:give(player, entry.stack)
	if not ok then
		self._entries[uid] = entry
		Net.fire(player, "Toast", reason or "Não deu para pegar.", "bad")
		return
	end
	self:_unspawn(entry)
	S.Equipment:_animate(player, "pickup")
	local def = definition(entry.stack.id)
	Sfx.at("item_pegar", entry.position)
	if Items[entry.stack.id] and def.sound then
		Sfx.at(def.sound, entry.position)
	end
	local keyText = if entry.stack.id == "chave_porta" then self:keyText(entry.stack) else nil
	if keyText then
		Net.fire(player, "Toast", keyText, "story")
	end

	local category = entry.category
	if not entry.home or not category then
		return
	end
	local isLoot = LOOT[category] == true
	if isLoot then
		local added = self:_vacancyOf(entry.stack, category)
		self._origins[uid] = { roomId = entry.roomId, added = added, at = os.clock(), placement = entry.placement, category = category }
		bump(self._remaining, entry.roomId, -1)
		bump(self._taken, entry.roomId, 1)
		if entry.placement then
			self:_openVacancy(exp, entry.placement)
		end
		S.Vacancy:add(added, "itemTaken", player)
		S.Creatures:event("itemTaken", { roomId = entry.roomId, player = player, stack = entry.stack })
	end
	self.Taken:Fire(player, entry.stack, entry.placement)
end

-- ===== repor =====
-- O lugar vazio fica marcado: quem trouxer um objeto recolhido pode preenchê-lo (Norma 7).
function Loot:_openVacancy(exp: Api.Expedition, placement: Types.Placement)
	if self._vacant[placement.spotId] then
		return
	end
	local part = Instance.new("Part")
	part.Name = "Vaga"
	part.Size = Vector3.new(0.6, 0.6, 0.6)
	part.CFrame = exp.world:spotCFrame(placement.spotId) * CFrame.new(0, 0.3, 0)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Parent = self._folder
	exp.trove:add(part)
	local handle = S.Interact:add(part, {
		action = "REPOR",
		object = "O lugar está vazio",
		hold = 0.6,
		secondary = true,
		distance = PICK_DISTANCE,
		lineOfSight = false,
		can = function(player: Player): (boolean, string?)
			local stack = S.Inventory:hand(player)
			if not stack or not self._origins[stack.uid] then
				return false, "Só um objeto recolhido preenche este lugar."
			end
			return true
		end,
		run = function(player: Player)
			local stack = S.Inventory:hand(player)
			if stack then
				self:_giveBackAt(player, stack, placement.roomId, placement.spotId)
			end
		end,
	})
	-- para o cliente só mostrar a quem tem algo na mão
	handle.prompt:SetAttribute("NeedsHand", true)
	self._vacant[placement.spotId] = { part = part, handle = handle }
end

function Loot:_closeVacancy(spotId: number)
	local vacant = self._vacant[spotId]
	if vacant then
		self._vacant[spotId] = nil
		vacant.handle:destroy()
		vacant.part:Destroy()
	end
end

function Loot:giveBack(player: Player, stack: ItemStack, roomId: number): boolean
	return self:_giveBackAt(player, stack, roomId, nil)
end

function Loot:_giveBackAt(player: Player, stack: ItemStack, roomId: number, spotId: number?): boolean
	local exp = S.Session.exp
	local origin = self._origins[stack.uid]
	if not exp or not origin or not exp.layout.rooms[roomId] then
		return false
	end
	-- o próprio lugar tem preferência; senão, o chão da sala
	local home = origin.placement
	if not spotId and home and home.roomId == roomId and self._vacant[home.spotId] then
		spotId = home.spotId
	end
	if spotId and not self._vacant[spotId] then
		return false -- outra pessoa preencheu a vaga neste instante
	end
	if not S.Inventory:remove(player, stack.uid) then
		return false
	end

	local cframe: CFrame
	if spotId then
		self:_closeVacancy(spotId)
		cframe = exp.world:spotCFrame(spotId)
	else
		local root = rootOf(player)
		local near = if root and roomOf(exp, root.Position) == roomId then root.Position else nil
		if not near then
			local x, z = exp.nav:randomPoint(roomId, exp.rng)
			near = exp.world:toWorld(Vector3.new(x, exp.nav:floorAt(x, z), z))
		end
		cframe = CFrame.new(self:_ground(exp, near :: Vector3))
	end
	local placement: Types.Placement? = nil
	if spotId then
		placement = {
			id = if home then home.id else 0,
			category = origin.category :: any,
			ref = stack.id,
			spotId = spotId,
			roomId = roomId,
		}
	end
	self._origins[stack.uid] = nil
	self:_spawn(exp, stack, cframe, { roomId = roomId, home = true, category = origin.category, placement = placement })
	bump(self._remaining, roomId, 1)
	bump(self._taken, roomId, -1)

	local settled = os.clock() - origin.at >= FULL_RETURN_AFTER
	S.Vacancy:add(if settled then math.min(Balance.Vacancy.returnItem, -origin.added) else -origin.added, "itemReturned", player)
	Sfx.at("item_soltar", cframe.Position)
	S.Equipment:_animate(player, "place")
	S.Creatures:event("itemReturned", { roomId = roomId, player = player })
	return true
end

-- ===== largar =====
function Loot:dropAt(stack: ItemStack, position: Vector3, by: Player?): Instance
	local exp = S.Session.exp
	assert(exp and self._folder, "Loot:dropAt fora de expedição")
	local existing = self._entries[stack.uid]
	if existing then
		return existing.model -- já está no mundo: largar de novo não duplica
	end
	local ground = self:_ground(exp, position)
	local yaw = exp.rng:range(0, 2 * math.pi)
	local entry = self:_spawn(exp, stack, CFrame.new(ground) * CFrame.Angles(0, yaw, 0), { home = false })
	Sfx.at("item_soltar", ground)
	S.Noise:emit(ground, Balance.Noise.drop, "drop", by)
	return entry.model
end

-- ===== chaves =====
-- Quem abre a porta certa é o serviço Doors, pela colocação de origem da chave; aqui só se lê o número gravado.
function Loot:keyText(stack: ItemStack): string?
	local exp = S.Session.exp
	if not exp or not stack.placement then
		return nil
	end
	for _, placement in exp.layout.placements do
		if placement.id == stack.placement then
			local data: any = if type(placement.data) == "table" then placement.data else {}
			for _, door in exp.layout.doors do
				if door.id == (data.doorId or data.door) or (door.keyId ~= nil and door.keyId == (data.keyId or data.key)) then
					local a, b = exp.layout.rooms[door.a], exp.layout.rooms[door.b]
					local inner = if a.depth > b.depth then a else b
					return `Gravado no metal: {inner.number} · {inner.label}`
				end
			end
		end
	end
	return nil
end

local function keyFor(player: Player, doorId: number): ItemStack?
	local exp = S.Session.exp
	local door = exp and exp.layout.doors[doorId]
	if not exp or not door then
		return nil
	end
	for _, stack in S.Inventory:items(player) do
		if stack.placement then
			for _, placement in exp.layout.placements do
				if
					placement.id == stack.placement
					and placement.category == "key"
					and placement.data
					and placement.data.doorId == doorId
				then
					return stack
				end
			end
		end
	end
	return nil
end

function Loot:keyFits(player: Player, doorId: number): boolean
	return keyFor(player, doorId) ~= nil
end

function Loot:useKey(player: Player, doorId: number): boolean
	local stack = keyFor(player, doorId)
	return stack ~= nil and S.Inventory:remove(player, stack.uid) ~= nil
end

-- objeto recolhido nesta expedição: o Inquilino aceita de volta
function Loot:returnable(stack: ItemStack): boolean
	return self._origins[stack.uid] ~= nil
end

-- ===== ciclo de vida =====
function Loot:_reset()
	for _, map in { self._entries, self._origins, self._remaining, self._taken, self._vacant } :: { any } do
		table.clear(map)
	end
	self._folder = nil
end

function Loot:onExpedition(exp: Api.Expedition)
	self:_reset()
	local folder = Instance.new("Folder")
	folder.Name = "Itens"
	folder.Parent = exp.world.root
	exp.trove:add(folder)
	self._folder = folder

	for _, placement in exp.layout.placements do
		if PICKABLE[placement.category] then
			local data: any = placement.data
			local id = placement.ref
			if not definition(id) then
				if placement.category == "key" then
					id = "chave_porta" -- a colocação pode citar a chave pelo código da porta
				else
					S.Log:warn("Loot", `colocação {placement.id} cita objeto desconhecido: {id}`)
					continue
				end
			end
			local stack = S.Inventory:newStack(id)
			stack.placement = placement.id
			stack.room = placement.roomId
			if type(data) == "table" and type(data.uses) == "number" and stack.uses then
				stack.uses = math.clamp(data.uses, 1, stack.uses)
			end
			self:_spawn(exp, stack, exp.world:spotCFrame(placement.spotId), {
				roomId = placement.roomId,
				home = true,
				category = placement.category,
				placement = placement,
			})
			if LOOT[placement.category] then
				bump(self._remaining, placement.roomId, 1)
			end
		end
	end
end

function Loot:onCleanup(_exp: Api.Expedition)
	for _, entry in table.clone(self._entries) do
		self:_unspawn(entry)
	end
	for spotId in table.clone(self._vacant) do
		self:_closeVacancy(spotId)
	end
	self:_reset()
end

return Loot
