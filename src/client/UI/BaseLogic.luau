--!strict
--[[
	BaseLogic — contas das telas da base, sem nenhuma instância: patente, desbloqueios, requisição, progresso do acervo.
	É puro para ser testado sem motor. O servidor refaz todas essas contas; aqui elas só explicam ao jogador o que falta.
]]
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Artifacts = require(Shared.Config.Artifacts)
local Balance = require(Shared.Config.Balance)
local Creatures = require(Shared.Config.Creatures)
local Items = require(Shared.Config.Items)
local Progress = require(Shared.Config.Progress)

export type ProfileView = { [string]: any }
export type RankInfo = { index: number, name: string, xp: number, floor: number, nextXp: number?, nextName: string?, fraction: number }
export type Lock = { open: boolean, xpHave: number, xpNeed: number, docsHave: number, docsNeed: number }
export type Offer = { state: string, missing: number } -- state: "owned" | "buy" | "vales" | "xp"
export type Chapter = {
	key: string,
	title: string,
	entries: { { id: string, found: boolean, at: number, doc: any } },
	found: number,
	total: number,
}

local L = {}

-- ===== leitura tolerante do perfil (pode ainda estar carregando) =====
function L.number(profile: ProfileView?, key: string): number
	local value = if profile then profile[key] else nil
	return if type(value) == "number" then value else 0
end

function L.map(profile: ProfileView?, key: string): { [string]: any }
	local value = if profile then profile[key] else nil
	return if type(value) == "table" then value else {}
end

function L.count(map: { [string]: any }): number
	local total = 0
	for _, value in map do
		if value then
			total += 1
		end
	end
	return total
end

function L.stat(profile: ProfileView?, key: string): number
	local value = L.map(profile, "stats")[key]
	return if type(value) == "number" then value else 0
end

-- 1234567 -> "1.234.567" (milhar brasileiro)
function L.thousands(value: number): string
	local digits = tostring(math.floor(math.abs(value) + 0.5))
	local out = digits:reverse():gsub("(%d%d%d)", "%1."):reverse()
	if out:sub(1, 1) == "." then
		out = out:sub(2)
	end
	return if value < 0 then "-" .. out else out
end

function L.vales(value: number): string
	return `{L.thousands(value)} {if math.abs(value) == 1 then "vale" else "vales"}`
end

-- 1.5 -> "1,5"; 2 -> "2"
function L.decimal(value: number): string
	local rounded = math.floor(value * 10 + 0.5) / 10
	local text = if rounded % 1 == 0 then string.format("%d", rounded) else string.format("%.1f", rounded)
	return (text:gsub("%.", ","))
end

function L.kilos(value: number): string
	return L.decimal(value) .. " kg"
end

