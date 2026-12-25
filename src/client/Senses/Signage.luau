--!strict
--[[
	Signage — faz a sinalização mentir para UM jogador e desfaz sem deixar rastro.
	  * linhas do piso (peças "Linha", atributo LineSector) ganham a cor de outro setor;
	  * placas de rumo (rótulo "Rumo") apontam o setor errado; nomes de sala (rótulo "Nome") embaralham o miolo;
	  * com o nome do jogador sendo apagado (NameMask), as letras do mundo falham junto.
	Nada muda enquanto está sendo olhado: a pessoa vira o rosto, volta, e jura que lia outra coisa.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Sectors = require(Shared.Config.Sectors)
local Mix = require(script.Parent.Mix)
local Rooms = require(script.Parent.Rooms)

local Signage = {}

type Target = {
	item: any, -- TextLabel ou BasePart
	anchor: BasePart,
	sector: string?,
	isText: boolean,
	seed: number,
	original: any, -- string ou Color3
	written: any?, -- o que este módulo pôs lá; nil = intacto
}

local STEP = 0.4
local RESCAN = 7 -- o streaming traz placas novas
local SCAN_SLICE = 1400 -- instâncias examinadas por quadro
local LIE_SHARE = 0.62 -- se todas mentissem, bastaria ler ao contrário
local SEEN_DOT = 0.62
local SEEN_RANGE = 48
local READABLE = { Rumo = true, Nome = true } :: { [string]: boolean }

local targets: { [Instance]: Target } = {}
local queue: { Instance }? = nil
local cursor = 0
local count = 0
local sinceStep, sinceScan = 0, math.huge
local radius = 0
local mask = 0
local swap: { [string]: string } = {}

-- Cada setor passa a "ser" outro, sem repetir e sem nenhum ficar no lugar.
function Signage.permute(names: { string }, seed: number): { [string]: string }
	local out: { [string]: string } = {}
	local sorted = table.clone(names)
	table.sort(sorted)
	local total = #sorted
	if total < 2 then
		return out
	end
	local shift = 1 + math.floor(Mix.hash(seed, 1) * (total - 1))
	for index, name in sorted do
		out[name] = sorted[(index - 1 + shift) % total + 1]
	end
	return out
end

local function sectorNames(): { string }
	local names = {}
	for id in Sectors do
		if id ~= "secreta" and id ~= "circulacao" and id ~= "entrada" then
			table.insert(names, id)
		end
	end
	return names
end

local function collect(item: Instance)
	if targets[item] then
		return
	end
	if item.Name == "Linha" and item:IsA("BasePart") then
		local sector = item:GetAttribute("LineSector")
		if type(sector) == "string" then
			count += 1
			targets[item] = {
				item = item,
				anchor = item,
				sector = sector,
				isText = false,
				seed = count,
				original = item.Color,
				written = nil,
			}
		end
	elseif READABLE[item.Name] and item:IsA("TextLabel") then
		local anchor = item:FindFirstAncestorWhichIsA("BasePart")
		if anchor then
			local sector = item:GetAttribute("LineSector")
			count += 1
			targets[item] = {
				item = item,
				anchor = anchor,
				sector = if type(sector) == "string" then sector else nil,
				isText = true,
				seed = count,
				original = item.Text,
				written = nil,
			}
		end
	end
end

local function scan(dt: number)
	sinceScan += dt
	if not queue and sinceScan >= RESCAN then
		local root = Rooms.root()
		queue = if root then root:GetDescendants() else nil
		cursor = 0
		sinceScan = 0
	end
	local list = queue
	if list then
		for index = cursor + 1, math.min(cursor + SCAN_SLICE, #list) do
			collect(list[index])
		end
		cursor += SCAN_SLICE
		if cursor >= #list then
			queue = nil
		end
	end
end

local function write(target: Target, value: any)
	if target.isText then
		target.item.Text = value
	else
		target.item.Color = value
	end
end

local function desired(target: Target, distance: number): any
	local lying = distance < radius and Mix.hash(target.seed, 77) < LIE_SHARE
	if not target.isText then
		local other = if lying and target.sector then Sectors[swap[target.sector]] else nil
		return if other then Color3.fromRGB(other.line[1], other.line[2], other.line[3]) else target.original
	end
	local text: string = target.original
	if lying then
		local other = if target.sector then Sectors[swap[target.sector]] else nil
		text = if other then other.short else Mix.scramble(text, target.seed)
	end
	return Mix.erase(text, mask, target.seed)
end

local function revise(eye: CFrame)
	for item, target in targets do
		if not item.Parent or not target.anchor:IsDescendantOf(Workspace) then
			-- saiu pelo streaming: quando voltar, volta com o valor do servidor
			targets[item] = nil
			continue
		end
		local current = if target.isText then target.item.Text else target.item.Color
		if target.written ~= nil and current ~= target.written then
			target.original = current -- o servidor escreveu por cima: esta é a nova verdade
			target.written = nil
		end
		local offset = target.anchor.Position - eye.Position
		local distance = offset.Magnitude
		local value = desired(target, distance)
		if value ~= (if target.written ~= nil then target.written else target.original) then
			local seen = distance < SEEN_RANGE and distance > 0.1 and offset.Unit:Dot(eye.LookVector) > SEEN_DOT
			if not seen then
				write(target, value)
				target.written = if value == target.original then nil else value
			end
		end
	end
end

-- lieRadius: 0 = verdade. erase: 0..1, fração de letras apagadas.
function Signage.set(lieRadius: number, erase: number, seed: number)
	if lieRadius > 0 and radius <= 0 then
		swap = Signage.permute(sectorNames(), seed)
		sinceScan = math.huge
	end
	if erase > 0 and mask <= 0 then
		sinceScan = math.huge
	end
	radius = lieRadius
	-- em degraus: apagar letra por letra, não um valor novo a cada quadro
	mask = math.floor(math.clamp(erase, 0, 1) * 8 + 0.5) / 8 * 0.8
end

function Signage.step(dt: number, eye: CFrame)
	local active = radius > 0 or mask > 0
	if not active and next(targets) == nil then
		return
	end
	if active then
		scan(dt)
	end
	sinceStep += dt
	if sinceStep < STEP then
		return
	end
	sinceStep = 0
	revise(eye)
	if not active then
		-- só esquece o alvo depois de devolvido ao original (o que está sendo olhado espera a vez)
		for item, target in targets do
			if target.written == nil then
				targets[item] = nil
			end
		end
	end
end

-- Fim da expedição: devolve tudo na hora, olhando ou não.
function Signage.restore()
	for item, target in targets do
		if target.written ~= nil and item.Parent then
			write(target, target.original)
		end
	end
	table.clear(targets)
	queue = nil
	radius, mask = 0, 0
	sinceScan = math.huge
end

return Signage
