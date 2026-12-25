--!strict
--[[
	Shop — regras de compra, venda e requisição. Funções puras sobre um perfil: devolvem (deu certo, mensagem) e só mexem no
	perfil quando a operação inteira é possível. Quem chama roda dentro de Profiles:update, que descarta tudo se der errado.
]]
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Types = require(Shared.Types)
local Artifacts = require(Shared.Config.Artifacts)
local Balance = require(Shared.Config.Balance)
local Facilities = require(Shared.Config.Facilities)
local Items = require(Shared.Config.Items)
local Progress = require(Shared.Config.Progress)
local Template = require(script.Parent.Template)

type Profile = Types.Profile
type Action = (profile: Profile, arg: string, now: number) -> (boolean, string)

local Shop = {}

local KEEP_XP = 15 -- primeira vez que uma peça entra na coleção
local BANDAGE = "bandagem"

local SLOTS = { uniform = "colete", lamp = "facho", patch = "emblema", decor = "decoração" }

local function lookup(source: any, id: string): any
	return source[id]
end

local function money(amount: number): string
	return if amount == 1 then "1 vale" else `{amount} vales`
end

local function kilos(value: number): string
	return (string.format("%.1f kg", value):gsub("%.", ","))
end

local function charge(profile: Profile, cost: number, xp: number): (boolean, string)
	if profile.xp < xp then
		return false, `Exige {xp} de tempo de casa. Você tem {profile.xp}.`
	end
	if profile.vales < cost then
		return false, `Faltam {money(cost - profile.vales)}.`
	end
	profile.vales -= cost
	return true, ""
end

function Shop.earn(profile: Profile, amount: number)
	profile.vales = math.min(Template.MAX_VALES, profile.vales + math.max(0, math.floor(amount)))
end

-- Preço de um objeto guardado: o fixado na saída (peças que mudam de valor), senão o de catálogo.
function Shop.priceOf(entry: { uid: string, id: string }): number?
	local artifact = lookup(Artifacts, entry.id)
	if not artifact then
		return nil
	end
	return (entry :: any).value or artifact.value
end

local function stashIndex(profile: Profile, uid: string): number?
	for index, entry in profile.stash do
		if entry.uid == uid then
			return index
		end
	end
	return nil
end

-- ===== o que a pessoa já tem =====
function Shop.ownsItem(profile: Profile, id: string): boolean
	local item = lookup(Items, id)
	return item ~= nil and item.requisition and ((item.price == 0 and profile.xp >= item.xp) or profile.unlocked[id] == true)
end

function Shop.ownsCosmetic(profile: Profile, id: string): boolean
	local cosmetic = lookup(Progress.Cosmetics, id)
	return cosmetic ~= nil and ((cosmetic.cost == 0 and profile.xp >= cosmetic.xp) or profile.cosmetics[id] == true)
end

function Shop.facilityOpen(profile: Profile, id: string): boolean
	local facility = lookup(Facilities, id)
	if not facility then
		return false
	end
	local docs = 0
	for _ in profile.docs do
		docs += 1
	end
	return profile.xp >= facility.unlock.xp and docs >= facility.unlock.docs
end

function Shop.level(profile: Profile, upgrade: string): number
	local def = lookup(Progress.Upgrades, upgrade)
	return if def then math.clamp(profile.upgrades[upgrade] or 0, 0, def.max) else 0
end

-- ===== ações do balcão, da oficina e do vestiário =====
local actions: { [string]: Action } = {}

function actions.sell(profile, uid)
	local index = stashIndex(profile, uid)
	if not index then
		return false, "Esse objeto não está no seu depósito."
	end
	local entry = profile.stash[index]
	local price = Shop.priceOf(entry)
	if not price then
		return false, "A Curadoria não reconhece esse objeto."
	end
	table.remove(profile.stash, index)
	Shop.earn(profile, price)
	return true, `{lookup(Artifacts, entry.id).name}: {money(price)}.`
end

function actions.sellAll(profile)
	local rest, total, count = {}, 0, 0
	for _, entry in profile.stash do
		local price = Shop.priceOf(entry)
		if price then
			total += price
			count += 1
		else
			table.insert(rest, entry)
		end
	end
	if count == 0 then
		return false, "Não há nada para vender."
	end
	profile.stash = rest
	Shop.earn(profile, total)
	return true, `{if count == 1 then "1 objeto entregue" else `{count} objetos entregues`}: {money(total)}.`
end

function actions.keep(profile, uid)
	local index = stashIndex(profile, uid)
	local entry = if index then profile.stash[index] else nil
	if not index or not entry then
		return false, "Esse objeto não está no seu depósito."
	end
	local artifact = lookup(Artifacts, entry.id)
	if not artifact then
		return false, "A Curadoria não reconhece esse objeto."
	end
	table.remove(profile.stash, index)
	local before = profile.collection[entry.id] or 0
	profile.collection[entry.id] = before + 1
	if before > 0 then
		return true, `{artifact.name} foi para o seu acervo ({before + 1}).`
	end
	profile.xp = math.min(Template.MAX_XP, profile.xp + KEEP_XP)
	return true, `{artifact.name}: peça inédita no seu acervo. +{KEEP_XP} de tempo de casa.`
