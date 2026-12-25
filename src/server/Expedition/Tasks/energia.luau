--!strict
-- Energia: dois fusíveis no quadro, depois os dois disjuntores dentro de uma janela curta.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Common = require(script.Parent.Parent.Common)
local TaskContext = require(script.Parent.Parent.TaskContext)
local Sfx = require(script.Parent.Parent.Parent.Sfx)
local S = require(script.Parent.Parent.Parent.Services)

local SOLO_WINDOW = 45 -- sozinho é preciso correr de um disjuntor ao outro
local INSERT_TIME = 1.2
local ARM_TIME = 0.9
local SUPPLY_CHECK = 8 -- de quanto em quanto tempo confere se ainda há fusível no mapa
local RESERVE_TEXT = "Consta falta de fusível no local. Há um de reserva na recepção. Assinem a retirada. Câmbio."

return function(ctx: TaskContext.Context): TaskContext.Run
	local exp = ctx.exp
	local need: number = ctx.plan.data.fuses or 2
	local window: number = ctx.plan.data.window or 20
	local box = ctx:role("fusebox")[1]
	local breakers = ctx:role("breaker")
	local inserted = 0
	local armed: { [number]: boolean } = {}
	local armedAt = 0
	local nextSupply = os.clock() + SUPPLY_CHECK
	local breakerHandles = {}
	local boxHandle

	local function currentWindow(): number
		return if #S.Crew:active() <= 1 then math.max(window, SOLO_WINDOW) else window
	end

	local function showFuse(index: number)
		local prop = box.prop
		local part = prop and prop:FindFirstChild("Fusivel" .. index, true)
		if part and part:IsA("BasePart") then
			part.Transparency = 0
		end
	end

	local function disarm()
		table.clear(armed)
		for _, point in breakers do
			Common.mechanism(point.prop, false)
			Sfx.at("disjuntor", point.position, { volume = 1.1 })
		end
		for _, handle in breakerHandles do
			handle:setEnabled(true)
		end
		Common.toastCrew("O disjuntor desarmou. Os dois precisam ficar armados juntos.", "bad")
		ctx:changed()
	end

	boxHandle = ctx:interact(box, {
		action = "ENCAIXAR",
		object = "Quadro de fusíveis",
		hold = INSERT_TIME,
		can = function(player)
			if S.Inventory:has(player, "fusivel") or S.Inventory:has(player, "kit_reparo") then
				return true
			end
			return false, `Faltam {need - inserted} fusíveis. Os encaixes estão vazios.`
		end,
		run = function(player)
			if inserted >= need then
				return
			end
			local fuse = S.Inventory:has(player, "fusivel")
			if fuse then
				if not S.Inventory:remove(player, fuse.uid) then
					return
				end
			else
				local kit = S.Inventory:has(player, "kit_reparo")
				if not kit or not S.Inventory:useCharge(player, kit.uid, 1) then
					return
				end
				Common.toast(player, "Um fio grosso faz as vezes de fusível.", "info")
			end
			inserted += 1
			ctx:join(player)
			showFuse(inserted)
			Sfx.at("fusivel_encaixe", box.position)
			if inserted >= need then
				boxHandle:setEnabled(false)
				for _, handle in breakerHandles do
					handle:setEnabled(true)
				end
				Common.toastCrew("Fusíveis no lugar. Agora os dois disjuntores.", "good")
			end
			ctx:changed()
		end,
	})

	for index, point in breakers do
		breakerHandles[index] = ctx:interact(point, {
			action = "ARMAR",
			object = "Disjuntor " .. index,
			hold = ARM_TIME,
			can = function()
				if inserted < need then
					return false, "A alavanca volta sozinha. Falta fusível no quadro."
				end
				return true
			end,
			run = function(player)
				if armed[index] or inserted < need then
					return
				end
				armed[index] = true
				ctx:join(player)
				Common.mechanism(point.prop, true)
				Sfx.at("disjuntor", point.position)
				S.Noise:emit(point.position, Balance.Noise.doorOpen, "breaker", player)
				breakerHandles[index]:setEnabled(false)
				local count = 0
				for _ in armed do
					count += 1
				end
				if count >= #breakers then
					S.Power:set("B", true)
					S.Power:set("C", true)
					Common.mechanism(box.prop, true)
					-- o gerador passa a roncar até o fim: espanta a Surdina, chama o Plantonista
					exp.trove:add(S.Noise:continuous(function()
						return box.position
					end, Balance.Noise.generator, "generator", nil))
					ctx:complete()
				else
					armedAt = os.clock()
					Common.toastCrew(`Um disjuntor armado. O outro em {math.ceil(currentWindow())} s.`, "info")
					ctx:changed()
				end
			end,
		})
	end

	return {
		progress = function()
			if inserted < need then
				return `{inserted}/{need} fusíveis`
			end
			local count = 0
			for _ in armed do
				count += 1
			end
			return `{count}/{#breakers} disjuntores`
		end,
		tick = function()
			if next(armed) and os.clock() - armedAt > currentWindow() then
				disarm()
			end
			if inserted < need and os.clock() >= nextSupply then
				nextSupply = os.clock() + SUPPLY_CHECK
				Common.ensureItem(exp, "fusivel", need - inserted, RESERVE_TEXT)
			end
		end,
	}
end
