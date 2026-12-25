--!strict
--[[
	Template — modelo do perfil persistente: como nasce, como migra e como é conferido ao abrir.
	Puro (sem serviços além da configuração), para ser testado fora do Roblox.

	REGRAS DE COMPATIBILIDADE
	  * Campo novo no primeiro nível: some VERSION + 1 e, se precisar converter dados, acrescente em Migrations[versão antiga].
	  * Item/melhoria/cosmético novo não muda a versão: ids desconhecidos são PRESERVADOS, porque durante uma atualização
	    servidores antigos e novos convivem e o antigo não pode apagar o que o novo gravou.
	  * Perfil de versão mais nova que este servidor nunca é gravado por ele (report.future).
]]
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Types = require(Shared.Types)
local Items = require(Shared.Config.Items)
local Progress = require(Shared.Config.Progress)
local Settings = require(Shared.Config.Settings)

export type Migration = (data: { [string]: any }) -> ()
export type Report = {
	damaged: { string }, -- campos que não puderam ser lidos como estavam
	migrated: boolean,
	future: boolean,
}

local Template = {}

Template.VERSION = 1
-- Migrations[n] converte, no lugar, um perfil da versão n para n + 1.
Template.Migrations = {} :: { [number]: Migration }

Template.MAX_VALES = 9999999
Template.MAX_XP = 9999999
Template.MAX_STASH = 80 -- acima disso o excedente é vendido na chegada
Template.MAX_PROCESSED = 60
local MAX_COUNT = 1e9
local MAX_TIME = 4102444800 -- 01/01/2100, em segundos
local MAX_KEYS = 600 -- por mapa: muito acima do conteúdo do jogo, só barra lixo
local MAX_ID = 48
local MAX_LOADOUT = 8

local DEFAULT_LOADOUT = { "lanterna", "radio" }
local DEFAULT_EQUIPPED = { uniform = "uni_padrao", lamp = "lamp_padrao", patch = "patch_nenhum", title = "avulso", decor = "decor_padrao" }

function Template.copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for key, item in value do
		out[key] = Template.copy(item)
	end
	return out
end

function Template.new(now: number): Types.Profile
	return {
		version = Template.VERSION,
		vales = 0,
		xp = 0,
		unlocked = {},
		upgrades = {},
		expansions = {},
		cosmetics = {},
		titles = { avulso = true },
		trophies = {},
		equipped = table.clone(DEFAULT_EQUIPPED),
		loadout = table.clone(DEFAULT_LOADOUT),
		stash = {},
		collection = {},
		docs = {},
		rules = {},
		secrets = {},
		creatures = {},
		fragments = {},
		finale = 0,
		stats = {},
		processed = {},
		settings = Settings.defaults(),
		createdAt = now,
		updatedAt = now,
	}
end

-- ===== leitura campo a campo =====
local function isId(value: any): boolean
	return type(value) == "string" and #value > 0 and #value <= MAX_ID and utf8.len(value) ~= nil
end

local function isNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

type Reader = { raw: { [string]: any }, damaged: { string } }

local function hurt(reader: Reader, field: string)
	if not table.find(reader.damaged, field) then
		table.insert(reader.damaged, field)
	end
end

local function readCount(reader: Reader, field: string, default: number, max: number): number
	local value = reader.raw[field]
	if value == nil then
		return default
	end
	if not isNumber(value) or value < 0 or value > max then
		hurt(reader, field)
		-- fora do limite ainda diz algo: aproveita o limite mais próximo
		return if isNumber(value) then math.floor(math.clamp(value, 0, max)) else default
	end
	return math.floor(value)
end

local function readMap(reader: Reader, field: string, readValue: (value: any, key: string) -> any): { [string]: any }
	local out = {}
	local value = reader.raw[field]
	if value == nil then
		return out
	end
	if type(value) ~= "table" then
		hurt(reader, field)
		return out
	end
	local count = 0
	for key, item in value do
		local clean = if isId(key) then readValue(item, key) else nil
		if clean == nil or count >= MAX_KEYS then
			hurt(reader, field)
		else
			count += 1
			out[key] = clean
		end
	end
	return out
end

local function readList(reader: Reader, field: string, default: { any }, max: number, readValue: (value: any) -> any): { any }
	local value = reader.raw[field]
	if value == nil then
		return default
	end
	if type(value) ~= "table" then
		hurt(reader, field)
		return default
	end
	local out, seen = {}, 0
	for index = 1, #value do
		local clean = readValue(value[index])
		if clean == nil then
			hurt(reader, field)
		else
			table.insert(out, clean)
		end
	end
	for _ in value do
		seen += 1
	end
	if seen ~= #value then
		hurt(reader, field)
	end
	while #out > max do
		table.remove(out, 1) -- o começo é o mais antigo
	end
	return out
end

local function asFlag(value: any): any
	return if type(value) == "boolean" then value else nil