end

function actions.unlock(profile, id)
	local item = lookup(Items, id)
	if not item or not item.requisition then
		return false, "Esse equipamento não existe na Requisição."
	end
	if Shop.ownsItem(profile, id) then
		return false, "Esse equipamento já está liberado para você."
	end
	local ok, why = charge(profile, item.price, item.xp)
	if not ok then
		return false, why
	end
	profile.unlocked[id] = true
	return true, `{item.name}: liberado para requisição.`
end

function actions.upgrade(profile, id)
	local def = lookup(Progress.Upgrades, id)
	if not def then
		return false, "Essa melhoria não existe."
	end
	local level = Shop.level(profile, id)
	local cost = def.cost[level + 1]
	if level >= def.max or not cost then
		return false, "Essa melhoria já está no máximo."
	end
	local ok, why = charge(profile, cost, 0)
	if not ok then
		return false, why
	end
	profile.upgrades[id] = level + 1
	return true, `{def.name}: nível {level + 1} de {def.max}.`
end

function actions.expand(profile, id)
	local def = lookup(Progress.Expansions, id)
	if not def then
		return false, "Essa expansão não existe."
	end
	if profile.expansions[id] then
		return false, "Essa expansão já foi construída."
	end
	local ok, why = charge(profile, def.cost, def.xp)
	if not ok then
		return false, why
	end
	profile.expansions[id] = true
	return true, `{def.name}: obra concluída.`
end

function actions.cosmetic(profile, id)
	local def = lookup(Progress.Cosmetics, id)
	if not def then
		return false, "Essa peça não existe no Vestiário."
	end
	if Shop.ownsCosmetic(profile, id) then
		return false, "Você já tem essa peça."
	end
	local ok, why = charge(profile, def.cost, def.xp)
	if not ok then
		return false, why
	end
	profile.cosmetics[id] = true
	return true, `{def.name}: guardado no seu armário.`
end

function actions.equip(profile, id)
	local def = lookup(Progress.Cosmetics, id)
	if not def then
		return false, "Essa peça não existe no Vestiário."
	end
	if not Shop.ownsCosmetic(profile, id) then
		return false, "Você ainda não tem essa peça."
	end
	(profile.equipped :: any)[def.slot] = id
	return true, `Em uso ({SLOTS[def.slot]}): {def.name}.`
end

function actions.title(profile, id)
	local def = lookup(Progress.Titles, id)
	if not def then
		return false, "Esse título não existe."
	end
	if not profile.titles[id] then
		return false, "Você ainda não ganhou esse título."
	end
	profile.equipped.title = id
	return true, `Título no crachá: {def.name}.`
end

function Shop.has(action: string): boolean
	return actions[action] ~= nil
end

function Shop.run(profile: Profile, action: string, arg: string, now: number): (boolean, string)
	local fn = actions[action]
	if not fn then
		return false, "Pedido desconhecido."
	end
	return fn(profile, arg, now)
end

-- ===== requisição =====
export type Limits = { slots: number, weight: number }

function Shop.limits(profile: Profile): Limits
	local inventory = Balance.Inventory
	local pockets, pack = Progress.Upgrades.bolsos, Progress.Upgrades.mochila
	return {
		slots = math.min(inventory.maxSlots, inventory.slots + Shop.level(profile, "bolsos") * pockets.step),
		weight = inventory.maxWeight + Shop.level(profile, "mochila") * pack.step,
	}
end

-- Quantas unidades de um item a equipe toda pode levar. A Enfermaria da base soma uma bandagem.
function Shop.crewCap(id: string, infirmary: boolean): number
	local item = lookup(Items, id)
	local cap = if item and item.maxPerCrew then item.maxPerCrew else math.huge
	return if id == BANDAGE and infirmary then cap + 1 else cap
end

-- Confere uma requisição. `others` = quantas unidades de cada item os colegas já separaram.
function Shop.checkLoadout(profile: Profile, ids: { string }, others: { [string]: number }, infirmary: boolean): (boolean, string)
	local limits = Shop.limits(profile)
	if #ids > limits.slots then
		return false, `Só cabem {limits.slots} itens nos seus bolsos.`
	end
	local weight, mine = 0, {} :: { [string]: number }
	for _, id in ids do
		local item = lookup(Items, id)
		if not item or not item.requisition then
			return false, "Esse equipamento não existe na Requisição."
		end
		if not Shop.ownsItem(profile, id) then
			return false, `{item.name} ainda não foi liberado para você.`
		end
		mine[id] = (mine[id] or 0) + 1
		weight += item.weight
		local cap = Shop.crewCap(id, infirmary)
		if mine[id] + (others[id] or 0) > cap then
			return false, `A equipe já separou o máximo de {item.name} ({cap}).`
		end
	end
	if weight > limits.weight + 1e-6 then
		return false, `Pesado demais: {kilos(weight)} de {kilos(limits.weight)}.`
	end
	return true, "Requisição assinada."
end

return Shop
