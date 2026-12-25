--!strict
--[[
	Veil — o único dono de "o corpo de verdade desta pessoa não aparece". Enquanto a cena usa uma cópia, o original fica escondido inteiro:
	peças, rosto (Decal), partículas. Confere de novo a cada quadro, porque o corpo pode chegar tarde pela rede, ser trocado ou ganhar peças.
	Quem morreu continua escondido até aquele corpo sair do mundo: ninguém reaparece de pé ao lado dos próprios pedaços.
]]
local Players = game:GetService("Players")

local Veil = {}
local RESCAN = 0.4 -- segundos entre procuras por peças novas

type Entry = { character: Model?, items: { any }, effects: { any }, scanAt: number, farewell: boolean }
local entries: { [Player]: Entry } = {}

local function reveal(entry: Entry)
	for _, item in entry.items do
		if item.Parent then
			item.LocalTransparencyModifier = 0
		end
	end
	for _, item in entry.effects do
		if item.Parent then
			item.Enabled = true
		end
	end
	entry.items, entry.effects = {}, {}
end

local function scan(entry: Entry)
	entry.items = {}
	for _, item in (entry.character :: Model):GetDescendants() do
		if item:IsA("BasePart") or item:IsA("Decal") then
			table.insert(entry.items, item)
		elseif
			(item:IsA("ParticleEmitter") or item:IsA("Trail") or item:IsA("Beam") or item:IsA("BillboardGui")) and (item :: any).Enabled
		then
			(item :: any).Enabled = false
			table.insert(entry.effects, item)
		end
	end
end

function Veil.hide(player: Player)
	local entry = entries[player]
	if entry then
		entry.farewell = false
	else
		entries[player] = { character = nil, items = {}, effects = {}, scanAt = 0, farewell = false }
	end
	Veil.step()
end

function Veil.release(player: Player)
	local entry = entries[player]
	if entry then
		entries[player] = nil
		reveal(entry)
	end
end

-- escondido até este corpo deixar de existir
function Veil.farewell(player: Player)
	local entry = entries[player]
	if entry then
		entry.farewell = true
	end
end

function Veil.hidden(player: Player): boolean
	return entries[player] ~= nil
end

function Veil.step()
	local clock = os.clock()
	for player, entry in entries do
		local character = player.Character
		if player.Parent ~= Players or (entry.farewell and character ~= entry.character) then
			entries[player] = nil
			continue
		end
		if character ~= entry.character then
			entry.character, entry.items, entry.effects, entry.scanAt = character, {}, {}, 0
		end
		if character then
			if clock >= entry.scanAt then
				entry.scanAt = clock + RESCAN
				scan(entry)
			end
			for _, item in entry.items do
				if item.LocalTransparencyModifier < 1 then
					item.LocalTransparencyModifier = 1
				end
			end
		end
	end
end

function Veil.clear()
	for player in table.clone(entries) do
		Veil.release(player)
	end
end

return Veil
