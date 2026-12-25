--!strict
-- Ferramentas comuns dos serviços da expedição: pontos físicos, mecanismos, trabalho cronometrado e reposição de peças.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Artifacts = require(Shared.Config.Artifacts)
local Balance = require(Shared.Config.Balance)
local Items = require(Shared.Config.Items)
local Net = require(Shared.Net)
local Types = require(Shared.Types)
local S = require(script.Parent.Parent.Services)
local Api = require(script.Parent.Parent.Api)

local Common = {}

local WORK_STEP = 0.1
local WORK_DRIFT = 4 -- studs que a pessoa pode se mexer sem perder o trabalho
local ITEMS_FOLDER = "Itens"

function Common.now(): number
	return Workspace:GetServerTimeNow()
end

function Common.toast(player: Player, text: string, style: string?)
	Net.fire(player, "Toast", text, style or "info")
end

-- Só a equipe em expedição; quem está na base não precisa saber.
function Common.toastCrew(text: string, style: string?, except: Player?)
	for _, member in S.Crew:all() do
		if member.status ~= "left" and member.player ~= except then
			Common.toast(member.player, text, style)
		end
	end
end

function Common.root(player: Player): BasePart?
	local character = player.Character
	return (character and character:FindFirstChild("HumanoidRootPart")) :: BasePart?
end

function Common.position(player: Player): Vector3?
	local root = Common.root(player)
	return root and root.Position
end

function Common.isActive(player: Player): boolean
	local member = S.Crew:member(player)
	return member ~= nil and member.status == "active"
end

-- Distância no plano; a altura só conta quando muda de andar.
function Common.flat(a: Vector3, b: Vector3): number
	if math.abs(a.Y - b.Y) > 8 then
		return math.huge
	end
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

function Common.near(player: Player, position: Vector3, extra: number?): boolean
	local at = Common.position(player)
	return at ~= nil and (at - position).Magnitude <= Balance.Interact.distance + Balance.Interact.tolerance + (extra or 0)
end

-- Impede usar um painel através da parede (o prompt de um móvel não pode depender de linha de visão).
function Common.sameRoom(exp: Api.Expedition, player: Player, roomId: number): (boolean, string?)
	local at = Common.position(player)
	if not at then
		return false
	end
	local p = exp.world:toLocal(at)
	local room = exp.nav:roomAt(p.X, p.Z)
	if room == roomId or room == 0 then
		return true
	end
	return false, "Há uma parede no caminho."
end

function Common.spot(exp: Api.Expedition, spotId: number): Types.Spot
	return exp.layout.spots[spotId]
end

function Common.spotsIn(exp: Api.Expedition, roomId: number, kind: string, tag: string?): { Types.Spot }
	local out = {}
	for _, spot in exp.layout.spots do
		if spot.roomId == roomId and spot.kind == kind and (not tag or spot.tag == tag) then
			table.insert(out, spot)
		end
	end
	return out
end

function Common.propOf(exp: Api.Expedition, spotId: number): Model?
	local spot = exp.layout.spots[spotId]
	return if spot and spot.propId then exp.world.props[spot.propId] else nil
end

-- Peça invisível no ponto exato: o prompt aparece onde a mão vai, mesmo em objeto grande.
function Common.anchor(exp: Api.Expedition, spotId: number, name: string?): BasePart
	local part = Instance.new("Part")
	part.Name = name or "Ponto"
	part.Size = Vector3.new(0.6, 0.6, 0.6)
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.CFrame = exp.world:spotCFrame(spotId)
	local spot = exp.layout.spots[spotId]
	part.Parent = Common.propOf(exp, spotId) or (exp.world.rooms[spot.roomId] :: Instance?) or exp.world.root
	exp.trove:add(part)
	return part
end

function Common.registerTarget(target: Instance, tools: { [string]: (player: Player, stack: Types.ItemStack) -> boolean })
	local equipment = S.Equipment :: any
	if equipment and equipment.registerTarget then
		equipment:registerTarget(target, tools)
	end
