--!strict
--[[
	Quality — nível visual e sonoro efetivo ("low" | "medium" | "high"). Parte do aparelho e
	corrige pelo tempo de quadro medido: cai rápido, sobe devagar, e desiste depois de quedas repetidas.
]]
local Quality = {}

Quality.Levels = { "low", "medium", "high" }

local DROP_FPS = 34
local RAISE_FPS = 55
local DROP_AFTER = 4 -- segundos ruins seguidos
local RAISE_AFTER = 18
local MAX_REGRETS = 2 -- quantas vezes subir e ter de descer antes de parar de tentar

export type Tuner = { level: number, cap: number, bad: number, good: number, regrets: number, fps: number }

function Quality.tuner(start: number, cap: number): Tuner
	return { level = start, cap = cap, bad = 0, good = 0, regrets = 0, fps = 60 }
end

function Quality.step(tuner: Tuner, dt: number): number
	-- travada isolada (carregando mapa, aba em segundo plano) não conta
	if dt <= 0 or dt > 0.5 then
		return tuner.level
	end
	tuner.fps += (1 / dt - tuner.fps) * math.min(1, dt * 1.5)
	if tuner.fps < DROP_FPS then
		tuner.bad += dt
		tuner.good = 0
	elseif tuner.fps > RAISE_FPS then
		tuner.good += dt
		tuner.bad = 0
	else
		tuner.bad = 0
		tuner.good = 0
	end
	if tuner.bad >= DROP_AFTER and tuner.level > 1 then
		tuner.level -= 1
		tuner.regrets += 1
		tuner.bad = 0
	elseif tuner.good >= RAISE_AFTER and tuner.level < tuner.cap and tuner.regrets < MAX_REGRETS then
		tuner.level += 1
		tuner.good = 0
	end
	return tuner.level
end

-- Ponto de partida pelo aparelho. Celular nunca passa de médio: bateria e calor importam mais que sombra.
function Quality.device(touch: boolean, keyboard: boolean, shortSide: number): (number, number)
	if touch and not keyboard then
		if shortSide < 600 then
			return 1, 2
		end
		return 2, 2
	end
	return 2, 3
end

local current: string = "medium"
local tuner: Tuner? = nil
local applied: string? = nil

function Quality.level(): string
	return current
end

-- Chamado a cada quadro por Lights. Devolve true quando o nível mudou.
-- O ajuste do jogador é um TETO: o jogo desce sozinho se o aparelho não acompanhar. "auto" = teto do aparelho.
function Quality.update(setting: string, dt: number, describe: () -> (boolean, boolean, number)): boolean
	if applied ~= setting or not tuner then
		local start, cap = Quality.device(describe())
		local chosen = table.find(Quality.Levels, setting)
		-- escolha feita no meio do jogo é obedecida na hora; a primeira, só depois de medir o aparelho
		tuner = if chosen then Quality.tuner(if applied then chosen else math.min(start, chosen), chosen) else Quality.tuner(start, cap)
		applied = setting
	end
	local target = Quality.Levels[Quality.step(tuner :: Tuner, dt)]
	local changed = target ~= current
	current = target
	return changed
end

return Quality
