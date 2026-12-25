--!strict
--[[
	BaseParts — móveis comuns das telas da base (Mapa, Requisição, Balcão, Oficina, Acervo, Vestiário, Ajustes, Monitor).
	Tudo é montado com Components; aqui só mora o que se repete entre elas: a mesa com cabeçalho e saldo, cartões, barras,
	controle deslizante, bilhete da Curadoria, silhuetas e o vai-e-vem de um pedido ao servidor.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Trove = require(Shared.Util.Trove)
local Client = script.Parent.Parent
local C = require(Client.Registry)
local Components = require(script.Parent.Components)
local Logic = require(script.Parent.BaseLogic)
local Theme = require(script.Parent.Theme)

local Color, Text, Space = Theme.Color, Theme.Text, Theme.Space
local create, text = Components.create, Components.text

type Props = { [string]: any }
export type Trove = Trove.Trove
export type Desk = {
	frame: any,
	body: any,
	compact: boolean,
	close: any,
	status: (self: Desk, message: string, tone: string?) -> (),
	request: (self: Desk, action: string, argument: string, after: ((ok: boolean) -> ())?) -> (),
	send: (self: Desk, name: string, payload: any, after: ((ok: boolean) -> ())?) -> (),
}

local ANSWER_TIMEOUT = 6 -- segundos até admitir que o servidor não respondeu
local TONES: { [string]: Color3 } = { info = Color.inkSoft, good = Color.green, bad = Color.stamp }

local P = {}

-- nil enquanto o servidor ainda procura a ficha (o retrato chega antes com `loading`)
function P.profile(): Logic.ProfileView?
	local profile = C.State.profile
	return if profile and not profile.loading then profile else nil
end

-- Remonta a tela quando o aparelho passa de "larga" para "compacta" (girar o celular, redimensionar a janela).
function P.screen(host: any, ctx: any, compose: (trove: Trove.Trove) -> any): any
	local inner: Trove.Trove? = nil
	local handle: any = {}
	local compact: boolean? = nil
	local proxy: any = {}
	local function mount()
		if inner then
			inner:clean()
		end
		Components.clear(host)
		local trove = Trove.new()
		inner = trove
		handle = compose(trove) or {}
		proxy.focus = handle.focus
		proxy.update = handle.update
	end
	function proxy.back(): boolean?
		return if handle.back then handle.back() else nil
	end
	function proxy.render(dt: number)
		if handle.render then
			handle.render(dt)
		end
	end
	ctx.trove:add(function()
		if inner then
			inner:clean()
		end
	end)
	Components.onResize(host, function(viewport)
		if viewport.compact ~= compact then
			compact = viewport.compact
			mount()
		end
	end)
	return proxy
end

-- Conta de vales e patente, sempre atual, no canto do cabeçalho.
local function purse(parent: Instance, compact: boolean, trove: Trove.Trove)
	local rank = text({
		style = "label",
		size = Text.small,
		color = Color.inkSoft,
		align = "Right",
		auto = false,
		TextWrapped = false,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.new(0, 0, 0, Components.tap(38)),
		LayoutOrder = 1,
		Visible = not compact,
		Parent = parent,
	})
	local money =
		Components.dymo({ text = "—", size = if compact then Text.small else Text.body, color = Color.dymoGreen, LayoutOrder = 2 })
	money.Parent = parent
	local function refresh()
		local profile = P.profile()
		if profile then
			rank.Text = `{Logic.rank(Logic.number(profile, "xp")).name} · {Logic.thousands(Logic.number(profile, "xp"))} de casa`
			local unsaved = profile.saving == false
			Components.setDymo(
				money,
				Logic.vales(Logic.number(profile, "vales")) .. (if unsaved then " · SEM SALVAR" else ""),
				if unsaved then Color.dymoRed else Color.dymoGreen
			)
		else
			rank.Text = "Localizando sua ficha…"
			Components.setDymo(money, "— vales")
		end
	end
	trove:add(C.State.Changed:Connect(function(key: string)
		if key == "profile" then
			refresh()
		end
	end))
	refresh()
end

--[[ A folha sobre a mesa: cabeçalho de formulário (código, título, saldo, fechar), corpo livre e linha de despacho no rodapé.
	 options: title, code, kind, width, height, purse, binder, footer ]]
function P.desk(host: any, ctx: any, trove: Trove.Trove, options: Props): Desk
	local compact = Components.viewport().compact
	local crt = options.kind == "crt"
	local ink = if crt then Color.amber else Color.ink
	local frame, content = Components.paper({
		kind = options.kind or "form",
		binder = options.binder and not compact,
		sheets = if crt then 0 else 2,
		padding = if compact then 10 else Space.l,
		paddingX = if compact then Space.m else Space.l + 4,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		-- sem isto, clicar numa área vazia da folha atravessa e fecha a tela
		Active = true,
	})
	Components.fit(frame, options.width or 1180, options.height or 660)
	frame.Parent = host

	local button = Components.tap(38)
	local headerHeight = if compact then button else math.max(button, 56)
	local header =
		create("Frame", { Name = "Cabecalho", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, headerHeight), Parent = content })
	if not compact then
		text({
			style = if crt then "terminal" else "label",
			size = Text.micro,
			color = if crt then Color.amberDim else Color.inkSoft,
			text = `INSTITUTO NONADA · DEPÓSITO 9 · {options.code or ""}`,
			Parent = header,
		})
	end
	text({
		Name = "Titulo",
		style = if crt then "terminal" else "title",
		size = if compact then 24 else 32,
		color = ink,
		text = Components.upper(options.title or ""),
		auto = false,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(0, if compact then 0 else 14),
		Size = UDim2.new(0.52, 0, 1, if compact then 0 else -14),
		Parent = header,
	})
	local right = create("Frame", {
		Name = "Direita",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.new(0.5, 0, 0, button),
		Parent = header,
	}, {
		Components.layout(true, if compact then Space.s else Space.m, {
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			VerticalAlignment = Enum.VerticalAlignment.Center,
		}),
	})
	if options.purse then
		purse(right, compact, trove)
	end
	local close = Components.button({
		Name = "Fechar",
		text = "Fechar",
		style = if crt then "crt" else "paper",
		size = Text.small,
		LayoutOrder = 9,
		Size = UDim2.fromOffset(if compact then 84 else 104, button),
		onActivate = ctx.close,
		Parent = right,
	})
	Components.rule({
		double = not crt,
		color = if crt then Color.amberDim else nil,
		Position = UDim2.fromOffset(0, headerHeight + 3),
		Parent = content,
	})

	local top = headerHeight + (if compact then 14 else 20)
	local footer = if options.footer == false then 0 elseif compact then 22 else 28
	local body = create("Frame", {
		Name = "Corpo",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, top),
		Size = UDim2.new(1, 0, 1, -(top + footer)),
		Parent = content,
	})
	local line = text({
		Name = "Despacho",
		style = if crt then "terminal" else "type",
		size = Text.small,
		color = Color.inkSoft,
		auto = false,
		valign = "Bottom",
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, footer),
		Visible = footer > 0,
		Parent = content,
	})

	-- Um pedido por vez: o servidor responde BaseResult(ok, ação, mensagem) e a linha do rodapé vira o despacho.
	local waiting: { action: string, after: ((ok: boolean) -> ())?, token: number }? = nil
	local token = 0
	local desk: any = { frame = frame, body = body, compact = compact, close = close }
	function desk.status(_self: any, message: string, tone: string?)
		line.Text = message
		line.TextColor3 = if crt then Color.amber else TONES[tone or "info"] or Color.inkSoft
	end
	function desk.send(self: any, name: string, payload: any, after: ((ok: boolean) -> ())?)
		if waiting then
			self:status("Aguarde: o pedido anterior ainda está no guichê.")
			return
		end
		token += 1
		local mine = token
		waiting = { action = name, after = after, token = mine }
		self:status("Em análise…")
		if type(payload) == "table" and payload.action then
			Net.send("BaseAction", payload.action, payload.argument)
		else
			Net.send(name, payload)
		end
		trove:add(task.delay(ANSWER_TIMEOUT, function()
			if waiting and waiting.token == mine then
				waiting = nil
				self:status("O guichê não respondeu. Tente de novo.", "bad")
				if after then
					after(false)
				end
			end
		end))
	end
	function desk.request(self: any, action: string, argument: string, after: ((ok: boolean) -> ())?)
		self:send("BaseAction", { action = action, argument = argument }, after)
	end
	trove:add(Net.listen("BaseResult", function(ok: any, _action: any, message: any)
		local pending = waiting
		waiting = nil
		local good = ok == true
		if type(message) == "string" and message ~= "" then
			desk:status(message, if good then "good" else "bad")
		else
			desk:status(if good then "Deferido." else "Indeferido.", if good then "good" else "bad")
		end
		Components.sound(if good then "ui_confirma" else "ui_nega")
		if pending and pending.after then
			pending.after(good)
		end
	end))
	return desk :: Desk
