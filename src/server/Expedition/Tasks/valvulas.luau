--!strict
-- Válvulas: três registros coloridos, abertos na ordem que a ordem de serviço manda.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Common = require(script.Parent.Parent.Common)
local TaskContext = require(script.Parent.Parent.TaskContext)
local Sfx = require(script.Parent.Parent.Parent.Sfx)
local S = require(script.Parent.Parent.Parent.Services)

local TURN_TIME = 2
local STEAM_LOCK = 5 -- segundos até a pressão baixar e dar para tentar de novo

return function(ctx: TaskContext.Context): TaskContext.Run
	local data = ctx.plan.data
	local valves = ctx:role("valve")
	local opened = 0
	local isOpen: { [number]: boolean } = {}
	local steamUntil = 0
	local handles = {}

	local function reset()
		opened = 0
		table.clear(isOpen)
		for index, point in valves do
			Common.mechanism(point.prop, false)
			handles[index]:setEnabled(true)
		end
		ctx:changed()
	end

	for index, point in valves do
		local color: string = data.colors[index]
		handles[index] = ctx:interact(point, {
			action = "ABRIR",
			freeHands = true,
			object = "Registro " .. color,
			hold = TURN_TIME,
			can = function()
				if steamUntil > os.clock() then
					return false, "O volante está pelando. Espere a pressão baixar."
				end
				return true
			end,
			run = function(player)
				if isOpen[index] or steamUntil > os.clock() then
					return
				end
				ctx:join(player)
				Sfx.at("valvula", point.position)
				Common.mechanism(point.prop, true)
				if data.order[opened + 1] ~= color then
					steamUntil = os.clock() + STEAM_LOCK
					Sfx.at("vapor", point.position)
					Sfx.fx("steam", CFrame.new(point.position), { seconds = STEAM_LOCK })
					S.Noise:emit(point.position, Balance.Noise.doorSlam, "steam", player)
					ctx:mistake(player, "wrongValve")
					Common.toastCrew("Ordem errada: a pressão voltou e fechou os registros.", "bad")
					reset()
					return
				end
				isOpen[index] = true
				opened += 1
				handles[index]:setEnabled(false)
				S.Noise:emit(point.position, Balance.Noise.repair, "valve", player)
				if opened >= #valves then
					Sfx.at("trovao_subterraneo", point.position, { range = 400 })
					ctx:complete()
				else
					Common.toastCrew(`Registro {color} aberto.`, "good")
					ctx:changed()
				end
			end,
		})
	end

	return {
		progress = function()
			return `{opened}/{#valves} registros`
		end,
	}
end
