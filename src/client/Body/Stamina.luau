--!strict
-- Fôlego: regra pura (testada no Lune). Corre até esvaziar; depois de esvaziar, só volta a correr com um mínimo recuperado.
local Stamina = {}

export type State = { value: number, exhausted: boolean, rest: number }
export type Rules = {
	max: number, -- pontos de fôlego (já com a melhoria)
	drain: number, -- por segundo correndo
	regen: number, -- por segundo parado ou andando
	minToRun: number, -- pontos necessários para voltar a correr depois de esgotar
}

Stamina.REST_DELAY = 0.7 -- segundos ofegando antes de começar a recuperar
Stamina.STILL_BONUS = 1.35 -- parado recupera mais rápido que andando

function Stamina.new(): State
	return { value = 1, exhausted = false, rest = 0 }
end

function Stamina.canRun(state: State): boolean
	return not state.exhausted and state.value > 0
end

function Stamina.step(state: State, dt: number, running: boolean, moving: boolean, rules: Rules): State
	if running then
		state.rest = 0
		state.value = math.max(0, state.value - rules.drain / rules.max * dt)
		if state.value <= 0 then
			state.exhausted = true
		end
	else
		state.rest += dt
		if state.rest >= Stamina.REST_DELAY then
			local rate = rules.regen * (if moving then 1 else Stamina.STILL_BONUS)
			state.value = math.min(1, state.value + rate / rules.max * dt)
		end
		if state.exhausted and state.value * rules.max >= rules.minToRun then
			state.exhausted = false
		end
	end
	return state
end

return Stamina
