--!strict
-- Mapa da Curadoria: as três instalações, o que se sabe delas, o que exigem. Marcar vale para a equipe inteira.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Facilities = require(Shared.Config.Facilities)
local Sectors = require(Shared.Config.Sectors)
local Client = script.Parent.Parent.Parent
local C = require(Client.Registry)
local Components = require(Client.UI.Components)
local Logic = require(Client.UI.BaseLogic)
local Parts = require(Client.UI.BaseParts)
local Theme = require(Client.UI.Theme)
local create, text = Components.create, Components.text
local Color, Text, Space = Theme.Color, Theme.Text, Theme.Space

local ORDER = { "barro_preto", "morro_do_eco", "poco_zero" }
-- onde cada uma cai no mapa de papel (fração)
local PIN = { barro_preto = { 0.27, 0.66 }, morro_do_eco = { 0.58, 0.27 }, poco_zero = { 0.76, 0.73 } }
local DANGER = { "risco conhecido", "risco alto", "não recomendado" }

local function drawMap(parent: any, trove: any, pick: (string) -> ()): { [string]: any }
	local sheet = create(
		"Frame",
		{ Name = "Carta", BackgroundColor3 = Color.paperDark, Size = UDim2.fromScale(1, 1), ClipsDescendants = true, Parent = parent },
		{
			Components.stroke(Color.ink, 1.5),
		}
	)
	-- curvas de nível em volta de cada ponto, estrada e quadrícula
	for index = 1, 7 do
		create("Frame", {
			BackgroundColor3 = Color.line,
			BackgroundTransparency = 0.7,
			Position = UDim2.fromScale(index / 8, 0),
			Size = UDim2.new(0, 1, 1, 0),
			Parent = sheet,
		})
		if index < 5 then
			create("Frame", {
				BackgroundColor3 = Color.line,
				BackgroundTransparency = 0.7,
				Position = UDim2.fromScale(0, index / 5),
				Size = UDim2.new(1, 0, 0, 1),
				Parent = sheet,
			})
		end
	end
	for _, id in ORDER do
		local at = PIN[id]
		for ring = 1, 5 do
			local size = 46 + ring * 44
			create("Frame", {
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(at[1], (ring * 7) % 13 - 6, at[2], (ring * 5) % 9 - 4),
				Size = UDim2.fromOffset(size * 1.25, size),
				Rotation = ring * 9,
				Parent = sheet,
			}, {
				create("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
				create("UIStroke", { Color = Color.kraftDark, Transparency = 0.5 + ring * 0.08, Thickness = 1 }),
			})
		end
	end
	local road = { { 0.05, 0.95 }, { 0.27, 0.66 }, { 0.44, 0.5 }, { 0.58, 0.27 }, { 0.66, 0.5 }, { 0.76, 0.73 } }
	for index = 1, #road - 1 do
		local a, b = road[index], road[index + 1]
		for step = 0, 6 do
			local u = step / 7
			create("Frame", {
				BackgroundColor3 = Color.stampDark,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(a[1] + (b[1] - a[1]) * u, a[2] + (b[2] - a[2]) * u),
				Size = UDim2.fromOffset(9, 2),
				Rotation = math.deg(math.atan2((b[2] - a[2]) * 0.72, b[1] - a[1])),
				Parent = sheet,
			})
		end
	end
	text({
		style = "label",
		size = Text.micro,
		color = Color.inkSoft,
		text = "CARTA 9 · ESCALA IMPRECISA",
		Position = UDim2.fromOffset(8, 6),
		Parent = sheet,
	})
	local pins = {}
	for _, id in ORDER do
		local at = PIN[id]
		local pin = Components.button({
			Name = "Alfinete_" .. id,
			text = Facilities[id].name,
			style = "paper",
			size = Text.small,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(at[1], at[2]),
			Size = UDim2.fromOffset(168, Components.tap(36)),
			onActivate = function()
				pick(id)
			end,
			Parent = sheet,
		})
		pins[id] = pin
	end
	local _ = trove
	return pins
end

local function compose(host: any, data: any, ctx: any, trove: any): any
	local desk = Parts.desk(host, ctx, trove, { title = "Mapa", code = "CARTA DE SERVIÇO", width = 1120 })
	local columns = Parts.columns(desk.body, { 56, 44 }, Space.l)
	local state = ReplicatedStorage:FindFirstChild("State")
	local function marked(): string
		local id = state and state:GetAttribute("Selected")
		return if type(id) == "string" and Facilities[id] then id else (data and data.selected) or "barro_preto"
	end
	local chosen = marked()
	local refresh: () -> ()
	local pins = drawMap(columns[1], trove, function(id: string)
		chosen = id
		refresh()
	end)
	local tap = Components.tap(48)
	local sheet = Components.list({ gap = 8, Size = UDim2.new(1, 0, 1, -(tap + 10)), Parent = columns[2] })
	local mark = Components.button({
		text = "Marcar destino",
		style = "plate",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, tap),
		onActivate = function()
			desk:send("SelectFacility", chosen, function()
				refresh()
			end)
		end,
		Parent = columns[2],
	})
	function refresh()
		local facility = Facilities[chosen]
		local lock = Logic.facilityLock(facility, Parts.profile())
		Components.clear(sheet)
		local order = 0
		local function add(props: any)
			order += 1
			props.LayoutOrder = order
			props.Parent = sheet
			return text(props)
		end
		add({ style = "title", size = 30, text = facility.name })
		add({ style = "label", size = Text.small, color = Color.inkSoft, text = facility.place })
		add({ size = Text.body, text = facility.summary })
		order += 1
		local row = create(
			"Frame",
			{ BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = order, Parent = sheet },
			{ Components.layout(true, 8) }
		)
		Components.dymo({
			text = DANGER[facility.danger] or "",
			size = Text.small,
			color = if facility.danger > 1 then Color.dymoRed else Color.dymoBlue,
		}).Parent =
			row
		Components.dymo({
			text = `paga ×{(string.format("%.1f", facility.reward):gsub("%.", ","))}`,
			size = Text.small,
			color = Color.dymoGreen,
		}).Parent =
			row
		add({ style = "title", size = Text.small, color = Color.green, text = "SETORES MAIS PRESENTES" })
		local names = {}
		for _, id in Logic.strongSectors(facility, 4) do
			table.insert(names, Sectors[id].name)
		end
		add({ size = Text.body - 1, text = table.concat(names, " · ") })
		add({ style = "title", size = Text.small, color = Color.green, text = "SAÍDAS PREVISTAS" })
		add({ size = Text.body - 1, text = "Uma oficial e uma de emergência. Qual delas funciona, só lá dentro se descobre." })
		if not lock.open then
			add({ style = "title", size = Text.small, color = Color.stamp, text = "EXIGÊNCIA" })
			add({
				size = Text.body - 1,
				text = `Tempo de casa {lock.xpHave} de {lock.xpNeed} · documentos {lock.docsHave} de {lock.docsNeed}. Basta uma pessoa da equipe ter.`,
			})
		end
		local now = marked()
		for id, pin in pins do
			Components.setSelected(pin, id == chosen)
			Components.setText(pin, (if id == now then "● " else "") .. Facilities[id].name)
		end
		Components.setText(mark, if chosen == now then "Destino marcado" else "Marcar destino")
		Components.setEnabled(mark, chosen ~= now)
	end
	if state then
		trove:connect(state:GetAttributeChangedSignal("Selected"), refresh)
	end
	Parts.onProfile(trove, refresh)
	desk:status("O destino vale para todos. Quando a equipe bater o ponto, a descida começa.")
	refresh()
	local _ = C
	return { focus = pins[chosen] }
end

return {
	build = function(host: any, data: any, ctx: any): any
		return Parts.screen(host, ctx, function(trove)
			return compose(host, data, ctx, trove)
		end)
	end,
}
