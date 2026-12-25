--!strict
--[[
	Reader — um documento por vez, cada um no papel em que nasceu.
	data = { id, title, body, style, category, new }   style: form | memo | handwritten | tape | photo | terminal
]]
local Client = script.Parent.Parent.Parent
local C = require(Client.Registry)
local Theme = require(Client.UI.Theme)
local Components = require(Client.UI.Components)
local Photo = require(Client.UI.Photo)

local create, text = Components.create, Components.text
local Color, Text, Space = Theme.Color, Theme.Text, Theme.Space

local CATEGORY: { [string]: string } = {
	evidence = "PROVA DA OCORRÊNCIA",
	lore = "ACERVO",
	recording = "GRAVAÇÃO",
	photo = "FOTOGRAFIA",
	rule = "NORMA DE SEGURANÇA",
}
local FOOTER = 56 -- altura da fileira de botões
local TAPE_MIN, TAPE_PER_LETTER = 1.5, 0.052 -- ritmo de fala da transcrição
local REEL_SPEED = 95 -- graus por segundo
local TERMINAL_RATE = 90 -- letras por segundo

local Reader = {}

-- "Rótulo: valor" em linha própria vira campo impresso; o resto continua texto corrido.
function Reader.parse(body: string): { { label: string?, value: string } }
	local parts: { { label: string?, value: string } } = {}
	for _, line in string.split(body, "\n") do
		local label, value = line:match("^([^:%.]+):%s+(.+)$")
		if label and value and (utf8.len(label) or 99) <= 26 and (utf8.len(value) or 99) <= 90 then
			table.insert(parts, { label = label, value = value })
		else
			local last = parts[#parts]
			if last and not last.label then
				last.value ..= "\n" .. line
			else
				table.insert(parts, { value = line })
			end
		end
	end
	-- parágrafos vazios nas pontas só criariam buracos no formulário
	local clean = {}
	for _, part in parts do
		if not part.label then
			part.value = part.value:gsub("^%s*\n", ""):gsub("%s+$", "")
		end
		if part.label or part.value ~= "" then
			table.insert(clean, part)
		end
	end
	return clean
end

local function letterhead(parent: Instance, data: any, kicker: string)
	text({
		style = "label",
		size = Text.micro,
		color = Color.inkSoft,
		text = "INSTITUTO NONADA DE FÍSICA DO VAZIO",
		LayoutOrder = 1,
		Parent = parent,
	})
	Components.heading(data.title or "", { LayoutOrder = 2, size = 27, Size = UDim2.new(1, -130, 0, 0), Parent = parent })
	text({ style = "label", size = Text.micro, color = Color.inkSoft, text = kicker, LayoutOrder = 3, Parent = parent })
	Components.rule({ double = true, LayoutOrder = 4, Parent = parent })
end

type View = { typing: (() -> ())?, render: ((number) -> ())?, extra: { any }? }

local function page(content: any, gap: number?): any
	return Components.list({
		gap = gap or 10,
		padding = 4,
		Size = UDim2.new(1, 0, 1, -FOOTER),
		Parent = content,
	})
end

local function form(content: any, data: any): View
	local list = page(content)
	letterhead(list, data, CATEGORY[data.category or ""] or "DOCUMENTO")
	for index, part in Reader.parse(data.body or "") do
		if part.label then
			Components.field({ label = Components.upper(part.label), value = part.value, LayoutOrder = 10 + index, Parent = list })
		else
			text({ text = part.value, LineHeight = 1.15, LayoutOrder = 10 + index, Parent = list })
		end
	end
	return {}
end

local function memo(content: any, data: any): View
	local list = page(content, 12)
	letterhead(list, data, "MEMORANDO INTERNO")
	text({ text = data.body or "", LineHeight = 1.2, LayoutOrder = 10, Parent = list })
	return {}
end

local function handwritten(content: any, data: any): View
	local list = page(content, 12)
	text({
		style = "hand",
		size = 26,
		color = Color.pen,
		text = data.title or "",
		Size = UDim2.new(1, -130, 0, 0),
		LayoutOrder = 1,
		Parent = list,
	})
	local holder = create("Frame", {
		Name = "Carta",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
		Parent = list,
	})
	local body = text({ style = "hand", size = 21, color = Color.pen, text = data.body or "", ZIndex = 2, Parent = holder })
	-- a pauta acompanha a altura real da linha da fonte, medida numa letra só
	local probe = text({ style = "hand", size = 21, text = "A", TextTransparency = 1, Parent = holder })
	local drawn = 0
	local function rule()
		local scale = Components.viewport().scale
		local step, height = probe.TextBounds.Y / scale, body.AbsoluteSize.Y / scale
		if step < 8 or height < step or math.abs(height - drawn) < 1 then
			return
		end
		drawn = height
		local old = holder:FindFirstChild("Pauta")
		if old then
			old:Destroy()
		end
		local lines = Components.ruled(height, step)
		lines.Size = UDim2.new(1, 0, 0, height)
		lines.Parent = holder
	end
	body:GetPropertyChangedSignal("AbsoluteSize"):Connect(rule)
	task.defer(rule)
	return {}
end

local function reel(parent: Instance, x: number): Frame
	local wheel = create("Frame", {
		Name = "Rolo",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x, 0.5),
		Size = UDim2.fromOffset(46, 46),
		BackgroundColor3 = Color.paperLight,
		Parent = parent,
	}, { create("UICorner", { CornerRadius = UDim.new(1, 0) }), Components.stroke(Color.ink, 3) })
	for angle = 0, 120, 60 do
		create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(40, 5),
			Rotation = angle,
			BackgroundColor3 = Color.inkSoft,
			Parent = wheel,
		})
	end
	create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(16, 16),
		BackgroundColor3 = Color.ink,
		Parent = wheel,
	}, { create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	return wheel :: Frame
end

local function tape(content: any, data: any, trove: any): View
	local compact = Components.viewport().compact
	local shellHeight = if compact then 96 else 150
	local shell = create("Frame", {
		Name = "Cassete",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(0, 330, 0, shellHeight),
		BackgroundColor3 = Color3.fromRGB(44, 40, 36),
		Parent = content,
	}, { create("UICorner", { CornerRadius = UDim.new(0, 8) }), Components.stroke(Color.black, 2) })
	local tag = create("Frame", {
		Name = "Etiqueta",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.new(1, -30, 0, 30),
		BackgroundColor3 = Color.paper,
		Parent = shell,
	})
	text({
		auto = false,
		style = "hand",
		size = 17,
		color = Color.pen,
		align = "Center",
		text = data.title or "",
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextWrapped = false,
		Size = UDim2.fromScale(1, 1),
		Parent = tag,
	})
	local window = create("Frame", {
		Name = "Janela",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, if compact then -4 else -20),
		Size = UDim2.new(0.72, 0, 0, 52),
		BackgroundColor3 = Color.kraft,
		Parent = shell,
	}, { Components.stroke(Color.ink, 2) })
	local left, right = reel(window, 0.2), reel(window, 0.8)

	local list = Components.list({
		gap = 8,
		padding = 8,
		color = Color.kraft,
		Position = UDim2.fromOffset(0, shellHeight + 14),
		Size = UDim2.new(1, 0, 1, -(shellHeight + 14 + FOOTER)),
		Parent = content,
	})
	local lines = {}
	for _, line in string.split(data.body or "", "\n") do
		if line:match("%S") then
			table.insert(lines, line)
		end
	end
	local playing, shown, wait = true, 0, 0.4
	local labels: { TextLabel } = {}
	local toggle: any = nil
	local function finish()
		playing = false
		Components.setText(toggle, "Ouvir de novo")
	end
	local function push()
		shown += 1
		local previous = labels[#labels]
		if previous then
			previous.TextColor3 = Color.kraft
		end
		local label = text({ text = lines[shown], size = 20, color = Color.paperLight, LayoutOrder = shown, Parent = list })
		table.insert(labels, label)
		wait = TAPE_MIN + #lines[shown] * TAPE_PER_LETTER
		task.defer(function()
			-- acompanha a fala; quem rolou para reler não é puxado de volta quando a fita acaba
			list.CanvasPosition = Vector2.new(0, math.max(0, list.AbsoluteCanvasSize.Y))
		end)
		if shown == #lines then
			finish()
		end
	end
	toggle = Components.button({
		text = "Pausar",
		onActivate = function()
			if shown >= #lines then
				for _, label in labels do
					label:Destroy()
				end
				table.clear(labels)
				shown, wait, playing = 0, 0.4, true
			else
				playing = not playing
			end
			Components.setText(toggle, if playing then "Pausar" else "Continuar")
		end,
	})
	local all = Components.button({
		text = "Ler tudo",
		onActivate = function()
			while shown < #lines do
				push()
			end
		end,
	})
	if C.Audio then
		local ok, handle = pcall(function()
			return C.Audio:loop("projetor_loop", nil, { volume = 0.18, speed = 1.3 })
		end)
		if ok and handle and handle.stop then
			trove:add(function()
				handle:stop(0.3)
			end)
		end
	end
	return {
		extra = { toggle, all },
		render = function(dt: number)
			if not playing or #lines == 0 then
				return
			end
			left.Rotation = (left.Rotation + REEL_SPEED * dt) % 360
			right.Rotation = (right.Rotation + REEL_SPEED * 0.8 * dt) % 360
			wait -= dt
			if wait <= 0 and shown < #lines then
				push()
			end
		end,
	}
end

local function photo(content: any, data: any): View
	local list = page(content, 12)
	local compact = Components.viewport().compact
	Photo.draw(data.id or data.title or "", {
		Size = UDim2.new(1, 0, 0, if compact then 190 else 270),
		LayoutOrder = 1,
		Parent = list,
	})
	text({ style = "hand", size = 24, color = Color.pen, align = "Center", text = data.title or "", LayoutOrder = 2, Parent = list })
	Components.rule({ thickness = 1, color = Color.line, LayoutOrder = 3, Parent = list })
	text({ text = data.body or "", LineHeight = 1.15, LayoutOrder = 4, Parent = list })
	return {}
end

local function terminal(content: any, data: any): View
	local list = page(content, 10)
	list.ScrollBarImageColor3 = Color.amberDim
	text({
		style = "terminal",
		size = Text.small,
		color = Color.amberDim,
		text = "NONADA/OS 2.1   TERMINAL DE CONSULTA",
		LayoutOrder = 1,
		Parent = list,
	})
	text({
		style = "terminal",
		size = 22,
		color = Color.amber,
		text = "> " .. Components.upper(data.title or ""),
		Size = UDim2.new(1, -130, 0, 0),
		LayoutOrder = 2,
		Parent = list,
	})
	Components.rule({ color = Color.amberDim, LayoutOrder = 3, Parent = list })
	local body = text({ style = "terminal", size = 18, color = Color.amber, text = data.body or "", LayoutOrder = 4, Parent = list })
	local cursor = create("Frame", {
		Name = "Cursor",
		BackgroundColor3 = Color.amber,
		Size = UDim2.fromOffset(10, 18),
		LayoutOrder = 5,
		Parent = list,
	})
	local clock = 0
	return {
		typing = Components.typewriter(body, nil, TERMINAL_RATE),
		render = function(dt: number)
			clock += dt
			cursor.BackgroundTransparency = if clock % 1 < 0.5 then 0 else 1
		end,
	}
end

local STYLES: { [string]: { paper: any, view: (content: any, data: any, trove: any) -> View } } = {
	form = { paper = { kind = "form", holes = true, stain = true, sheets = 1, width = 700, height = 620 }, view = form },
	memo = { paper = { kind = "memo", clip = true, fold = true, sheets = 1, width = 660, height = 600 }, view = memo },
	handwritten = { paper = { kind = "lined", fold = true, width = 620, height = 610 }, view = handwritten },
	tape = { paper = { kind = "kraft", color = Color3.fromRGB(66, 54, 42), width = 700, height = 600 }, view = tape },
	photo = { paper = { kind = "photo", tape = true, width = 600, height = 620 }, view = photo },
	terminal = { paper = { kind = "crt", width = 780, height = 580, padding = 26 }, view = terminal },
}

function Reader.build(host: Frame, data: any, ctx: any): any
	data = data or {}
	local style = STYLES[data.style or "memo"] or STYLES.memo
	local frame, content = Components.panel(host, table.clone(style.paper))
	local view = style.view(content, data, ctx.trove)
	if view.typing then
		ctx.trove:add(view.typing)
	end

	local dark = data.style == "terminal" or data.style == "tape"
	local look = if dark then "crt" else "paper"
	local row = create("Frame", {
		Name = "Botoes",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, FOOTER - 6),
		Parent = content,
	}, {
		Components.layout(true, 10, {
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			VerticalAlignment = Enum.VerticalAlignment.Bottom,
		}),
	})
	for index, button in (view.extra or {}) :: { any } do
		button.Size = UDim2.fromOffset(136, Components.tap(42))
		button.LayoutOrder = index
		button.Parent = row
	end
	if C.State:inExpedition() then
		Components.button({
			Name = "Prancheta",
			text = "Prancheta",
			style = look,
			hint = if C.Input.device == "touch" then nil else C.Input:label("Clipboard"),
			Size = UDim2.fromOffset(172, Components.tap(42)),
			LayoutOrder = 8,
			onActivate = function()
				ctx.close()
				C.UI:open("Clipboard", { tab = "report", evidence = data.id })
			end,
			Parent = row,
		})
	end
	local close = Components.button({
		Name = "Guardar",
		text = "Guardar",
		style = if dark then "crt" else "plate",
		sound = "ui_papel",
		Size = UDim2.fromOffset(136, Components.tap(42)),
		LayoutOrder = 9,
		onActivate = ctx.close,
		Parent = row,
	})
	if data.new and not dark then
		-- carimbo de entrada: só na primeira leitura
		local stamp = Components.stamp({
			text = "Recolhido",
			sub = "Curadoria · 1997",
			size = 20,
			Rotation = 8,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -22, 0, 20),
			ZIndex = 9,
			Parent = frame,
		})
		Components.slam(stamp, Theme.Time.slide)
	end
	return {
		focus = close,
		render = view.render,
		action = function(name: string): boolean?
			if name == "Clipboard" and C.State:inExpedition() then
				ctx.close()
				C.UI:open("Clipboard", { tab = "report", evidence = data.id })
				return true
			end
			return false
		end,
	}
end

return Reader
