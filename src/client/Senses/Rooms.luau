--!strict
--[[
	Rooms — a sala onde o jogador está, vista pelo cliente: pasta, setor, tipo e objetos que fazem som.
	Lê só o que o construtor publica em Workspace.Expedicao (atributos da pasta da sala). Pastas replicam mesmo
	quando as peças ainda não chegaram pelo streaming, então o setor é conhecido antes da geometria.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Sectors = require(Shared.Config.Sectors)
local RoomTypes = require(Shared.Config.RoomTypes)

local Rooms = {}

local cache: { [number]: Instance } = {}
local cachedRoot: Instance? = nil
local lastScan = 0
local SCAN_COOLDOWN = 1.5 -- a sala pode demorar a replicar; não varrer a cada consulta

function Rooms.root(): Instance?
	return Workspace:FindFirstChild("Expedicao")
end

local function idOf(folder: Instance): number?
	local id = folder:GetAttribute("RoomId") or folder:GetAttribute("Room")
	if type(id) == "number" then
		return id
	end
	return tonumber(string.match(folder.Name, "^%a*_?(%d+)$"))
end

function Rooms.folder(id: number): Instance?
	local root = Rooms.root()
	if root ~= cachedRoot then
		cachedRoot = root
		table.clear(cache)
		lastScan = 0
	end
	local found = cache[id]
	if found and found.Parent then
		return found
	end
	if root and os.clock() - lastScan > SCAN_COOLDOWN then
		lastScan = os.clock()
		for _, item in root:GetDescendants() do
			-- só pastas de sala têm Sector; luminária e porta também têm Room, mas não isto
			if item:GetAttribute("Sector") and (item:IsA("Folder") or item:IsA("Model")) then
				local roomId = idOf(item)
				if roomId then
					cache[roomId] = item
				end
			end
		end
	end
	return cache[id]
end

-- Sala atual do jogador local; nil na base ou durante a descida.
function Rooms.current(): number?
	local id = Players.LocalPlayer:GetAttribute("RoomId")
	return if type(id) == "number" and id > 0 then id else nil
end

function Rooms.typeId(id: number): string
	local folder = Rooms.folder(id)
	local value = folder and folder:GetAttribute("TypeId")
	return if type(value) == "string" then value else ""
end

function Rooms.sector(id: number): Sectors.Sector
	local folder = Rooms.folder(id)
	local value: any = folder and folder:GetAttribute("Sector")
	if value == nil and folder then
		local kind = RoomTypes[Rooms.typeId(id)]
		value = kind and kind.sector
	end
	return Sectors[value or "circulacao"] or Sectors.circulacao
end

-- Objetos da sala cujo Kind contém `pattern` ("relogio", "tv"...).
function Rooms.props(id: number, pattern: string): { Model }
	local out: { Model } = {}
	local folder = Rooms.folder(id)
	if folder then
		for _, item in folder:GetDescendants() do
			if item:IsA("Model") then
				local kind = item:GetAttribute("Kind")
				if type(kind) == "string" and string.find(kind, pattern) then
					table.insert(out, item)
				end
			end
		end
	end
	return out
end

return Rooms
