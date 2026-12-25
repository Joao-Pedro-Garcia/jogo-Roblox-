--!strict
-- Inventário: cinco etiquetas de patrimônio; uma não consta na relação. Dar baixa nela.
local Common = require(script.Parent.Parent.Common)
local TaskContext = require(script.Parent.Parent.TaskContext)
local Sfx = require(script.Parent.Parent.Parent.Sfx)

return function(ctx: TaskContext.Context): TaskContext.Run
	local data = ctx.plan.data
	local items = ctx:role("item")
	local checked: { [number]: boolean } = {}
	local cleared: { [number]: boolean } = {}
	local count = 0
	local handles = {}

	for index, point in items do
		handles[index] = ctx:interact(point, {
			action = "CONFERIR",
			object = "Etiqueta de patrimônio",
			run = function(player)
				ctx:join(player)
				if not checked[index] then
					checked[index] = true
					count += 1
					ctx:changed()
				end
				local item = data.items[index]
				ctx:open(player, tostring(index), "TaskInventory", {
					tag = item.tag,
					name = item.name,
					checked = count,
					total = #items,
				}, point)
			end,
		})
	end

	return {
		progress = function()
			return `{count}/{#items} etiquetas`
		end,
		input = function(player, stepId, value)
			local index = tonumber(stepId)
			local point = ctx:panelPoint(player, stepId)
			if not index or not point or value ~= "baixa" or cleared[index] then
				return
			end
			ctx:close(player, stepId)
			Sfx.at("baixa_carimbo", point.position)
			if index == data.wrong then
				Common.toast(player, "BAIXA. O que não consta deixou de estar.", "good")
				ctx:complete()
				return
			end
			cleared[index] = true
			handles[index]:setEnabled(false)
			ctx:mistake(player, "wrongInventory")
			Common.toastCrew(`{data.items[index].tag} constava na relação. A baixa abriu uma falta.`, "bad")
			ctx:changed()
		end,
	}
end
