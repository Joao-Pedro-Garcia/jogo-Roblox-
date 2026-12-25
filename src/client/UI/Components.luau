--!strict
--[[
	Components — peças de papelaria que montam todas as telas. Cada função devolve uma instância (sem Parent, a não ser que
	`props.Parent` venha junto). Qualquer propriedade da instância pode vir em `props`.

	CRIAR        create(class, props?, children?)
	ESCALA       scale(frame) -> UIScale          root(screenGui) -> Frame em pontos de projeto (já com scale)
	             viewport() -> { px, size, scale, compact }    Resized (sinal)    fit(frame, w, h) mantém o painel dentro da tela
	             tap(h) -> altura que garante alvo de toque de 44 px reais
	PAPEL        paper { kind, holes, clip, tape, stain, fold, sheets, padding } -> moldura, conteúdo
	             panel(host, { width, height, ...paper }) -> folha centralizada que cabe na tela    closeButton(folha, fn)
	             kind: "form" | "memo" | "lined" | "kraft" | "photo" | "receipt" | "crt"
	TEXTO        text { style, size, color, align, valign, auto }   style: type|title|sign|hand|terminal|label|dymo
	             heading(texto, props?)   rule(props?)
	FORMULÁRIO   field { label, value, style, lines }  setField(campo, valor)    checkbox { checked, text }
	ETIQUETAS    stamp { text, color, size, Rotation } -> usar slam(carimbo) para bater    dymo { text, color, size }
	CONTROLES    button { text, style, icon, onActivate, small } ; setText, setEnabled, setSelected
	             style: "paper" | "plate" (placa verde) | "stamp" (vermelho) | "crt" | "dymo" | "tab"
	             tabs { items = {{ id, label }}, selected, onSelect } ; selectTab(barra, id)
	             list { padding, horizontal } -> ScrollingFrame com AutomaticCanvasSize
	MOVIMENTO    typewriter(label, texto?, porSegundo?) -> cancelar    tween(inst, tempo, props)    slideIn(frame)
	CONTROLE     focus(botao)  seleciona para o direcional (só se o aparelho atual for controle)
]]
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Signal = require(ReplicatedStorage:WaitForChild("Shared").Util.Signal)
local Registry = require(script.Parent.Parent.Registry)
local Theme = require(script.Parent.Theme)

local Color, Font, Text, Space, Line = Theme.Color, Theme.Font, Theme.Text, Theme.Space, Theme.Line

export type Props = { [string]: any }
export type Viewport = { px: Vector2, size: Vector2, scale: number, compact: boolean }

local Components = {}
Components.Resized = Signal.new() :: Signal.Signal<Viewport>

-- ===== criação =====
function Components.create(class: string, props: Props?, children: { Instance }?): any
	local instance = Instance.new(class :: any) :: any
	local parent: Instance? = nil
	if instance:IsA("GuiObject") then
		instance.BorderSizePixel = 0
		if instance:IsA("GuiButton") then
			instance.AutoButtonColor = false
		end
	end
	for key, value in props or {} :: Props do
		if key == "Parent" then
			parent = value
		else
			instance[key] = value
		end
	end
	for _, child in (children or {}) :: { Instance } do
		child.Parent = instance
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end
local create = Components.create

-- Separa as opções nossas das propriedades da instância.
local function split(props: Props?, options: { string }): (Props, Props)
	local own: Props, rest: Props = {}, {}
	for key, value in props or {} :: Props do
		if table.find(options, key) then
			own[key] = value
		else
			rest[key] = value
		end
	end
	return own, rest
end

local function apply(instance: any, props: Props)
	local parent = props.Parent
	for key, value in props do
		if key ~= "Parent" then
			instance[key] = value
		end
	end
	if parent then
		instance.Parent = parent
	end
end

local function corner(radius: number): Instance
	return create("UICorner", { CornerRadius = UDim.new(0, radius) })
end
local function stroke(color: Color3, thickness: number, transparency: number?): Instance
	return create("UIStroke", {
		Color = color,
		Thickness = thickness,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Miter,
	})
end
Components.stroke = stroke

function Components.padding(all: number, x: number?): Instance
	local side = UDim.new(0, x or all)
	return create("UIPadding", { PaddingTop = UDim.new(0, all), PaddingBottom = UDim.new(0, all), PaddingLeft = side, PaddingRight = side })
end

