--!strict
--[[
	Mix — a parte pura (sem Roblox) do som e da percepção: combinação de abafamentos, prioridade de vozes,
	cadência de passos, histerese da música e letras que falham. Testada em tests/cliente_sentidos.spec.luau.
]]
local Mix = {}

export type Latch = { on: boolean, since: number }
export type LatchSpec = { enter: number, leave: number, enterAfter: number, leaveAfter: number }

-- Aproximação exponencial independente do quadro: `seconds` é o tempo para percorrer ~63% do caminho.
function Mix.approach(current: number, target: number, dt: number, seconds: number): number
	if seconds <= 0 or math.abs(target - current) < 1e-4 then
		return target
	end
	return target + (current - target) * math.exp(-dt / seconds)
end

-- Dois motivos de abafamento somam como duas paredes: cada um tira uma fração do que o outro deixou passar.
function Mix.combine(amounts: { [string]: number }): number
	local open = 1
	for _, amount in amounts do
		open *= 1 - math.clamp(amount, 0, 1)
	end
	return 1 - open
end

-- Quanto a Surdina abafa a esta distância. Curva côncava: percebe-se cedo, e o fim é quase total.
function Mix.muffleAt(distance: number, radius: number): number
	if distance >= radius then
		return 0
	end
	return 0.94 * (1 - distance / radius) ^ 0.7
end

-- Importância de uma voz: prioridade do grupo manda; dentro do grupo, o que chega mais alto ao ouvido.
function Mix.score(priority: number, volume: number, distance: number, minDistance: number, maxDistance: number): number
	if distance >= maxDistance then
		return 0
	end
	local heard = volume * math.min(1, minDistance / math.max(distance, 0.1))
	return priority * 10 + math.min(heard, 1) * 9
end

-- Distância percorrida entre dois passos, por postura. Correr alonga a passada além de acelerar o ritmo.
Mix.Stride = { crouch = 3.5, walk = 4.7, run = 6.3 } :: { [string]: number }
Mix.StepVolume = { crouch = 0.16, walk = 0.5, run = 0.95 } :: { [string]: number }

-- Acumula distância e diz quantos passos caíram. Parado, o pé já fica quase pronto: o primeiro passo sai logo.
function Mix.stride(accumulated: number, moved: number, stance: string, dt: number): (number, boolean)
	local stride = Mix.Stride[stance] or Mix.Stride.walk
	if dt <= 0 or moved / dt < 1.2 then
		return stride * 0.6, false
	end
	local total = accumulated + moved
	if total >= stride then
		-- um teleporte não vira uma rajada de passos
		return (total - stride) % stride, moved < stride * 2
	end
	return total, false
end

function Mix.latch(): Latch
	return { on = false, since = 0 }
end

-- Liga acima de `enter` mantido por `enterAfter`; desliga abaixo de `leave` por `leaveAfter`. Sem pisca-pisca de música.
function Mix.hysteresis(latch: Latch, value: number, dt: number, spec: LatchSpec): boolean
	local wants = if latch.on then value < spec.leave else value > spec.enter
	if not wants then
		latch.since = 0
		return latch.on
	end
	latch.since += dt
	if latch.since >= (if latch.on then spec.leaveAfter else spec.enterAfter) then
		latch.on = not latch.on
		latch.since = 0
	end
	return latch.on
end

-- Ruído determinístico 0..1 por balde de tempo: dá variação sem gerar números aleatórios a cada quadro.
function Mix.hash(a: number, b: number): number
	local h = bit32.bxor(bit32.band(math.floor(a) * 374761393, 0xFFFFFFFF), bit32.band(math.floor(b) * 668265263, 0xFFFFFFFF))
	h = bit32.band(bit32.bxor(h, bit32.rshift(h, 13)), 0xFFFF)
	h = bit32.band(h * 40503 + 12345, 0xFFFFFF)
	h = bit32.bxor(h, bit32.rshift(h, 7))
	return bit32.band(h, 0xFFFF) / 65536
end

local function graphemes(text: string): { string }
	local out = {}
	for _, code in utf8.codes(text) do
		table.insert(out, utf8.char(code))
	end
	return out
end

-- Letra latina, acentuadas incluídas (À até ʯ). Pontuação, travessão e "▇" ficam de fora.
local function isLetter(char: string): boolean
	local code = utf8.codepoint(char)
	return (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or (code >= 0xC0 and code <= 0x2AF)
end

-- Embaralha o miolo das palavras: a forma da placa continua certa, o sentido não. Números trocam de lugar também.
function Mix.scramble(text: string, seed: number): string
	local out = {}
	local word: { string } = {}
	local count = 0
	local function flush()
		count += 1
		if #word > 3 then
			-- rotação + trocas: garante resultado diferente do original sempre que as letras do miolo diferem
			local original = table.concat(word)
			for attempt = 0, 3 do
				for index = #word - 1, 3, -1 do
					local other = 2 + math.floor(Mix.hash(seed + attempt * 17 + count, index) * (index - 1))
					word[index], word[other] = word[other], word[index]
				end
				if table.concat(word) ~= original then
					break
				end
			end
		end
		table.move(word, 1, #word, #out + 1, out)
		table.clear(word)
	end
	for _, char in graphemes(text) do
		if isLetter(char) then
			table.insert(word, char)
		else
			flush()
			table.insert(out, char)
		end
	end
	flush()
	return table.concat(out)
end

-- Letras do mundo falhando (Arquivista): apaga a fração `mask` das letras, sempre as mesmas para a mesma semente.
function Mix.erase(text: string, mask: number, seed: number): string
	if mask <= 0 then
		return text
	end
	local out = {}
	for index, char in graphemes(text) do
		if isLetter(char) and Mix.hash(seed, index) < mask then
			table.insert(out, "▇")
		else
			table.insert(out, char)
		end
	end
	return table.concat(out)
end

-- Sussurro: o nome em minúsculas, espaçado, sem nada que pareça interface.
function Mix.whisper(name: string): string
	local chars = graphemes(string.lower(name))
	return "…" .. table.concat(chars, " ") .. "…"
end

return Mix
