--!strict
-- Luz de mão e luz que fica: lanterna, holofote, lampião, sinalizador. O facho na mão é do cliente; aqui mora o estado.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Items = require(Shared.Config.Items)
local ItemModels = require(Shared.Models.ItemModels)
local Types = require(Shared.Types)
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)
local Sfx = require(script.Parent.Parent.Sfx)

type ItemStack = Types.ItemStack

local SPOTLIGHT_NOISE = 14 -- o relé do holofote estala alto
local HANDHELD = { lanterna = true, holofote = true, lampiao = true }

local LANTERN = { color = Color3.fromRGB(255, 196, 120), brightness = 1.4, range = 26 }

local FLARE_SECONDS = 45
local FLARE = { color = Color3.fromRGB(255, 84, 60), brightness = 3.2, range = 34 }
local FLARE_SPEED = 34
local FLARE_LIFT = 9
local FLARE_GRAVITY = 60
local FLARE_BOUNCE = 0.25
local FLARE_RADIUS = 0.35
local FLARE_STEP = 1 / 30
local FLARE_MAX_STEPS = 120
local FLARE_FX_EVERY = 1.5
local FLOOR_NORMAL = 0.7

return function(E: any)
	local function toggle(player: Player, stack: ItemStack)
		if not stack.on and (stack.charge or 0) <= 0 then
			Sfx.to(player, "lanterna_clique")
			E:_toast(player, "Sem carga. Precisa de pilhas.", "bad")
			return
		end
		stack.on = not stack.on
		S.Inventory:sync(player)
		E:_animate(player, "use")
		local root = E:_root(player)
		if root then
			Sfx.at(Items[stack.id].sound :: string, root, { range = 40 })
			if stack.id == "holofote" then
				S.Noise:emit(root.Position, SPOTLIGHT_NOISE, "click", player)
			end
		end
	end

	-- ===== lampião =====
	local function setLantern(placed: any, on: boolean)
		placed.on = on
		placed.data.lit = on
		placed.stack.on = on
		placed.model:SetAttribute("On", on)
		placed.data.light.Enabled = on
		placed.data.toggle:setText(if on then "APAGAR" else "ACENDER", Items.lampiao.name)
	end

	local function placeLantern(player: Player, stack: ItemStack, direction: Vector3)
		local point, reason = E:_floorAim(player, direction)
		if not point then
			E:_toast(player, reason or "Não há onde apoiar aqui.", "bad")
			return
		end
		if not S.Inventory:remove(player, stack.uid) then
			return
		end
		local placed = E:_place(player, stack, CFrame.new(point))
		local light = Instance.new("PointLight")
		light.Name = "Luz"
		light.Color = LANTERN.color
		light.Brightness = LANTERN.brightness
		light.Range = LANTERN.range
		light.Shadows = true
		light.Enabled = false
		light.Parent = placed.model.PrimaryPart
		placed.data.light = light
		placed.data.toggle = S.Interact:add(placed.model, {
			action = "ACENDER",
			object = Items.lampiao.name,
			secondary = true,
			lineOfSight = false,
			run = function(by: Player)
				if not placed.on and (placed.stack.charge or 0) <= 0 then
					E:_toast(by, "O lampião está sem carga.", "bad")
					return
				end
				setLantern(placed, not placed.on)
				Sfx.at("lanterna_clique", placed.position, { range = 40 })
			end,
		})
		placed.trove:add(function()
			placed.data.toggle:destroy()
		end)
		E:_pickupPrompt(placed)
		setLantern(placed, stack.on == true)
	end

	-- ===== sinalizador =====
	-- Trajetória calculada no servidor por raios: cai sempre em lugar válido e não depende de física de corpo rígido.
	local function flight(origin: Vector3, look: Vector3, params: RaycastParams): { Vector3 }
		local points = { origin }
		local position = origin
		local velocity = look * FLARE_SPEED + Vector3.new(0, FLARE_LIFT, 0)
		for _ = 1, FLARE_MAX_STEPS do
			velocity -= Vector3.new(0, FLARE_GRAVITY * FLARE_STEP, 0)
			local step = velocity * FLARE_STEP
			local hit = Workspace:Raycast(position, step + step.Unit * FLARE_RADIUS, params)
			if hit then
				position = hit.Position + hit.Normal * FLARE_RADIUS
				table.insert(points, position)
				if hit.Normal.Y >= FLOOR_NORMAL then
					break
				end
				velocity = (velocity - hit.Normal * 2 * velocity:Dot(hit.Normal)) * FLARE_BOUNCE
			else
				position += step
				table.insert(points, position)
			end
		end
		return points
	end

	local flares = 0
	local function throwFlare(player: Player, stack: ItemStack, direction: Vector3)
		local exp = S.Session.exp :: Api.Expedition
		local eye = E:_eye(player)
		if not eye or not E:_spend(player, stack) then
			return
		end
		E:_animate(player, "throw")
		Sfx.at("sinalizador", eye)
		flares += 1
		local trove = exp.trove:extend()
		local model = ItemModels.build("sinalizador", CFrame.new(eye))
		model.Name = "SinalizadorAceso"
		model:SetAttribute("ItemId", "sinalizador")
		model:SetAttribute("On", true)
		local base = model.PrimaryPart :: BasePart
		base.CanQuery = false -- objeto lançado não pode tapar miras nem prompts
		local light = Instance.new("PointLight")
		light.Name = "Luz"
		light.Color = FLARE.color
		light.Brightness = FLARE.brightness
		light.Range = FLARE.range
		light.Shadows = true
		light.Parent = base
		model.Parent = exp.world.root
		trove:add(model)

		local uid = "sinalizador#" .. flares
		local placed: any = {
			uid = uid,
			id = "sinalizador",
			model = model,
			position = eye,
			stack = { uid = uid, id = "sinalizador" },
			on = true,
			owner = player,
			trove = trove,
			data = { lit = true, until_ = Workspace:GetServerTimeNow() + FLARE_SECONDS, nextFx = 0, landed = false },
		}
		E._placed[uid] = placed
		E:_startLoop(placed, "sinalizador_loop", function()
			return if base:IsDescendantOf(Workspace) then base else nil
		end)
		trove:add(S.Noise:continuous(function()
			return placed.position
		end, Balance.Noise.flareHiss, "flare", player))

		local points = flight(eye, direction, E:_params(player))
		-- o último ponto pode ter parado no ar (fresta, poço): assenta no piso da sala
		local last = points[#points]
		local at = exp.world:toLocal(last)
		if exp.nav:roomAt(at.X, at.Z) ~= 0 then
			local floor = exp.world:toWorld(Vector3.new(at.X, exp.nav:floorAt(at.X, at.Z), at.Z))
			if last.Y - floor.Y > 8 or last.Y < floor.Y then
				points[#points] = floor + Vector3.new(0, FLARE_RADIUS, 0)
			end
		end
		trove:spawn(function()
			for index, point in points do
				placed.position = point
				model:PivotTo(CFrame.new(point) * CFrame.Angles(index * 0.7, 0, index * 0.4))
				task.wait(FLARE_STEP)
			end
			model:PivotTo(CFrame.new(points[#points]) * CFrame.Angles(0, 0, math.rad(90)))
			placed.data.landed = true
			S.Creatures:event("flare", { position = placed.position })
		end)
	end

	local function tickFlare(placed: any, now: number)
		local left = placed.data.until_ - now
		if left <= 0 then
			E:_unplace(placed)
			return
		end
		if now >= placed.data.nextFx then
			placed.data.nextFx = now + FLARE_FX_EVERY
			Sfx.fx("flare", CFrame.new(placed.position), { seconds = math.min(left, FLARE_FX_EVERY) }, 120)
		end
		local light = placed.model.PrimaryPart:FindFirstChild("Luz")
		if light and left < 5 then
			light.Brightness = FLARE.brightness * left / 5 -- morre aos poucos: dá para ver que vai acabar
		end
	end

	return {
		items = {
			lanterna = { primary = toggle },
			holofote = { primary = toggle },
			lampiao = { primary = toggle, secondary = placeLantern },
			sinalizador = { primary = throwFlare },
		},
		tick = function(_exp: Api.Expedition, dt: number, now: number)
			for _, member in S.Crew:active() do
				local player = member.player
				local stack = S.Inventory:hand(player)
				if stack and stack.on and HANDHELD[stack.id] then
					if not (S.Inventory :: any):drain(player, stack, dt / E:_capacity(player, stack.id)) then
						stack.on = false
						S.Inventory:sync(player)
						Sfx.to(player, "lanterna_clique")
						E:_toast(player, `{Items[stack.id].name}: a carga acabou.`, "bad")
					end
				end
			end
			for _, placed in table.clone(E._placed) do
				if placed.id == "sinalizador" then
					tickFlare(placed, now)
				elseif placed.id == "lampiao" and placed.on then
					placed.stack.charge = math.max(0, (placed.stack.charge or 0) - dt / E:_capacity(placed.owner, "lampiao"))
					if placed.stack.charge <= 0 then
						setLantern(placed, false)
					end
				end
			end
		end,
	}
end
