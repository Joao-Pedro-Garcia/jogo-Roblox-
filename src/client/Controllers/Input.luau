--!strict
--[[
	Input — transforma teclado, controle e toque nas mesmas ações. O aparelho em uso é o último que foi tocado.
	Correr/agachar podem ser "segurar" ou "alternar" conforme o aparelho; quem escuta só enxerga Began/Ended e down().
]]
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Signal = require(Shared.Util.Signal)
local C = require(script.Parent.Parent.Registry)

type Binding = { action: string, toggle: boolean? }
export type TouchAction = { action: string, label: string, glyph: string, toggle: boolean? }

local KEYS: { [Enum.KeyCode]: Binding } = {
	[Enum.KeyCode.LeftShift] = { action = "Run" },
	[Enum.KeyCode.RightShift] = { action = "Run" },
	[Enum.KeyCode.C] = { action = "Crouch", toggle = true },
	[Enum.KeyCode.LeftControl] = { action = "Crouch" },
	[Enum.KeyCode.G] = { action = "Drop" },
	[Enum.KeyCode.Tab] = { action = "Clipboard" },
	[Enum.KeyCode.R] = { action = "Radio" },
	[Enum.KeyCode.Q] = { action = "Empty" },
	[Enum.KeyCode.One] = { action = "Slot1" },
	[Enum.KeyCode.Two] = { action = "Slot2" },
	[Enum.KeyCode.Three] = { action = "Slot3" },
	[Enum.KeyCode.Four] = { action = "Slot4" },
	[Enum.KeyCode.Five] = { action = "Slot5" },
	[Enum.KeyCode.Six] = { action = "Slot6" },
	[Enum.KeyCode.M] = { action = "Menu" },
	[Enum.KeyCode.Escape] = { action = "Back" },
}
local PAD: { [Enum.KeyCode]: Binding } = {
	[Enum.KeyCode.ButtonL3] = { action = "Run", toggle = true },
	[Enum.KeyCode.ButtonR3] = { action = "Crouch", toggle = true },
	[Enum.KeyCode.ButtonR2] = { action = "UsePrimary" },
	[Enum.KeyCode.ButtonL2] = { action = "UseSecondary" },
	[Enum.KeyCode.ButtonY] = { action = "Drop" },
	[Enum.KeyCode.ButtonR1] = { action = "NextSlot" },
	[Enum.KeyCode.ButtonL1] = { action = "PrevSlot" },
	[Enum.KeyCode.DPadDown] = { action = "Empty" },
	[Enum.KeyCode.DPadUp] = { action = "Radio" },
	[Enum.KeyCode.DPadRight] = { action = "Menu" },
	[Enum.KeyCode.ButtonSelect] = { action = "Clipboard" },
	[Enum.KeyCode.ButtonB] = { action = "Back" }, -- só com painel aberto: em jogo o B é a interação secundária
}
-- Com painel aberto só passam as ações que abrem e fecham painéis
local PANEL_ACTIONS: { [string]: boolean } = { Back = true, Menu = true, Clipboard = true, Radio = true }

local LABELS: { [string]: { [string]: string } } = {
	keyboard = {
		Run = "SHIFT",
		Crouch = "C",
		UsePrimary = "CLIQUE",
		UseSecondary = "CLIQUE DIR.",
		Drop = "G",
		Clipboard = "TAB",
		Radio = "R",
		Empty = "Q",
		NextSlot = "RODA",
		PrevSlot = "RODA",
		Menu = "M",
		Back = "ESC",
		Interact = "E",
		InteractSecondary = "F",
	},
	touch = {
		Run = "CORRER",
		Crouch = "AGACHAR",
		UsePrimary = "USAR",
		UseSecondary = "MODO",
		Drop = "LARGAR",
		Clipboard = "PRANCHETA",
		Radio = "RÁDIO",
		Empty = "GUARDAR",
		Menu = "MENU",
		Back = "VOLTAR",
		Interact = "TOQUE",
		InteractSecondary = "TOQUE",
	},
}
local PAD_FOR: { [string]: Enum.KeyCode } = {
	Interact = Enum.KeyCode.ButtonX,
	InteractSecondary = Enum.KeyCode.ButtonB,
}
for code, binding in PAD do
	PAD_FOR[binding.action] = code
