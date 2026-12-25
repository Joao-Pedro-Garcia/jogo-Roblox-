--!strict
--[[
	UI — gerenciador de telas, avisos, legendas e cortina.

	CONTRATO DE UMA TELA (Client/UI/Screens/<Nome>.luau devolve uma tabela):
	  kind       "modal" (padrão: entra na pilha, solta o mouse, uma por vez) | "overlay" (vive por cima do jogo, não captura entrada)
	  closable   Esc / B / Voltar / clique fora fecham (padrão true)
	  dim        escuridão do fundo, 0..1 (padrão 0.45)
	  transition "paper" (padrão, desliza de baixo) | "none"
	  sound      nome em Config.Sounds ao abrir (padrão "ui_papel"; "" = mudo)
	  layer      DisplayOrder (padrão Theme.Layer.screen)
	  build(host, data, ctx) -> handle?
	      host    Frame da área segura inteira, em pontos de projeto (Components.scale já aplicado)
	      ctx     { close(), trove, name }   tudo que for conexão/thread vai em ctx.trove (limpo ao fechar)
	      handle  { update(data)?, back() -> boolean?, focus: GuiObject?, render(dt)?, action(nome) -> boolean? }
	              update: reabrir a mesma tela só atualiza; sem update, ela é refeita
	              back: true = a própria tela tratou o "voltar"
	              action: "Radio"/"Clipboard"/"Menu" apertados com a tela aberta; true = tratado
	Abrir B por cima de A guarda A na pilha; fechar B devolve A.
]]
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Trove = require(Shared.Util.Trove)
local Client = script.Parent.Parent
local C = require(Client.Registry)
local Theme = require(Client.UI.Theme)
local Components = require(Client.UI.Components)
local SoundCaptions = require(Client.UI.SoundCaptions)

local create, Color = Components.create, Theme.Color
local player = Players.LocalPlayer

export type Handle = {
	update: ((data: any) -> ())?,
	back: (() -> boolean?)?,
	focus: GuiObject?,
	render: ((dt: number) -> ())?,
	action: ((name: string) -> boolean?)?,
}
export type Context = { close: () -> (), trove: Trove.Trove, name: string }
type Entry = {
	name: string,
	screen: any,
	data: any,
	gui: ScreenGui,
	host: Frame,
	trove: Trove.Trove,
	handle: Handle,
	closing: boolean,
}

local TOAST_SECONDS = { info = 3.6, good = 3.6, bad = 4.4, story = 6 }
local TOAST_LIMIT = 3
local CAPTION_LIMIT = 3
local CAPTION_MIN, CAPTION_PER_LETTER = 2.6, 0.055 -- tempo de leitura confortável
local RADIO_LOG = 12
local BACK_GUARD = 0.12 -- Esc e o menu do Roblox avisam juntos; conta como um toque só

-- Painel pedido pelo servidor (campo `ui`, ou o id da tarefa) -> tela
local TASK_SCREENS: { [string]: string } = {
	clock = "TaskClock",
	clocks = "TaskClock",
	relogios = "TaskClock",
	console = "TaskConsole",
	frequency = "TaskConsole",
	transmissao = "TaskConsole",
	inventory = "TaskInventory",
	inventario = "TaskInventory",
	item = "TaskInventory",
}

local UI: any = {
	radioLog = {} :: { { from: string, text: string, urgent: boolean, at: number } },
	_stack = {} :: { Entry },
	_overlays = {} :: { [string]: Entry },
	_toasts = {} :: { any },
	_captions = {} :: { any },
	_lastBack = 0,
	_playerGui = nil :: Instance?,
}

-- ===== camadas =====
local function layer(name: string, order: number, insets: Enum.ScreenInsets?): ScreenGui
	return create("ScreenGui", {
		Name = name,
		DisplayOrder = order,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ScreenInsets = insets or Enum.ScreenInsets.DeviceSafeInsets,
		Parent = UI._playerGui,
	}) :: ScreenGui
end