end
local function asCount(value: any): any
	return if isNumber(value) and value >= 0 and value <= MAX_COUNT then math.floor(value) else nil
end
local function asTime(value: any): any
	return if isNumber(value) and value >= 0 and value <= MAX_TIME then value else nil
end
local function asLevel(value: any, key: string): any
	local level = asCount(value)
	local def = (Progress.Upgrades :: any)[key]
	return if level and def then math.min(level, def.max) else level
end
local function asCreature(value: any): any
	if type(value) ~= "table" then
		return nil
	end
	local seen, captured, escaped = asCount(value.seen or 0), asCount(value.captured or 0), asCount(value.escaped or 0)
	return if seen and captured and escaped then { seen = seen, captured = captured, escaped = escaped } else nil
end
local function asStash(value: any): any
	if type(value) ~= "table" or not isId(value.uid) or not isId(value.id) then
		return nil
	end
	-- `value`: preço fixado na saída, para peças que mudam de valor durante a expedição
	return { uid = value.uid, id = value.id, value = asCount(value.value) }
end
local function asLoadout(value: any): any
	return if isId(value) and Items[value] then value else nil
end

local function readEquipped(reader: Reader)
	local out = table.clone(DEFAULT_EQUIPPED) :: { [string]: string }
	local value = reader.raw.equipped
	if type(value) == "table" then
		for slot in DEFAULT_EQUIPPED :: { [string]: string } do
			if isId(value[slot]) then
				out[slot] = value[slot]
			elseif value[slot] ~= nil then
				hurt(reader, "equipped")
			end
		end
	elseif value ~= nil then
		hurt(reader, "equipped")
	end
	return out
end

-- Aplica as migrações em sequência. Uma migração que falha conta como avaria, nunca como perfil perdido.
function Template.migrate(data: { [string]: any }, target: number, migrations: { [number]: Migration }): boolean
	local version = data.version
	while version < target do
		local step = migrations[version]
		if step then
			local ok = pcall(step, data)
			if not ok then
				return false
			end
		end
		version += 1
		data.version = version
	end
	return true
end

-- Lê qualquer coisa que tenha vindo do armazenamento e devolve um perfil íntegro + o que precisou ser consertado.
function Template.open(raw: any, now: number, target: number?, migrations: { [number]: Migration }?): (Types.Profile, Report)
	local report: Report = { damaged = {}, migrated = false, future = false }
	if raw == nil then
		return Template.new(now), report
	end
	if type(raw) ~= "table" then
		table.insert(report.damaged, "perfil")
		return Template.new(now), report
	end
	local wanted = target or Template.VERSION
	local data = Template.copy(raw)
	if not isNumber(data.version) or data.version < 1 or data.version % 1 ~= 0 then
		-- sem versão legível não há como saber quais migrações faltam: trata como a primeira e confere campo a campo
		table.insert(report.damaged, "version")
		data.version = 1
	end
	if data.version > wanted then
		report.future = true
	elseif data.version < wanted then
		local ok = Template.migrate(data, wanted, migrations or Template.Migrations)
		report.migrated = ok
		if not ok then
			table.insert(report.damaged, "migração")
		end
	end

	local reader: Reader = { raw = data, damaged = report.damaged }
	local fresh = Template.new(now)
	local titles = readMap(reader, "titles", asFlag)
	titles.avulso = true
	local profile: Types.Profile = {
		version = wanted,
		vales = readCount(reader, "vales", 0, Template.MAX_VALES),
		xp = readCount(reader, "xp", 0, Template.MAX_XP),
		unlocked = readMap(reader, "unlocked", asFlag),
		upgrades = readMap(reader, "upgrades", asLevel),
		expansions = readMap(reader, "expansions", asFlag),
		cosmetics = readMap(reader, "cosmetics", asFlag),
		titles = titles,
		trophies = readMap(reader, "trophies", asTime),
		equipped = readEquipped(reader) :: any,
		loadout = readList(reader, "loadout", fresh.loadout, MAX_LOADOUT, asLoadout),
		stash = readList(reader, "stash", {}, Template.MAX_STASH, asStash),
		collection = readMap(reader, "collection", asCount),
		docs = readMap(reader, "docs", asTime),
		rules = readMap(reader, "rules", asFlag),
		secrets = readMap(reader, "secrets", asFlag),
		creatures = readMap(reader, "creatures", asCreature),
		fragments = readMap(reader, "fragments", asFlag),
		finale = readCount(reader, "finale", 0, MAX_COUNT),
		stats = readMap(reader, "stats", asCount),
		processed = readList(reader, "processed", {}, Template.MAX_PROCESSED, function(value)
			return if isId(value) then value else nil
		end),
		settings = Settings.fill(data.settings),
		createdAt = readCount(reader, "createdAt", now, MAX_TIME),
		updatedAt = readCount(reader, "updatedAt", now, MAX_TIME),
	}
	return profile, report
end

return Template
