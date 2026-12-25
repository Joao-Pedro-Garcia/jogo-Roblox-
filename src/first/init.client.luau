--!strict
-- Carregamento: uma ficha sendo datilografada no escuro. Sai quando o mundo e a interface estão prontos (ou depois de 25 s, sempre).
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local TweenService = game:GetService("TweenService")

local MIN_SHOW, MAX_SHOW = 3.2, 25
local player = Players.LocalPlayer
local gui = Instance.new("ScreenGui")
gui.Name = "Carregando"
gui.IgnoreGuiInset = true
gui.DisplayOrder = 1000
gui.ResetOnSpawn = false
local back = Instance.new("Frame")
back.Size = UDim2.fromScale(1, 1)
back.BackgroundColor3 = Color3.fromRGB(12, 11, 9)
back.BorderSizePixel = 0
back.Parent = gui

local function label(text: string, y: number, height: number, font: Enum.Font, color: Color3): TextLabel
	local item = Instance.new("TextLabel")
	item.BackgroundTransparency = 1
	item.AnchorPoint = Vector2.new(0.5, 0.5)
	item.Position = UDim2.fromScale(0.5, y)
	item.Size = UDim2.fromScale(0.86, height)
	item.Font = font
	item.TextScaled = true
	item.TextColor3 = color
	item.Text = text
	item.Parent = back
	return item
end
label("INSTITUTO NONADA DE FÍSICA DO VAZIO", 0.3, 0.035, Enum.Font.RobotoCondensed, Color3.fromRGB(122, 154, 136))
label("NÃO SAIA COM AS MÃOS VAZIAS", 0.42, 0.11, Enum.Font.Oswald, Color3.fromRGB(230, 221, 196))
local line = label("", 0.6, 0.045, Enum.Font.SpecialElite, Color3.fromRGB(176, 146, 104))
label("Prefira fones de ouvido.", 0.9, 0.032, Enum.Font.SpecialElite, Color3.fromRGB(110, 102, 84))

gui.Parent = player:WaitForChild("PlayerGui")
ReplicatedFirst:RemoveDefaultLoadingScreen()

local STEPS = {
	"Localizando sua ficha…",
	"Sua ficha foi localizada.",
	"Há duas fichas com o seu nome.",
	"Arquivando a sobra.",
	"Acendendo o Depósito 9.",
}
local began = os.clock()
local done = false
task.spawn(function()
	local index = 1
	while not done do
		local text = STEPS[(index - 1) % #STEPS + 1]
		for letter = 1, utf8.len(text) or #text do
			if done then
				return
			end
			line.Text = string.sub(text, 1, (utf8.offset(text, letter + 1) or #text + 1) - 1)
			task.wait(0.028)
		end
		task.wait(1.1)
		index += 1
	end
end)
if not game:IsLoaded() then
	game.Loaded:Wait()
end
while os.clock() - began < MAX_SHOW do
	-- o cliente cria a camada "Avisos" quando a interface termina de montar
	local ready = player.Character ~= nil and player:WaitForChild("PlayerGui"):FindFirstChild("Avisos") ~= nil
	if ready and os.clock() - began >= MIN_SHOW then
		break
	end
	task.wait(0.1)
end
done = true
line.Text = "Pode entrar."
task.wait(0.5)
local out = TweenInfo.new(1.1, Enum.EasingStyle.Quad)
for _, item in back:GetChildren() do
	if item:IsA("TextLabel") then
		TweenService:Create(item, out, { TextTransparency = 1 }):Play()
	end
end
TweenService:Create(back, out, { BackgroundTransparency = 1 }):Play()
task.wait(1.2)
gui:Destroy()
