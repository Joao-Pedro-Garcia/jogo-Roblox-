--!strict
--[[
	Requisição — catálogo à esquerda, ficha do item no meio, o que vai nos bolsos à direita.
	O rascunho só vale quando entregue (SetLoadout); se a pessoa fechar sem entregar, ele é enviado assim mesmo.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Items = require(Shared.Config.Items)
local Client = script.Parent.Parent.Parent
local C = require(Client.Registry)
local Components = require(Client.UI.Components)
local Logic = require(Client.UI.BaseLogic)
local Parts = require(Client.UI.BaseParts)
local Theme = require(Client.UI.Theme)

local create, text = Components.create, Components.text
local Color, Text, Space = Theme.Color, Theme.Text, Theme.Space

local GROUPS: { { name: string, categories: { string } } } = {
	{ name = "LUZ", categories = { "lanterna", "iluminacao", "sinalizador", "energia" } },
	{ name = "SINAL E MEDIÇÃO", categories = { "radio", "detector", "sensor" } },
	{ name = "PASSAGEM E REPARO", categories = { "porta", "obstaculo", "reparo" } },
	{ name = "PROTEÇÃO", categories = { "defesa", "medico" } },
}

local function usage(item: any): string
	local parts = {}
	if item.battery then
		table.insert(
			parts,
			if item.battery >= 60 then `bateria de {Logic.decimal(item.battery / 60)} min ligado` else `{item.battery} s de uso`
		)
	end
	if item.uses then
		table.insert(parts, if item.uses == 1 then "1 uso" else `{item.uses} usos`)
	end
	if item.placeable then
		table.insert(parts, "pode ficar no chão")
	end
	return if #parts > 0 then table.concat(parts, " · ") else "sem desgaste"
end

local function compose(host: any, ctx: any, trove: Parts.Trove): any
	local desk = Parts.desk(host, ctx, trove, {
		title = "Requisição de equipamento",
		code = "FORM. 12-B, EM TRÊS VIAS",
		purse = true,
		binder = true,
	})
	if not Parts.profile() then
		Parts.waiting(desk.body)
	end
	local compact = desk.compact
	local columns = Parts.columns(desk.body, { 35, 34, 31 })
	local draft: { string } = Logic.sanitize(Logic.map(Parts.profile(), "loadout"), Parts.profile())
	local dirty = false
	local chosen = draft[1] or "lanterna"
	local cards: { [string]: { button: any, name: any, state: any, count: any } } = {}
	local refresh: () -> ()

	-- ===== catálogo =====
	local catalog = Components.list({ gap = 5, Parent = columns[1] })
	local ordered = Logic.requisitionItems()
	local order = 0
	for _, group in GROUPS do
		order += 1
		text({
			style = "title",
			size = Text.small,
			color = Color.green,
			text = group.name,
			LayoutOrder = order,
			Size = UDim2.new(1, -Space.s, 0, 0),
			Parent = catalog,
		})
		for _, item in ordered do
			if table.find(group.categories, item.category) then
				order += 1
				local button, inside = Parts.card({
					Name = "Item_" .. item.id,
					height = 48,
					padY = 4,
					Size = UDim2.new(1, -Space.s, 0, Components.tap(48)),
					LayoutOrder = order,
					onActivate = function()
						chosen = item.id
						refresh()
					end,
					Parent = catalog,
				})
				cards[item.id] = {
					button = button,
					name = Parts.line({ text = item.name, size = 18, Size = UDim2.new(1, -44, 0.54, 0), Parent = inside }),
					state = Parts.line({
						style = "label",
						size = Text.micro + 1,
						color = Color.inkSoft,
						Position = UDim2.fromScale(0, 0.54),
						Size = UDim2.new(1, -44, 0.46, 0),
						Parent = inside,
					}),
					count = Parts.line({
						style = "hand",
						size = 24,
						color = Color.pen,
						align = "Right",
						AnchorPoint = Vector2.new(1, 0),
						Position = UDim2.fromScale(1, 0),
						Size = UDim2.new(0, 42, 1, 0),
						Parent = inside,
					}),
				}
			end
		end
	end

	-- ===== ficha do item =====
	local sheet = columns[2]
	local buttonHeight = Components.tap(50)
	local sheetList = Components.list({ gap = if compact then 6 else 10, Size = UDim2.new(1, 0, 1, -(buttonHeight + 8)), Parent = sheet })
	local tag = Components.dymo({ text = "", size = 17, LayoutOrder = 1 })
	tag.Parent = sheetList
	local title = Components.heading("", { size = if compact then 24 else 30, LayoutOrder = 2, Parent = sheetList })
	local description = text({ size = Text.body - 1, LayoutOrder = 3, Parent = sheetList })
	local facts = Components.field({ label = "PESO · DURAÇÃO", size = Text.small + 1, LayoutOrder = 4, Parent = sheetList })
	local against = Components.field({ label = "SERVE CONTRA", size = Text.small + 1, LayoutOrder = 5, Parent = sheetList })
	local limit = text({ style = "label", size = Text.small, color = Color.inkSoft, LayoutOrder = 6, Parent = sheetList })

	local function add(id: string)
		local ok, why = Logic.canAdd(draft, id, Parts.profile())
		if not ok then
			desk:status(why or "Indeferido.", "bad")
			Components.sound("ui_nega")
			return
		end
		table.insert(draft, id)
		dirty = true
		desk:status(`{Items[id].name}: anotado. Falta entregar a requisição.`)
		refresh()
	end
	local action = Components.button({
		Name = "Acao",
		text = "",
		style = "plate",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, buttonHeight),
		onActivate = function()
			if Logic.itemOwned(chosen, Parts.profile()) then
				add(chosen)
			else
				desk:request("unlock", chosen)
			end
		end,
		Parent = sheet,
	})

	-- ===== bolsos =====
	local pockets = columns[3]
	local bottom = buttonHeight + 8 + 40
	Components.heading("LEVO COMIGO", { size = 22, Parent = pockets })
	local slots = Components.list({
		gap = 5,
		Position = UDim2.fromOffset(0, 32),
		Size = UDim2.new(1, 0, 1, -(32 + bottom + 6)),
		Parent = pockets,
	})
	local weightText = Parts.line({
		size = Text.small,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -(buttonHeight + 8 + 18)),
		Size = UDim2.new(1, 0, 0, 20),
		Parent = pockets,
	})
	local _, setWeight = Parts.bar({
		Position = UDim2.new(0, 0, 1, -(buttonHeight + 8 + 14)),
		height = 12,
		Parent = pockets,
	})
	local submit = Components.button({
		Name = "Entregar",
		text = "Entregar requisição",
		style = "stamp",
		sound = "ui_carimbo",
		size = if compact then Text.body else Text.lead,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, buttonHeight),
		onActivate = function()
			dirty = false
			desk:send("SetLoadout", table.clone(draft), function(ok: boolean)
				if not ok then
					dirty = true
				end
				refresh()
			end)
			refresh()
		end,
		Parent = pockets,
	})

	local function refreshSlots(profile: Logic.ProfileView?)
		Components.clear(slots)
		for index = 1, Logic.slots(profile) do
			local item = if draft[index] then Items[draft[index]] else nil
			if item then
				local _, inside = Parts.card({
					Name = "Bolso_" .. index,
					height = 42,
					padY = 3,
					sound = "item_soltar",
					Size = UDim2.new(1, -Space.s, 0, Components.tap(42)),
					LayoutOrder = index,
					onActivate = function()
						table.remove(draft, index)
						dirty = true
						desk:status(`{item.name}: devolvido à prateleira.`)
						refresh()
					end,
					Parent = slots,
				})
				Parts.line({ text = `{index}. {item.name}`, size = 17, Size = UDim2.new(1, -24, 1, 0), Parent = inside })
				Parts.line({
					text = "×",
					style = "title",
					size = 22,
					color = Color.stamp,
					align = "Right",
					Size = UDim2.fromScale(1, 1),
					Parent = inside,
				})
			else
				create("Frame", {
					Name = "BolsoVazio_" .. index,
					BackgroundTransparency = 1,
					Size = UDim2.new(1, -Space.s, 0, if compact then 34 else 42),
					LayoutOrder = index,
					Parent = slots,
				}, {
					Components.stroke(Color.line, 1),
					Parts.line({
						text = `{index}. vazio`,
						style = "type",
						size = 17,
						color = Color.inkFaint,
						Position = UDim2.fromOffset(12, 0),
						Size = UDim2.new(1, -24, 1, 0),
					}),
				})
			end
		end
	end

	function refresh()
		local profile = Parts.profile()
		for id, card in cards do
			local item = Items[id]
			local offer = Logic.offer(Logic.itemOwned(id, profile), item.price, item.xp, profile)
			local copies = Logic.copies(draft, id)
			card.count.Text = if copies > 0 then "×" .. copies else ""
			card.state.Text = if offer.state == "owned"
				then `liberado · {Logic.kilos(item.weight)}`
				elseif offer.state == "xp" then `exige {item.xp} de casa · {Logic.vales(item.price)}`
				else `{Logic.vales(item.price)} para liberar`
			card.state.TextColor3 = if offer.state == "buy" then Color.green else Color.inkSoft
			card.name.TextColor3 = if offer.state == "owned" or offer.state == "buy" then Color.ink else Color.inkFaint
			Components.setSelected(card.button, id == chosen)
		end

		local item = Items[chosen]
		Components.setDymo(tag, item.label)
		title.Text = item.name
		description.Text = item.desc
		Components.setField(facts, `{Logic.kilos(item.weight)} · {usage(item)}`)
		local known, unknown = Logic.repels(item, profile)
		against.Visible = item.repels ~= nil
		if #known > 0 then
			Components.setField(against, table.concat(known, ", "), Color.ink)
		elseif unknown then
			Components.setField(against, "▇▇▇▇▇▇▇ (o acervo ainda não sabe)", Color.stamp)
		end
		limit.Visible = item.maxPerCrew ~= nil
		if item.maxPerCrew then
			limit.Text = `Limite: {item.maxPerCrew} para a equipe inteira.`
		end

		local owned = Logic.itemOwned(chosen, profile)
		local offer = Logic.offer(owned, item.price, item.xp, profile)
		if owned then
			Components.setText(action, "Incluir")
			Components.setEnabled(action, (Logic.canAdd(draft, chosen, profile)))
		elseif offer.state == "buy" then
			Components.setText(action, `Liberar por {Logic.vales(item.price)}`)
			Components.setEnabled(action, true)
		else
			Components.setText(
				action,
				if offer.state == "xp" then `Faltam {offer.missing} de casa` else `Faltam {Logic.vales(offer.missing)}`
			)
			Components.setEnabled(action, false)
		end

		refreshSlots(profile)
		local weight, capacity = Logic.weight(draft), Logic.maxWeight(profile)
		weightText.Text = `Peso: {Logic.decimal(weight)} de {Logic.kilos(capacity)}`
		setWeight(weight / capacity, if weight / capacity > 0.85 then Color.stamp else Color.green)
		Components.setEnabled(submit, dirty and profile ~= nil)
	end

	Parts.onProfile(trove, function()
		local waiting = desk.body:FindFirstChild("Carregando")
		if waiting then
			waiting:Destroy()
		end
		if not dirty then
			draft = Logic.sanitize(Logic.map(Parts.profile(), "loadout"), Parts.profile())
		end
		refresh()
	end)
	trove:add(function()
		if dirty then
			dirty = false
			Net.send("SetLoadout", table.clone(draft))
			C.UI:toast("Requisição enviada ao guichê.", "info")
		end
	end)
	desk:status("Escolha no catálogo. O que não couber fica.")
	refresh()
	return { focus = cards[chosen].button }
end

return {
	build = function(host: any, _data: any, ctx: any): any
		return Parts.screen(host, ctx, function(trove)
			return compose(host, ctx, trove)
		end)
	end,
}