function UI:_layers()
	if self._playerGui then
		return
	end
	self._playerGui = player:WaitForChild("PlayerGui")

	local fadeGui = layer("Cortina", Theme.Layer.fade, Enum.ScreenInsets.None)
	self._curtain = create("Frame", {
		Name = "Pano",
		BackgroundColor3 = Color.black,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = fadeGui,
	})

	local toastRoot = Components.root(layer("Avisos", Theme.Layer.toast))
	self._toastBox = create("Frame", {
		Name = "Bilhetes",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 14),
		Size = UDim2.fromOffset(460, 10),
		Parent = toastRoot,
	}, { Components.layout(false, 10, { HorizontalAlignment = Enum.HorizontalAlignment.Center }) })

	local captionRoot = Components.root(layer("Legendas", Theme.Layer.caption))
	self._captionBox = create("Frame", {
		Name = "Falas",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(700, 10),
		Parent = captionRoot,
	}, {
		Components.layout(
			false,
			4,
			{ HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Bottom }
		),
	})
	Components.onResize(self._captionBox, function(viewport)
		-- acima da fita do item; no celular sobe mais e estreita para não cruzar com o polegar
		self._captionBox.Position = UDim2.new(0.5, 0, 1, if viewport.compact then -112 else -128)
		self._captionBox.Size = UDim2.fromOffset(math.min(700, viewport.size.X * 0.56), 10)
	end)
end

-- ===== pilha =====
local function screenModule(name: string): any
	local module = Client.UI.Screens:FindFirstChild(name)
	if not module then
		warn(`[UI] tela inexistente: {name}`)
		return nil
	end
	return require(module) :: any
end

