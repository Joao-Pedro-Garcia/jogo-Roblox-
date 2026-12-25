--!strict
--[[
	Power — circuitos A/B/C, modo de cada luminária, interruptores, piscadas, apagões e alarme.
	Modo final de uma luz = circuito + interruptor + apagão + piscada sobre o modo de fábrica (dead continua dead).
	Luz de emergência ("E") tem bateria; sala secreta tem alimentação própria, que ninguém sabe de onde vem.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Types = require(Shared.Types)
local Common = require(script.Parent.Parent.Expedition.Common)
local Sfx = require(script.Parent.Parent.Sfx)
local S = require(script.Parent.Parent.Services)
local Api = require(script.Parent.Parent.Api)

local CIRCUITS = { "A", "B", "C" }
local EMERGENCY = "E"
local RESTORE_FLICKER = 1.6 -- hesitação das lâmpadas quando o circuito volta
local SWITCH_HEIGHT = 4.2
local SWITCH_SIDE = 1.1 -- afastamento do batente
local SWITCH_COOLDOWN = 0.4
local MIN_ROOM_SIDE = 14 -- studs: abaixo disso a sala não tem interruptor próprio

local Power: any = {
	rate = 0.2,
	_circuits = { A = true, B = true, C = true } :: { [string]: boolean },
	_byRoom = {} :: { [number]: { Types.LightDef } },
	_switchedOff = {} :: { [number]: boolean },
	_flicker = {} :: { [number]: number },
	_blackout = {} :: { [number]: number },
	_mode = {} :: { [number]: string },
	_switches = {} :: { [number]: Model },
	_switchHandles = {} :: { [number]: Api.InteractHandle },
	_alarm = false,
	_exp = nil :: Api.Expedition?,
}

local function publish()
	local on = {}
	for _, circuit in CIRCUITS do
		if Power._circuits[circuit] then
			table.insert(on, circuit)
		end
	end
	local state = ReplicatedStorage:FindFirstChild("State")
	if state then
		state:SetAttribute("Circuits", table.concat(on, ","))
		state:SetAttribute("Alarm", Power._alarm)
	end
end

function Power:_modeOf(light: Types.LightDef): string
	local exp = self._exp :: Api.Expedition
	local room = exp.layout.rooms[light.roomId]
	if light.mode == "dead" then
		return "dead"
	end
	if light.circuit == EMERGENCY then
		return if self._alarm then "on" else light.mode
	end
	if (self._blackout[light.roomId] or 0) > os.clock() or self._switchedOff[light.roomId] then
		return "off"
	end
	if room.kind ~= "secret" and not self._circuits[light.circuit] then
		return "off"
	end
	if (self._flicker[light.roomId] or 0) > os.clock() and light.mode ~= "off" then
		return "flicker"
	end
	return light.mode
end

function Power:_applyRoom(roomId: number)
	local exp = self._exp
	if not exp then
		return
	end
	for _, light in self._byRoom[roomId] or {} do
		local mode = self:_modeOf(light)
		if self._mode[light.id] ~= mode then
			self._mode[light.id] = mode
			local model = exp.world.lights[light.id]
			if model then
				model:SetAttribute("Mode", mode)
			end
		end
	end
end

function Power:_applyAll()
	for roomId in self._byRoom do
		self:_applyRoom(roomId)
	end
end

function Power:isOn(circuit: string): boolean
	return circuit == EMERGENCY or self._circuits[circuit] == true
end

function Power:set(circuit: string, on: boolean)
	if self._circuits[circuit] == nil or self._circuits[circuit] == on then
		return
	end
	self._circuits[circuit] = on
	publish()
	local exp = self._exp
	if not exp then
		return
	end
	Sfx.all(if on then "energia_volta" else "energia_cai")
	if on then
		for _, room in exp.layout.rooms do
			if room.circuit == circuit then
				self._flicker[room.id] = os.clock() + RESTORE_FLICKER
			end
		end
	end
	self:_applyAll()
end

function Power:roomLit(roomId: number): boolean
	for _, light in self._byRoom[roomId] or {} do
		local mode = self._mode[light.id]
		if light.circuit ~= EMERGENCY and (mode == "on" or mode == "flicker") then
			return true
		end
	end
	return false
end

function Power:setRoom(roomId: number, on: boolean)
	local exp = self._exp
	if not exp or (self._switchedOff[roomId] ~= true) == on then
		return
	end
	self._switchedOff[roomId] = if on then nil else true
	self:_applyRoom(roomId)
	local room = exp.layout.rooms[roomId]
	local tile = Balance.TILE
	local center = Vector3.new((room.rect.x0 + room.rect.x1 - 1) / 2 * tile, room.floorY + 5, (room.rect.z0 + room.rect.z1 - 1) / 2 * tile)
	Sfx.at(if on then "luz_liga" else "luz_apaga", exp.world:toWorld(center), { range = 70 })
	local switch = self._switches[roomId]
	if switch then
		Common.mechanism(switch, on)
		self._switchHandles[roomId]:setText(if on then "APAGAR" else "ACENDER", "Luz")
	end
end

function Power:roomSwitchedOff(roomId: number): boolean
	return self._switchedOff[roomId] == true
end

function Power:flicker(roomId: number, seconds: number)
	self._flicker[roomId] = math.max(self._flicker[roomId] or 0, os.clock() + seconds)
	self:_applyRoom(roomId)
end

function Power:blackout(roomIds: { number }, seconds: number)
	for _, roomId in roomIds do
		self._blackout[roomId] = math.max(self._blackout[roomId] or 0, os.clock() + seconds)
		self:_applyRoom(roomId)
	end
end

function Power:alarm(on: boolean)
	if self._alarm == on then
		return
	end
	self._alarm = on
	publish()
	if on and self._exp then
		Sfx.all("sirene")
	end
	self:_applyAll()
end

-- Interruptor ao lado do batente, do lado de dentro. A tecla é um Mecanismo: o cliente gira.
function Power:_buildSwitch(exp: Api.Expedition, room: Types.Room)
	local rect, tile, wall = room.rect, Balance.TILE, Balance.WALL
	local x0, x1 = (rect.x0 - 1) * tile + wall / 2, rect.x1 * tile - wall / 2
	local z0, z1 = (rect.z0 - 1) * tile + wall / 2, rect.z1 * tile - wall / 2
	if math.min(x1 - x0, z1 - z0) < MIN_ROOM_SIDE then
		return
	end
	local door: Types.Door? = nil
	for _, id in room.doors do
		local candidate = exp.layout.doors[id]
		if candidate.kind ~= "hidden" and candidate.kind ~= "open" then
			door = candidate
			break
		end
	end
	if not door then
		return
	end
	local alongX = door.axis == "x"
	local low, high = if alongX then x0 else z0, if alongX then x1 else z1
	local center = if alongX then door.x else door.z
	local along = center + door.width / 2 + SWITCH_SIDE
	if along > high - 0.6 then
		along = center - door.width / 2 - SWITCH_SIDE
	end
	if along < low + 0.6 then
		return -- a porta ocupa a parede inteira
	end
	local x, z, normal
	if alongX then
		local north = door.z < (z0 + z1) / 2
		x, z, normal = along, if north then z0 else z1, Vector3.new(0, 0, if north then 1 else -1)
	else
		local west = door.x < (x0 + x1) / 2
		x, z, normal = if west then x0 else x1, along, Vector3.new(if west then 1 else -1, 0, 0)
	end
	local at = exp.world:toWorld(Vector3.new(x, room.floorY + SWITCH_HEIGHT, z))
	local face = CFrame.lookAt(at, exp.world:toWorld(Vector3.new(x, room.floorY + SWITCH_HEIGHT, z) + normal))
	local model = Instance.new("Model")
	model.Name = "Interruptor"
	local function piece(name: string, size: Vector3, offset: Vector3, color: Color3): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.CFrame = face * CFrame.new(offset)
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = false
		part.Material = Enum.Material.SmoothPlastic
		part.Color = color
		part.Parent = model
		return part
	end
	local plate = piece("Espelho", Vector3.new(0.4, 0.62, 0.06), Vector3.new(0, 0, -0.03), Color3.fromRGB(206, 198, 174))
	local toggle = piece("Tecla", Vector3.new(0.12, 0.24, 0.1), Vector3.new(0, 0, -0.1), Color3.fromRGB(58, 50, 42))
	toggle:SetAttribute("Turn", Vector3.new(28, 0, 0))
	toggle:SetAttribute("Time", 0.08)
	model.PrimaryPart = plate
	model:AddTag("Mecanismo")
	model:SetAttribute("Active", true)
	model.Parent = (exp.world.rooms[room.id] :: Instance?) or exp.world.root
	exp.trove:add(model)
	self._switches[room.id] = model
	local last = 0
	self._switchHandles[room.id] = S.Interact:add(plate, {
		action = "APAGAR",
		object = "Luz",
		distance = 6,
		can = function(player)
			return Common.sameRoom(exp, player, room.id)
		end,
		run = function(player)
			if os.clock() - last < SWITCH_COOLDOWN then
				return
			end
			last = os.clock()
			local on = self._switchedOff[room.id] == true
			self:setRoom(room.id, on)
			if on and not self._circuits[room.circuit] then
				Common.toast(player, `Nada. O circuito {room.circuit} está sem energia.`, "info")
			end
		end,
	})
end

function Power:onExpedition(exp: Api.Expedition)
	self._exp = exp
	self._byRoom, self._switchedOff, self._flicker, self._blackout, self._mode = {}, {}, {}, {}, {}
	self._switches, self._switchHandles = {}, {}
	self._alarm = false
	-- sem a tarefa de energia, a casa inteira está ligada: nada pode ficar preso por falta de luz
	local broken = false
	for _, plan in exp.layout.tasks do
		broken = broken or plan.id == "energia"
	end
	self._circuits = { A = true, B = not broken, C = not broken }
	for _, light in exp.layout.lights do
		self._byRoom[light.roomId] = self._byRoom[light.roomId] or {}
		table.insert(self._byRoom[light.roomId], light)
	end
	publish()
	self:_applyAll()
	for _, room in exp.layout.rooms do
		if room.kind == "room" and room.typeId ~= "recepcao" and self._byRoom[room.id] then
			self:_buildSwitch(exp, room)
		end
	end
end

function Power:tick(_exp: Api.Expedition, _dt: number)
	local now = os.clock()
	for _, map in { self._flicker, self._blackout } do
		for roomId, deadline in map do
			if deadline <= now then
				map[roomId] = nil
				self:_applyRoom(roomId)
			end
		end
	end
end

function Power:onCleanup(_exp: Api.Expedition)
	self._exp = nil
	self._byRoom, self._switches, self._switchHandles = {}, {}, {}
	self._circuits = { A = true, B = true, C = true }
	self._alarm = false
	publish()
end

return Power