function Components.layout(horizontal: boolean?, gap: number?, props: Props?): any
	local layout = create("UIListLayout", {
		FillDirection = if horizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical,
		Padding = UDim.new(0, gap or Space.s),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	apply(layout, props or {})
	return layout
end

-- Caixa invisível que cresce com o conteúdo.
function Components.stack(props: Props?): any
	local own, rest = split(props, { "gap", "horizontal", "layout" })
	local box = create("Frame", { BackgroundTransparency = 1 })
	if own.horizontal then
		box.AutomaticSize = Enum.AutomaticSize.XY
	else
		box.Size = UDim2.fromScale(1, 0)
		box.AutomaticSize = Enum.AutomaticSize.Y
	end
	Components.layout(own.horizontal, own.gap, own.layout).Parent = box
	apply(box, rest)
	return box
end

-- ===== escala =====
local function xAlign(name: string?): Enum.TextXAlignment
	return (Enum.TextXAlignment :: any)[name or "Left"]
end
local function yAlign(name: string): Enum.TextYAlignment
	return (Enum.TextYAlignment :: any)[name]
end
local current: Viewport = { px = Theme.Layout.reference, size = Theme.Layout.reference, scale = 1, compact = false }

local function measure(px: Vector2): Viewport
	local reference = Theme.Layout.reference
	local scale = math.min(px.X / reference.X, px.Y / reference.Y)
	scale = math.clamp(scale, Theme.Layout.minScale, Theme.Layout.maxScale)
	local size = px / scale
	return {
		px = px,
		size = size,
		scale = scale,
		compact = size.Y < Theme.Layout.compactHeight or size.X < Theme.Layout.compactWidth,
	}
end
Components.measure = measure

local watching = false
local function watch()
	if watching then
		return
	end
	watching = true
	local connection: RBXScriptConnection? = nil
	local function update()
		local camera = Workspace.CurrentCamera
		if camera and camera.ViewportSize.X > 1 and camera.ViewportSize ~= current.px then
			current = measure(camera.ViewportSize)
			Components.Resized:Fire(current)
		end
	end
	local function bind()
		if connection then
			connection:Disconnect()
		end
		local camera = Workspace.CurrentCamera
		if camera then
			connection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
		end
		update()
	end
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bind)
	bind()
end

function Components.viewport(): Viewport
	watch()
	return current
end

-- Ouve o redimensionamento enquanto `instance` existir.
function Components.onResize(instance: Instance, fn: (Viewport) -> ())
	watch()
	local connection = Components.Resized:Connect(fn)
	instance.Destroying:Once(function()
		connection:Disconnect()
	end)
	fn(current)
end

function Components.scale(target: GuiObject): UIScale
	local scale = create("UIScale", { Parent = target }) :: UIScale
	Components.onResize(target, function(viewport)
		scale.Scale = viewport.scale
	end)
	return scale
end

-- Moldura que ocupa a área segura inteira do ScreenGui, medida em pontos de projeto.
function Components.root(gui: Instance, name: string?): Frame
	local frame = create("Frame", { Name = name or "Raiz", BackgroundTransparency = 1 }) :: Frame
	Components.scale(frame)
	Components.onResize(frame, function(viewport)
		-- UIScale encolhe a moldura junto; compensa para continuar cobrindo a tela
		frame.Size = UDim2.fromScale(1 / viewport.scale, 1 / viewport.scale)
	end)
	frame.Parent = gui
	return frame
end

-- Espaço útil para um painel, em pontos de projeto, descontando entalhe do aparelho e o botão do Roblox no celular.
function Components.room(): Vector2
	local viewport = Components.viewport()
	local topLeft, bottomRight = Vector2.zero, Vector2.zero
	pcall(function()
		local safe = (GuiService :: any):GetInsetArea(Enum.ScreenInsets.DeviceSafeInsets) :: Rect
		topLeft, bottomRight = safe.Min, viewport.px - safe.Max
	end)
	local inset = (topLeft + bottomRight) / viewport.scale
	inset = Vector2.new(math.clamp(inset.X, 0, viewport.size.X * 0.25), math.clamp(inset.Y, 0, viewport.size.Y * 0.25))
	local side = if viewport.compact then Theme.Layout.sideMargin else Space.xl
	local edge = if viewport.compact then Theme.Layout.edgeMargin else Space.l
	return viewport.size - inset - Vector2.new(side * 2, edge * 2)
end

function Components.fit(frame: GuiObject, width: number, height: number)
	Components.onResize(frame, function()
		local room = Components.room()
		frame.Size = UDim2.fromOffset(math.floor(math.min(width, room.X)), math.floor(math.min(height, room.Y)))
	end)
end

function Components.tap(height: number): number
	return math.max(height, math.ceil(Theme.Touch.target / Components.viewport().scale))
end

-- ===== movimento e som =====
function Components.tween(
	instance: Instance,
	seconds: number,
	goal: Props,
	style: Enum.EasingStyle?,
	direction: Enum.EasingDirection?
): Tween
	local tween =
		TweenService:Create(instance, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), goal)
	tween:Play()
	return tween
end

function Components.sound(name: string, options: Props?)
	-- a interface nasce antes do áudio; sem ele, segue muda
	local audio = Registry.Audio :: any
	if audio and audio.play then
		pcall(audio.play, audio, name, nil, options)
	end
end

function Components.reducedMotion(): boolean
	local ok, value = pcall(function()
		return (GuiService :: any).ReducedMotionEnabled
	end)
	return ok and value == true
end

-- Papel empurrado para cima da mesa: entra por baixo e assenta.
function Components.slideIn(frame: GuiObject, from: UDim2?)
	local target = frame.Position
	if Components.reducedMotion() then
		return
	end
	frame.Position = target + (from or UDim2.fromScale(0, 1))
	Components.tween(frame, Theme.Time.slide, { Position = target }, Enum.EasingStyle.Quint)
end