function UI:_top(): Entry?
	return self._stack[#self._stack]
end

function UI:_refreshCapture()
	local open = #self._stack > 0
	if C.Input then
		C.Input:capture("ui", open)
	end
	if not open then
		GuiService.SelectedObject = nil
	end
end

function UI:_build(name: string, data: any, screen: any): Entry?
	local overlay = screen.kind == "overlay"
	local order = screen.layer or Theme.Layer.screen
	local gui = layer("Tela_" .. name, if overlay then order else order + #self._stack)
	local trove = Trove.new()
	trove:add(gui)
	local dim = screen.dim or 0.45
	if not overlay then
		-- pano de fundo do tamanho da tela inteira, mesmo além da área segura
		local back = create("TextButton", {
			Name = "Fundo",
			Text = "",
			Selectable = false,
			Modal = true,
			BackgroundColor3 = Color.shadow,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1.5, 1.5),
			Parent = gui,
		})
		Components.tween(back, Theme.Time.slide, { BackgroundTransparency = 1 - dim })
		if screen.closable ~= false then
			back.Activated:Connect(function()
				self:back()
			end)
		end
	end
	local host = Components.root(gui, "Mesa")
	local context: Context = {
		name = name,
		trove = trove,
		close = function()
			self:close(name)
		end,
	}
	local ok, result = xpcall(screen.build, debug.traceback, host, data, context)
	if not ok then
		trove:clean()
		warn(`[UI] {name}: {result}`)
		return nil
	end
	return {
		name = name,
		screen = screen,
		data = data,
		gui = gui,
		host = host,
		trove = trove,
		handle = (result or {}) :: Handle,
		closing = false,
	}
end

function UI:open(name: string, data: any?)
	self:_layers()
	local screen = screenModule(name)
	if not screen then
		return
	end
	local overlay = screen.kind == "overlay"
	local existing: Entry? = if overlay then self._overlays[name] else nil
	if not overlay then
		for _, entry in self._stack :: { Entry } do
			if entry.name == name then
				existing = entry
			end
		end
	end
	if existing then
		if existing.handle.update then
			existing.data = data
			existing.handle.update(data)
			return
		end
		self:_remove(existing, true)
	end

	local entry = self:_build(name, data, screen)
	if not entry then
		return
	end
	if overlay then
		self._overlays[name] = entry
		return
	end
	local below = self:_top()
	if below then
		below.gui.Enabled = false
	end
	table.insert(self._stack, entry)
	self:_refreshCapture()
	if screen.transition ~= "none" then
		Components.slideIn(entry.host, UDim2.fromScale(0, 0.55))
	end
	local sound = screen.sound or "ui_papel"
	if sound ~= "" then
		Components.sound(sound)
	end
	Components.focus(entry.handle.focus)
end

function UI:_remove(entry: Entry, instant: boolean?)
	if entry.closing then
		return
	end
	entry.closing = true
	local index = table.find(self._stack, entry)
	if index then
		table.remove(self._stack, index)
	elseif self._overlays[entry.name] == entry then
		self._overlays[entry.name] = nil
	end
	if instant or not index or entry.screen.transition == "none" or Components.reducedMotion() then
		entry.trove:clean()
	else
		-- a folha volta para baixo da mesa; nada mais responde enquanto ela sai
		local back = entry.gui:FindFirstChild("Fundo") :: any
		if back then
			back.Modal, back.Active = false, false
			Components.tween(back, Theme.Time.quick * 1.5, { BackgroundTransparency = 1 })
		end
		Components.tween(
			entry.host,
			Theme.Time.quick * 1.5,
			{ Position = UDim2.fromScale(0, 0.7) },
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.In
		)
		task.delay(Theme.Time.quick * 1.5, function()
			entry.trove:clean()
		end)
	end
	if index then
		local top = self:_top()
		if top then
			top.gui.Enabled = true
			Components.focus(top.handle.focus)
		end
		self:_refreshCapture()
	end
end

function UI:close(name: string?)
	if not name then
		local top = self:_top()
		if top then
			self:_remove(top)
		end
		return
	end
	local overlay = self._overlays[name]
	if overlay then
		self:_remove(overlay)
	end
	for _, entry in table.clone(self._stack) :: { Entry } do
		if entry.name == name then
			self:_remove(entry)
		end
	end
end

function UI:closeAll(except: string?)
	for _, entry in table.clone(self._stack) :: { Entry } do
		if entry.name ~= except then
			self:_remove(entry, true)
		end
	end
end

function UI:isOpen(name: string?): boolean
	if not name then
		return #self._stack > 0
	end
	if self._overlays[name] then
		return true
	end
	for _, entry in self._stack :: { Entry } do
		if entry.name == name then
			return true
		end
	end
	return false
end

-- "Voltar": primeiro a tela decide; se não tratar, fecha.
function UI:back()
	local now = os.clock()
	if now - self._lastBack < BACK_GUARD then
		return
	end
	self._lastBack = now
	local top = self:_top()
	if not top then
		return
	end
	if top.handle.back and top.handle.back() then
		return
	end
	if top.screen.closable ~= false then
		self:_remove(top)
	end
end

-- ===== avisos: bilhetes de papel no alto =====
function UI:toast(text: string, style: string?)
	if type(text) ~= "string" or text == "" then
		return
	end
	self:_layers()
	local key = if Theme.Toast[style or "info"] then style or "info" else "info"
	-- o mesmo aviso repetido não empilha: só renova
	for _, item in self._toasts do
		if item.text == text and item.alive then
			item.expires = os.clock() + (TOAST_SECONDS :: any)[key]
			return
		end
	end
	local look = (Theme.Toast :: any)[key]
	local story = key == "story"
	local slip = create("Frame", {
		Name = "Bilhete",
		BackgroundColor3 = look.back,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 0),
		Rotation = if #self._toasts % 2 == 0 then -0.6 else 0.5,
	}, {
		Components.stroke(if story then Color.amberDim else Color.inkSoft, 1, 0.35),
		Components.padding(9, 18),
		Components.text({
			text = text,
			style = if story then "terminal" else "type",
			size = Theme.Text.body,
			color = look.ink,
			align = "Center",
		}),
	})
	-- tarja na beirada: o tipo do aviso se reconhece antes de ler
	create("Frame", {
		Name = "Tarja",
		BackgroundColor3 = look.ink,
		Position = UDim2.fromOffset(-18, -9),
		Size = UDim2.new(0, 6, 1, 18),
		Parent = slip,
	})
	local item: any = { text = text, gui = slip, expires = os.clock() + (TOAST_SECONDS :: any)[key], alive = true }
	table.insert(self._toasts, item)
	while #self._toasts > TOAST_LIMIT do
		local oldest = table.remove(self._toasts, 1) :: any
		oldest.alive = false
		oldest.gui:Destroy()
	end
	slip.Parent = self._toastBox
	Components.sound(if key == "bad" then "ui_nega" else "ui_aviso", { volume = 0.6 })
	task.spawn(function()
		while item.alive and os.clock() < item.expires do
			task.wait(0.2)
		end
		local index = table.find(self._toasts, item)
		if index then
			table.remove(self._toasts, index)
		end
		if item.alive then
			item.alive = false
			slip:Destroy()
		end
	end)
