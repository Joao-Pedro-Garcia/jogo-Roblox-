--!strict
--[[
	Balcão da Curadoria — o que veio da expedição fica sobre o feltro: vender (vales) ou guardar no acervo próprio.
	A Curadoria nunca aparece: responde por bilhete, e cada peça anômala tem o seu.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Artifacts = require(Shared.Config.Artifacts)
local Client = script.Parent.Parent.Parent
local Components = require(Client.UI.Components)
local Logic = require(Client.UI.BaseLogic)
local Parts = require(Client.UI.BaseParts)
local Theme = require(Client.UI.Theme)

local text = Components.text
local Color, Text, Space = Theme.Color, Theme.Text, Theme.Space

local CONFIRM_TIME = 4 -- segundos para confirmar "vender tudo" antes de o botão voltar ao normal

local NOTES = {
	"Confere com a ficha. Deixe sobre o feltro e dê um passo atrás.",
	"Estava faltando aqui. Agora falta lá.",
	"Aceitamos. Não é preciso dizer onde estava.",
	"Bom estado. Alguém cuidou disto até a véspera.",
	"Peso conferido: um pouco menor que o de 1983. É normal.",
	"Agradecemos a presteza. Agradecemos muito.",
	"Havia uma marca de poeira onde isto ficava. Não a limpe.",
}
local NOTES_BY_EFFECT: { [string]: string } = {
	silence = "Não abra perto de nós. Já temos bastante.",
	darkness = "Acenda, por gentileza. Aqui dentro lemos melhor assim.",
	ringing = "Se tocar, é para nós. Pode deixar que atendemos.",
	slowVacancy = "Chegou na hora. Chega sempre.",
	unseen = "Coberto, por favor. Não gostamos de não nos ver.",
	anyLock = "Uma porta se fechou quando você entrou. Não se preocupe com qual.",
	namer = "Ela perguntou por você. Dissemos que não consta.",
	heavier = "Quanto pesa agora? E agora?",
	echo = "Ouvimos os seus passos antes de você chegar.",
	seat = "Que gentileza. Ficaremos de pé.",
}
local EMPTY_NOTE = "Nada sobre o balcão.\nMãos vazias, então."

local function noteFor(entry: any): string
	local artifact = Artifacts[entry.id]
	if artifact and artifact.effect and NOTES_BY_EFFECT[artifact.effect] then
		return NOTES_BY_EFFECT[artifact.effect]
	end
	-- o mesmo objeto recebe sempre o mesmo comentário
	local sum = 0
	for index = 1, #entry.uid do
		sum += string.byte(entry.uid, index) * index
	end
	return NOTES[sum % #NOTES + 1]
end

local function compose(host: any, ctx: any, trove: Parts.Trove): any
	local desk = Parts.desk(host, ctx, trove, {
		title = "Balcão da Curadoria",
		code = "GUIA DE RECOLHIMENTO, MOD. 9",
		width = 1100,
		purse = true,
	})
	local compact = desk.compact
	local columns = Parts.columns(desk.body, { 54, 46 }, Space.l)
	local buttonHeight = Components.tap(46)
	local selected: string? = nil
	local confirming = false
	local refresh: () -> ()

	local summary = Parts.line({ size = Text.body, Size = UDim2.new(1, 0, 0, 26), Parent = columns[1] })
	local list = Components.list({
		gap = 5,
		Position = UDim2.fromOffset(0, 32),
		Size = UDim2.new(1, 0, 1, -(32 + buttonHeight + 8)),
		Parent = columns[1],
	})
	local sellAll: any
	sellAll = Components.button({
		Name = "VenderTudo",
		text = "Vender tudo",
		style = "stamp",
		sound = "ui_tecla",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, buttonHeight),
		onActivate = function()
			if not confirming then
				confirming = true
				refresh()
				trove:delay(CONFIRM_TIME, function()
					if confirming then
						confirming = false
						refresh()
					end
				end)
				return
			end
			confirming = false
			desk:request("sellAll", "")
			refresh()
		end,
		Parent = columns[1],
	})

	-- ===== guia do objeto escolhido =====
	local guide = columns[2]
	local noteHeight = if compact then 112 else 158
	local details = Components.list({
		gap = if compact then 5 else 9,
		Size = UDim2.new(1, 0, 1, -(noteHeight + buttonHeight + 22)),
		Parent = guide,
	})
	local title = Components.heading("", { size = if compact then 24 else 30, LayoutOrder = 1, Parent = details })
	local description = text({ size = Text.body - 1, LayoutOrder = 2, Parent = details })
	local warning = Components.dymo({ text = "", size = Text.small - 1, color = Color.dymoRed, LayoutOrder = 3 })
	warning.Parent = details
	local record = text({ style = "label", size = Text.small, color = Color.inkSoft, LayoutOrder = 4, Parent = details })
	local function act(action: string): () -> ()
		return function()
			if selected then
				desk:request(action, selected)
			end
		end
	end
	local sell = Components.button({
		Name = "Vender",
		text = "Vender",
		style = "plate",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -(noteHeight + 14)),
		Size = UDim2.new(0.5, -4, 0, buttonHeight),
		onActivate = act("sell"),
		Parent = guide,
	})
	local keep = Components.button({
		Name = "Guardar",
		text = "Guardar no acervo",
		size = 17,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, 0, 1, -(noteHeight + 14)),
		Size = UDim2.new(0.5, -4, 0, buttonHeight),
		onActivate = act("keep"),
		Parent = guide,
	})
	local _, setNote = Parts.note({
		size = if compact then Text.body else Text.lead,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, noteHeight),
		Parent = guide,
	})

	function refresh()
		local profile = Parts.profile()
		local stash = Logic.map(profile, "stash") :: any
		local total, current = 0, nil :: any
		for _, entry in stash do
			total += Logic.priceOf(entry)
			if entry.uid == selected then
				current = entry
			end
		end
		if not current and stash[1] then
			current = stash[1]
			selected = current.uid
		end

		Components.clear(list)
		local collection = Logic.map(profile, "collection")
		for index, entry in stash do
			local artifact = Artifacts[entry.id]
			local button, inside = Parts.card({
				Name = "Objeto_" .. index,
				height = 48,
				padY = 4,
				Size = UDim2.new(1, -Space.s, 0, Components.tap(48)),
				LayoutOrder = index,
				onActivate = function()
					selected = entry.uid
					confirming = false
					refresh()
				end,
				Parent = list,
			})
			Parts.line({
				text = if artifact then artifact.name else "Objeto não identificado",
				size = 18,
				Size = UDim2.new(1, -104, 0.54, 0),
				Parent = inside,
			})
			local fresh = not collection[entry.id]
			Parts.line({
				style = "label",
				size = Text.micro + 1,
				color = if fresh then Color.green else Color.inkSoft,
				text = if fresh then "falta no seu acervo" else `no acervo: {collection[entry.id]}`,
				Position = UDim2.fromScale(0, 0.54),
				Size = UDim2.new(1, -104, 0.46, 0),
				Parent = inside,
			})
			Parts.line({
				text = Logic.vales(Logic.priceOf(entry)),
				size = 18,
				align = "Right",
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.new(0, 100, 1, 0),
				Parent = inside,
			})
			Components.setSelected(button, current ~= nil and entry.uid == current.uid)
		end

		local count = #stash
		summary.Text = if not profile
			then "Localizando sua ficha…"
			elseif count == 0 then "Nenhum objeto a declarar."
			else `{if count == 1 then "1 objeto" else `{count} objetos`} sobre o feltro · {Logic.vales(total)}`
		Components.setText(sellAll, if confirming then `Confirmar: tudo por {Logic.vales(total)}` else "Vender tudo")
		Components.setEnabled(sellAll, count > 0)
		Components.setSelected(sellAll, confirming)

		local artifact = if current then Artifacts[current.id] else nil
		details.Visible = artifact ~= nil
		Components.setEnabled(sell, artifact ~= nil)
		Components.setEnabled(keep, artifact ~= nil)
		if current and artifact then
			title.Text = artifact.name
			description.Text = artifact.desc
			warning.Visible = artifact.rule ~= nil
			Components.setDymo(warning, artifact.rule or "")
			record.Text = if collection[current.id]
				then `Você já guardou {collection[current.id]} no acervo.`
				else "Peça inédita: guardar conta para o seu acervo e para o tempo de casa."
			Components.setText(sell, `Vender · {Logic.vales(Logic.priceOf(current))}`)
			setNote(noteFor(current))
		else
			Components.setText(sell, "Vender")
			setNote(if profile then EMPTY_NOTE else "Um momento.")
		end
	end

	Parts.onProfile(trove, refresh)
	desk:status("Vender rende vales. Guardar completa o acervo; objeto guardado não volta ao balcão.")
	refresh()
	return { focus = list:FindFirstChildWhichIsA("TextButton") or desk.close }
end

return {
	build = function(host: any, _data: any, ctx: any): any
		return Parts.screen(host, ctx, function(trove)
			return compose(host, ctx, trove)
		end)
	end,
}