function Components.typewriter(label: any, text: string?, perSecond: number?): () -> ()
	if text then
		label.Text = text
	end
	local target = label
	local total = utf8.len(target.Text) or #target.Text
	target.MaxVisibleGraphemes = 0
	local thread = task.spawn(function()
		local rate = perSecond or 34
		local shown = 0
		while shown < total do
			shown = math.min(total, shown + math.max(1, math.floor(rate / 20)))
			target.MaxVisibleGraphemes = shown
			if shown % 3 == 0 then
				Components.sound("ui_tecla", { volume = 0.25, speed = 0.94 + (shown % 5) * 0.03 })
			end
			task.wait(math.max(1 / 20, 1 / rate))
		end
		target.MaxVisibleGraphemes = -1
	end)
	return function()
		if coroutine.status(thread) ~= "dead" then
			task.cancel(thread)
		end
		target.MaxVisibleGraphemes = -1
	end
end

-- ===== texto =====
local FONT_OF: { [string]: Enum.Font } = Theme.Font

function Components.text(props: Props?): any
	local own, rest = split(props, { "style", "size", "color", "align", "valign", "auto", "text" })
	local label = create("TextLabel", {
		BackgroundTransparency = 1,
		Font = FONT_OF[own.style or "type"],
		TextSize = own.size or Text.body,
		TextColor3 = own.color or Color.ink,
		TextXAlignment = xAlign(own.align),
		TextYAlignment = yAlign(own.valign or if own.auto == false then "Center" else "Top"),
		TextWrapped = true,
		Text = own.text or "",
	})
	if own.auto ~= false then
		label.Size = UDim2.fromScale(1, 0)
		label.AutomaticSize = Enum.AutomaticSize.Y
	end
	apply(label, rest)
	return label
end
local text = Components.text

function Components.heading(value: string, props: Props?): any
	local label = text({ style = "title", size = Text.title, text = value })
	local own, rest = split(props, { "size", "color", "align" })
	if own.size then
		label.TextSize = own.size
	end
	if own.color then
		label.TextColor3 = own.color
	end
	if own.align then
		label.TextXAlignment = xAlign(own.align)
	end
	apply(label, rest)
	return label
end

function Components.rule(props: Props?): any
	local own, rest = split(props, { "color", "thickness", "double" })
	local thickness = own.thickness or Line.rule
	local rule = create("Frame", {
		Name = "Fio",
		BackgroundColor3 = own.color or Color.ink,
		Size = UDim2.new(1, 0, 0, thickness),
	})
	if own.double then
		rule.BackgroundTransparency = 1
		rule.Size = UDim2.new(1, 0, 0, thickness * 4)
		for _, y in { 0, 1 } do
			create("Frame", {
				BackgroundColor3 = own.color or Color.ink,
				AnchorPoint = Vector2.new(0, y),
				Position = UDim2.fromScale(0, y),
				Size = UDim2.new(1, 0, 0, if y == 0 then thickness * 1.6 else thickness * 0.8),
				Parent = rule,
			})
		end
	end
	apply(rule, rest)
	return rule
end

-- ===== papel =====
local PAPER_COLOR: { [string]: Color3 } = {
	form = Color.paper,
	memo = Color.paperLight,
	lined = Color.paperLight,
	kraft = Color.kraft,
	photo = Color.paperLight,
	receipt = Color.paperLight,
	crt = Color.crt,
}
local LINED_STEP = 30

local function noise(alpha: number, tile: number): Instance
	return create("ImageLabel", {
		Name = "Grao",
		BackgroundTransparency = 1,
		Image = Theme.Texture.noise,
		ImageColor3 = Color.inkSoft,
		ImageTransparency = alpha,
		ScaleType = Enum.ScaleType.Tile,
		TileSize = UDim2.fromOffset(tile, tile),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
	})
end

local function binderClip(): Instance
	-- prendedor "jacaré" da prancheta: chapa, mola e dois rebites
	return create("Frame", {
		Name = "Prendedor",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 2),
		Size = UDim2.fromOffset(170, 34),
		BackgroundColor3 = Color.metal,
		ZIndex = 8,
	}, {
		corner(5),
		stroke(Color.shadow, 1, 0.4),
		create("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(232, 232, 226)),
				ColorSequenceKeypoint.new(0.45, Color3.fromRGB(150, 150, 146)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(96, 96, 92)),
			}),
		}),
		create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.12, 0.5),
			Size = UDim2.fromOffset(9, 9),
			BackgroundColor3 = Color.inkSoft,
		}, { corner(5) }),
		create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.88, 0.5),
			Size = UDim2.fromOffset(9, 9),
			BackgroundColor3 = Color.inkSoft,
		}, { corner(5) }),
	})
end

local function paperClip(): Instance
	local function loop(width: number, height: number, x: number, y: number): Instance
		return create("Frame", {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(width, height),
		}, { corner(width / 2), stroke(Color3.fromRGB(112, 114, 112), 2.4) })
	end
	return create("Frame", {
		Name = "Clipe",
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 34, 0, -16),
		Size = UDim2.fromOffset(18, 62),
		Rotation = -4,
		ZIndex = 8,
	}, { loop(18, 60, 0, 0), loop(11, 42, 3.5, 11) })
