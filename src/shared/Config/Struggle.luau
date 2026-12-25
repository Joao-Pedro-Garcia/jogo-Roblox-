--!strict
--[[
	Struggle — como se soltar sozinho de cada criatura. Seis gestos, um botão só: o que muda é QUANDO apertar, e cada um repete a lógica
	da criatura. O servidor julga; o cliente usa as mesmas contas só para mostrar a deixa.
	  puxar   qualquer aperto vale
	  calma   apertos com menos de `gap` segundos entre si fazem barulho: perdem o que se ganhou
	  escuro  só vale enquanto a luz está apagada (ciclo de `period`, apagada a partir de `dark`)
	  tres    três apertos e uma pausa de `gap`: o arquivista confere em lotes
	  parado  não apertar: ele afrouxa com o tempo; apertar o faz segurar mais forte
	  peso    a mobília torna a assentar: o que se ganhou escorre
]]
export type Mode = { mode: string, need: number, gap: number, period: number, dark: number, text: string, now: string?, wait: string? }

local function mode(kind: string, need: number, text: string, extra: { [string]: any }?): Mode
	local out: any = { mode = kind, need = need, text = text, gap = 0, period = 1, dark = 0 }
	for key, value in (extra or {}) :: { [string]: any } do
		out[key] = value
	end
	return out
end

local FORGIVE = 0.45 -- segundos de luz em que um puxão atrasado não custa nada
local SLOP = 0.75 -- a pausa exigida é menor que a mostrada: a rede encurta intervalos

local Struggle = {}
Struggle.Time = 16 -- segundos até acordar na recepção

Struggle.Of = {
	surdina = mode("calma", 8, "Ela ouve cada puxão. Um de cada vez, devagar.", { gap = 0.75, now = "AGORA", wait = "espere..." }),
	plantonista = mode("puxar", 30, "As correias são velhas. Puxe sem parar."),
	observado = mode(
		"escuro",
		10,
		"Ele só segura o que se vê. Puxe quando a luz apagar.",
		{ period = 2.4, dark = 1.2, now = "ESCURO: PUXE", wait = "não se mexa" }
	),
	arquivista = mode(
		"tres",
		12,
		"Ele confere de três em três. Três empurrões, uma pausa.",
		{ gap = 0.9, now = "EMPURRE", wait = "pausa..." }
	),
	acompanhante = mode("parado", 8, "Não puxe. Fique quieto até ele afrouxar a mão."),
	inquilino = mode("peso", 20, "A mobília torna a descer. Não pare de empurrar."),
} :: { [string]: Mode }

function Struggle.dark(rule: Mode, t: number): boolean
	return t % rule.period >= rule.dark
end

-- estado = { value, last, batch }. Devolve o progresso novo (0..need). `t` = segundos desde o começo da espera
function Struggle.pull(rule: Mode, state: any, t: number)
	local since = t - (state.last or -10)
	if rule.mode == "calma" then
		state.value += if since >= rule.gap * SLOP then 1 else -1.5
	elseif rule.mode == "escuro" then
		if Struggle.dark(rule, t) then
			state.value += 1
		elseif t % rule.period > FORGIVE then
			state.value -= 2 -- logo que acende ainda é reflexo ou rede, não descuido
		end
	elseif rule.mode == "tres" then
		if since >= rule.gap * SLOP then
			state.batch = 0
		end
		state.batch = (state.batch or 0) + 1
		state.value += if state.batch <= 3 then 1 else -2
	elseif rule.mode == "parado" then
		state.value -= 2.5
	else
		state.value += 1
	end
	state.last = t
	state.value = math.clamp(state.value, 0, rule.need)
end

function Struggle.rest(rule: Mode, state: any, dt: number)
	if rule.mode == "parado" then
		state.value = math.clamp(state.value + dt, 0, rule.need)
	elseif rule.mode == "peso" then
		state.value = math.max(0, state.value - 0.9 * dt)
	end
end

return Struggle
