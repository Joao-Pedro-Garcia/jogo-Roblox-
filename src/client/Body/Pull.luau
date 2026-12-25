--!strict
--[[
	Puxão do Acompanhante: combina o comando do jogador com a deriva. Regra pura.
	Resistir funciona no começo; a cada segundo de resistência a mão cede um pouco (`yield`), e largar o comando deixa o braço descansar.
]]
local Pull = {}

export type State = { yield: number }

Pull.YIELD_PER_SECOND = 0.055 -- quanto a resistência cansa
Pull.REST_PER_SECOND = 0.04
Pull.MAX_YIELD = 0.6 -- nunca tira o controle inteiro: isso é papel da captura

function Pull.new(): State
	return { yield = 0 }
end

-- command e direction: vetores no plano, |command| <= 1. Devolve a direção final (|v| <= 1).
function Pull.step(state: State, dt: number, command: Vector3, direction: Vector3?, strength: number): Vector3
	if not direction or strength <= 0 or direction.Magnitude < 1e-3 then
		state.yield = math.max(0, state.yield - Pull.REST_PER_SECOND * 4 * dt)
		return command
	end
	local along = direction.Unit
	local against = -math.min(0, command:Dot(along))
	if against > 0.1 then
		state.yield = math.min(Pull.MAX_YIELD, state.yield + Pull.YIELD_PER_SECOND * against * dt)
	else
		state.yield = math.max(0, state.yield - Pull.REST_PER_SECOND * dt)
	end
	local s = math.clamp(strength, 0, 1)
	local result = command * (1 - state.yield * s) + along * (s * (1 + state.yield))
	return if result.Magnitude > 1 then result.Unit else result
end

return Pull