end

local function tapeStrip(x: number, rotation: number): Instance
	return create("Frame", {
		Name = "FitaAdesiva",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x, 0),
		Size = UDim2.fromOffset(96, 26),
		Rotation = rotation,
		BackgroundColor3 = Color.tape,
		BackgroundTransparency = 0.28,
		ZIndex = 8,
	}, {
		create("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.35),
				NumberSequenceKeypoint.new(0.06, 0),
				NumberSequenceKeypoint.new(0.94, 0),
				NumberSequenceKeypoint.new(1, 0.35),
			}),
		}),
	})
end

local function coffeeRing(position: UDim2, diameter: number): Instance
	return create("Frame", {
		Name = "ManchaDeCafe",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = position,
		Size = UDim2.fromOffset(diameter, diameter),
		BackgroundColor3 = Color.coffee,
		BackgroundTransparency = 0.965,
		ZIndex = 3,
	}, {
		create("UICorner", { CornerRadius = UDim.new(1, 0) }),
		create("UIStroke", { Color = Color.coffee, Thickness = 4, Transparency = 0.84 }, {
			create("UIGradient", {
				Rotation = 38,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.1),
					NumberSequenceKeypoint.new(0.5, 0.75),
					NumberSequenceKeypoint.new(1, 0.3),
				}),
			}),
		}),
	})
end

--[[ Folha com sombra, grão e acessórios. Devolve a moldura (posicione e gire) e o conteúdo (já com margens).
	 Atenção: o Roblox não recorta conteúdo dentro de algo girado; folha com `list` dentro deve ficar com Rotation = 0. ]]
function Components.paper(props: Props?): (any, any)
	local own, rest = split(props, { "kind", "holes", "clip", "binder", "tape", "stain", "fold", "sheets", "padding", "paddingX", "color" })
	local kind = own.kind or "form"
	local crt = kind == "crt"
	local base: Color3 = own.color or PAPER_COLOR[kind] or Color.paper
	local frame = create("Frame", { Name = "Papel", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })

	for index, offset in { 5, 12 } do
		create("Frame", {
			Name = "Sombra",
			BackgroundColor3 = Color.shadow,
			BackgroundTransparency = if index == 1 then 0.62 else 0.84,
			Position = UDim2.fromOffset(offset * 0.6, offset),
			Size = UDim2.fromScale(1, 1),
			ZIndex = 0,
			Parent = frame,
		}, { corner(if crt then 16 else 3) })
	end
	-- folhas de baixo, tortas, aparecendo nas beiradas
	for index = 1, own.sheets or 0 do
		create("Frame", {
			Name = "FolhaDeBaixo",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 3 * index, 0.5, 2 * index),
			Size = UDim2.fromScale(1, 1),
			Rotation = if index % 2 == 1 then 0.9 else -0.7,
			BackgroundColor3 = base:Lerp(Color.inkSoft, 0.12 * index),
			ZIndex = 1,
			Parent = frame,
		}, { stroke(Color.inkSoft, 1, 0.75) })
	end

	local sheet = create("Frame", {
		Name = "Folha",
		BackgroundColor3 = Color.white,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Parent = frame,
	}, {
		corner(if crt then 14 else 2),
		if crt then stroke(Color.crtEdge, 9) else stroke(Color.inkSoft, 1, 0.55),
		create("UIGradient", {
			Rotation = if crt then 90 else 72,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, base:Lerp(Color.white, if crt then 0.02 else 0.18)),
				ColorSequenceKeypoint.new(0.55, base),
				ColorSequenceKeypoint.new(1, base:Lerp(if crt then Color.black else Color.coffee, if crt then 0.4 else 0.16)),
			}),
		}),
		noise(if crt then 0.95 else 0.9, 220),
	})
	if crt then
		create("ImageLabel", {
			Name = "Brilho",
			BackgroundTransparency = 1,
			Image = Theme.Texture.glow,
			ImageColor3 = Color.amber,
			ImageTransparency = 0.9,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 2,
			Parent = sheet,
		})
		create("Frame", {
			Name = "Varredura",
			BackgroundColor3 = Color.amber,
			BackgroundTransparency = 0.95,
			Position = UDim2.fromScale(0, 0.3),
			Size = UDim2.fromScale(1, 0.12),
			ZIndex = 3,
			Parent = sheet,
		})
	else
		-- beiradas amareladas
		local function edge(size: number, y: number, rotation: number)
			create("Frame", {
				Name = "Amarelado",
				BackgroundColor3 = Color.coffee,
				Position = UDim2.fromScale(0, y),
				Size = UDim2.fromScale(1, size),
				ZIndex = 2,
				Parent = sheet,
			}, {
				create("UIGradient", { Rotation = rotation, Transparency = NumberSequence.new(0.87, 1) }),
			})
		end
		edge(0.09, 0, 90)
		edge(0.12, 0.88, 270)
	end
	if own.fold then
		create("Frame", {
			Name = "Dobra",
			BackgroundColor3 = Color.inkSoft,
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.new(1, 0, 0, 10),
			ZIndex = 2,
			Parent = sheet,
		}, {
			create("UIGradient", {
				Rotation = 90,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.48, 0.82),
					NumberSequenceKeypoint.new(0.52, 1),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		})
	end
	if own.stain then
		coffeeRing(if typeof(own.stain) == "UDim2" then own.stain else UDim2.new(1, -90, 1, -70), 118).Parent = sheet
	end
	if own.holes then
		for _, y in { 0.2, 0.8 } do
			create("Frame", {
				Name = "Furo",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0, 17, y, 0),
				Size = UDim2.fromOffset(15, 15),
				BackgroundColor3 = Color.shadow,
				BackgroundTransparency = 0.12,
				ZIndex = 4,
				Parent = sheet,
			}, { create("UICorner", { CornerRadius = UDim.new(1, 0) }), stroke(base:Lerp(Color.ink, 0.35), 1) })
		end
	end
	if own.clip then
		paperClip().Parent = frame
	end
	if own.binder then
		binderClip().Parent = frame
	end
	if own.tape then
		tapeStrip(0.16, -7).Parent = frame
		tapeStrip(0.84, 5).Parent = frame
	end

	local margin = own.padding or Space.l
	local content = create("Frame", {
		Name = "Conteudo",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 5,
		Parent = frame,
	}, {
		create("UIPadding", {
			PaddingTop = UDim.new(0, margin),
			PaddingBottom = UDim.new(0, margin),
			PaddingLeft = UDim.new(0, (own.paddingX or margin) + (if own.holes then 16 else 0)),
			PaddingRight = UDim.new(0, own.paddingX or margin),
		}),
	})
	apply(frame, rest)
	return frame, content