end
-- GetStringForKeyCode devolve o nome certo do controle conectado (Xbox ou PlayStation)
local PAD_GLYPHS: { [string]: string } = {
	ButtonA = "Ⓐ",
	ButtonB = "Ⓑ",
	ButtonX = "Ⓧ",
	ButtonY = "Ⓨ",
	ButtonCross = "✕",
	ButtonCircle = "○",
	ButtonSquare = "□",
	ButtonTriangle = "△",
	ButtonL1 = "LB",
	ButtonR1 = "RB",
	ButtonL2 = "LT",
	ButtonR2 = "RT",
	ButtonL3 = "L3",
	ButtonR3 = "R3",
	ButtonSelect = "SELECT",
	ButtonShare = "SHARE",
	ButtonTouchpad = "PAINEL",
	DPadUp = "▲",
	DPadDown = "▼",
	DPadLeft = "◀",
	DPadRight = "▶",
}

local Input: any = {
	Began = Signal.new(),
	Ended = Signal.new(),
	DeviceChanged = Signal.new(),
	device = "keyboard",
	-- ordem de desenho sugerida para os botões de toque; a interface chama Input:press(action, down)
	TouchActions = {
		{ action = "UsePrimary", label = "USAR", glyph = "●" },
		{ action = "UseSecondary", label = "MODO", glyph = "◐" },
		{ action = "Run", label = "CORRER", glyph = "»", toggle = true },
		{ action = "Crouch", label = "AGACHAR", glyph = "▾", toggle = true },
		{ action = "Drop", label = "LARGAR", glyph = "↓" },
		{ action = "Empty", label = "GUARDAR", glyph = "○" },
		{ action = "Radio", label = "RÁDIO", glyph = "◉" },
		{ action = "Clipboard", label = "PRANCHETA", glyph = "≡" },
	} :: { TouchAction },
	_held = {} :: { [string]: { [string]: boolean } }, -- ação → fontes que a mantêm ativa
	_captures = {} :: { [string]: boolean },
	_modal = nil :: TextButton?,
}
local TOGGLE_ON_TOUCH: { [string]: boolean } = { Run = true, Crouch = true }

function Input:down(action: string): boolean
	local sources = self._held[action]
	return sources ~= nil and next(sources) ~= nil
end

function Input:captured(): boolean
	return next(self._captures) ~= nil
end

function Input:_set(action: string, source: string, active: boolean)
	local before = self:down(action)
	local sources = self._held[action]
	if active then
		if self:captured() and not PANEL_ACTIONS[action] then
			return
		end
		if not sources then
			sources = {}
			self._held[action] = sources
		end
		sources[source] = true
	elseif sources then
		sources[source] = nil
	end
	local now = self:down(action)
	if now and not before then
		self.Began:Fire(action)
	elseif before and not now then
		self.Ended:Fire(action)
	end
end

-- Solta uma ação travada por alternância (ex.: parou de andar, então parou de correr).
function Input:release(action: string)
	if self:down(action) then
		self._held[action] = nil
		self.Ended:Fire(action)
	end
end

function Input:_bind(binding: Binding, source: string, active: boolean)
	if binding.toggle then
		if active then
			local latched = self._held[binding.action] and self._held[binding.action].latch
			self:_set(binding.action, "latch", not latched)
		end
	else
		self:_set(binding.action, source, active)
	end
end

function Input:_pulse(action: string)
	self:_set(action, "pulse", true)
	self:_set(action, "pulse", false)
end

-- Botões desenhados pela interface (toque ou clique)
function Input:press(action: string, active: boolean)
	self:_bind({ action = action, toggle = TOGGLE_ON_TOUCH[action] }, "ui", active)
end

function Input:label(action: string): string
	if self.device == "gamepad" then
		local code = PAD_FOR[action]
		if not code then
			return ""
		end
		local ok, name = pcall(function()
			return UserInputService:GetStringForKeyCode(code)
		end)
		return (ok and PAD_GLYPHS[name]) or PAD_GLYPHS[code.Name] or code.Name
	end
	local slot = string.match(action, "^Slot(%d)$")
	if slot then
		return slot
	end
	return LABELS[self.device][action] or ""
