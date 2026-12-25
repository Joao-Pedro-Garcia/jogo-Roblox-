--!strict
--[[
	Ferramentas. Portas, correntes, pedais e quadros se registram como alvos (Equipment:registerTarget) no serviço dono de cada um,
	então o trabalho em si acontece lá. Aqui ficam o que não tem dono (luminárias) e o que dizer quando não há nada na mira.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Items = require(Shared.Config.Items)
local Types = require(Shared.Types)
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)
local Sfx = require(script.Parent.Parent.Sfx)

type ItemStack = Types.ItemStack

local REPAIR_SECONDS = 4
local LAMP_REACH = 15 -- luminária de teto: o kit tem haste
local LAMP_DOT = 0.9
local BROKEN = { dead = true, flicker = true }

return function(E: any)
	local function hint(text: string)
		return function(player: Player)
			E:_toast(player, text, "info")
		end
	end

	-- luminária estragada mais alinhada com o olhar
	local function aimLamp(player: Player, direction: Vector3): Model?
		local exp = S.Session.exp :: Api.Expedition
		local eye = E:_eye(player)
		if not eye then
			return nil
		end
		local best, bestDot = nil, LAMP_DOT
		for _, model in exp.world.lights do
			if BROKEN[model:GetAttribute("Mode") :: any] then
				local offset = model:GetPivot().Position - eye
				if offset.Magnitude <= LAMP_REACH and offset.Magnitude > 0.1 then
					local dot = offset.Unit:Dot(direction)
					if dot > bestDot then
						best, bestDot = model, dot
					end
				end
			end
		end
		return best
	end

	local function repair(player: Player, stack: ItemStack, direction: Vector3)
		local lamp = aimLamp(player, direction)
		if not lamp then
			E:_toast(player, "Mire no que está quebrado: luminária, quadro ou painel.", "info")
			return
		end
		local started = E:_channel(player, stack, REPAIR_SECONDS, "use", function()
			if not BROKEN[lamp:GetAttribute("Mode") :: any] or not E:_spend(player, stack) then
				return
			end
			lamp:SetAttribute("Mode", "on")
			local position = lamp:GetPivot().Position
			Sfx.at("luz_liga", position)
			Sfx.fx("sparks", CFrame.new(position), nil, 80)
			E:_toast(player, "Luminária consertada.", "good")
		end)
		if started then
			local root = E:_root(player) :: BasePart
			Sfx.at(Items.kit_reparo.sound :: string, root)
			S.Noise:emit(root.Position, Balance.Noise.repair, "repair", player)
		end
	end

	return {
		items = {
			pe_de_cabra = { primary = hint("Mire numa porta trancada ou emperrada.") },
			gazua = { primary = hint("Mire numa porta trancada à chave.") },
			alicate = { primary = hint("Mire numa corrente, grade ou arame.") },
			calco = { primary = hint("Mire numa porta ou num pedal.") },
			kit_reparo = { primary = repair },
			fusivel = { primary = hint("Encaixa no quadro do gerador.") },
			chave_ambulancia = { primary = hint("Abre a ambulância, na doca.") },
			chave_porta = {
				primary = function(player: Player, stack: ItemStack)
					E:_toast(player, (S.Loot :: any):keyText(stack) or "O número gravado no metal está gasto.", "story")
				end,
			},
		},
	}
end