end

-- Folha centralizada na mesa, que nunca passa da tela. `width`/`height` são o tamanho ideal; o resto vai para `paper`.
function Components.panel(host: Instance, props: Props): (any, any)
	local own, rest = split(props, { "width", "height" })
	local frame, content = Components.paper(rest)
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	Components.fit(frame, own.width or 640, own.height or 520)
	frame.Parent = host
	return frame, content
end

-- Botão "Fechar" no canto da folha, com a tecla do aparelho em uso.
function Components.closeButton(frame: Instance, onClose: () -> ()): any
	local input = Registry.Input :: any
	local key = if input and input.device ~= "touch" then input:label("Back") else nil
	local size = Components.tap(38)
	return Components.button({
		Name = "Fechar",
		text = "Fechar",
		style = "stamp",
		size = Text.small,
		hint = key,
		sound = "ui_papel",
		onActivate = onClose,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 8),
		Size = UDim2.fromOffset(if key then 124 else 92, size),
		ZIndex = 9,
		Parent = frame,
	})
end

-- Pauta de caderno atrás de um texto manuscrito.
function Components.ruled(height: number, step: number?): any
	local gap = step or LINED_STEP
	local box = create("Frame", { Name = "Pauta", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 0 })
	for y = gap, height, gap do
		create("Frame", {
			BackgroundColor3 = Color.pen,
			BackgroundTransparency = 0.82,
			Position = UDim2.fromOffset(0, y),
			Size = UDim2.new(1, 0, 0, 1),
			Parent = box,
		})
	end
	return box
end

-- ===== formulário =====
function Components.field(props: Props?): any
	local own, rest = split(props, { "label", "value", "style", "lines", "color", "size" })
	local box = create("Frame", {
		Name = "Campo",
		BackgroundColor3 = Color.paperLight,
		BackgroundTransparency = 0.55,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}, {
		stroke(Color.line, 1),
		create("UIPadding", {
			PaddingTop = UDim.new(0, 5),
			PaddingBottom = UDim.new(0, 6),
			PaddingLeft = UDim.new(0, 9),
			PaddingRight = UDim.new(0, 9),
		}),
		Components.layout(false, 1),
		text({
			Name = "Rotulo",
			style = "label",
			size = Text.micro,
			color = Color.inkSoft,
			text = own.label or "",
			LayoutOrder = 1,
		}),
		text({
			Name = "Valor",
			style = own.style or "type",
			size = own.size or Text.body,
			color = own.color or Color.ink,
			text = own.value or "",
			LayoutOrder = 2,
		}),
	})
	if own.lines and own.lines > 1 then
		create("UISizeConstraint", { MinSize = Vector2.new(0, 24 + own.lines * 22), Parent = box })
	end
	apply(box, rest)
	return box
end

function Components.setField(field: any, value: string, color: Color3?)
	local label = field:FindFirstChild("Valor") :: TextLabel?
	if label then
		label.Text = value
		if color then
			label.TextColor3 = color
		end
	end
end

