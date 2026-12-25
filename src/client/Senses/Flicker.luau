--!strict
--[[
	Flicker — padrões de lâmpada ruim como função pura do tempo: mesma semente + mesmo instante = mesmo brilho.
	Sem estado e sem sorteio por quadro. Cada defeito tem causa reconhecível:
	  starter  reator de lâmpada fluorescente tentando acender: tentativas curtas, acende, aguenta, cai.
	  contact  mau contato: acesa quase sempre, com quedas secas em grupos irregulares.
	  burst    lâmpada boa sacudida: falha densa por poucos segundos.
	  breath   tensão fraca: nunca apaga, só respira devagar.
]]
local Mix = require(script.Parent.Mix)

local Flicker = {}

local STARTER_CYCLE = 9
local CONTACT_WINDOW = 2.4
local BREATH_PERIOD = 6.5

local function starter(seed: number, t: number): number
	local cycle = STARTER_CYCLE + (seed % 5)
	local index = math.floor(t / cycle)
	local at = t - index * cycle
	local trying = 1.6 + Mix.hash(seed, index) * 1.4 -- tempo tentando acender
	local holds = trying + 3.5 + Mix.hash(seed + 7, index) * (cycle - trying - 4.2)
	if at < trying then
		local beat = math.floor(at / 0.11)
		local spark = Mix.hash(seed * 3 + index, beat)
		return if spark > 0.72 then 0.35 + spark * 0.45 else 0.06
	elseif at < trying + 0.25 then
		return 0.5 + (at - trying) * 2 -- pega: sobe até o brilho cheio
	elseif at < holds then
		return 1
	end
	return 0.05
end

local function contact(seed: number, t: number): number
	local window = math.floor(t / CONTACT_WINDOW)
	if Mix.hash(seed, window) > 0.42 then
		return 1
	end
	local at = t - window * CONTACT_WINDOW
	local from = Mix.hash(seed + 11, window) * (CONTACT_WINDOW - 0.8)
	if at < from or at > from + 0.75 then
		return 1
	end
	return if Mix.hash(seed + window, math.floor(at / 0.07)) > 0.5 then 0.12 else 0.85
end

local function breath(seed: number, t: number): number
	local wave = math.sin((t + seed % 13) * 2 * math.pi / BREATH_PERIOD)
	return 0.68 + 0.27 * wave + 0.05 * math.sin(t * 2.3 + seed)
end

-- Lâmpada boa sendo sacudida (queda de tensão, presença): falha densa e curta.
local function burst(seed: number, t: number): number
	local roll = Mix.hash(seed, math.floor(t / 0.08))
	return if roll > 0.5 then 1 elseif roll > 0.25 then 0.4 else 0.05
end

local STYLES = { burst = burst, starter = starter, contact = contact, breath = breath } :: { [string]: (number, number) -> number }

-- Fluorescente falha no reator; bulbo e gaiola, no contato; abajur, na tensão. Um terço foge à regra.
function Flicker.style(fixture: string, seed: number): string
	local natural = if fixture == "tube" or fixture == "panel"
		then "starter"
		elseif fixture == "lamp" or fixture == "industrial" then "breath"
		else "contact"
	if Mix.hash(seed, 5) < 0.33 then
		return if natural == "contact" then "breath" else "contact"
	end
	return natural
end

-- Brilho 0..1. Com `calm` (Reduzir clarões) toda lâmpada ruim vira uma oscilação lenta e rasa.
function Flicker.value(style: string, seed: number, t: number, calm: boolean): number
	if calm then
		return 0.8 + 0.12 * math.sin((t + seed % 11) * 2 * math.pi / BREATH_PERIOD)
	end
	return math.clamp((STYLES[style] or contact)(seed, t), 0, 1)
end

-- Acender de uma fluorescente boa: duas piscadas curtas antes de firmar. `at` = segundos desde a ordem.
function Flicker.strike(fixture: string, at: number, calm: boolean): number
	if calm or (fixture ~= "tube" and fixture ~= "panel") then
		return math.clamp(at / 0.35, 0, 1)
	end
	if at < 0.07 then
		return 0.6
	elseif at < 0.22 then
		return 0.05
	elseif at < 0.3 then
		return 0.75
	elseif at < 0.42 then
		return 0.15
	end
	return math.clamp(0.7 + (at - 0.42) * 0.6, 0, 1)
end

-- Giroflex: 0..1, um lampejo largo por volta.
function Flicker.beacon(t: number, phase: number, calm: boolean): number
	if calm then
		return 0.55
	end
	return math.max(0, math.cos((t * 0.55 + phase) * 2 * math.pi)) ^ 2
end

return Flicker
