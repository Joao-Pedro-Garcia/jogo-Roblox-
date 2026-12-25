--!strict
-- Vacuômetro (mede e aponta, com imprecisão) e sensor de passagem (avisa, sem dizer o quê).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared.Config.Items)
local ItemModels = require(Shared.Models.ItemModels)
local Types = require(Shared.Types)
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)
local Sfx = require(script.Parent.Parent.Sfx)

type ItemStack = Types.ItemStack

local NEEDLE_EVERY = 0.5
local NEEDLE_RANGE = 110 -- além disso o ponteiro só passeia
local NEEDLE_VACANCY = 0.5 -- quanto da leitura vem do índice; o resto é proximidade
local NEEDLE_JITTER = 0.05
local NEEDLE_ERROR_NEAR = math.rad(8)
local NEEDLE_ERROR_FAR = math.rad(55)
local TICK_FROM = 0.35 -- leitura a partir da qual o aparelho estala
local TICK_RANGE = 22

local BEAM_HALF = 9 -- meio comprimento máximo do feixe
local BEAM_MIN = 2.5
local BEAM_HEIGHT = 0.8
local BEAM_REACH = 1.7 -- largura de quem cruza
local BEAM_LEVEL = 8 -- diferença de altura que ainda é o mesmo andar
local TRIPOD_GAP = 0.6
local ALERT_GAP = 3
local REPORT_GAP = 12 -- entre avisos falados do mesmo sensor
local ALERT_RANGE = 70

local function flatAngle(v: Vector3): number
	return math.atan2(v.X, -v.Z)
end