function Components.checkbox(props: Props?): any
	local own, rest = split(props, { "checked", "text", "size", "color" })
	local size = own.size or Text.body
	local row = create("Frame", {
		Name = "Quadricula",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}, {
		create("Frame", {
			Name = "Caixa",
			BackgroundColor3 = Color.paperLight,
			Position = UDim2.fromOffset(1, 1),
			Size = UDim2.fromOffset(size, size),
		}, {
			stroke(Color.ink, 1.5),
			-- o X à caneta vaza a quadrícula, como numa ficha preenchida com pressa
			text({
				Name = "X",
				style = "hand",
				auto = false,
				align = "Center",
				size = size * 1.7,
				color = Color.pen,
				text = "X",
				Visible = own.checked == true,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.54, 0.44),
				Size = UDim2.fromOffset(size * 2, size * 2),
			}),
		}),
		text({
			Name = "Texto",
			size = size,
			color = own.color,
			text = own.text or "",
			Position = UDim2.fromOffset(size + 10, 0),
			Size = UDim2.new(1, -(size + 10), 0, 0),
		}),
	})
	apply(row, rest)
	return row
end

-- ===== etiquetas =====
local ACCENTS: { [string]: string } = {
	["á"] = "Á",
	["à"] = "À",
	["â"] = "Â",
	["ã"] = "Ã",
	["é"] = "É",
	["ê"] = "Ê",
	["í"] = "Í",
	["ó"] = "Ó",
	["ô"] = "Ô",
	["õ"] = "Õ",
	["ú"] = "Ú",
	["ü"] = "Ü",
	["ç"] = "Ç",
}
-- string.upper ignora acentos; aqui eles também sobem.
function Components.upper(value: string): string
	return (string.gsub(string.upper(value), utf8.charpattern, ACCENTS))
end

function Components.stamp(props: Props?): any
	local own, rest = split(props, { "text", "color", "size", "sub" })
	local color = own.color or Color.stamp
	local size = own.size or Text.title
	local frame = create("Frame", {
		Name = "Carimbo",
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.XY,
		Rotation = -7,
	}, {
		stroke(color, math.max(2, size * 0.12), 0.18),
		corner(4),
		Components.padding(size * 0.22, size * 0.5),
		Components.layout(false, 0, { HorizontalAlignment = Enum.HorizontalAlignment.Center }),
		create("TextLabel", {
			Name = "Texto",
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.XY,
			Font = Font.title,
			TextSize = size,
			TextColor3 = color,
			TextTransparency = 0.14,
			Text = Components.upper(own.text or ""),
			LayoutOrder = 1,
		}, {
			-- tinta falhada: o carimbo nunca pega por igual
			create("UIGradient", {
				Rotation = 24,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.05),
					NumberSequenceKeypoint.new(0.38, 0),
					NumberSequenceKeypoint.new(0.52, 0.42),
					NumberSequenceKeypoint.new(0.6, 0.06),
					NumberSequenceKeypoint.new(1, 0.28),
				}),
			}),
		}),
	})
	if own.sub then
		create("TextLabel", {
			Name = "Linha",
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.XY,
			Font = Font.type,
			TextSize = math.max(Text.micro, size * 0.42),
			TextColor3 = color,
			TextTransparency = 0.2,
			Text = own.sub,
			LayoutOrder = 2,
			Parent = frame,
		})
	end
	apply(frame, rest)
	return frame
end

function Components.slam(stamp: GuiObject, delay: number?)
	local scale = stamp:FindFirstChildOfClass("UIScale") or create("UIScale", { Parent = stamp })
	stamp.Visible = false
	task.delay(delay or 0, function()
		if not stamp.Parent then
			return
		end
		stamp.Visible = true
		if not Components.reducedMotion() then
			scale.Scale = 2.1
			Components.tween(scale, 0.13, { Scale = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			task.wait(0.11)
		end
		Components.sound("ui_carimbo")
	end)
end

-- Fita Dymo: plástico colorido com letras brancas em relevo.
function Components.dymo(props: Props?): any
	local own, rest = split(props, { "text", "color", "size" })
	local size = own.size or Text.body
	local frame = create("Frame", {
		Name = "Dymo",
		BackgroundColor3 = own.color or Color.dymo,
		AutomaticSize = Enum.AutomaticSize.XY,
	}, {
		corner(2),
		stroke(Color.black, 1, 0.5),
		create("UIPadding", {
			PaddingTop = UDim.new(0, size * 0.22),
			PaddingBottom = UDim.new(0, size * 0.22),
			PaddingLeft = UDim.new(0, size * 0.6),
			PaddingRight = UDim.new(0, size * 0.6),
		}),
		create("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
				ColorSequenceKeypoint.new(0.16, Color3.fromRGB(196, 196, 196)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(150, 150, 150)),
			}),
		}),
		create("TextLabel", {
			Name = "Texto",
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.XY,
			Font = Font.dymo,
			TextSize = size,
			TextColor3 = Color.dymoText,
			TextStrokeColor3 = Color.white,
			TextStrokeTransparency = 0.86,
			Text = Components.upper(own.text or ""),
		}),
	})
	apply(frame, rest)
	return frame
end

function Components.setDymo(dymo: any, value: string, color: Color3?)
	local label = dymo:FindFirstChild("Texto") :: TextLabel?
	if label then
		label.Text = Components.upper(value)
	end
	if color then
		dymo.BackgroundColor3 = color
	end
end

