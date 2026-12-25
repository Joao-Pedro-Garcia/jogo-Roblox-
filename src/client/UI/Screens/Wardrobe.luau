--!strict
-- Vestiário: colete, facho, emblema, tema do galpão e título. Só aparência: nada aqui muda a chance de ninguém.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Progress = require(Shared.Config.Progress)
local Client = script.Parent.Parent.Parent
local Components = require(Client.UI.Components)
local Logic = require(Client.UI.BaseLogic)
local Parts = require(Client.UI.BaseParts)
local Theme = require(Client.UI.Theme)
local create, text = Components.create, Components.text
local Color, Text, Space = Theme.Color, Theme.Text, Theme.Space

local GROUPS = {
	{ slot = "uniform", name = "COLETE" },
	{ slot = "lamp", name = "LUZ DA LANTERNA" },
	{ slot = "patch", name = "EMBLEMA" },
	{ slot = "decor", name = "GALPÃO" },
}

local function compose(host: any, ctx: any, trove: any): any
	local desk = Parts.desk(host, ctx, trove, { title = "Vestiário", code = "GUARDA-ROUPA DE SERVIÇO", width = 1100, purse = true })
	local list = Components.list({ gap = 7, Parent = desk.body })
	local function refresh()
		Components.clear(list)
		local profile = Parts.profile()
		if not profile then
			Parts.waiting(list)
			return
		end
		local equipped = Logic.map(profile, "equipped") :: any
		local order = 0
		local function heading(value: string)
			order += 1
			text({
				style = "title",
				size = Text.small,
				color = Color.green,
				text = value,
				LayoutOrder = order,
				Size = UDim2.new(1, -Space.s, 0, 0),
				Parent = list,
			})
		end
		local function grid(count: number): any
			order += 1
			local per = if desk.compact then 2 else 3
			local rows = math.ceil(count / per)
			local tall = Components.tap(58)
			return create(
				"Frame",
				{ BackgroundTransparency = 1, Size = UDim2.new(1, -Space.s, 0, rows * (tall + 6)), LayoutOrder = order, Parent = list },
				{
					create("UIGridLayout", {
						CellSize = UDim2.new(1 / per, -6, 0, tall),
						CellPadding = UDim2.fromOffset(6, 6),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
				}
			)
		end
		for _, group in GROUPS do
			heading(group.name)
			local items = {}
			for _, cosmetic in Progress.Cosmetics do
				if (cosmetic :: any).slot == group.slot then
					table.insert(items, cosmetic)
				end
			end
			table.sort(items, function(a: any, b: any)
				return if a.cost == b.cost then a.id < b.id else a.cost < b.cost
			end)
			local box = grid(#items)
			for index, cosmetic in items :: { any } do
				local owned = Logic.cosmeticOwned(cosmetic.id, profile)
				local wearing = equipped[group.slot] == cosmetic.id
				local offer = Logic.offer(owned, cosmetic.cost, cosmetic.xp, profile)
				local card, inside = Parts.card({
					LayoutOrder = index,
					onActivate = function()
						if owned and not wearing then
							desk:request("equip", cosmetic.id)
						elseif offer.state == "buy" then
							desk:request("cosmetic", cosmetic.id)
						elseif offer.state == "xp" then
							desk:status(`Faltam {offer.missing} de tempo de casa.`, "bad")
						elseif offer.state == "vales" then
							desk:status(`Faltam {Logic.vales(offer.missing)}.`, "bad")
						end
					end,
					Parent = box,
				})
				Components.setSelected(card, wearing)
				Parts.swatch(Color3.fromRGB(cosmetic.color[1], cosmetic.color[2], cosmetic.color[3]), {
					AnchorPoint = Vector2.new(0, 0.5),
					Position = UDim2.fromScale(0, 0.5),
					Parent = inside,
				})
				text({
					size = 17,
					auto = false,
					TextWrapped = false,
					TextTruncate = Enum.TextTruncate.AtEnd,
					text = cosmetic.name,
					Position = UDim2.fromOffset(44, 0),
					Size = UDim2.new(1, -46, 0.55, 0),
					Parent = inside,
				})
				text({
					style = "label",
					size = Text.small,
					auto = false,
					color = if wearing then Color.stamp elseif owned then Color.green else Color.inkSoft,
					text = if wearing then "em uso" elseif owned then "usar" else `{Logic.vales(cosmetic.cost)} · {cosmetic.xp} de casa`,
					Position = UDim2.new(0, 44, 0.55, 0),
					Size = UDim2.new(1, -46, 0.45, 0),
					Parent = inside,
				})
			end
		end
		heading("TÍTULO NO CRACHÁ")
		local titles = {}
		for _, title in Progress.Titles do
			table.insert(titles, title)
		end
		table.sort(titles, function(a: any, b: any)
			return a.name < b.name
		end)
		local box = grid(#titles)
		for index, title in titles :: { any } do
			local owned = Logic.titleOwned(title.id, profile) or title.goal == 0
			local have, goal = Logic.goal(title, profile)
			local wearing = equipped.title == title.id
			local card, inside = Parts.card({
				LayoutOrder = index,
				onActivate = function()
					if owned and not wearing then
						desk:request("title", title.id)
					end
				end,
				Parent = box,
			})
			Components.setSelected(card, wearing)
			Components.setEnabled(card, owned)
			text({ size = 17, auto = false, text = title.name, Size = UDim2.fromScale(1, 0.55), Parent = inside })
			text({
				style = "label",
				size = Text.small,
				auto = false,
				color = Color.inkSoft,
				text = if wearing then "em uso" elseif owned then "usar" else `{have} de {goal}`,
				Position = UDim2.fromScale(0, 0.55),
				Size = UDim2.fromScale(1, 0.45),
				Parent = inside,
			})
		end
	end
	Parts.onProfile(trove, refresh)
	desk:status("Só aparência. Nada aqui muda o que acontece lá embaixo.")
	refresh()
	return { focus = desk.close }
end

return {
	build = function(host: any, _data: any, ctx: any): any
		return Parts.screen(host, ctx, function(trove)
			return compose(host, ctx, trove)
		end)
	end,
}
