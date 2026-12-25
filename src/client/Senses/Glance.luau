--!strict
--[[
	Glance — quanto o jogador tentou virar o olhar desde a última leitura, em graus, por mouse, dedo ou analógico.
	Serve às cenas em que a câmera é nossa (preso, escondido) e a pessoa ainda pode espiar um pouco.
]]
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Glance = {}
local MOUSE, TOUCH, PAD = 0.22, 0.32, 95 -- graus por ponto; graus por segundo no analógico
local DEAD = 0.18
local touched = Vector2.zero
local stick = Vector2.zero

UserInputService.InputChanged:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.Touch then
		-- só a metade direita da tela olha; a esquerda é do analógico de andar
		local camera = Workspace.CurrentCamera
		if camera and input.Position.X > camera.ViewportSize.X * 0.4 then
			touched += Vector2.new(input.Delta.X, input.Delta.Y)
		end
	elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
		stick = Vector2.new(input.Position.X, -input.Position.Y)
	end
end)

-- x = virar para a direita, y = para baixo. O mouse já chega com a sensibilidade do ajuste (Input aplica no motor)
function Glance.read(dt: number, sensitivity: number): Vector2
	local mouse = UserInputService:GetMouseDelta()
	local finger = touched
	touched = Vector2.zero
	local pad = if stick.Magnitude > DEAD then stick * PAD * dt else Vector2.zero
	return Vector2.new(mouse.X, mouse.Y) * MOUSE + finger * TOUCH * sensitivity + pad
end

-- o mouse só informa movimento quando está preso no centro
function Glance.hold(active: boolean)
	if UserInputService.MouseEnabled then
		UserInputService.MouseBehavior = if active then Enum.MouseBehavior.LockCenter else Enum.MouseBehavior.Default
	end
end

return Glance
