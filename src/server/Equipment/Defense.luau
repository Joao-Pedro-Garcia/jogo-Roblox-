--!strict
-- O que se usa CONTRA as criaturas, cada coisa contra uma: metrônomo, flash, crachá, carimbo.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Creatures = require(Shared.Config.Creatures)
local Items = require(Shared.Config.Items)
local Types = require(Shared.Types)
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)
local Sfx = require(script.Parent.Parent.Sfx)

type ItemStack = Types.ItemStack

local WIND_SECONDS = 50
local FLASH_RECHARGE = 1.6
local FLASH_FX_RANGE = 160
local STAMP_RANGE = 7
local STAMP_REFRESH = 30 -- com mais que isso de tinta fresca, carimbar de novo é desperdício

return function(E: any)
	-- ===== metrônomo: a corda é do objeto; na mão, no bolso ou no chão ele continua batendo =====
	local ticking: { [string]: { stack: ItemStack, till: number, stop: () -> (), position: () -> Vector3?, placed: boolean } } = {}

	local function carrierOf(uid: string): Player?
		for _, member in S.Crew:active() do
			for _, stack in S.Inventory:items(member.player) do
				if stack.uid == uid then
					return member.player
				end
			end
		end
		return nil
	end

	local function bodyOf(uid: string): BasePart?
		local placed = E._placed[uid]
		if placed then
			return placed.model.PrimaryPart
		end
		local carrier = carrierOf(uid)
		return if carrier then E:_root(carrier) else nil
	end

	local function stopTicking(uid: string)
		local entry = ticking[uid]
		if not entry then
			return
		end
		ticking[uid] = nil
		entry.stop()
		E:_stopLoop("metronomo:" .. uid)
		entry.stack.on = false
		local placed = E._placed[uid]
		if placed then
			placed.on = false
			placed.model:SetAttribute("On", false)
			placed.model:SetAttribute("Active", false)
		else
			local carrier = carrierOf(uid)
			if carrier then
				S.Inventory:sync(carrier)
			end
		end
		S.Creatures:event("metronome", { position = entry.position(), on = false })
	end

	local function wind(stack: ItemStack, player: Player)
		stopTicking(stack.uid)
		local last: Vector3? = nil
		local function position(): Vector3?
			local body = bodyOf(stack.uid)
			last = if body then body.Position else last
			return last
		end
		stack.on = true
		ticking[stack.uid] = {
			stack = stack,
			till = Workspace:GetServerTimeNow() + WIND_SECONDS,
			position = position,
			placed = E._placed[stack.uid] ~= nil,
			stop = S.Noise:continuous(position, Balance.Noise.metronome, "metronome", nil),
		}
		E:_startLoop("metronomo:" .. stack.uid, "metronomo", function()
			return bodyOf(stack.uid)
		end)
		local at = position()
		if at then
			Sfx.at("metronomo_corda", at, { range = 40 })
		end
		S.Creatures:event("metronome", { position = at, on = true })
		S.Crew:stat(player, "resourcesUsed", 1)
	end

	-- usos = voltas de corda. O último aperto não faz o objeto sumir: ele ainda está batendo.
	local function tryWind(player: Player, stack: ItemStack): boolean
		if (stack.uses or 0) <= 0 then
			E:_toast(player, "A mola do metrônomo quebrou.", "bad")
			return false
		end
		stack.uses = (stack.uses :: number) - 1
		wind(stack, player)
		E:_animate(player, "wind")
		return true
	end

	local function placeMetronome(player: Player, stack: ItemStack, direction: Vector3)
		local point, reason = E:_floorAim(player, direction)
		if not point then
			E:_toast(player, reason or "Não há onde apoiar aqui.", "bad")
			return
		end
		if not S.Inventory:remove(player, stack.uid) then
			return
		end
		local placed = E:_place(player, stack, CFrame.new(point))
		placed.model:SetAttribute("Active", stack.on == true)
		if ticking[stack.uid] then
			ticking[stack.uid].placed = true
		end
		local handle = S.Interact:add(placed.model, {
			action = "DAR CORDA",
			object = Items.metronomo.name,
			secondary = true,
			lineOfSight = false,
			run = function(by: Player)
				if E._placed[placed.uid] == placed and tryWind(by, stack) then
					placed.on = true
					placed.model:SetAttribute("On", true)
					placed.model:SetAttribute("Active", true)
				end
			end,
		})
		placed.trove:add(function()
			handle:destroy()
		end)
		E:_pickupPrompt(placed, function()
			if ticking[stack.uid] then
				ticking[stack.uid].placed = false
			end
		end)
	end

	-- ===== flash =====
	local charged: { [Player]: number } = {}
	local function fire(player: Player, stack: ItemStack, direction: Vector3)
		local now = Workspace:GetServerTimeNow()
		local eye = E:_eye(player)
		if not eye or now < (charged[player] or 0) or not E:_spend(player, stack) then
			return
		end
		charged[player] = now + FLASH_RECHARGE
		E:_animate(player, "raise")
		Sfx.at("flash", eye)
		Sfx.fx("flash", CFrame.lookAt(eye, eye + direction), { by = player.UserId }, FLASH_FX_RANGE)
		S.Noise:emit(eye, Balance.Noise.flash, "flash", player)
		S.Creatures:event("flash", { player = player, position = eye, direction = direction })
	end

	-- ===== crachá =====
	local function badge(player: Player, stack: ItemStack)
		if not stack.on and (stack.charge or 0) <= 0 then
			E:_toast(player, "A validade venceu. Ele não olharia duas vezes.", "bad")
			return
		end
		stack.on = not stack.on
		S.Inventory:sync(player)
		E:_animate(player, if stack.on then "raise" else "use")
		local root = E:_root(player)
		if root then
			Sfx.at("papel", root, { range = 30 })
		end
		if stack.on then
			S.Creatures:event("badge", { player = player })
		end
	end

	-- ===== carimbo =====
	local function stamp(player: Player, stack: ItemStack, direction: Vector3)
		local now = Workspace:GetServerTimeNow()
		local mate = E:_aimMate(player, direction, STAMP_RANGE, { active = true })
		local target: Player = if mate then mate.player else player
		if (E._stamped[target] or 0) - now > STAMP_REFRESH then
			E:_toast(player, if mate then "A tinta dessa pessoa ainda está fresca." else "Sua tinta ainda está fresca.")
			return
		end
		if not E:_spend(player, stack) then
			return
		end
		E._stamped[target] = now + Creatures.arquivista.params.stampProtects
		target:SetAttribute("StampedUntil", E._stamped[target])
		E:_animate(player, "stamp")
		local root = E:_root(target)
		if root then
			Sfx.at("carimbo", root)
			Sfx.fx("ink", CFrame.new(root.Position), nil, 40)
		end
		if mate then
			E:_toast(target, `{player.DisplayName} carimbou o seu nome: PRESENTE.`, "good")
			E:_toast(player, `{target.DisplayName}: PRESENTE.`, "good")
		else
			E:_toast(player, "Seu nome está carimbado: PRESENTE.", "good")
		end
		S.Creatures:event("stamped", { player = target })
	end

	return {
		items = {
			metronomo = {
				primary = function(player: Player, stack: ItemStack)
					if tryWind(player, stack) then
						S.Inventory:sync(player)
					end
				end,
				secondary = placeMetronome,
			},
			flash = { primary = fire },
			cracha = { primary = badge },
			carimbo = { primary = stamp },
		},
		tick = function(_exp: Api.Expedition, dt: number, now: number)
			for uid, entry in table.clone(ticking) do
				local lost = E._placed[uid] == nil and carrierOf(uid) == nil
				-- largado ou apagado por quem o carregava: a corda para
				if now >= entry.till or lost or not entry.stack.on then
					stopTicking(uid)
				end
			end
			for _, member in S.Crew:active() do
				local player = member.player
				if E:isOn(player, "cracha") then
					local stack = S.Inventory:hand(player) :: ItemStack
					-- a validade é do papel: melhoria de bateria não estica
					if not (S.Inventory :: any):drain(player, stack, dt / (Items.cracha.battery :: number)) then
						stack.on = false
						S.Inventory:sync(player)
						E:_toast(player, "A validade do crachá acabou.", "bad")
					end
				end
			end
		end,
		forget = function(player: Player)
			charged[player] = nil
		end,
		begin = function()
			for uid in table.clone(ticking) do
				stopTicking(uid)
			end
		end,
	}
end
