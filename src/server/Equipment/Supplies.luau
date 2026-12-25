--!strict
-- Consumíveis: primeiros socorros e pilhas.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Items = require(Shared.Config.Items)
local Types = require(Shared.Types)
local S = require(script.Parent.Parent.Services)
local Sfx = require(script.Parent.Parent.Sfx)

type ItemStack = Types.ItemStack

local HEAL_SECONDS = 3.5
local HEAL_RANGE = 8
local RESCUE_RANGE = 14
local HASTE_SECONDS = 25
local BATTERY_CHARGE = 0.5
local FULL_ENOUGH = 0.95

return function(E: any)
	-- alguém preso por perto? A bandagem prepara as mãos de quem vai soltar.
	local function captiveNear(player: Player): Player?
		local root = E:_root(player)
		if not root then
			return nil
		end
		for _, member in S.Crew:all() do
			local state = if member.status == "captured" then S.Capture:of(member.player) else nil
			if state and state.phase == "hold" and (state.cframe.Position - root.Position).Magnitude <= RESCUE_RANGE then
				return member.player
			end
		end
		return nil
	end

	local function bandage(player: Player, stack: ItemStack, direction: Vector3)
		local now = Workspace:GetServerTimeNow()
		local captive = captiveNear(player)
		if captive then
			if (E._haste[player] or 0) > now then
				E:_toast(player, "Suas mãos já estão prontas. Solte a pessoa!")
				return
			end
			if not E:_spend(player, stack) then
				return
			end
			E._haste[player] = now + HASTE_SECONDS
			player:SetAttribute("HandsFastUntil", E._haste[player])
			E:_animate(player, "use")
			Sfx.at("bandagem", E:_root(player) :: BasePart)
			E:_toast(player, `Resgate na metade do tempo por {HASTE_SECONDS} segundos.`, "good")
			return
		end

		local mate = E:_aimMate(player, direction, HEAL_RANGE, { active = true })
		local patient = if mate and mate.presence < Balance.Presence and not mate.bandaged then mate else S.Crew:member(player)
		if not patient then
			return
		end
		if patient.presence >= Balance.Presence then
			E:_toast(player, "Ninguém aqui precisa de socorro.")
			return
		elseif patient.bandaged then
			E:_toast(player, "Curativo não repõe duas vezes a mesma pessoa.", "bad")
			return
		end
		local target = patient.player
		local started = E:_channel(player, stack, HEAL_SECONDS, "use", function()
			local root, other = E:_root(player), E:_root(target)
			if not root or not other or (root.Position - other.Position).Magnitude > HEAL_RANGE + 2 then
				E:_toast(player, "A pessoa se afastou.", "bad")
				return
			end
			-- primeiro o efeito, depois o gasto: nunca se perde a bandagem à toa
			if S.Crew:restorePresence(target) then
				E:_spend(player, stack)
				E:_toast(target, "A foto do seu crachá voltou a ter cor.", "good")
				if target ~= player then
					E:_toast(player, `{target.DisplayName} está mais presente.`, "good")
				end
			end
		end)
		if started then
			Sfx.at("bandagem", E:_root(player) :: BasePart)
		end
	end

	local function batteries(player: Player, stack: ItemStack)
		local weakest: ItemStack? = nil
		for _, other in S.Inventory:items(player) do
			-- o crachá tem validade, não pilha
			if Items[other.id] and Items[other.id].battery and other.id ~= "cracha" and (other.charge or 0) < FULL_ENOUGH then
				if not weakest or (other.charge or 0) < (weakest.charge or 0) then
					weakest = other
				end
			end
		end
		if not weakest then
			E:_toast(player, "Nenhum aparelho seu precisa de pilhas.")
			return
		end
		if not E:_spend(player, stack) then
			return
		end
		weakest.charge = math.min(1, (weakest.charge or 0) + BATTERY_CHARGE)
		S.Inventory:sync(player)
		E:_animate(player, "use")
		Sfx.at("pilhas", E:_root(player) :: BasePart, { range = 40 })
		E:_toast(player, `Pilhas trocadas: {Items[weakest.id].name}.`, "good")
	end

	return {
		items = {
			bandagem = { primary = bandage },
			pilhas = { primary = batteries },
		},
	}
end