end

-- ===== legendas: texto de filme, sem caixa =====
function UI:caption(speaker: string?, text: string, seconds: number?)
	if type(text) ~= "string" or text == "" then
		return
	end
	-- fala tem dono e é informação de jogo: aparece sempre. Som descrito respeita o ajuste "Legendas".
	if not speaker and C.State and C.State.settings.captions == false then
		return
	end
	-- a mesma frase duas vezes seguidas não informa nada
	if self._lastCaption == text and os.clock() - (self._lastCaptionAt or 0) < 12 then
		return
	end
	self._lastCaption, self._lastCaptionAt = text, os.clock()
	self:_layers()
	local label = Components.text({
		Name = "Fala",
		style = if speaker then "type" else "hand",
		size = Theme.Text.body + 1,
		color = Color.paperLight,
		align = "Center",
		TextStrokeColor3 = Color.black,
		TextStrokeTransparency = 0.15,
	})
	if speaker and speaker ~= "" then
		label.RichText = true
		local function escape(value: string): string
			return (value:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
		end
		label.Text = `<font color="#E8A33D">{escape(Components.upper(speaker))}:</font> {escape(text)}`
	else
		label.Text = if speaker then text else `[ {text} ]`
	end
	table.insert(self._captions, label)
	while #self._captions > CAPTION_LIMIT do
		(table.remove(self._captions, 1) :: Instance):Destroy()
	end
	label.LayoutOrder = math.floor(os.clock() * 100) % 1000000
	label.Parent = self._captionBox
	task.delay(seconds or (CAPTION_MIN + #text * CAPTION_PER_LETTER), function()
		local index = table.find(self._captions, label)
		if index then
			table.remove(self._captions, index)
			label:Destroy()
		end
	end)
end

-- ===== cortina =====
function UI:fade(target: number, seconds: number, color: Color3?)
	self:_layers()
	local curtain = self._curtain
	if color then
		curtain.BackgroundColor3 = color
	elseif target > 0 then
		curtain.BackgroundColor3 = Color.black
	end
	target = math.clamp(target, 0, 1)
	self._fadeToken = (self._fadeToken or 0) + 1
	local token = self._fadeToken
	curtain.Visible = true
	if seconds <= 0 then
		curtain.BackgroundTransparency = 1 - target
		curtain.Visible = target > 0
		return
	end
	Components.tween(curtain, seconds, { BackgroundTransparency = 1 - target }, Enum.EasingStyle.Sine)
	task.delay(seconds, function()
		if self._fadeToken == token then
			curtain.BackgroundTransparency = 1 - target
			curtain.Visible = target > 0
		end
	end)
end

-- ===== mensagens do servidor =====
function UI:_radio(message: any)
	if type(message) ~= "table" or type(message.text) ~= "string" then
		return
	end
	local from = if type(message.from) == "string" and message.from ~= "" then message.from else "Rádio"
	table.insert(self.radioLog, { from = from, text = message.text, urgent = message.urgent == true, at = os.clock() })
	while #self.radioLog > RADIO_LOG do
		table.remove(self.radioLog, 1)
	end
	self:caption(from, message.text)
end

function UI:_overlaysFor(phase: string)
	local playing = phase == "expedition" and C.State:inExpedition()
	if playing then
		self:open("Hud")
	else
		self:close("Hud")
	end
	local touch = C.Input ~= nil and C.Input.device == "touch"
	if touch and playing and C.State:status() == "active" then
		self:open("Touch")
	else
		self:close("Touch")
	end
end

function UI:_listen()
	Net.listen("Document", function(document: any)
		if type(document) == "table" then
			self:open("Reader", document)
		end
	end)
	Net.listen("RadioMessage", function(message: any)
		self:_radio(message)
	end)
	Net.listen("Occurrence", function(event: any)
		if type(event) == "table" and event.id == "chamada" and (event.seconds or 0) > 0 then
			C.Perception:distort(0.25)
			for left = 1, math.floor(event.seconds) do
				task.delay(left - 1, function()
					self:caption("CONTAGEM", `Não se mexa. {math.floor(event.seconds) - left + 1}`, 1.05)
				end)
			end
		end
	end)
	Net.listen("Toast", function(text: string, style: string?)
		self:toast(text, style)
	end)
	Net.listen("Sound", function(name: string)
		local caption = SoundCaptions.take(name, os.clock())
		if caption then
			self:caption(nil, caption, 2.4)
		end
	end)
	Net.listen("TaskPanel", function(panel: any)
		if type(panel) ~= "table" then
			return
		end
		local screen = TASK_SCREENS[panel.ui or ""] or TASK_SCREENS[panel.taskId or ""]
		if screen then
			self:open(screen, panel)
		end
	end)
	Net.listen("Results", function(payload: any)
		self:closeAll()
		self:open("Results", payload)
	end)
	Net.listen("Cutscene", function(kind: string, data: any)
		self:closeAll()
		self:open("Deploy", { kind = kind, data = data or {} })
	end)
	Net.listen("OpenScreen", function(name: string, data: any)
		if type(name) == "string" then
			self:open(name, data)
		end
	end)
	Net.listen("Phase", function(phase: string, data: any)
		if phase == "deploying" then
			self:closeAll("Deploy")
		elseif phase == "expedition" then
			self:closeAll("Deploy")
			if self:isOpen("Deploy") then
				self:open("Deploy", { kind = "arrived", data = data or {} })
			end
		end
	end)
	Net.listen("Capture", function(event: any)
		-- quem está sendo levado não fica com papel na cara
		if type(event) == "table" and event.phase == "grab" and event.victim == player.UserId then
			self:closeAll()
		end
	end)
end

function UI:_action(action: string)
	local top = self:_top()
	if action == "Back" then
		self:back()
		return
	end
	if top then
		if top.handle.action and top.handle.action(action) then
			return
		end
		if top.name == action and top.screen.closable ~= false then
			self:_remove(top) -- a mesma tecla que abre fecha
		end
		return
	end
	if action == "Clipboard" and C.State:inExpedition() then
		self:open("Clipboard")
	elseif action == "Radio" and C.State:inExpedition() and C.State:status() == "active" then
		self:open("Radio")
	elseif action == "Menu" then
		self:open("Menu")
	end
end

function UI:init()
	self:_layers()
	-- o jogo tem crachá, bolsos e gestos próprios; os do Roblox só cobririam a tela
	for _, kind in { Enum.CoreGuiType.Backpack, Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.Health, Enum.CoreGuiType.EmotesMenu } do
		pcall(function()
			StarterGui:SetCoreGuiEnabled(kind, false)
		end)
	end
	self:_listen()
end

function UI:start()
	C.Input.Began:Connect(function(action: string)
		if action == "Back" or action == "Clipboard" or action == "Radio" or action == "Menu" then
			self:_action(action)
		end
	end)
	local function refresh()
		self:_overlaysFor(C.State.phase)
	end
	C.Input.DeviceChanged:Connect(refresh)
	C.State.Changed:Connect(function(key: string)
		if key == "phase" or key == "status" then
			refresh()
		end
	end)
	player:GetAttributeChangedSignal("Phase"):Connect(refresh)
	refresh()
end

function UI:render(dt: number)
	for _, entry in self._overlays :: { [string]: Entry } do
		if entry.handle.render then
			entry.handle.render(dt)
		end
	end
	local top = self:_top()
	-- lendo um papel, a fala não passa por cima dele: fica no registro do rádio
	if self._captionBox then
		self._captionBox.Visible = top == nil or top.name == "Deploy"
	end
	if top and top.handle.render then
		top.handle.render(dt)
	end
end

return UI