end

-- Liga/desliga a parte móvel de um objeto (ver "Mecanismos animados" na ARQUITETURA).
function Common.mechanism(target: Instance?, active: boolean, level: number?)
	if not target then
		return
	end
	target:SetAttribute("Active", active)
	target:SetAttribute("Level", level)
	for _, item in target:GetDescendants() do
		if CollectionService:HasTag(item, "Mecanismo") then
			item:SetAttribute("Active", active)
			item:SetAttribute("Level", level)
		elseif item:IsA("BasePart") and item:GetAttribute("Block") then
			-- portão e porta: aberto não barra (a animação é do cliente; a passagem é daqui)
			item.CanCollide = not active
		end
	end
end

function Common.setLabel(target: Instance?, name: string, text: string): boolean
	local found = false
	if target then
		for _, item in target:GetDescendants() do
			if item.Name == name and item:IsA("TextLabel") then
				item.Text = text
				found = true
			end
		end
	end
	return found
end

function Common.weightOf(id: string): number
	local def: any = Items[id] or Artifacts[id]
	return if def then def.weight else 0
end

-- Ação demorada com ferramenta na mão. Bloqueia a thread; false se a pessoa largar, se afastar ou for interrompida.
local working: { [Player]: boolean } = setmetatable({}, { __mode = "k" }) :: any
function Common.work(exp: Api.Expedition, player: Player, seconds: number, uid: string?, valid: (() -> boolean)?): boolean
	if working[player] then
		return false
	end
	local start = Common.position(player)
	if not start then
		return false
	end
	working[player] = true
	local finish = os.clock() + seconds
	local ok = true
	while os.clock() < finish do
		task.wait(WORK_STEP)
		local at = Common.position(player)
		if exp.over or not at or not Common.isActive(player) or (at - start).Magnitude > WORK_DRIFT or (valid and not valid()) then
			ok = false
		elseif uid then
			local hand = S.Inventory:hand(player)
			ok = hand ~= nil and hand.uid == uid
		end
		if not ok then
			break
		end
	end
	working[player] = nil
	return ok
end

function Common.names(players: { Player }): string
	local list = {}
	for _, player in players do
		table.insert(list, player.DisplayName)
	end
	local count = #list
	if count <= 1 then
		return list[1] or "Ninguém"
	end
	return table.concat(list, ", ", 1, count - 1) .. " e " .. list[count]
end

-- Quantas unidades de uma peça ainda estão ao alcance da equipe (chão, vitrine ou bolso).
function Common.countItem(exp: Api.Expedition, id: string): number
	local total = 0
	local folder = exp.world.root:FindFirstChild(ITEMS_FOLDER)
	if folder then
		for _, model in folder:GetChildren() do
			if model:GetAttribute("ItemId") == id then
				total += 1
			end
		end
	end
	for _, member in S.Crew:all() do
		if member.status == "active" or member.status == "captured" then
			for _, stack in S.Inventory:items(member.player) do
				if stack.id == id then
					total += 1
				end
			end
		end
	end
	return total
end

-- Peça levada embora por quem saiu: a Curadoria manda outra para a recepção, para a tarefa nunca morrer.
function Common.ensureItem(exp: Api.Expedition, id: string, needed: number, message: string): boolean
	if not exp.world.root:FindFirstChild(ITEMS_FOLDER) or Common.countItem(exp, id) >= needed then
		return false
	end
	local spawns = Common.spotsIn(exp, exp.layout.entranceRoomId, "spawn")
	if #spawns == 0 then
		return false
	end
	local position = exp.world:spotCFrame(spawns[1].id).Position
	S.Loot:dropAt(S.Inventory:newStack(id), position, nil)
	S.Radio:curator(message)
	return true
end

function Common.playersInside(test: (position: Vector3) -> boolean): Player?
	for _, player in Players:GetPlayers() do
		local at = Common.position(player)
		if at and test(at) then
			return player
		end
	end
	return nil
end

return Common
