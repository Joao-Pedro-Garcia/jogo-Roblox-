--!strict
--[[
	HideView — o que se vê de dentro do esconderijo. Armário: pela persiana da porta. Embaixo do leito: rente ao chão, só os pés de quem passa.
	Dá para espiar um pouco para os lados. Sair é andar (o servidor lê a intenção de movimento).
]]
local Players = game:GetService("Players")
local C = require(script.Parent.Parent.Registry)
local Glance = require(script.Parent.Parent.Senses.Glance)

local player = Players.LocalPlayer
local LIMIT = { armario = Vector2.new(34, 14), leito = Vector2.new(62, 9) }

local HideView: any = { _look = Vector2.zero, _gui = nil :: ScreenGui?, _on = false }

local function mask(kind: string): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = "Fresta"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 2
	local function bar(y: number, height: number, transparency: number?)
		local item = Instance.new("Frame")
		item.BackgroundColor3 = Color3.fromRGB(7, 7, 6)
		item.BackgroundTransparency = transparency or 0
		item.BorderSizePixel = 0
		item.Position = UDim2.fromScale(-0.1, y)
		item.Size = UDim2.fromScale(1.2, height)
		item.Parent = gui
		-- a luz de fora morde a aresta de baixo da lâmina
		local edge = Instance.new("Frame")
		edge.BackgroundColor3 = Color3.fromRGB(58, 60, 54)
		edge.BorderSizePixel = 0
		edge.Position = UDim2.new(0, 0, 1, -2)
		edge.Size = UDim2.new(1, 0, 0, 2)
		edge.Parent = item
	end
	if kind == "leito" then
		bar(-0.1, 0.42)
		bar(0.9, 0.2)
	else
		bar(-0.1, 0.2)
		for index = 0, 4 do
			bar(0.2 + index * 0.135, 0.06)
		end
		bar(0.875, 0.3)
	end
	local hint = Instance.new("TextLabel")
	hint.BackgroundTransparency = 1
	hint.Position = UDim2.fromScale(0.2, 0.92)
	hint.Size = UDim2.fromScale(0.6, 0.05)
	hint.Font = Enum.Font.SpecialElite
	hint.TextScaled = true
	hint.TextColor3 = Color3.fromRGB(176, 146, 104)
	hint.Text = "Ande para sair."
	hint.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")
	return gui
end

function HideView:_enter()
	local place = player:GetAttribute("HidePlace")
	local kind = player:GetAttribute("HideKind")
	if self._on or typeof(place) ~= "CFrame" then
		return
	end
	local where: CFrame = place
	local style = if kind == "leito" then "leito" else "armario"
	self._on, self._look = true, Vector2.zero
	self._gui = mask(style)
	local limit = LIMIT[style]
	local depth = player:GetAttribute("HideDepth")
	local front = -((if type(depth) == "number" then depth else 1) + 0.12)
	C.CameraFx:cinematic(function(t: number, dt: number): CFrame
		local delta = Glance.read(dt, C.State.settings.sensitivity)
		self._look =
			Vector2.new(math.clamp(self._look.X - delta.X, -limit.X, limit.X), math.clamp(self._look.Y - delta.Y, -limit.Y, limit.Y))
		local breath = 0.02 * math.sin(t * 1.9)
		-- a frente do móvel é -Z: a câmera fica rente à porta, do lado de fora da chapa e atrás da máscara
		local eye = if style == "leito" then where * CFrame.new(0, 0.75 + breath, -1.9) else where * CFrame.new(0, 5.1 + breath, front)
		return eye * CFrame.Angles(0, math.rad(self._look.X), 0) * CFrame.Angles(math.rad(self._look.Y), 0, 0)
	end, 0.25)
end

function HideView:_leave()
	if not self._on then
		return
	end
	self._on = false
	if self._gui then
		self._gui:Destroy()
		self._gui = nil
	end
	-- se foi uma captura que o tirou dali, a câmera já é dela
	if not C.CaptureView:victim() and C.CameraFx:active() then
		C.CameraFx:cinematic(nil, 0.3)
	end
end

function HideView:render(_dt: number)
	if self._on then
		Glance.hold(true)
	end
end

function HideView:start()
	local function refresh()
		if player:GetAttribute("Hidden") == true and C.State:status() == "active" then
			self:_enter()
		else
			self:_leave()
		end
	end
	player:GetAttributeChangedSignal("Hidden"):Connect(refresh)
	player:GetAttributeChangedSignal("Status"):Connect(refresh)
	refresh()
end

return HideView