function L.clock(seconds: number): string
	local whole = math.max(0, math.floor(seconds))
	return string.format("%02d:%02d", whole // 60, whole % 60)
end

-- ===== tempo de casa =====
function L.rank(xp: number): RankInfo
	local index = 1
	for position, rank in Progress.Ranks do
		if xp >= rank.xp then
			index = position
		end
	end
	local current, following = Progress.Ranks[index], Progress.Ranks[index + 1]
	return {
		index = index,
		name = current.name,
		xp = xp,
		floor = current.xp,
		nextXp = if following then following.xp else nil,
		nextName = if following then following.name else nil,
		fraction = if following then math.clamp((xp - current.xp) / (following.xp - current.xp), 0, 1) else 1,
	}
end

function L.facilityLock(facility: any, profile: ProfileView?): Lock
	local xp, docs = L.number(profile, "xp"), L.count(L.map(profile, "docs"))
	return {
		open = xp >= facility.unlock.xp and docs >= facility.unlock.docs,
		xpHave = xp,
		xpNeed = facility.unlock.xp,
		docsHave = docs,
		docsNeed = facility.unlock.docs,
	}
end

-- setores mais frequentes primeiro: é o que caracteriza o lugar
function L.strongSectors(facility: any, limit: number): { string }
	local list = {}
	for id, range in facility.sectors do
		table.insert(list, { id = id, weight = range[1] + range[2] })
	end
	table.sort(list, function(a, b)
		return if a.weight == b.weight then a.id < b.id else a.weight > b.weight
	end)
	local out = {}
	for index = 1, math.min(limit, #list) do
		table.insert(out, list[index].id)
	end
	return out
end

-- ===== compras =====
function L.offer(owned: boolean, price: number, xp: number, profile: ProfileView?): Offer
	if owned then
		return { state = "owned", missing = 0 }
	end
	local haveXp, haveVales = L.number(profile, "xp"), L.number(profile, "vales")
	if haveXp < xp then
		return { state = "xp", missing = xp - haveXp }
	elseif haveVales < price then
		return { state = "vales", missing = price - haveVales }
	end
	return { state = "buy", missing = 0 }
end

function L.itemOwned(id: string, profile: ProfileView?): boolean
	local item = Items[id]
	if not item then
		return false
	end
	return (item.price == 0 and L.number(profile, "xp") >= item.xp) or L.map(profile, "unlocked")[id] == true
end

function L.cosmeticOwned(id: string, profile: ProfileView?): boolean
	local cosmetic = (Progress.Cosmetics :: any)[id]
	return cosmetic ~= nil and ((cosmetic.cost == 0 and L.number(profile, "xp") >= cosmetic.xp) or L.map(profile, "cosmetics")[id] == true)
end

function L.titleOwned(id: string, profile: ProfileView?): boolean
	return (Progress.Titles :: any)[id] ~= nil and L.map(profile, "titles")[id] == true
end

-- o servidor fixa em `value` o preço de peças que mudam de valor; as outras valem o de catálogo
function L.priceOf(entry: any): number
	local artifact = Artifacts[entry.id]
	return entry.value or (if artifact then artifact.value else 0)
end

function L.upgradeLevel(id: string, profile: ProfileView?): number
	local level = L.map(profile, "upgrades")[id]
	return if type(level) == "number" then level else 0
end

-- efeito de uma melhoria em números, no nível dado
function L.upgradeEffect(id: string, level: number): string
	local def = (Progress.Upgrades :: any)[id]
	local gain = def.step * level
	if id == "mochila" then
		return `até {L.kilos(Balance.Inventory.maxWeight + gain)}`
	elseif id == "bolsos" then
		return `{Balance.Inventory.slots + gain} espaços`
	elseif def.max == 1 then
		return if level > 0 then "ativo" else "sem efeito"
	elseif level == 0 then
		return "normal"
	end
	local signs =
		{ baterias = "+%d%% de bateria", solado = "−%d%% de ruído", folego = "+%d%% de fôlego", maos_firmes = "%d%% mais rápido" }
	return string.format((signs :: any)[id] or "+%d%%", math.round(gain * 100))
end

-- ===== requisição =====
function L.slots(profile: ProfileView?): number
	local extra = L.upgradeLevel("bolsos", profile) * Progress.Upgrades.bolsos.step
	return math.min(Balance.Inventory.maxSlots, Balance.Inventory.slots + extra)
end

function L.maxWeight(profile: ProfileView?): number
	return Balance.Inventory.maxWeight + L.upgradeLevel("mochila", profile) * Progress.Upgrades.mochila.step
end

function L.weight(loadout: { string }): number
	local total = 0
	for _, id in loadout do
		local item = Items[id]
		total += if item then item.weight else 0
	end
	return total
end

function L.copies(loadout: { string }, id: string): number
	local total = 0
	for _, other in loadout do
		if other == id then
			total += 1
		end
	end
	return total
end

-- pode somar mais um? A segunda resposta é o motivo, pronto para o jogador ler.
function L.canAdd(loadout: { string }, id: string, profile: ProfileView?): (boolean, string?)
	local item = Items[id]
	if not item or not item.requisition then
		return false, "Este item não consta na requisição."
	elseif not L.itemOwned(id, profile) then
		return false, "Item ainda não liberado para você."
	elseif #loadout >= L.slots(profile) then
		return false, "Sem espaço. Devolva um item antes."
	elseif L.weight(loadout) + item.weight > L.maxWeight(profile) + 1e-6 then
		return false, "Peso acima do limite do colete."
	elseif item.maxPerCrew and L.copies(loadout, id) >= item.maxPerCrew then
		return false, `Limite de {item.maxPerCrew} por equipe.`
	end
	return true, nil
end

-- descarta o que não cabe mais (item removido, melhoria perdida), preservando a ordem escolhida
function L.sanitize(loadout: any, profile: ProfileView?): { string }
	local out: { string } = {}
	if type(loadout) == "table" then
		for _, id in loadout do
			if type(id) == "string" and L.canAdd(out, id, profile) then
				table.insert(out, id)
			end
		end
	end
	return out
end

function L.requisitionItems(): { any }
	local list: { any } = {}
	for _, item in Items do
		if item.requisition then
			table.insert(list, item)
		end
	end
	table.sort(list, function(a: any, b: any)
		return if a.xp ~= b.xp then a.xp < b.xp elseif a.price ~= b.price then a.price < b.price else a.id < b.id
	end)
	return list
end

-- ===== bestiário =====
-- 0 nunca visto · 1 visto · 2 capturado por ela · 3 escapou (única forma de aprender como se sobrevive)
function L.creatureStage(id: string, profile: ProfileView?): number
	local record = L.map(profile, "creatures")[id]
	if type(record) ~= "table" then
		return 0
	elseif (record.escaped or 0) > 0 then
		return 3
	elseif (record.captured or 0) > 0 then
		return 2
	elseif (record.seen or 0) > 0 then
		return 1
	end
	return 0
end

-- nomes das criaturas contra as quais o item serve, só das que o jogador já entendeu; e se há alguma ainda desconhecida
function L.repels(item: any, profile: ProfileView?): ({ string }, boolean)
	local known, unknown = {}, false
	for _, id in item.repels or {} do
		local creature = Creatures[id]
		if creature and L.creatureStage(id, profile) >= 3 then
			table.insert(known, creature.name)
		else
			unknown = true
		end
	end
	return known, unknown
end

-- troca cada palavra por blocos do mesmo tamanho aproximado: mostra que existe algo, não o quê
function L.redact(text: string): string
	local out = {}
	for word in text:gmatch("%S+") do
		local length = utf8.len(word) or #word
		table.insert(out, string.rep("▇", math.clamp(length, 1, 9)))
	end
	return table.concat(out, " ")
end

-- ===== acervo =====
function L.chapters(documents: { [string]: any }, profile: ProfileView?): { Chapter }
	local owned = L.map(profile, "docs")
	local byKey: { [string]: Chapter } = {}
	local list: { Chapter } = {}
	for key, doc in documents do
		if type(doc) == "table" and type(doc.title) == "string" then
			local id = if type(doc.id) == "string" then doc.id else tostring(key)
			local chapterKey = tostring(if doc.chapter == nil then "Avulsos" else doc.chapter)
			local chapter: Chapter = byKey[chapterKey] or { key = chapterKey, title = chapterKey, entries = {}, found = 0, total = 0 }
			if not byKey[chapterKey] then
				byKey[chapterKey] = chapter
				table.insert(list, chapter)
			end
			local at = owned[id]
			local found = at ~= nil and at ~= false
			table.insert(chapter.entries, { id = id, found = found, at = if type(at) == "number" then at else 0, doc = doc })
			chapter.total += 1
			chapter.found += if found then 1 else 0
		end
	end
	for _, chapter in list do
		table.sort(chapter.entries, function(a, b)
			local orderA, orderB = tonumber(a.doc.order) or 0, tonumber(b.doc.order) or 0
			return if orderA == orderB then a.id < b.id else orderA < orderB
		end)
	end
	table.sort(list, function(a, b)
		local numberA, numberB = tonumber(a.key), tonumber(b.key)
		if numberA and numberB then
			return numberA < numberB
		end
		return a.key < b.key
	end)
	return list
end

-- progresso de título/troféu, limitado à meta para a barra não estourar
function L.goal(entry: any, profile: ProfileView?): (number, number)
	return math.min(L.stat(profile, entry.stat), entry.goal), entry.goal
end

function L.vacancyBand(value: number): (number, string)
	local names = { "ESTÁVEL", "INQUIETO", "FAMINTO", "DESOCUPAÇÃO" }
	local band = 1
	for index, limit in Balance.Vacancy.bands do
		if value >= limit then
			band = index + 1
		end
	end
	return band, names[band]
end

return L