-- ===== botões =====
type Look = {
	fill: Color3,
	fillAlpha: number,
	ink: Color3,
	edge: Color3,
	edgeAlpha: number,
	font: string,
	radius: number,
	hover: Color3,
	hoverAlpha: number,
	chosen: Color3,
	chosenInk: Color3,
	upper: boolean,
}
local function look(
	fill: Color3,
	fillAlpha: number,
	ink: Color3,
	edge: Color3,
	font: string,
	hover: Color3,
	hoverAlpha: number,
	chosen: Color3,
	chosenInk: Color3,
	upper: boolean,
	radius: number?,
	edgeAlpha: number?
): Look
	return {
		fill = fill,
		fillAlpha = fillAlpha,
		ink = ink,
		edge = edge,
		edgeAlpha = edgeAlpha or 0,
		font = font,
		radius = radius or 2,
		hover = hover,
		hoverAlpha = hoverAlpha,
		chosen = chosen,
		chosenInk = chosenInk,
		upper = upper,
	}
end
local LOOKS: { [string]: Look } = {
	paper = look(Color.paperLight, 0.35, Color.ink, Color.ink, "type", Color.white, 0, Color.marker, Color.ink, false),
	plate = look(
		Color.green,
		0,
		Color.paperLight,
		Color.greenDark,
		"title",
		Color.green:Lerp(Color.white, 0.14),
		0,
		Color.greenDark,
		Color.marker,
		true,
		4
	),
	stamp = look(Color.stamp, 1, Color.stamp, Color.stamp, "title", Color.stamp, 0.86, Color.stamp, Color.paperLight, true, 3),
	crt = look(Color.crt, 0.2, Color.amber, Color.amberDim, "terminal", Color.amberDim, 0.45, Color.amber, Color.crt, true, 0),
	dymo = look(Color.dymo, 0, Color.dymoText, Color.black, "dymo", Color.dymoBlue, 0, Color.dymoRed, Color.dymoText, true),
	tab = look(
		Color.kraft,
		0,
		Color.ink,
		Color.kraftDark,
		"title",
		Color.kraft:Lerp(Color.white, 0.2),
		0,
		Color.paper,
		Color.ink,
		true,
		6,
		0.3
	),
}

local ring: GuiObject? = nil
-- Marca de seleção do controle: moldura âmbar em volta do alvo, igual em todas as telas.
local function selectionRing(): GuiObject
	if not ring then
		ring = create("Frame", {
			Name = "Selecao",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(-4, -4),
			Size = UDim2.new(1, 8, 1, 8),
		}, { corner(3), stroke(Color.amber, 3) })
	end
	return ring :: GuiObject
end

local refreshers: { [Instance]: () -> () } = setmetatable({}, { __mode = "k" }) :: any

function Components.button(props: Props?): any
	local own, rest = split(props, { "text", "style", "hint", "onActivate", "size", "align", "sound", "wrap" })
	local style = LOOKS[own.style or "paper"] or LOOKS.paper
	local textSize = own.size or Text.body
	local button = create("TextButton", {
		Name = "Botao",
		BackgroundTransparency = 1,
		Text = "",
		Selectable = true,
		SelectionImageObject = selectionRing(),
		Size = UDim2.new(1, 0, 0, Components.tap(textSize + 24)),
	})
	local border = stroke(style.edge, Line.rule, style.edgeAlpha) :: UIStroke
	local face = create("Frame", {
		Name = "Face",
		BackgroundColor3 = style.fill,
		BackgroundTransparency = style.fillAlpha,
		Size = UDim2.fromScale(1, 1),
		Parent = button,
	}, { corner(style.radius), border })
	local label = create("TextLabel", {
		Name = "Rotulo",
		BackgroundTransparency = 1,
		Font = FONT_OF[style.font],
		TextSize = textSize,
		TextColor3 = style.ink,
		TextWrapped = own.wrap ~= false,
		TextXAlignment = xAlign(own.align or "Center"),
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -20, 1, 0),
		Text = if style.upper then Components.upper(own.text or "") else own.text or "",
		Parent = face,
	})
	if own.hint then
		-- tecla correspondente, no canto, para quem joga de teclado ou controle
		label.Size = UDim2.new(1, -62, 1, 0)
		create("TextLabel", {
			Name = "Tecla",
			BackgroundTransparency = 1,
			Font = Font.terminal,
			TextSize = Text.micro + 1,
			TextColor3 = style.ink,
			TextTransparency = 0.25,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 0),
			Size = UDim2.fromOffset(46, 18),
			TextXAlignment = Enum.TextXAlignment.Right,
			Text = own.hint,
			Parent = face,
		})
	end

	local hover, pressed, focused = false, false, false
	local function refresh()
		local disabled = button:GetAttribute("Disabled") == true
		local chosen = button:GetAttribute("Selected") == true
		local lit = (hover or focused) and not disabled
		face.BackgroundColor3 = if chosen then style.chosen elseif lit then style.hover else style.fill
		face.BackgroundTransparency = if chosen then 0 elseif lit then style.hoverAlpha else style.fillAlpha
		label.TextColor3 = if chosen then style.chosenInk else style.ink
		label.TextTransparency = if disabled then 0.55 else 0
		border.Transparency = if disabled then 0.7 else style.edgeAlpha
		border.Thickness = if lit then Line.frame else Line.rule
		face.Position = if pressed and not disabled then UDim2.fromOffset(1, 3) else UDim2.new()
		button.Active = not disabled
	end
	refreshers[button] = refresh
	button.MouseEnter:Connect(function()
		hover = true
		refresh()
	end)
	button.MouseLeave:Connect(function()
		hover, pressed = false, false
		refresh()
	end)
	button.SelectionGained:Connect(function()
		focused = true
		refresh()
	end)
	button.SelectionLost:Connect(function()
		focused, pressed = false, false
		refresh()
	end)
	button.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch or input.KeyCode == Enum.KeyCode.ButtonA then
			pressed = true
			refresh()
		end
	end)
	button.InputEnded:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.Touch then
			hover = false -- o dedo saiu da tela: não existe "passar por cima"
		end
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch or input.KeyCode == Enum.KeyCode.ButtonA then
			pressed = false
			refresh()
		end
	end)
	button:GetAttributeChangedSignal("Disabled"):Connect(refresh)
	button:GetAttributeChangedSignal("Selected"):Connect(refresh)
	button.Activated:Connect(function()
		if button:GetAttribute("Disabled") then
			Components.sound("ui_nega")
			return
		end
		Components.sound(own.sound or "ui_toque")
		if own.onActivate then
			own.onActivate(button)
		end
	end)
	apply(button, rest)
	refresh()
	return button