end

-- Divide uma área em colunas proporcionais. Devolve os quadros na ordem.
function P.columns(parent: Instance, weights: { number }, gap: number?): { any }
	local space = gap or Space.m
	local total = 0
	for _, weight in weights do
		total += weight
	end
	local out: { any }, at = {}, 0
	for index, weight in weights do
		local share = weight / total
		table.insert(
			out,
			create("Frame", {
				Name = "Coluna" .. index,
				BackgroundTransparency = 1,
				Position = UDim2.new(at, (space * (index - 1)) / #weights, 0, 0),
				Size = UDim2.new(share, -space * (#weights - 1) / #weights, 1, 0),
				Parent = parent,
			})
		)
		at += share
	end
	return out
end

-- Botão vazio que serve de linha/ficha; o conteúdo vai no quadro devolvido (sem atrapalhar o clique).
function P.card(props: Props): (any, any)
	local height = Components.tap(props.height or 52)
	local own: Props = {
		style = props.style or "paper",
		text = "",
		sound = props.sound,
		onActivate = props.onActivate,
		Size = props.Size or UDim2.new(1, 0, 0, height),
		LayoutOrder = props.LayoutOrder or 0,
		Name = props.Name or "Ficha",
	}
	local card = Components.button(own)
	local content = create("Frame", {
		Name = "Dentro",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(props.padX or 12, props.padY or 6),
		Size = UDim2.new(1, -(props.padX or 12) * 2, 1, -(props.padY or 6) * 2),
		ZIndex = 3,
		Parent = card,
	})
	card.Parent = props.Parent
	return card, content
end

-- Linha de texto única que corta com reticências; usada dentro das fichas.
function P.line(props: Props): any
	local own = table.clone(props)
	own.auto = false
	own.TextWrapped = false
	own.TextTruncate = Enum.TextTruncate.AtEnd
	return text(own)
end

-- Barra de formulário com graduação. Devolve o quadro e a função que muda o valor.
function P.bar(props: Props): (any, (fraction: number, color: Color3?) -> ())
	local box = create("Frame", {
		Name = "Barra",
		BackgroundColor3 = props.back or Color.paperLight,
		Size = props.Size or UDim2.new(1, 0, 0, props.height or 14),
		LayoutOrder = props.LayoutOrder or 0,
	}, { Components.stroke(props.edge or Color.ink, 1.5) })
	if props.Position then
		box.Position = props.Position
	end
	local fill = create("Frame", {
		Name = "Cheio",
		BackgroundColor3 = props.color or Color.green,
		Size = UDim2.fromScale(0, 1),
		Parent = box,
	})
	for tick = 1, (props.ticks or 10) - 1 do
		create("Frame", {
			Name = "Risco",
			BackgroundColor3 = props.edge or Color.ink,
			BackgroundTransparency = 0.6,
			Position = UDim2.fromScale(tick / (props.ticks or 10), 0),
			Size = UDim2.new(0, 1, 1, 0),
			ZIndex = 2,
			Parent = box,
		})
	end
	local function set(fraction: number, color: Color3?)
		fill.Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
		if color then
			fill.BackgroundColor3 = color
		end
	end
	set(props.fraction or 0)
	box.Parent = props.Parent
	return box, set
end

-- Quadrículas de nível: ■■□□
function P.pips(level: number, max: number, props: Props?): any
	local own: Props = props or {}
	local size = own.size or 16
	local row = create("Frame", {
		Name = "Niveis",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(max * (size + 5), size),
		LayoutOrder = own.LayoutOrder or 0,
	})
	for index = 1, max do
		create("Frame", {
			BackgroundColor3 = if index <= level then own.color or Color.green else Color.paperLight,
			Position = UDim2.fromOffset((index - 1) * (size + 5), 0),
			Size = UDim2.fromOffset(size, size),
			Parent = row,
		}, { Components.stroke(Color.ink, 1.5) })
	end
	if own.Position then
		row.Position = own.Position
	end
	if own.AnchorPoint then
		row.AnchorPoint = own.AnchorPoint
	end
	row.Parent = own.Parent
	return row
end

--[[ Controle deslizante. Arrasta com mouse/dedo; os botões − e + servem ao controle e ao ajuste fino.
	 props: min, max, step, value, format(valor) -> texto, onChange(valor) ]]
function P.slider(trove: Trove.Trove, props: Props): (any, (value: number) -> ())
	local min, max, step = props.min :: number, props.max :: number, props.step :: number
	local side = Components.tap(36)
	local row = create("Frame", { Name = "Deslizante", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, side) })
	local value = math.clamp(props.value :: number, min, max)
	local VALUE_WIDTH = 74

	local track = create("TextButton", {
		Name = "Trilho",
		Text = "",
		BackgroundTransparency = 1,
		Selectable = false,
		Position = UDim2.fromOffset(side + 14, 0),
		Size = UDim2.new(1, -(side * 2 + 28 + VALUE_WIDTH), 1, 0),
		Parent = row,
	})
	create("Frame", {
		Name = "Fio",
		BackgroundColor3 = Color.ink,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.new(1, 0, 0, 3),
		Parent = track,
	})
	for tick = 0, 10 do
		create("Frame", {
			Name = "Risco",
			BackgroundColor3 = Color.inkFaint,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(tick / 10, 0.5),
			Size = UDim2.fromOffset(1, if tick % 5 == 0 then 18 else 10),
			Parent = track,
		})
	end
	local knob = create("Frame", {
		Name = "Cursor",
		BackgroundColor3 = Color.stamp,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(14, 28),
		ZIndex = 3,
		Parent = track,
	}, { Components.stroke(Color.stampDark, 1.5) })
	local reading = text({
		Name = "Leitura",
		style = "type",
		size = Text.body,
		align = "Right",
		auto = false,
		TextWrapped = false,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, VALUE_WIDTH - 6, 1, 0),
		Parent = row,
	})

	local function paint()
		knob.Position = UDim2.fromScale((value - min) / (max - min), 0.5)
		reading.Text = props.format(value)
	end
	local function set(target: number, silent: boolean?)
		local snapped = math.clamp(min + math.round((target - min) / step) * step, min, max)
		if math.abs(snapped - value) < 1e-6 then
			return
		end
		value = snapped
		paint()
		if not silent then
			props.onChange(value)
		end
	end
	for index, sign in { -1, 1 } do
		Components.button({
			Name = if sign < 0 then "Menos" else "Mais",
			text = if sign < 0 then "−" else "+",
			size = Text.lead,
			sound = "ui_tecla",
			Size = UDim2.fromOffset(side, side),
			Position = if index == 1 then UDim2.new() else UDim2.new(1, -(VALUE_WIDTH + side), 0, 0),
			onActivate = function()
				set(value + sign * step)
			end,
			Parent = row,
		})
	end

	local dragging = false
	local function follow(input: InputObject)
		local width = track.AbsoluteSize.X
		if width > 0 then
			set(min + math.clamp((input.Position.X - track.AbsolutePosition.X) / width, 0, 1) * (max - min))
		end
	end
	local function isPress(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
	end
	track.InputBegan:Connect(function(input: InputObject)
		if isPress(input) then
			dragging = true
			follow(input)
		end
	end)
	trove:add(UserInputService.InputChanged:Connect(function(input: InputObject)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			follow(input)
		end
	end))
	trove:add(UserInputService.InputEnded:Connect(function(input: InputObject)
		if isPress(input) then
			dragging = false
		end
	end))
	paint()
	row.LayoutOrder = props.LayoutOrder or 0
	row.Parent = props.Parent
	return row, function(target: number)
		set(target, true)
	end
end

-- Escolha única entre poucas opções, lado a lado. props: options { { id, label } }, selected, onSelect(id)
function P.choice(props: Props): (any, (id: any) -> ())
	local options = props.options :: { { id: any, label: string } }
	local height = Components.tap(props.height or 36)
	local row = create("Frame", {
		Name = "Escolha",
		BackgroundTransparency = 1,
		Size = props.Size or UDim2.new(1, 0, 0, height),
		LayoutOrder = props.LayoutOrder or 0,
	}, { Components.layout(true, 6) })
	local buttons: { [any]: any } = {}
	local function mark(id: any)
		for key, button in buttons do
			Components.setSelected(button, key == id)
		end
	end
	for index, option in options do
		buttons[option.id] = Components.button({
			Name = "Opcao_" .. tostring(option.id),
			text = option.label,
			size = props.size or Text.small,
			sound = "ui_tecla",
			LayoutOrder = index,
			Size = UDim2.new(1 / #options, -6 * (#options - 1) / #options, 0, height),
			onActivate = function()
				mark(option.id)
				props.onSelect(option.id)
			end,
			Parent = row,
		})
	end
	mark(props.selected)
	row.Parent = props.Parent
	return row, mark
end

-- Bilhete da Curadoria: papel avulso, letra à mão, assinado só com carimbo.
function P.note(props: Props): (any, (message: string) -> ())
	local frame, content = Components.paper({ kind = "memo", tape = false, padding = 12, paddingX = 14 })
	frame.Name = "Bilhete"
	frame.Size = props.Size or UDim2.fromScale(1, 1)
	frame.LayoutOrder = props.LayoutOrder or 0
	if props.Position then
		frame.Position = props.Position
	end
	if props.AnchorPoint then
		frame.AnchorPoint = props.AnchorPoint
	end
	local body = text({
		style = "hand",
		size = props.size or Text.body,
		color = Color.pen,
		text = props.text or "",
		auto = false,
		valign = "Top",
		Size = UDim2.new(1, 0, 1, -24),
		Parent = content,
	})
	Components.stamp({
		text = "Curadoria",
		size = Text.small,
		Rotation = -5,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -2, 1, 0),
		Parent = content,
	})
	frame.Parent = props.Parent
	return frame, function(message: string)
		body.Text = message
	end
end

--[[ Silhuetas recortadas em cartolina: cada peça é { x, y, largura, altura, giro, arredondamento } em centésimos do quadro.
	 Bastam para reconhecer a postura de cada criatura sem mostrar o modelo. ]]
type Cut = { number }
local SHAPES: { [string]: { Cut } } = {
	-- mãos em concha atrás da cabeça, cotovelos em losango
	surdina = {
		{ 50, 17, 13, 17, 0, 50 },
		{ 50, 45, 14, 44, 0, 30 },
		{ 34, 23, 6, 27, 48, 50 },
		{ 33, 37, 6, 25, -42, 50 },
		{ 66, 23, 6, 27, -48, 50 },
		{ 67, 37, 6, 25, 42, 50 },
		{ 41, 16, 7, 15, 14, 50 },
		{ 59, 16, 7, 15, -14, 50 },
		{ 45, 80, 6, 38, 3, 40 },
		{ 55, 80, 6, 38, -3, 40 },
	},
	-- curvado sobre a maca
	plantonista = {
		{ 38, 17, 13, 15, 20, 50 },
		{ 29, 34, 21, 34, 36, 40 },
		{ 21, 63, 22, 40, 4, 16 },
		{ 45, 48, 6, 34, -62, 50 },
		{ 71, 60, 48, 5, 0, 10 },
		{ 73, 55, 40, 7, 0, 50 },
		{ 55, 73, 3, 24, 0, 0 },
		{ 88, 73, 3, 24, 0, 0 },
		{ 55, 87, 7, 7, 0, 100 },
		{ 88, 87, 7, 7, 0, 100 },
		{ 16, 88, 7, 18, 0, 20 },
		{ 27, 88, 7, 18, 0, 20 },
	},
	-- largo de frente, rosto côncavo
	observado = {
		{ 50, 21, 34, 30, 0, 100 },
		{ 50, 40, 9, 14, 0, 20 },
		{ 50, 62, 46, 36, 0, 24 },
		{ 25, 66, 7, 48, 5, 50 },
		{ 75, 66, 7, 48, -5, 50 },
		{ 41, 89, 10, 22, 0, 10 },
		{ 59, 89, 10, 22, 0, 10 },
	},
	-- tronco de gavetas e seis braços
	arquivista = {
		{ 50, 14, 14, 13, 0, 12 },
		{ 50, 27, 5, 18, 0, 40 },
		{ 50, 62, 40, 54, 0, 6 },
		{ 24, 38, 4, 34, 58, 50 },
		{ 20, 56, 4, 34, 84, 50 },
		{ 23, 76, 4, 34, 116, 50 },
		{ 76, 38, 4, 34, -58, 50 },
		{ 80, 56, 4, 34, -84, 50 },
		{ 77, 76, 4, 34, -116, 50 },
	},
	-- casaco grande demais, um braço comprido estendido
	acompanhante = {
		{ 43, 24, 15, 16, -14, 60 },
		{ 45, 56, 34, 52, 5, 24 },
		{ 69, 58, 6, 46, -32, 50 },
		{ 83, 78, 9, 10, -20, 60 },
		{ 27, 55, 7, 30, 8, 50 },
		{ 38, 89, 8, 18, 0, 20 },
		{ 52, 89, 8, 18, 0, 20 },
	},
	-- dobrado contra o teto, móveis nas costas, cabeça ao contrário
	inquilino = {
		{ 50, 6, 96, 5, 0, 0 },
		{ 50, 27, 66, 30, 0, 30 },
		{ 28, 15, 20, 15, -9, 0 },
		{ 67, 14, 26, 13, 7, 0 },
		{ 50, 51, 14, 20, 180, 50 },
		{ 20, 56, 6, 56, 14, 50 },
		{ 33, 66, 5, 50, 5, 50 },
		{ 69, 66, 5, 50, -6, 50 },
		{ 82, 56, 6, 56, -14, 50 },
	},
}
function P.silhouette(kind: string, props: Props): any
	local box = create("Frame", {
		Name = "Silhueta",
		BackgroundTransparency = 1,
		Size = props.Size or UDim2.fromScale(1, 1),
		ZIndex = props.ZIndex or 1,
	}, { create("UIAspectRatioConstraint", { AspectRatio = 1 }) })
	if props.AnchorPoint then
		box.AnchorPoint = props.AnchorPoint
	end
	if props.Position then
		box.Position = props.Position
	end
	if props.unknown then
		-- nunca visto: só a tarja da censura, do tamanho de alguém
		for row = 1, 7 do
			create("Frame", {
				BackgroundColor3 = props.color or Color.ink,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.05 + row * 0.13),
				Size = UDim2.fromScale(({ 0.2, 0.26, 0.52, 0.58, 0.5, 0.38, 0.38 })[row], 0.105),
				Parent = box,
			})
		end
	else
		for _, cut in (SHAPES[kind] or {}) :: { Cut } do
			create("Frame", {
				BackgroundColor3 = props.color or Color.ink,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(cut[1] / 100, cut[2] / 100),
				Size = UDim2.fromScale(cut[3] / 100, cut[4] / 100),
				Rotation = cut[5],
				Parent = box,
			}, { create("UICorner", { CornerRadius = UDim.new(cut[6] / 100, 0) }) })
		end
	end
	box.Parent = props.Parent
	return box
end

-- Amostra de tinta: quadrado de cor com fio, como catálogo de tintas.
function P.swatch(color: Color3, props: Props): any
	local box = create("Frame", {
		Name = "Amostra",
		BackgroundColor3 = color,
		Size = props.Size or UDim2.fromOffset(34, 34),
	}, { Components.stroke(Color.ink, 1.5) })
	if props.Position then
		box.Position = props.Position
	end
	if props.AnchorPoint then
		box.AnchorPoint = props.AnchorPoint
	end
	box.Parent = props.Parent
	return box
end

-- Aviso de "ainda carregando", no lugar do conteúdo que depende do perfil.
function P.waiting(parent: Instance): any
	return text({
		Name = "Carregando",
		style = "type",
		size = Text.lead,
		color = Color.inkSoft,
		align = "Center",
		auto = false,
		text = "Localizando sua ficha no arquivo…",
		Size = UDim2.fromScale(1, 1),
		Parent = parent,
	})
end

-- Repinta quando o perfil muda; devolve nada porque a trove desliga sozinha.
function P.onProfile(trove: Trove.Trove, fn: () -> ())
	trove:add(C.State.Changed:Connect(function(key: string)
		if key == "profile" then
			fn()
		end
	end))
end

return P
