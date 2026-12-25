--!strict
--[[
	HoldScene — a linha do tempo da mão que segura a sua. Função pura: tempo e aperto entram, posições dos dedos saem.
	Ritmo pensado para a pessoa ter tempo de entender o que está vendo:
	  0,0 s  a mão aparece na borda, por baixo, devagar
	  1,3 s  hesita, como quem não sabe se pode
	  2,4 s  a palma encosta (a sua mão estremece)
	  2,7 s  os dedos fecham um por um, do mínimo ao indicador
	  4,6 s  o polegar pousa por último e faz um carinho
]]
local HoldScene = {}

HoldScene.TOUCH = 2.4
HoldScene.CLOSED = 5.4 -- todos os dedos fechados
HoldScene.RELEASE = 1.9 -- duração da soltura

export type Frame = {
	reach: number, -- 0 fora da tela, 1 encostada
	fingers: { number }, -- polegar, indicador, médio, anelar, mínimo: 0 aberto, 1 fechado
	flinch: number, -- 0..1 susto da sua mão no primeiro toque
	squeeze: number, -- 0..1 aperto que esmaga
	stroke: number, -- -1..1 carinho do polegar
}

local FINGER_START = { 4.45, 3.9, 3.5, 3.1, 2.7 }
local FINGER_TIME = { 0.95, 0.75, 0.75, 0.75, 0.75 }
local PAUSE_AT, PAUSE_END, PAUSE_REACH = 1.25, 1.75, 0.68

local function smooth(x: number): number
	local t = math.clamp(x, 0, 1)
	return t * t * (3 - 2 * t)
end

function HoldScene.reach(t: number): number
	if t <= PAUSE_AT then
		return PAUSE_REACH * smooth(t / PAUSE_AT)
	elseif t <= PAUSE_END then
		-- recua um dedo antes de se decidir
		return PAUSE_REACH - 0.035 * math.sin((t - PAUSE_AT) / (PAUSE_END - PAUSE_AT) * math.pi)
	end
	return PAUSE_REACH + (1 - PAUSE_REACH) * smooth((t - PAUSE_END) / (HoldScene.TOUCH - PAUSE_END))
end

-- t: segundos desde que pegou. releasing: segundos desde que soltou (nil enquanto segura).
function HoldScene.at(t: number, grip: number, releasing: number?): Frame
	local fingers = table.create(5, 0)
	for index = 1, 5 do
		fingers[index] = smooth((t - FINGER_START[index]) / FINGER_TIME[index])
	end
	local reach = HoldScene.reach(t)
	local settled = smooth((t - HoldScene.CLOSED) / 1.5)
	local squeeze = math.clamp(grip, 0, 1) * settled
	if releasing then
		for index = 1, 5 do
			-- solta na ordem inversa, contrariada
			fingers[index] *= 1 - smooth((releasing - (index - 1) * 0.12) / 0.45)
		end
		reach *= 1 - smooth((releasing - 0.7) / (HoldScene.RELEASE - 0.7))
		squeeze *= 1 - smooth(releasing / 0.3)
	end
	local since = t - HoldScene.TOUCH
	return {
		reach = reach,
		fingers = fingers,
		flinch = if since > 0 and not releasing then math.exp(-since * 5) * smooth(since / 0.06) else 0,
		squeeze = squeeze,
		stroke = math.sin(t * 0.9) * smooth((t - HoldScene.CLOSED) / 0.8) * (1 - squeeze) * (if releasing then 0 else 1),
	}
end

return HoldScene
