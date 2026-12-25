--!strict
-- Relógios: três relógios parados; acertar todos na hora do ocorrido, que está escrita em algum papel.
local Common = require(script.Parent.Parent.Common)
local TaskContext = require(script.Parent.Parent.TaskContext)
local Sfx = require(script.Parent.Parent.Parent.Sfx)

local JAM_TIME = 8 -- segundos em que o ponteiro teima depois de um erro

return function(ctx: TaskContext.Context): TaskContext.Run
	local data = ctx.plan.data
	local clocks = ctx:role("clock")
	local current: { [number]: string } = {}
	local right: { [number]: boolean } = {}
	local jammed: { [number]: number } = {}
	local punished = false
	local handles = {}

	local function show(index: number, hour: string)
		current[index] = hour
		local prop = clocks[index].prop
		if prop then
			prop:SetAttribute("Hora", hour)
		end
	end

	local function count(): number
		local total = 0
		for _ in right do
			total += 1
		end
		return total
	end

	for index, point in clocks do
		show(index, data.start[index])
		handles[index] = ctx:interact(point, {
			action = "ACERTAR",
			object = "Relógio parado",
			can = function()
				if (jammed[index] or 0) > os.clock() then
					return false, "O ponteiro resiste. Espere um pouco."
				end
				return true
			end,
			run = function(player)
				ctx:open(
					player,
					tostring(index),
					"TaskClock",
					{ current = current[index], options = data.options, index = index, total = #clocks },
					point
				)
			end,
		})
	end

	return {
		progress = function()
			return `{count()}/{#clocks} relógios`
		end,
		input = function(player, stepId, value)
			local index = tonumber(stepId)
			local point = ctx:panelPoint(player, stepId)
			if not index or not point or right[index] or (jammed[index] or 0) > os.clock() then
				return
			end
			if not table.find(data.options, value) then
				return
			end
			Sfx.at("relogio_acertar", point.position)
			show(index, value)
			ctx:close(player, stepId)
			if value == data.target then
				right[index] = true
				ctx:join(player)
				handles[index]:setEnabled(false)
				if count() >= #clocks then
					ctx:complete()
					return
				end
				Common.toast(player, "O relógio voltou a andar. Faltam os outros.", "good")
				ctx:changed()
				return
			end
			jammed[index] = os.clock() + JAM_TIME
			-- o ponteiro volta sozinho para a hora em que parou: o erro é visível sem nenhum aviso
			ctx.exp.trove:delay(1.2, function()
				if not right[index] then
					show(index, data.start[index])
				end
			end)
			Common.toast(player, "Os ponteiros voltaram sozinhos. Não era essa a hora.", "bad")
			if not punished then
				punished = true
				ctx:mistake(player, "wrongClock")
			end
		end,
	}
end
