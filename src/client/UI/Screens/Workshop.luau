--!strict
-- Oficina: melhorias pessoais permanentes e ampliações do Depósito 9.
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

local ORDER = { "mochila", "bolsos", "baterias", "solado", "folego", "maos_firmes", "olho_clinico" }

local function compose(host: any, ctx: any, trove: any): any
	local desk = Parts.desk(host, ctx, trove, { title = "Oficina", code = "ORDEM DE MELHORIA", width = 1140, purse = true })
	local tab = "pessoal"
	local refresh: () -> ()
	local tabs = Components.tabs({
		items = { { id = "pessoal", label = "Meu equipamento" }, { id = "galpao", label = "Depósito 9" } },
		selected = tab,
		onSelect = function(id: string)
			tab = id
			refresh()
		end,
		Parent = desk.body,
	})
	local height = Components.tap(40) + 8
	local list =
		Components.list({ gap = 7, Position = UDim2.fromOffset(0, height), Size = UDim2.new(1, 0, 1, -height), Parent = desk.body })

	local function row(
		index: number,
		name: string,
		desc: string,
		after: string,
		button: { text: string, on: boolean, run: () -> () },
		level: { number }?
	)
		local tall = if desk.compact then 74 else 82
		local box = create("Frame", {
			BackgroundColor3 = Color.paperLight,
			BackgroundTransparency = 0.4,
			Size = UDim2.new(1, -Space.s, 0, tall),
			LayoutOrder = index,
			Parent = list,
		}, {
			Components.stroke(Color.line, 1),
		})
		text({
			style = "title",
			size = 21,
			text = name,
			auto = false,
			TextWrapped = false,
			Position = UDim2.fromOffset(12, 6),
			Size = UDim2.new(0.4, -12, 0, 26),
			Parent = box,
		})
		if level then
			local pips = Parts.pips(level[1], level[2], { Parent = box, Position = UDim2.fromOffset(12, 38) })
			local _ = pips
		end
		text({
			size = Text.body - 2,
			text = desc,
			auto = false,
			Position = UDim2.new(0.4, 0, 0, 5),
			Size = UDim2.new(0.34, 0, 0, tall - 34),
			Parent = box,
		})
		text({
			style = "label",
			size = Text.small,
			color = Color.green,
			text = after,
			auto = false,
			TextWrapped = false,
			Position = UDim2.new(0.4, 0, 1, -26),
			Size = UDim2.new(0.34, 0, 0, 20),
			Parent = box,
		})
		local buy = Components.button({
			text = button.text,
			style = "plate",
			size = 17,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
			Size = UDim2.new(0.24, -10, 0, Components.tap(46)),
			onActivate = button.run,
			Parent = box,
		})
		Components.setEnabled(buy, button.on)
	end

	function refresh()
		local profile = Parts.profile()
		Components.clear(list)
		if not profile then
			Parts.waiting(list)
			return
		end
		if tab == "pessoal" then
			for index, id in ORDER do
				local def = (Progress.Upgrades :: any)[id]
				if def then
					local level = Logic.upgradeLevel(id, profile)
					local full = level >= def.max
					local price = if full then 0 else def.cost[level + 1]
					local offer = Logic.offer(full, price, 0, profile)
					row(
						index,
						def.name,
						def.desc,
						if full
							then `agora: {Logic.upgradeEffect(id, level)}`
							else `{Logic.upgradeEffect(id, level)}  →  {Logic.upgradeEffect(id, level + 1)}`,
						{
							text = if full then "Completo" elseif offer.state == "buy" then Logic.vales(price) else `Faltam {offer.missing}`,
							on = offer.state == "buy",
							run = function()
								desk:request("upgrade", id)
							end,
						},
						{ level, def.max }
					)
				end
			end
		else
			for index, id in Progress.ExpansionOrder do
				local def = (Progress.Expansions :: any)[id]
				local owned = Logic.map(profile, "expansions")[id] == true
				local offer = Logic.offer(owned, def.cost, def.xp, profile)
				row(index, def.name, def.desc, if owned then "construída" else `exige {def.xp} de tempo de casa`, {
					text = if owned
						then "De pé"
						elseif offer.state == "buy" then Logic.vales(def.cost)
						elseif offer.state == "xp" then `+{offer.missing} de casa`
						else `Faltam {offer.missing}`,
					on = offer.state == "buy",
					run = function()
						desk:request("expand", id)
					end,
				})
			end
		end
	end
	Parts.onProfile(trove, refresh)
	desk:status("Tudo aqui se paga com vales ganhos em serviço. Não há outro caixa.")
	refresh()
	return { focus = tabs:FindFirstChildWhichIsA("TextButton") }
end

return {
	build = function(host: any, _data: any, ctx: any): any
		return Parts.screen(host, ctx, function(trove)
			return compose(host, ctx, trove)
		end)
	end,
}
