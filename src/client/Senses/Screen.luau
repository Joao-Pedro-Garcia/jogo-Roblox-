--!strict
--[[
	Screen — dono único dos pós-efeitos e da película sobre a tela (vinheta, clarão, interferência).
	Cada sistema escreve na própria camada; aqui elas se combinam. Ninguém mais mexe em ColorCorrection, então
	nada fica "preso" quando um efeito termina: camada removida = efeito desfeito.
]]
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")

local Mix = require(script.Parent.Mix)

local Screen = {}

export type Layer = {
	saturation: number?, -- somado
	contrast: number?, -- somado
	brightness: number?, -- somado
	tint: Color3?, -- multiplicado
	vignette: number?, -- 0..1, o maior vence
	lines: number?, -- 0..1, faixas de interferência de tubo
}

local EDGE = 0.34 -- quanto da tela a vinheta ocupa em cada borda
local LINE_COUNT = 5
local LINE_RATE = 12 -- trocas de posição por segundo
local INK = Color3.fromRGB(6, 6, 7)

local layers: { [string]: Layer } = {}
local correction: ColorCorrectionEffect? = nil
local bloom: BloomEffect? = nil
local depth: DepthOfFieldEffect? = nil
local gui: ScreenGui? = nil
local flashFrame: Frame? = nil
local edges: { Frame } = {}
local lines: { Frame } = {}
local flash = { level = 0, seconds = 1 }
local last = { vignette = -1, lines = -1, beat = -1, flash = -1 }
local clock = 0

local function effect(class: string, name: string, props: { [string]: any }): any
	local instance: any = Lighting:FindFirstChild(name) or Instance.new(class :: any)
	instance.Name = name
	for key, value in props do
		instance[key] = value
	end
	instance.Parent = Lighting
	return instance
end

local function frame(name: string, size: UDim2, position: UDim2, color: Color3, transparency: number): Frame
	local item = Instance.new("Frame")
	item.Name = name
	item.Size = size
	item.Position = position
	item.BackgroundColor3 = color
	item.BackgroundTransparency = transparency
	item.BorderSizePixel = 0
	item.Active = false
	return item
end

function Screen.setup()
	if gui then
		return
	end
	correction = effect("ColorCorrectionEffect", "NonadaCor", { Saturation = 0, Contrast = 0, Brightness = 0 })
	bloom = effect("BloomEffect", "NonadaBrilho", { Intensity = 0.32, Size = 20, Threshold = 1.35 })
	depth = effect("DepthOfFieldEffect", "NonadaFoco", {
		FarIntensity = 0.1,
		NearIntensity = 0,
		FocusDistance = 24,
		InFocusRadius = 42,
	})

	local screen = Instance.new("ScreenGui")
	screen.Name = "Pelicula"
	screen.DisplayOrder = -10 -- atrás de toda a interface: o clarão não pode esconder botão
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.None
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local sides: { { any } } = {
		{ UDim2.fromScale(1, EDGE), UDim2.fromScale(0, 0), 90 },
		{ UDim2.fromScale(1, EDGE), UDim2.fromScale(0, 1 - EDGE), 270 },
		{ UDim2.fromScale(EDGE * 0.8, 1), UDim2.fromScale(0, 0), 0 },
		{ UDim2.fromScale(EDGE * 0.8, 1), UDim2.fromScale(1 - EDGE * 0.8, 0), 180 },
	}
	for index, side in sides do
		local edge = frame("Borda" .. index, side[1], side[2], INK, 1)
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = side[3]
		gradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.45, 0.62),
			NumberSequenceKeypoint.new(1, 1),
		})
		gradient.Parent = edge
		edge.Visible = false
		edge.Parent = screen
		table.insert(edges, edge)
	end
	for index = 1, LINE_COUNT do
		local line = frame("Faixa" .. index, UDim2.new(1, 0, 0, 2), UDim2.fromScale(0, 0), Color3.fromRGB(196, 206, 200), 1)
		line.Visible = false
		line.Parent = screen
		table.insert(lines, line)
	end
	local white = frame("Clarao", UDim2.fromScale(1, 1), UDim2.fromScale(0, 0), Color3.new(1, 1, 1), 1)
	white.ZIndex = 5
	white.Visible = false
	white.Parent = screen
	flashFrame = white
	gui = screen
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

function Screen.set(name: string, layer: Layer?)
	layers[name] = layer :: any
end

-- Clarão que decai sozinho. Quem chama já decidiu a intensidade segura (Reduzir clarões).
function Screen.flash(level: number, seconds: number, color: Color3?)
	if level <= flash.level then
		return
	end
	flash.level = math.clamp(level, 0, 1)
	flash.seconds = math.max(seconds, 0.05)
	if flashFrame then
		flashFrame.BackgroundColor3 = color or Color3.new(1, 1, 1)
	end
end

function Screen.quality(level: string)
	if bloom and depth then
		bloom.Enabled = level ~= "low"
		depth.Enabled = level == "high"
	end
end

function Screen.clear()
	table.clear(layers)
	flash.level = 0
end

-- Soma pura das camadas; exposta para teste.
function Screen.compose(all: { [string]: Layer }): (number, number, number, Color3, number, number)
	local saturation, contrast, brightness, vignette, noise = 0, 0, 0, 0, 0
	local r, g, b = 1, 1, 1
	for _, layer in all do
		saturation += layer.saturation or 0
		contrast += layer.contrast or 0
		brightness += layer.brightness or 0
		vignette = math.max(vignette, layer.vignette or 0)
		noise = math.max(noise, layer.lines or 0)
		if layer.tint then
			r *= layer.tint.R
			g *= layer.tint.G
			b *= layer.tint.B
		end
	end
	-- limites: por mais efeitos que se acumulem, a cena continua legível
	return math.clamp(saturation, -1, 0.3),
		math.clamp(contrast, -0.25, 0.45),
		math.clamp(brightness, -0.08, 0.2),
		Color3.new(math.max(r, 0.45), math.max(g, 0.45), math.max(b, 0.45)),
		math.clamp(vignette, 0, 0.92),
		math.clamp(noise, 0, 1)
end

function Screen.render(dt: number)
	local cc = correction
	if not cc or not gui then
		return
	end
	clock += dt
	local saturation, contrast, brightness, tint, vignette, noise = Screen.compose(layers)
	cc.Saturation = saturation
	cc.Contrast = contrast
	cc.Brightness = brightness
	cc.TintColor = tint

	if math.abs(vignette - last.vignette) > 0.004 then
		last.vignette = vignette
		for _, edge in edges do
			edge.Visible = vignette > 0.01
			edge.BackgroundTransparency = 1 - vignette
		end
	end

	local beat = math.floor(clock * LINE_RATE)
	if noise > 0.01 and beat ~= last.beat then
		last.beat = beat
		for index, line in lines do
			local roll = Mix.hash(index * 31, beat)
			line.Visible = roll < noise
			line.Position = UDim2.fromScale(0, Mix.hash(index * 57, beat))
			line.Size = UDim2.new(1, 0, 0, 1 + math.floor(roll * 4))
			line.BackgroundTransparency = 1 - 0.16 * noise
		end
	elseif noise <= 0.01 and last.lines > 0.01 then
		for _, line in lines do
			line.Visible = false
		end
	end
	last.lines = noise

	local white = flashFrame
	if white and (flash.level > 0 or last.flash > 0) then
		white.Visible = flash.level > 0.01
		white.BackgroundTransparency = 1 - flash.level
		last.flash = flash.level
		flash.level = math.max(0, flash.level - dt / flash.seconds)
	end
end

return Screen