return function(E: any)
	local nextNeedle = 0
	local beams = 0

	local function needle(member: Api.CrewMember)
		local exp = S.Session.exp :: Api.Expedition
		local player = member.player
		local root = E:_root(player)
		if not root then
			return
		end
		local nearest, distance = nil, NEEDLE_RANGE
		for _, creature in S.Creatures:list() do
			local d = (creature.position - root.Position).Magnitude
			if creature.alive and d < distance then
				nearest, distance = creature, d
			end
		end
		local closeness = 1 - distance / NEEDLE_RANGE
		local look = E:_look(player)
		local value = NEEDLE_VACANCY * math.clamp(S.Vacancy.value / 100, 0, 1) + (1 - NEEDLE_VACANCY) * closeness
		value = math.clamp(value + exp.rng:range(-NEEDLE_JITTER, NEEDLE_JITTER), 0, 1)
		local direction
		if nearest then
			local spread = NEEDLE_ERROR_FAR + (NEEDLE_ERROR_NEAR - NEEDLE_ERROR_FAR) * closeness
			direction = flatAngle(nearest.position - root.Position) - flatAngle(look) + exp.rng:range(-spread, spread)
			direction = math.atan2(math.sin(direction), math.cos(direction))
		else
			direction = exp.rng:range(-math.pi, math.pi)
		end
		player:SetAttribute("NeedleValue", value)
		player:SetAttribute("NeedleDir", direction) -- radianos, 0 = em frente, positivo = à direita
		if value >= TICK_FROM then
			Sfx.at("vacuometro_tique", root, { volume = 0.4 + value * 0.6, speed = 0.9 + value * 0.5, range = TICK_RANGE })
		end
	end

	local function rest(player: Player)
		if player:GetAttribute("NeedleValue") ~= 0 then
			player:SetAttribute("NeedleValue", 0)
			player:SetAttribute("NeedleDir", 0)
		end
	end

	-- ===== sensor: um uso arma o par inteiro, atravessado na passagem mirada =====
	local function edge(center: Vector3, side: Vector3, params: RaycastParams): Vector3
		local from = center + Vector3.new(0, BEAM_HEIGHT, 0)
		local hit = Workspace:Raycast(from, side * BEAM_HALF, params)
		local reach = if hit then math.max(0, (hit.Position - from).Magnitude - TRIPOD_GAP) else BEAM_HALF
		return center + side * reach
	end

	local function placeSensor(player: Player, stack: ItemStack, direction: Vector3)
		local exp = S.Session.exp :: Api.Expedition
		local point, reason = E:_floorAim(player, direction)
		if not point then
			E:_toast(player, reason or "Não há onde apoiar aqui.", "bad")
			return
		end
		local ahead = Vector3.new(direction.X, 0, direction.Z)
		ahead = if ahead.Magnitude > 0.05 then ahead.Unit else (E:_root(player) :: BasePart).CFrame.LookVector
		local side = ahead:Cross(Vector3.yAxis).Unit
		local params = E:_params(player)
		local a, b = edge(point, side, params), edge(point, -side, params)
		if (a - b).Magnitude < BEAM_MIN then
			E:_toast(player, "Apertado demais: os dois tripés precisam de distância.", "bad")
			return
		end
		if not E:_spend(player, stack) then
			return
		end
		beams += 1
		local uid = "sensor#" .. beams
		local unit: ItemStack = { uid = uid, id = "sensor", uses = 1 }
		local placed = E:_place(player, unit, CFrame.lookAt(a, b))
		local twin = ItemModels.build("sensor", CFrame.lookAt(b, a))
		twin:SetAttribute("ItemId", "sensor")
		twin:SetAttribute("Uid", uid)
		twin.Parent = placed.model.Parent
		placed.trove:add(twin)

		local beam = Instance.new("Part")
		beam.Name = "FeixeSensor"
		beam.Size = Vector3.new(0.05, 0.05, (a - b).Magnitude)
		beam.CFrame = CFrame.lookAt((a + b) / 2, b) + Vector3.new(0, BEAM_HEIGHT, 0)
		beam.Anchored = true
		beam.CanCollide = false
		beam.CanQuery = false
		beam.CanTouch = false
		beam.CastShadow = false
		beam.Material = Enum.Material.Neon
		beam.Color = Color3.fromRGB(150, 28, 22)
		beam.Transparency = 0.82
		beam.Parent = placed.model
		placed.on = true
		placed.model:SetAttribute("On", true)

		local middle = exp.world:toLocal(point)
		local room = exp.layout.rooms[exp.nav:roomAt(middle.X, middle.Z)]
		placed.data = { a = a, b = b, inside = {}, alertAt = 0, reportAt = 0, label = if room then room.label else "local sem placa" }
		local handle = S.Interact:add(placed.model, {
			action = "RECOLHER",
			object = Items.sensor.name,
			lineOfSight = false,
			run = function(by: Player)
				if E._placed[uid] ~= placed then
					return
				end
				-- devolve um uso ao estojo de quem recolhe; sem espaço, continua armado
				local ok, why = (S.Inventory :: any):refund(by, "sensor", 1)
				if not ok then
					E:_toast(by, why or "Não cabe.", "bad")
					return
				end
				E:_unplace(placed)
				E:_animate(by, "pickup")
				Sfx.at("item_pegar", placed.position)
			end,
		})
		placed.trove:add(function()
			handle:destroy()
		end)
		Sfx.at("sensor_bip", point)
	end

	local function crossing(data: any, position: Vector3): boolean
		local a, b = data.a, data.b
		if math.abs(position.Y - a.Y) > BEAM_LEVEL then
			return false
		end
		local along = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		local offset = Vector3.new(position.X - a.X, 0, position.Z - a.Z)
		local t = math.clamp(offset:Dot(along) / along:Dot(along), 0, 1)
		return (offset - along * t).Magnitude <= BEAM_REACH
	end

	local function alert(placed: any, now: number)
		local data = placed.data
		if now < data.alertAt then
			return
		end
		data.alertAt = now + ALERT_GAP
		Sfx.at("sensor_alerta", placed.position, { range = ALERT_RANGE })
		if now >= data.reportAt then
			data.reportAt = now + REPORT_GAP(S.Radio :: any):notice(`Passagem registrada: {data.label}.`)
		else
			for _, member in S.Crew:active() do
				if E:isOn(member.player, "radio") then
					Sfx.to(member.player, "sensor_bip")
				end
			end
		end
	end

	-- dispara na ENTRADA do feixe: parar em cima dele não vira alarme contínuo
	local function watch(placed: any, now: number)
		local inside = placed.data.inside
		local present: { [any]: boolean } = {}
		for _, member in S.Crew:active() do
			local root = E:_root(member.player)
			if root and crossing(placed.data, root.Position) then
				present[member.player] = true
			end
		end
		for _, creature in S.Creatures:list() do
			if creature.alive and crossing(placed.data, creature.position) then
				present[creature.id] = true
			end
		end
		local entered = false
		for who in present do
			entered = entered or not inside[who]
		end
		placed.data.inside = present
		if entered then
			alert(placed, now)
		end
	end

	return {
		items = {
			vacuometro = {
				primary = function(player: Player, stack: ItemStack)
					if not stack.on and (stack.charge or 0) <= 0 then
						E:_toast(player, "Sem carga. Precisa de pilhas.", "bad")
						return
					end
					stack.on = not stack.on
					S.Inventory:sync(player)
					E:_animate(player, "use")
					Sfx.to(player, "lanterna_clique")
				end,
			},
			sensor = { primary = placeSensor },
		},
		tick = function(_exp: Api.Expedition, dt: number, now: number)
			local due = now >= nextNeedle
			if due then
				nextNeedle = now + NEEDLE_EVERY
			end
			for _, member in S.Crew:all() do
				local player = member.player
				if member.status == "active" and E:isOn(player, "vacuometro") then
					local stack = S.Inventory:hand(player) :: ItemStack
					if not (S.Inventory :: any):drain(player, stack, dt / E:_capacity(player, "vacuometro")) then
						stack.on = false
						S.Inventory:sync(player)
						E:_toast(player, "O ponteiro do Vacuômetro caiu: sem carga.", "bad")
					elseif due then
						needle(member)
					end
				elseif member.status ~= "left" then
					rest(player)
				end
			end
			for _, placed in table.clone(E._placed) do
				if placed.id == "sensor" then
					watch(placed, now)
				end
			end
		end,
	}
end
