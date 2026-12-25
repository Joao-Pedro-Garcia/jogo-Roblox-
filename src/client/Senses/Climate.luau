--!strict
--[[
	Climate — a cor do ar como função pura: instalação + setor + Vacância + pupila -> valores de Lighting.
	Regra dura: o jogador sempre enxerga o suficiente. MIN_AMBIENT é o piso de luminância, em qualquer combinação.
]]
local Mix = require(script.Parent.Mix)

local Climate = {}

export type Triple = { number }
export type Look = { ambient: Triple, fog: Triple, exposure: number, density: number, haze: number }

Climate.MIN_AMBIENT = 0.16 -- luminância mínima do Ambient (0..1)
local AMBIENT_GAIN = 1.7
local SECTOR_MIX = 0.16 -- quanto a cor da lâmpada do setor tinge o ambiente
local BASE_EXPOSURE = 0.3
local PUPIL_GAIN = 0.75 -- exposição extra com a pupila aberta
local ALARM_AMBIENT = { 0.17, 0.075, 0.06 }

function Climate.luminance(color: Triple): number
	return 0.2126 * color[1] + 0.7152 * color[2] + 0.0722 * color[3]
end

local function mix(a: Triple, b: Triple, k: number): Triple
	return { a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k }
end

function Climate.expedition(ambient255: Triple, fog255: Triple, sectorLight: Triple?, vacancy: number, pupil: number, alarm: number): Look
	local gain = AMBIENT_GAIN / 255
	local ambient: Triple = { ambient255[1] * gain, ambient255[2] * gain, ambient255[3] * gain }
	if sectorLight then
		-- só a COR do setor entra; o brilho continua o da instalação
		local level = Climate.luminance(ambient)
		local scale = level / math.max(Climate.luminance(sectorLight), 1)
		ambient = mix(ambient, { sectorLight[1] * scale, sectorLight[2] * scale, sectorLight[3] * scale }, SECTOR_MIX)
	end
	ambient = mix(ambient, ALARM_AMBIENT, 0.6 * alarm)
	local darken = 1 - 0.18 * math.clamp(vacancy, 0, 1)
	ambient = { ambient[1] * darken, ambient[2] * darken, ambient[3] * darken }
	local lift = Climate.MIN_AMBIENT / math.max(Climate.luminance(ambient), 0.001)
	if lift > 1 then
		ambient = { ambient[1] * lift, ambient[2] * lift, ambient[3] * lift }
	end
	return {
		ambient = ambient,
		fog = mix({ fog255[1] / 255, fog255[2] / 255, fog255[3] / 255 }, ALARM_AMBIENT, 0.4 * alarm),
		exposure = BASE_EXPOSURE + PUPIL_GAIN * math.clamp(pupil, 0, 1),
		density = 0.3 + 0.08 * math.clamp(vacancy, 0, 1),
		haze = 1.2 + vacancy,
	}
end

-- Depósito 9: o único lugar morno do jogo.
function Climate.base(): Look
	return { ambient = { 0.24, 0.205, 0.165 }, fog = { 0.2, 0.17, 0.135 }, exposure = 0.35, density = 0.18, haze = 0.6 }
end

local SETTLE = 0.9 -- segundos para o clima acompanhar uma mudança de setor

function Climate.blend(from: Look, to: Look, dt: number): Look
	local function triple(a: Triple, b: Triple): Triple
		return {
			Mix.approach(a[1], b[1], dt, SETTLE),
			Mix.approach(a[2], b[2], dt, SETTLE),
			Mix.approach(a[3], b[3], dt, SETTLE),
		}
	end
	return {
		ambient = triple(from.ambient, to.ambient),
		fog = triple(from.fog, to.fog),
		exposure = Mix.approach(from.exposure, to.exposure, dt, 0.25), -- a pupila já tem a própria demora
		density = Mix.approach(from.density, to.density, dt, SETTLE),
		haze = Mix.approach(from.haze, to.haze, dt, SETTLE),
	}
end

return Climate
