--!strict
-- Acervo: dossiês (documentos), Normas, criaturas, objetos guardados e troféus. O que falta aparece como falta.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Artifacts = require(Shared.Config.Artifacts) :: any
local Bestiary = require(Shared.Content.Bestiary)
local Creatures = require(Shared.Config.Creatures)
local Documents = require(Shared.Content.Documents) :: any
local Progress = require(Shared.Config.Progress)
local Rules = require(Shared.Content.Rules)
local Secrets = require(Shared.Config.Secrets)
local Client = script.Parent.Parent.Parent
local C = require(Client.Registry)
local Components = require(Client.UI.Components)
local Logic = require(Client.UI.BaseLogic)
local Parts = require(Client.UI.BaseParts)
local Theme = require(Client.UI.Theme)
local create, text = Components.create, Components.text
local Color, Text, Space = Theme.Color, Theme.Text, Theme.Space

local TABS = {
	{ id = "dossies", label = "Dossiês" },
	{ id = "normas", label = "Normas" },
	{ id = "criaturas", label = "Presenças" },
	{ id = "objetos", label = "Objetos" },
	{ id = "trofeus", label = "Estante" },
}
local CREATURES = { "surdina", "plantonista", "observado", "arquivista", "acompanhante", "inquilino" }

local function compose(host: any, data: any, ctx: any, trove: any): any
	local desk = Parts.desk(host, ctx, trove, { title = "Acervo", code = "INVENTÁRIO DO QUE SE SABE", width = 1160 })
	local tab = (data and data.tab) or "dossies"
	local opened: string? = nil
	local refresh: () -> ()
	Components.tabs({
		items = TABS,
		selected = tab,
		size = if desk.compact then Text.small else Text.body,
		onSelect = function(id: string)
			tab = id
			refresh()
		end,
		Parent = desk.body,
	})
	local top = Components.tap(40) + 8
	local list = Components.list({ gap = 6, Position = UDim2.fromOffset(0, top), Size = UDim2.new(1, 0, 1, -top), Parent = desk.body })
	local order = 0
	local function add(props: any): any
		order += 1
		props.LayoutOrder = order
		props.Parent = list
		props.Size = props.Size or UDim2.new(1, -Space.s, 0, 0)
		return text(props)
	end
	local function box(height: number): any
		order += 1
		return create("Frame", {
			BackgroundColor3 = Color.paperLight,
			BackgroundTransparency = 0.45,
			Size = UDim2.new(1, -Space.s, 0, height),
			LayoutOrder = order,
			Parent = list,
		}, {
			Components.stroke(Color.line, 1),
		})
	end

	local function dossiers(profile: any)
		for _, chapter in Logic.chapters(Documents, profile) do
			local hidden = chapter.found == 0
			order += 1
			local open = opened == chapter.key
			local head, inside = Parts.card({
				height = 48,
				Size = UDim2.new(1, -Space.s, 0, Components.tap(48)),
				LayoutOrder = order,
				onActivate = function()
					opened = if open then nil else chapter.key
					refresh()
				end,
				Parent = list,
			})
			Components.setSelected(head, open)
			text({
				style = "title",
				size = 20,
				auto = false,
				TextWrapped = false,
				text = if hidden then Logic.redact(chapter.title) else chapter.title,
				Size = UDim2.new(0.7, 0, 1, 0),
				Parent = inside,
			})
			text({
				style = "label",
				size = Text.small,
				align = "Right",
				auto = false,
				color = Color.inkSoft,
				text = `{chapter.found} de {chapter.total}`,
				Position = UDim2.fromScale(0.7, 0),
				Size = UDim2.fromScale(0.3, 1),
				Parent = inside,
			})
			if open then
				for _, entry in chapter.entries do
					order += 1
					local line = Components.button({
						text = if entry.found then "   " .. entry.doc.title else "   " .. Logic.redact(entry.doc.title),
						align = "Left",
						size = Text.body - 1,
						LayoutOrder = order,
						Size = UDim2.new(1, -Space.s, 0, Components.tap(38)),
						onActivate = function()
							if entry.found then
								C.UI:open("Reader", {
									id = entry.id,
									title = entry.doc.title,
									body = entry.doc.body,
									style = entry.doc.style,
									category = entry.doc.category,
								})
							end
						end,
						Parent = list,
					})
					Components.setEnabled(line, entry.found)
				end
			end
		end
	end
	local function rules(profile: any)
		local owned = Logic.map(profile, "rules")
		for index, rule in Rules do
			local known = owned[tostring(index)] == true
			local frame = box(if desk.compact then 66 else 74)
			text({
				style = "title",
				size = 34,
				color = Color.stamp,
				align = "Center",
				auto = false,
				text = tostring(index),
				Size = UDim2.new(0, 60, 1, 0),
				Parent = frame,
			})
			text({
				size = 20,
				auto = false,
				text = if known then rule.text else Logic.redact(rule.text),
				Position = UDim2.fromOffset(66, 6),
				Size = UDim2.new(1, -76, 0, 28),
				Parent = frame,
			})
			text({
				style = "hand",
				size = Text.body - 1,
				color = Color.pen,
				auto = false,
				valign = "Top",
				text = if known then rule.note else "",
				Position = UDim2.fromOffset(66, 34),
				Size = UDim2.new(1, -76, 1, -36),
				Parent = frame,
			})
		end
	end
	local function presences(profile: any)
		for _, id in CREATURES do
			local record = Logic.map(profile, "creatures")[id] or {}
			local seen, escaped, captured = (record.seen or 0) > 0, (record.escaped or 0) > 0, (record.captured or 0) > 0
			local entry = Bestiary[id]
			local lines = {}
			if seen then
				table.insert(lines, entry.seen)
			end
			if escaped then
				table.insert(lines, entry.escaped)
			end
			if captured then
				table.insert(lines, entry.captured)
			end
			if seen and escaped and captured then
				table.insert(lines, entry.complete)
			end
			local known = #lines > 0
			local body = if known then table.concat(lines, "\n") else Logic.redact(entry.seen)
			order += 1
			local frame = create("Frame", {
				BackgroundColor3 = Color.paperLight,
				BackgroundTransparency = 0.45,
				Size = UDim2.new(1, -Space.s, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				LayoutOrder = order,
				Parent = list,
			}, { Components.stroke(Color.line, 1), create("UISizeConstraint", { MinSize = Vector2.new(0, 130) }) })
			local shape = create(
				"Frame",
				{ BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 10), Size = UDim2.fromOffset(110, 110), Parent = frame }
			)
			Parts.silhouette(id, { unknown = not known, Parent = shape })
			local column =
				Components.stack({ gap = 3, Position = UDim2.fromOffset(134, 8), Size = UDim2.new(1, -146, 0, 0), Parent = frame })
			text({
				style = "title",
				size = 24,
				text = if known then Creatures[id].name else "▇▇▇▇▇▇▇▇",
				LayoutOrder = 1,
				Parent = column,
			})
			text({
				style = "label",
				size = Text.small,
				color = Color.stamp,
				text = if known then entry.fills else "Preenche ▇▇▇▇▇▇▇",
				LayoutOrder = 2,
				Parent = column,
			})
			text({ size = Text.body - 2, text = body, LayoutOrder = 3, Parent = column })
			text({
				style = "label",
				size = Text.small,
				color = Color.inkSoft,
				text = `vista {record.seen or 0} · escapou {record.escaped or 0} · levado {record.captured or 0}`,
				LayoutOrder = 4,
				Parent = column,
			})
		end
	end
	local function objects(profile: any)
		local owned = Logic.map(profile, "collection")
		local ids = {}
		for id in Artifacts do
			table.insert(ids, id)
		end
		table.sort(ids, function(a, b)
			return Artifacts[a].name < Artifacts[b].name
		end)
		for _, id in ids do
			local count = owned[id] or 0
			local artifact = Artifacts[id]
			local frame = box(if desk.compact then 58 else 62)
			text({
				style = "title",
				size = 19,
				auto = false,
				TextWrapped = false,
				text = if count > 0 then artifact.name else Logic.redact(artifact.name),
				Position = UDim2.fromOffset(12, 5),
				Size = UDim2.new(0.78, 0, 0, 24),
				Parent = frame,
			})
			text({
				size = Text.small,
				color = Color.inkSoft,
				auto = false,
				valign = "Top",
				text = if count > 0 then artifact.desc else "ainda não recolhido",
				Position = UDim2.fromOffset(12, 30),
				Size = UDim2.new(1, -24, 1, -32),
				Parent = frame,
			})
			text({
				style = "label",
				size = Text.small,
				align = "Right",
				auto = false,
				text = if count > 0 then `guardou {count}` else "falta",
				color = if count > 0 then Color.green else Color.stamp,
				Position = UDim2.new(0.78, 0, 0, 5),
				Size = UDim2.new(0.22, -12, 0, 24),
				Parent = frame,
			})
		end
	end
	local function shelf(profile: any)
		local names = {}
		for id, secret in Secrets do
			if Logic.map(profile, "secrets")[id] then
				table.insert(names, secret.name)
			end
		end
		add({ style = "title", size = Text.small, color = Color.green, text = "SALAS QUE NÃO CONSTAM NA PLANTA" })
		add({ size = Text.body, text = if #names > 0 then table.concat(names, " · ") else "Nenhuma. A planta parece completa." })
		local fragments = Logic.count(Logic.map(profile, "fragments"))
		add({ style = "title", size = Text.small, color = Color.green, text = "A PRIMEIRA PEÇA" })
		add({
			size = Text.body,
			text = if fragments == 0
				then "▇▇▇ ▇▇▇▇▇▇ ▇▇▇▇▇▇▇"
				else `{fragments} de 3 pedaços. {if fragments >= 3 then "Ela encaixa num lugar só." else "Falta o resto da mão."}`,
		})
		add({ style = "title", size = Text.small, color = Color.green, text = "TROFÉUS" })
		local all = {}
		for _, trophy in Progress.Trophies do
			table.insert(all, trophy)
		end
		table.sort(all, function(a: any, b: any)
			return a.name < b.name
		end)
		for _, trophy in all :: { any } do
			local have, goal = Logic.goal(trophy, profile)
			local frame = box(54)
			text({
				style = "title",
				size = 19,
				auto = false,
				text = trophy.name,
				color = if have >= goal then Color.ink else Color.inkFaint,
				Position = UDim2.fromOffset(12, 4),
				Size = UDim2.new(0.6, 0, 0, 24),
				Parent = frame,
			})
			text({
				size = Text.small,
				color = Color.inkSoft,
				auto = false,
				TextWrapped = false,
				text = trophy.desc,
				Position = UDim2.fromOffset(12, 28),
				Size = UDim2.new(0.74, 0, 0, 20),
				Parent = frame,
			})
			text({
				style = "label",
				size = Text.small,
				align = "Right",
				auto = false,
				text = if have >= goal then "na estante" else `{have} de {goal}`,
				color = if have >= goal then Color.green else Color.inkSoft,
				Position = UDim2.new(0.74, 0, 0, 0),
				Size = UDim2.new(0.26, -12, 1, 0),
				Parent = frame,
			})
		end
	end

	function refresh()
		Components.clear(list)
		order = 0
		local profile = Parts.profile()
		if not profile then
			Parts.waiting(list)
			return
		end
		if tab == "dossies" then
			dossiers(profile)
		elseif tab == "normas" then
			rules(profile)
		elseif tab == "criaturas" then
			presences(profile)
		elseif tab == "objetos" then
			objects(profile)
		else
			shelf(profile)
		end
	end
	local total, have = 0, Logic.count(Logic.map(Parts.profile(), "docs"))
	for _ in Documents do
		total += 1
	end
	desk:status(`{have} de {total} documentos recolhidos. O que falta também está na pasta: é a parte tarjada.`)
	Parts.onProfile(trove, refresh)
	refresh()
	return {}
end

return {
	build = function(host: any, data: any, ctx: any): any
		return Parts.screen(host, ctx, function(trove)
			return compose(host, data, ctx, trove)
		end)
	end,
}
