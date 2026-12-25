--!strict
-- Sons e efeitos disparados pelo servidor, só para quem está perto o bastante para perceber.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)

local Sfx = {}

local function positionOf(where: Vector3 | BasePart): Vector3
	return if typeof(where) == "Vector3" then where else (where :: BasePart).Position
end

local function nearby(position: Vector3, range: number, send: (Player) -> ())
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		-- espectadores não têm corpo: ouvem pelo foco de replicação, então recebem sempre
		if not root or (root.Position - position).Magnitude <= range then
			send(player)
		end
	end
end

function Sfx.at(name: string, where: Vector3 | BasePart, options: { [string]: any }?)
	local position = positionOf(where)
	nearby(position, (options and options.range) or 150, function(player)
		Net.fire(player, "Sound", name, position, options)
	end)
end

function Sfx.to(player: Player, name: string, options: { [string]: any }?)
	Net.fire(player, "Sound", name, nil, options)
end

function Sfx.all(name: string, options: { [string]: any }?)
	Net.fireAll("Sound", name, nil, options)
end

function Sfx.fx(kind: string, cframe: CFrame, data: { [string]: any }?, range: number?)
	local payload: { [string]: any } = if data then table.clone(data) else {}
	payload.cframe = cframe
	nearby(cframe.Position, range or 150, function(player)
		Net.fire(player, "Fx", kind, payload)
	end)
end

return Sfx