end

function Components.setText(button: any, value: string)
	local label = button:FindFirstChild("Rotulo", true) :: TextLabel?
	if label then
		local upper = label.Font == Font.title or label.Font == Font.terminal
		label.Text = if upper then Components.upper(value) else value
	end
end
function Components.setEnabled(button: Instance, enabled: boolean)
	button:SetAttribute("Disabled", not enabled)
	local refresh = refreshers[button]
	if refresh then
		refresh()
	end
end
function Components.setSelected(button: Instance, selected: boolean)
	button:SetAttribute("Selected", selected)
	local refresh = refreshers[button]
	if refresh then
		refresh()
	end
end

-- Orelhas de pasta suspensa. A aba escolhida tem a cor do papel e "encosta" nele.
function Components.tabs(props: Props?): any
	local own, rest = split(props, { "items", "selected", "onSelect", "width", "size" })
	local height = Components.tap(40)
	local bar = create("Frame", { Name = "Abas", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, height) })
	Components.layout(true, 4, { VerticalAlignment = Enum.VerticalAlignment.Bottom }).Parent = bar
	local items = own.items or {} :: any
	for index, item in items :: { { id: string, label: string } } do
		local tab = Components.button({
			Name = "Aba_" .. item.id,
			text = item.label,
			style = "tab",
			size = own.size or Text.body,
			sound = "ui_papel",
			LayoutOrder = index,
			Size = if own.width then UDim2.fromOffset(own.width, height) else UDim2.new(1 / #items, -4, 0, height),
			onActivate = function()
				Components.selectTab(bar, item.id)
				if own.onSelect then
					own.onSelect(item.id)
				end
			end,
		})
		tab.Parent = bar
	end
	Components.selectTab(bar, own.selected or (items[1] and items[1].id) or "")
	apply(bar, rest)
	return bar
end
function Components.selectTab(bar: Instance, id: string)
	bar:SetAttribute("Selected", id)
	for _, child in bar:GetChildren() do
		if child:IsA("TextButton") then
			Components.setSelected(child, child.Name == "Aba_" .. id)
		end
	end
end

function Components.list(props: Props?): any
	local own, rest = split(props, { "gap", "padding", "horizontal", "color" })
	local horizontal = own.horizontal == true
	local list = create("ScrollingFrame", {
		Name = "Lista",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = if horizontal then Enum.AutomaticSize.X else Enum.AutomaticSize.Y,
		ScrollingDirection = if horizontal then Enum.ScrollingDirection.X else Enum.ScrollingDirection.Y,
		ScrollBarThickness = 7,
		ScrollBarImageColor3 = own.color or Color.inkSoft,
		ScrollBarImageTransparency = 0.25,
		VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
		ElasticBehavior = Enum.ElasticBehavior.WhenScrollable,
		Selectable = false,
	})
	local margin = own.padding or Space.xs
	Components.padding(margin).Parent = list
	local layout = Components.layout(horizontal, own.gap or Space.s)
	layout.Parent = list
	-- AutomaticCanvasSize já mediu errado sob UIScale em versões do cliente; o mínimo calculado aqui garante o fim da lista.
	local function resize()
		local scale = Components.viewport().scale
		local content = layout.AbsoluteContentSize / scale
		if horizontal then
			list.CanvasSize = UDim2.fromOffset(math.ceil(content.X) + margin * 2, 0)
		else
			list.CanvasSize = UDim2.fromOffset(0, math.ceil(content.Y) + margin * 2)
		end
	end
	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(resize)
	resize()
	apply(list, rest)
	return list
end

function Components.clear(container: Instance)
	for _, child in container:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

function Components.focus(target: GuiObject?)
	local input = Registry.Input :: any
	if target and input and input.device == "gamepad" then
		GuiService.SelectedObject = target
	end
end

return Components
