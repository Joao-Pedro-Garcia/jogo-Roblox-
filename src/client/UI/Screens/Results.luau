--!strict
--[[
	Results — a folha de encerramento. A contagem de quem saiu é batida à máquina ANTES de tudo (Norma 9: conte de novo),
	depois o relatório corrigido e uma ficha por pessoa, com elogio próprio. Não existe colocação nem comparação.
	data = Types.ResultPayload
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Facilities = require(Shared.Config.Facilities)
local Secrets = require(Shared.Config.Secrets)
local Client = script.Parent.Parent.Parent
local C = require(Client.Registry)
local Theme = require(Client.UI.Theme)
local Components = require(Client.UI.Components)
local Clipboard = require(script.Parent.Clipboard)
local Format = require(Client.UI.Format)

local create, text = Components.create, Components.text
local Color, Text, Space = Theme.Color, Theme.Text, Theme.Space

local STAMPS: { [string]: { text: string, sub: string, color: Color3 } } = {
	complete = { text = "Encerrado", sub = "sem ressalvas", color = Color.green },
	partial = { text = "Com ressalvas", sub = "a Curadoria tomou ciência", color = Color.stamp },
	lost = { text = "Não consta", sub = "arquive-se", color = Color.stampDark },
}
local OUTCOMES: { [string]: string } = {
	extracted = "saiu",
	emptyHanded = "saiu de mãos vazias",
	accompanied = "saiu acompanhado",
	absent = "ausente",
	left = "deixou o posto",
}
local ERASED = "▇▇▇▇▇▇"
local COUNT_DELAY = 0.5
local FOOTER = 54

local Results = { closable = true, dim = 0.7, sound = "ui_papel" }

local function plural(count: number, one: string, many: string): string
	return `{Format.thousands(count)} {if count == 1 then one else many}`
end

-- Frase com o que a pessoa fez; só entra o que aconteceu de fato.
function Results.summary(person: any): string
	local parts = {}
	local function add(value: number?, one: string, many: string)
		if value and value > 0 then
			table.insert(parts, plural(value, one, many))
		end
	end
	add(person.documents, "documento", "documentos")
	add(person.artifacts, "peça", "peças")
	add(person.tasks, "tarefa", "tarefas")
	add(person.rescues, "resgate", "resgates")
	add(person.names, "nome chamado", "nomes chamados")
	add(person.secrets, "sala fora da planta", "salas fora da planta")
	add(person.captures, "captura", "capturas")
	if #parts == 0 then
		return "Nada consta."
	end
	return table.concat(parts, " · ")
end

local function answerName(field: string, id: string): string
	local case = (C.UI :: any).lastCase
	local lists = { who = "candidates", where = "places", what = "entities" }
	for _, value in (case and case[lists[field]]) or {} do
		local option = Clipboard.option(field, value)
		if option.id == id then
			return option.title
		end
	end
	-- quem entrou sem prancheta ainda recebe setor e vazio, que não dependem do caso
	return if field == "who" then "nome no processo" else Clipboard.option(field, id).title
end

function Results.build(host: Frame, data: any, ctx: any): any
	local compact = Components.viewport().compact
	local frame, content = Components.panel(host, {
		kind = "form",
		holes = true,
		sheets = 2,
		stain = UDim2.new(1, -120, 0.55, 0),
		width = 1000,
		height = 660,
		padding = Space.m,
		paddingX = Space.l,
	})
	local list = Components.list({ gap = 12, padding = 6, Size = UDim2.new(1, 0, 1, -FOOTER), Parent = content })
	local facility = (Facilities :: any)[data.facility]
	text({
		style = "label",
		size = Text.micro,
		color = Color.inkSoft,
		text = "CURADORIA · FOLHA DE ENCERRAMENTO DE EXPEDIÇÃO",
		LayoutOrder = 1,
		Parent = list,
	})
	Components.heading(if facility then facility.name else "Expedição", {
		size = if compact then 26 else 32,
		Size = UDim2.new(1, -230, 0, 0),
		LayoutOrder = 2,
		Parent = list,
	})
	Components.rule({ double = true, LayoutOrder = 3, Parent = list })

	-- a contagem
	local count = text({
		Name = "Contagem",
		size = if compact then 27 else 36,
		text = `PESSOAS QUE SAÍRAM: {data.countAtExit or 0}`,
		LayoutOrder = 4,
		Parent = list,
	})
	count.MaxVisibleGraphemes = 0
	ctx.trove:delay(COUNT_DELAY, function()
		ctx.trove:add(Components.typewriter(count, nil, 16))
	end)

	-- números da equipe, em campos
	local grid = create("Frame", {
		Name = "Equipe",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 5,
		Parent = list,
	}, {
		create("UIGridLayout", {
			CellSize = UDim2.new(1 / 5, -7, 0, 56),
			CellPadding = UDim2.fromOffset(8, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	local cells = {
		{ "TEMPO", Format.clock(data.duration or 0) },
		{ "TAREFAS", `{data.tasksDone or 0} de {data.tasksTotal or 0}` },
		{ "DOCUMENTOS", tostring(data.documents or 0) },
		{ "MAIOR VACÂNCIA", `{math.floor((data.vacancyPeak or 0) + 0.5)} · adicional pago` },
		{ "ACERVO RECOLHIDO", Format.vales(data.teamValue or 0) },
	}
	for index, cell in cells do
		local field = Components.field({ label = cell[1], value = cell[2], size = 18, LayoutOrder = index, Parent = grid })
		field.AutomaticSize = Enum.AutomaticSize.None
	end

	-- relatório corrigido
	local report = data.report or {}
	Components.heading("Relatório corrigido", { size = 22, LayoutOrder = 6, Parent = list })
	local right = 0
	for index, field in { { "who", "Quem não saiu" }, { "where", "Onde foi visto" }, { "what", "O que ocupou o lugar" } } do
		local ok = report[field[1]] == true
		if ok then
			right += 1
		end
		local row = create("Frame", {
			Name = "Correcao_" .. field[1],
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 6 + index,
			Parent = list,
		})
		text({
			style = "hand",
			size = 21,
			color = if ok then Color.green else Color.stamp,
			text = if ok then "certo" else "lacuna",
			Size = UDim2.fromOffset(78, 0),
			Parent = row,
		})
		text({
			text = `{field[2]}: {if report.answer then answerName(field[1], report.answer[field[1]]) else "…"}.`,
			Position = UDim2.fromOffset(82, 2),
			Size = UDim2.new(1, -82, 0, 0),
			Parent = row,
		})
	end
	if data.secretFound then
		local secret = (Secrets :: any)[data.secretFound]
		text({
			style = "hand",
			color = Color.pen,
			text = `Sala fora da planta: {if secret and secret.name then secret.name else "sem nome"}. Ninguém pediu para abrir.`,
			LayoutOrder = 12,
			Parent = list,
		})
	end

	-- uma ficha por pessoa: a de quem lê vem primeiro; as outras, na ordem do crachá
	Components.heading("Pessoal", { size = 22, LayoutOrder = 13, Parent = list })
	local me = Players.LocalPlayer.UserId
	local crew = table.clone(data.crew or {})
	table.sort(crew, function(a: any, b: any)
		if (a.userId == me) ~= (b.userId == me) then
			return a.userId == me
		end
		return a.userId < b.userId
	end)
	for index, person in crew do
		local mine = person.userId == me
		local card = create("Frame", {
			Name = "Ficha_" .. person.userId,
			BackgroundColor3 = Color.paperLight,
			BackgroundTransparency = if mine then 0.2 else 0.6,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 13 + index,
			Parent = list,
		}, {
			Components.stroke(if mine then Color.ink else Color.line, if mine then 2 else 1),
			Components.padding(9, 12),
			Components.layout(false, 3),
		})
		local name = if person.erased then ERASED else person.name
		text({
			size = 20,
			color = if person.outcome == "absent" then Color.stamp else Color.ink,
			text = `{name} — {OUTCOMES[person.outcome] or person.outcome}`,
			LayoutOrder = 1,
			Parent = card,
		})
		text({ size = Text.small, color = Color.inkSoft, text = Results.summary(person), LayoutOrder = 2, Parent = card })
		if person.commendation and person.commendation ~= "" then
			text({ style = "hand", size = 20, color = Color.pen, text = person.commendation, LayoutOrder = 3, Parent = card })
		end
		if mine then
			text({
				style = "title",
				size = 22,
				color = Color.green,
				text = `Pagamento: {Format.vales(person.pay or 0)}   ·   Tempo de casa: +{Format.thousands(person.xp or 0)}`,
				LayoutOrder = 4,
				Parent = card,
			})
		end
	end

	local look = STAMPS[data.outcome] or STAMPS.partial
	local stamp = Components.stamp({
		text = if data.finale then "Devolvido" elseif right == 3 and data.outcome == "complete" then "Sem lacunas" else look.text,
		sub = if data.finale then "nada consta em aberto" else look.sub,
		color = if data.finale then Color.green else look.color,
		size = if compact then 26 else 34,
		Rotation = 7,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -30, 0, 26),
		ZIndex = 9,
		Parent = frame,
	})
	Components.slam(stamp, COUNT_DELAY + 1.8)

	local close = Components.button({
		Name = "Voltar",
		text = "Voltar ao Depósito 9",
		style = "plate",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.fromOffset(270, Components.tap(42)),
		onActivate = ctx.close,
		Parent = content,
	})
	return { focus = close }
end

return Results
