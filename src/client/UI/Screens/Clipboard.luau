--!strict
--[[
	Clipboard — a prancheta da equipe. Três abas: Relatório (o formulário com TRÊS LACUNAS), Tarefas e saídas, Normas.
	À esquerda o formulário; à direita as provas ou, com uma lacuna escolhida, as opções para preenchê-la.
	data (opcional) = { tab = "report"|"tasks"|"rules", evidence = id }
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Creatures = require(Shared.Config.Creatures)
local Net = require(Shared.Net)
local Sectors = require(Shared.Config.Sectors)
local Client = script.Parent.Parent.Parent
local C = require(Client.Registry)
local Theme = require(Client.UI.Theme)
local Components = require(Client.UI.Components)

local create, text = Components.create, Components.text
local Color, Text, Space = Theme.Color, Theme.Text, Theme.Space

type Field = { id: string, label: string, hint: string, list: string }
local FIELDS: { Field } = {
	{ id = "who", label = "1. QUEM não saiu", hint = "Funcionário que não assinou a saída.", list = "candidates" },
	{ id = "where", label = "2. ONDE foi visto por último", hint = "Setor da última notícia.", list = "places" },
	{ id = "what", label = "3. O QUE ocupou o lugar", hint = "O vazio que encontrou quem o preenchesse.", list = "entities" },
}
local SPEAKS: { [string]: string } = { who = "QUEM", where = "ONDE", what = "O QUE" }
local BLANK = "▇▇▇▇▇▇▇▇▇"
local RULE_COUNT = 10
local CONFIRM_TIMEOUT = 2.5 -- segundos

local EXIT_STATE: { [string]: { text: string, good: boolean } } = {
	locked = { text = "falta uma condição", good = false },
	ready = { text = "pronta para chamar", good = true },
	calling = { text = "a caminho", good = true },
	open = { text = "ABERTA", good = true },
	departing = { text = "partindo", good = true },
	gone = { text = "já partiu", good = false },
}

local Clipboard = { sound = "ui_papel" }

-- ===== leitura dos dados =====
-- Nome e descrição de uma opção da lacuna. A criatura nunca é chamada pelo nome aqui: só pelo vazio que preenche.
function Clipboard.option(field: string, value: any): { id: string, title: string, detail: string, color: Color3? }
	if field == "who" and type(value) == "table" then
		local parts = { value.role or "", "crachá " .. tostring(value.badge or "?") }
		if value.extension then
			table.insert(parts, "ramal " .. value.extension)
		end
		local detail = table.concat(parts, " · ")
		if type(value.traits) == "table" and #value.traits > 0 then
			detail ..= "\n" .. table.concat(value.traits, ". ") .. "."
		end
		return { id = value.id, title = value.name or value.id, detail = detail }
	elseif field == "where" then
		local sector = Sectors[value]
		return {
			id = value,
			title = if sector then sector.name else tostring(value),
			detail = "",
			color = if sector then Theme.fromList(sector.line) else nil,
		}
	end
	local creature = Creatures[value]
	return {
		id = value,
		title = if creature then "O que preenche " .. creature.fills else tostring(value),
		detail = if creature then "“… " .. creature.symptom .. ".”" else "",
	}
end

function Clipboard.answer(clipboard: any, field: Field): any?
	local chosen = clipboard and clipboard.report and clipboard.report[field.id]
	if not chosen then
		return nil
	end
	for _, value in (clipboard.case and clipboard.case[field.list]) or {} do
		local option = Clipboard.option(field.id, value)
		if option.id == chosen then
			return option
		end
	end
	return { id = chosen, title = tostring(chosen), detail = "" }
end

function Clipboard.clock(seconds: number): string
	local whole = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", whole // 60, whole % 60)
end

local rulesText: any = nil
local function ruleText(number: number): string
	if rulesText == nil then
		-- o conteúdo das normas vive em Shared/Content; sem ele a norma aparece só pelo número
		local module = Shared:FindFirstChild("Content") and (Shared :: any).Content:FindFirstChild("Rules")
		local ok, result = pcall(function()
			return if module then require(module) :: any else {}
		end)
		rulesText = if ok then result else {}
	end
	local rule = rulesText[number]
	return if rule then rule.text else "Norma " .. number
end

-- ===== montagem =====
local function chip(value: string, color: Color3, order: number): any
	return create("TextLabel", {
		Name = "Marca",
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 18),
		Font = Theme.Font.label,
		TextSize = Text.micro + 1,
		TextColor3 = color,
		Text = " " .. value .. " ",
		LayoutOrder = order,
	}, { Components.stroke(color, 1) })
end

function Clipboard.build(host: Frame, data: any, ctx: any): any
	local view = {
		tab = (data and data.tab) or "report",
		field = nil :: string?, -- lacuna sendo preenchida
		evidence = (data and data.evidence) :: string?,
		pending = {} :: { [string]: string }, -- escolhas ainda não confirmadas pelo servidor
	}
	local frame, content = Components.panel(host, {
		kind = "form",
		binder = true,
		sheets = 2,
		stain = UDim2.new(0, 74, 1, -60),
		width = 1040,
		height = 640,
		padding = Space.m,
		paddingX = Space.l,
	})
	local compact = Components.viewport().compact
	local tabHeight = Components.tap(40)
	local tabs: any
	local body = create("Frame", {
		Name = "Corpo",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, tabHeight + 12),
		Size = UDim2.new(1, 0, 1, -(tabHeight + 12)),
		Parent = content,
	})
	local refresh: () -> ()

	local function clipboard(): any
		local source = C.State.clipboard
		return if type(source) == "table" then source else {}
	end
	local function reportOf(source: any): any
		local report = table.clone(source.report or {})
		for key, value in view.pending do
			report[key] = value
		end
		return report
	end

	-- lado esquerdo: o formulário
	local function drawForm(parent: any, source: any)
		local case = source.case or {}
		local list = Components.list({ gap = 10, padding = 6, Parent = parent })
		text({
			style = "label",
			size = Text.micro,
			color = Color.inkSoft,
			text = "CURADORIA · RELATÓRIO DE OCORRÊNCIA",
			LayoutOrder = 1,
			Parent = list,
		})
		Components.heading(case.number or "OCORRÊNCIA", { size = 26, LayoutOrder = 2, Parent = list })
		Components.rule({ double = true, LayoutOrder = 3, Parent = list })
		local shown = { report = reportOf(source), case = source.case }
		local filled = 0
		for index, field in FIELDS do
			local answer = Clipboard.answer(shown, field)
			if answer then
				filled += 1
			end
			local button = Components.button({
				Name = "Lacuna_" .. field.id,
				Size = UDim2.new(1, 0, 0, if compact then 74 else 92),
				LayoutOrder = 10 + index,
				onActivate = function()
					view.field = if view.field == field.id then nil else field.id
					view.evidence = nil
					refresh()
				end,
				Parent = list,
			})
			local face = button:FindFirstChild("Face")
			Components.setSelected(button, view.field == field.id)
			text({
				style = "label",
				size = Text.micro + 1,
				color = Color.inkSoft,
				text = field.label,
				Position = UDim2.fromOffset(10, 6),
				Size = UDim2.new(1, -20, 0, 0),
				Parent = face,
			})
			text({
				Name = "Resposta",
				auto = false,
				style = if answer then "hand" else "type",
				size = if answer then (if compact then 21 else 25) else 21,
				color = if answer then Color.pen else Color.stamp,
				text = if answer then answer.title else BLANK,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Position = UDim2.new(0, 10, 0, 24),
				Size = UDim2.new(1, -20, 1, -30),
				Parent = face,
			})
		end
		text({
			style = "type",
			size = Text.small,
			color = if filled == #FIELDS then Color.green else Color.inkSoft,
			text = if filled == #FIELDS
				then "Sem lacunas. A Curadoria só confere na saída: vocês ainda podem mudar de ideia."
				else "Toque numa lacuna para preencher. Lacuna vazia chama coisa pior.",
			LayoutOrder = 20,
			Parent = list,
		})
	end

	-- lado direito: opções da lacuna escolhida
	local function drawOptions(parent: any, source: any, field: Field)
		local case = source.case or {}
		local list = Components.list({ gap = 8, padding = 6, Parent = parent })
		Components.heading(field.label, { size = 22, LayoutOrder = 1, Parent = list })
		text({ size = Text.small, color = Color.inkSoft, text = field.hint, LayoutOrder = 2, Parent = list })
		local current = reportOf(source)[field.id]
		for index, value in case[field.list] or {} do
			local option = Clipboard.option(field.id, value)
			local button = Components.button({
				Name = "Opcao_" .. tostring(option.id),
				sound = "carimbo",
				LayoutOrder = 10 + index,
				AutomaticSize = Enum.AutomaticSize.Y,
				Size = UDim2.fromScale(1, 0),
				onActivate = function()
					if current ~= option.id then
						view.pending[field.id] = option.id
						Net.send("Report", field.id, option.id)
						ctx.trove:delay(CONFIRM_TIMEOUT, function()
							-- sem confirmação do servidor, a prancheta volta a mostrar o que vale de verdade
							if view.pending[field.id] == option.id then
								view.pending[field.id] = nil
								refresh()
							end
						end)
					end
					view.field = nil
					refresh()
				end,
				Parent = list,
			})
			local face = button:FindFirstChild("Face") :: any
			local chosen = current == option.id
			face.Size = UDim2.new(1, 0, 0, Components.tap(48))
			face.AutomaticSize = Enum.AutomaticSize.Y
			local inner = Components.stack({ gap = 2, Parent = face })
			create("UIPadding", {
				PaddingTop = UDim.new(0, 9),
				PaddingBottom = UDim.new(0, 9),
				PaddingLeft = UDim.new(0, if option.color then 34 else 12),
				PaddingRight = UDim.new(0, 34),
				Parent = inner,
			})
			text({ size = Text.body, text = option.title, LayoutOrder = 1, Parent = inner })
			if option.detail ~= "" then
				text({
					style = "type",
					size = Text.small - 1,
					color = Color.inkSoft,
					text = option.detail,
					LayoutOrder = 2,
					Parent = inner,
				})
			end
			if option.color then
				-- a mesma faixa pintada no chão que leva ao setor
				create("Frame", {
					Name = "Faixa",
					BackgroundColor3 = option.color,
					Position = UDim2.fromOffset(12, 10),
					Size = UDim2.new(0, 10, 1, -20),
					Parent = face,
				}, { Components.stroke(Color.ink, 1, 0.5) })
			end
			if chosen then
				text({
					auto = false,
					style = "hand",
					size = 30,
					color = Color.pen,
					align = "Center",
					text = "X",
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -4, 0.5, 0),
					Size = UDim2.fromOffset(30, 30),
					Parent = face,
				})
			end
		end
	end

	-- lado direito: provas
	local function drawEvidence(parent: any, source: any)
		local evidence = source.evidence or {}
		local list = Components.list({ gap = 8, padding = 6, Parent = parent })
		local open: any = nil
		for _, item in evidence do
			if item.id == view.evidence then
				open = item
			end
		end
		if open then
			Components.button({
				Name = "VoltarProvas",
				text = "Todas as provas",
				size = Text.small,
				Size = UDim2.new(0.6, 0, 0, Components.tap(36)),
				LayoutOrder = 1,
				onActivate = function()
					view.evidence = nil
					refresh()
				end,
				Parent = list,
			})
			Components.heading(open.title or "", { size = 24, LayoutOrder = 2, Parent = list })
			Components.rule({ LayoutOrder = 3, Parent = list })
			text({
				style = if open.style == "handwritten" then "hand" else "type",
				size = Text.body,
				color = if open.style == "handwritten" then Color.pen else Color.ink,
				text = open.body or "",
				LineHeight = 1.12,
				LayoutOrder = 4,
				Parent = list,
			})
			return
		end
		Components.heading("Provas juntadas", { size = 22, LayoutOrder = 1, Parent = list })
		if #evidence == 0 then
			text({
				size = Text.body,
				color = Color.inkSoft,
				text = "Nenhuma ainda. Papéis, fitas e fotos da ocorrência aparecem aqui para toda a equipe.",
				LayoutOrder = 2,
				Parent = list,
			})
		end
		for index, item in evidence do
			local button = Components.button({
				Name = "Prova_" .. tostring(item.id),
				sound = "ui_papel",
				LayoutOrder = 10 + index,
				Size = UDim2.new(1, 0, 0, Components.tap(60)),
				onActivate = function()
					view.evidence = item.id
					refresh()
				end,
				Parent = list,
			})
			local face = button:FindFirstChild("Face")
			text({
				auto = false,
				size = Text.body,
				text = item.title or "",
				TextTruncate = Enum.TextTruncate.AtEnd,
				TextWrapped = false,
				Position = UDim2.fromOffset(12, 6),
				Size = UDim2.new(1, -24, 0, 24),
				Parent = face,
			})
			local chips = Components.stack({ horizontal = true, gap = 6, Position = UDim2.new(0, 12, 0, 33), Parent = face })
			for order, key in { "who", "where", "what" } do
				if type(item.speaks) == "table" and table.find(item.speaks, key) then
					chip(SPEAKS[key], Color.stamp, order).Parent = chips
				end
			end
			if type(item.speaks) ~= "table" or #item.speaks == 0 then
				chip("SERVIÇO", Color.green, 1).Parent = chips
			end
		end
		local documents = source.documents or {}
		if #documents > 0 then
			text({
				size = Text.small,
				color = Color.inkSoft,
				text = `{#documents} {if #documents == 1 then "documento recolhido" else "documentos recolhidos"} para o Acervo. Ficam na base, para ler com calma.`,
				LayoutOrder = 900,
				Parent = list,
			})
		end
	end

	local function drawTasks(source: any)
		local left = create("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0.5, -10, 1, 0), Parent = body })
		local right = create(
			"Frame",
			{ BackgroundTransparency = 1, Position = UDim2.new(0.5, 10, 0, 0), Size = UDim2.new(0.5, -10, 1, 0), Parent = body }
		)
		local tasks = Components.list({ gap = 12, padding = 6, Parent = left })
		Components.heading("Ordens de serviço", { size = 22, LayoutOrder = 1, Parent = tasks })
		for index, item in source.tasks or {} do
			local box = Components.stack({ gap = 3, LayoutOrder = 10 + index, Parent = tasks })
			Components.checkbox({ checked = item.done == true, text = item.name or "", size = 20, LayoutOrder = 1, Parent = box })
			if not item.done then
				text({ size = Text.small, color = Color.inkSoft, text = item.brief or "", LayoutOrder = 2, Parent = box })
				text({ style = "hand", size = Text.small, color = Color.pen, text = item.coop or "", LayoutOrder = 3, Parent = box })
			end
			if type(item.progress) == "string" and item.progress ~= "" then
				text({
					style = "type",
					size = Text.small,
					color = if item.done then Color.green else Color.stamp,
					text = item.progress,
					LayoutOrder = 4,
					Parent = box,
				})
			end
			Components.rule({ thickness = 1, color = Color.line, LayoutOrder = 5, Parent = box })
		end

		local exits = Components.list({ gap = 12, padding = 6, Parent = right })
		Components.heading("Saídas", { size = 22, LayoutOrder = 1, Parent = exits })
		for index, item in source.exits or {} do
			local state = EXIT_STATE[item.state or ""] or EXIT_STATE.locked
			local box = Components.stack({ gap = 3, LayoutOrder = 10 + index, Parent = exits })
			text({ size = 20, text = item.name or "", LayoutOrder = 1, Parent = box })
			local chips = Components.stack({ horizontal = true, gap = 6, LayoutOrder = 2, Parent = box })
			chip(if item.official then "OFICIAL" else "EMERGÊNCIA", if item.official then Color.green else Color.stamp, 1).Parent = chips
			if item.maxWeight then
				chip(`ATÉ {tostring(item.maxWeight):gsub("%.", ",")} KG POR PESSOA`, Color.stamp, 2).Parent = chips
			end
			if not item.known then
				chip("NÃO LOCALIZADA", Color.inkSoft, 3).Parent = chips
			end
			text({ size = Text.small, color = Color.inkSoft, text = item.brief or "", LayoutOrder = 3, Parent = box })
			local situation = "Situação: " .. state.text
			if
				type(item.eta) == "number"
				and item.eta > 0
				and (item.state == "calling" or item.state == "departing" or item.state == "open")
			then
				situation ..= " (" .. Clipboard.clock(item.eta) .. ")"
			end
			text({
				size = Text.small,
				color = if state.good then Color.green else Color.stamp,
				text = situation,
				LayoutOrder = 4,
				Parent = box,
			})
			Components.rule({ thickness = 1, color = Color.line, LayoutOrder = 5, Parent = box })
		end
	end

	local function drawRules(source: any)
		local found = source.rules or {}
		local list = Components.list({ gap = 7, padding = 6, Parent = body })
		Components.heading("Normas de segurança", { size = 24, LayoutOrder = 1, Parent = list })
		for number = 1, RULE_COUNT do
			local known = found[tostring(number)] == true
			local row = create("Frame", {
				Name = "Norma" .. number,
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				LayoutOrder = 10 + number,
				Parent = list,
			})
			text({
				style = "title",
				size = 24,
				color = if known then Color.stamp else Color.inkFaint,
				text = number .. ".",
				Size = UDim2.fromOffset(44, 0),
				Parent = row,
			})
			text({
				size = 20,
				color = if known then Color.ink else Color.inkFaint,
				text = if known then ruleText(number) else "▇▇▇▇▇▇▇▇▇▇▇▇▇▇",
				Position = UDim2.fromOffset(48, 2),
				Size = UDim2.new(1, -48, 0, 0),
				Parent = row,
			})
		end
	end

	local focusTarget: any = nil
	function refresh()
		local source = clipboard()
		-- o servidor confirmou (ou outra pessoa mudou): a escolha local deixa de valer
		for key, value in view.pending do
			if source.report and source.report[key] == value then
				view.pending[key] = nil
			end
		end
		Components.clear(body)
		if view.tab == "report" then
			local left = create("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0.44, -10, 1, 0), Parent = body })
			create("Frame", {
				Name = "Margem",
				BackgroundColor3 = Color.stamp,
				BackgroundTransparency = 0.55,
				Position = UDim2.new(0.44, 0, 0, 0),
				Size = UDim2.new(0, 1, 1, 0),
				Parent = body,
			})
			local right = create(
				"Frame",
				{ BackgroundTransparency = 1, Position = UDim2.new(0.44, 10, 0, 0), Size = UDim2.new(0.56, -10, 1, 0), Parent = body }
			)
			drawForm(left, source)
			local choosing: Field? = nil
			for _, field in FIELDS do
				if field.id == view.field then
					choosing = field
				end
			end
			if choosing then
				drawOptions(right, source, choosing)
			else
				drawEvidence(right, source)
			end
			focusTarget = (if choosing then right else left):FindFirstChildWhichIsA("TextButton", true)
		elseif view.tab == "tasks" then
			drawTasks(source)
		else
			drawRules(source)
		end
		if C.Input.device == "gamepad" then
			Components.focus(focusTarget or tabs:FindFirstChildWhichIsA("TextButton"))
		end
	end

	tabs = Components.tabs({
		items = {
			{ id = "report", label = "Relatório" },
			{ id = "tasks", label = if compact then "Tarefas/saídas" else "Tarefas e saídas" },
			{ id = "rules", label = "Normas" },
		},
		selected = view.tab,
		Size = UDim2.new(1, -140, 0, tabHeight),
		onSelect = function(id: string)
			view.tab, view.field, view.evidence = id, nil, nil
			refresh()
		end,
		Parent = content,
	})
	local close = Components.closeButton(frame, ctx.close)
	close.Position = UDim2.new(1, -Space.l, 0, Space.m)
	refresh()
	ctx.trove:connect(C.State.Changed, function(key: string)
		if key == "clipboard" then
			refresh()
		end
	end)
	return {
		focus = focusTarget,
		update = function(newData: any)
			if newData and newData.tab then
				view.tab = newData.tab
				Components.selectTab(tabs, view.tab)
			end
			view.evidence = if newData then newData.evidence else nil
			view.field = nil
			refresh()
		end,
		back = function(): boolean?
			-- um "voltar" desfaz um passo antes de fechar a prancheta
			if view.field or view.evidence then
				view.field, view.evidence = nil, nil
				refresh()
				return true
			end
			return false
		end,
	}
end

return Clipboard