end

function Input:capture(reason: string, active: boolean)
	local before = self:captured()
	self._captures[reason] = if active then true else nil
	local now = self:captured()
	if now == before then
		return
	end
	if now then
		for action: string in table.clone(self._held) :: any do
			if not PANEL_ACTIONS[action] then
				self:release(action)
			end
		end
	end
	if self._modal then
		self._modal.Visible = now
	end
	self:_applyMouse()
end

function Input:_applyMouse()
	if self:captured() then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = self.device == "keyboard"
	else
		UserInputService.MouseIconEnabled = false
	end
end

function Input:_setDevice(device: string)
	if self.device ~= device then
		self.device = device
		self:_applyMouse()
		self.DeviceChanged:Fire(device)
	end
end

local function deviceOf(kind: Enum.UserInputType): string?
	if kind == Enum.UserInputType.Touch then
		return "touch"
	elseif kind == Enum.UserInputType.Keyboard or string.find(kind.Name, "^Mouse") then
		return "keyboard"
	elseif string.find(kind.Name, "^Gamepad") then
		return "gamepad"
	end
	return nil
end

function Input:init()
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		self.device = "touch"
	elseif UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then
		self.device = "gamepad"
	end

	-- Um botão Modal visível é o jeito oficial de soltar o mouse com a câmera travada em primeira pessoa
	local gui = Instance.new("ScreenGui")
	gui.Name = "MouseLivre"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = -10
	local modal = Instance.new("TextButton")
	modal.Name = "Modal"
	modal.Modal = true
	modal.Visible = false
	modal.Text = ""
	modal.BackgroundTransparency = 1
	modal.Selectable = false
	modal.Size = UDim2.fromOffset(1, 1)
	modal.Parent = gui
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	self._modal = modal

	-- Mochila e lista de jogadores do Roblox disputam 1–6 e Tab com o jogo
	for _, kind in { Enum.CoreGuiType.Backpack, Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.Health } do
		pcall(function()
			StarterGui:SetCoreGuiEnabled(kind, false)
		end)
	end
end

function Input:start()
	UserInputService.LastInputTypeChanged:Connect(function(kind: Enum.UserInputType)
		local device = deviceOf(kind)
		if device then
			self:_setDevice(device)
		end
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		local code = input.KeyCode
		local binding = KEYS[code] or PAD[code]
		if binding then
			if binding.action == "Back" then
				-- Esc chega como "processado" pelo menu do Roblox, mas ainda deve fechar o nosso painel
				if self:captured() then
					self:_pulse("Back")
				end
				return
			end
			if processed or UserInputService:GetFocusedTextBox() or GuiService.MenuIsOpen then
				return
			end
			self:_bind(binding, code.Name, true)
		elseif not processed and not self:captured() then
			if input.UserInputType == Enum.UserInputType.MouseButton1 then
				self:_set("UsePrimary", "mouse", true)
			elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
				self:_set("UseSecondary", "mouse", true)
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		local code = input.KeyCode
		local binding = KEYS[code] or PAD[code]
		if binding and binding.action ~= "Back" then
			self:_bind(binding, code.Name, false)
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			self:_set("UsePrimary", "mouse", false)
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			self:_set("UseSecondary", "mouse", false)
		end
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject, processed: boolean)
		if input.UserInputType == Enum.UserInputType.MouseWheel and not processed then
			self:_pulse(if input.Position.Z > 0 then "PrevSlot" else "NextSlot")
		end
	end)
	-- janela perdeu o foco: InputEnded não chega, então solta tudo
	UserInputService.WindowFocusReleased:Connect(function()
		for action: string in table.clone(self._held) :: any do
			self:release(action)
		end
	end)
	local function applySensitivity()
		UserInputService.MouseDeltaSensitivity = C.State.settings.sensitivity
	end
	C.State.Changed:Connect(function(key: string)
		if key == "settings" then
			applySensitivity()
		end
	end)
	applySensitivity()
	self:_applyMouse()
end

function Input:render()
	-- a câmera padrão volta a prender o mouse a cada quadro; com painel aberto ele precisa continuar livre
	if self:captured() and UserInputService.MouseBehavior ~= Enum.MouseBehavior.Default then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
end

return Input
