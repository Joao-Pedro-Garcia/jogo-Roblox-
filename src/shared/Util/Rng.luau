--!strict
--[[
	Gerador pseudoaleatório determinístico (xorshift128 de 32 bits). NÃO usar Random/math.random na geração:
	a mesma seed precisa produzir o mesmo mapa no Roblox, nos testes e daqui a um ano.
]]
export type Rng = {
	next: (self: Rng) -> number, -- [0, 1)
	int: (self: Rng, min: number, max: number) -> number, -- inclusivo
	range: (self: Rng, min: number, max: number) -> number,
	chance: (self: Rng, probability: number) -> boolean,
	pick: (self: Rng, list: { any }) -> any,
	shuffle: (self: Rng, list: { any }) -> { any }, -- embaralha no lugar e devolve
	weighted: (self: Rng, weights: { [string]: number }) -> string?, -- ordem de chaves estável
	fork: (self: Rng, label: string) -> Rng, -- fluxo independente: mudar um sistema não muda os outros
	seed: number,
}

local Rng = {} :: any
Rng.__index = Rng

local bxor, lshift, rshift, band = bit32.bxor, bit32.lshift, bit32.rshift, bit32.band

local function mix(value: number): number
	value = band(value, 0xFFFFFFFF)
	value = bxor(value, rshift(value, 16))
	value = band(value * 0x45D9, 0xFFFFFFFF)
	value = bxor(value, rshift(value, 15))
	value = band(value * 0x2C1B, 0xFFFFFFFF)
	value = bxor(value, rshift(value, 16))
	return value
end

function Rng.new(seed: number): Rng
	local s = band(math.floor(seed), 0xFFFFFFFF)
	local self: any = setmetatable({ seed = s }, Rng)
	self._x = mix(s + 0x9E37)
	self._y = mix(self._x + 0x79B9)
	self._z = mix(self._y + 0x7F4A)
	self._w = mix(self._z + 0x7C15)
	if self._x + self._y + self._z + self._w == 0 then
		self._w = 1
	end
	for _ = 1, 8 do
		self:next()
	end
	return self :: Rng
end

function Rng:next(): number
	local t = bxor(self._x, band(lshift(self._x, 11), 0xFFFFFFFF))
	self._x, self._y, self._z = self._y, self._z, self._w
	self._w = bxor(bxor(self._w, rshift(self._w, 19)), bxor(t, rshift(t, 8)))
	return self._w / 4294967296
end

function Rng:int(min: number, max: number): number
	return min + math.floor(self:next() * (max - min + 1))
end

function Rng:range(min: number, max: number): number
	return min + self:next() * (max - min)
end

function Rng:chance(probability: number): boolean
	return self:next() < probability
end

function Rng:pick(list)
	return list[self:int(1, #list)]
end

function Rng:shuffle(list)
	for index = #list, 2, -1 do
		local other = self:int(1, index)
		list[index], list[other] = list[other], list[index]
	end
	return list
end

function Rng:weighted(weights): string?
	local keys, total = {}, 0
	for key, weight in weights do
		if weight > 0 then
			table.insert(keys, key)
			total += weight
		end
	end
	if #keys == 0 then
		return nil
	end
	table.sort(keys)
	local roll = self:next() * total
	for _, key in keys do
		roll -= weights[key]
		if roll < 0 then
			return key
		end
	end
	return keys[#keys]
end

function Rng.hash(text: string): number
	local h = 2166136261
	for index = 1, #text do
		h = bxor(h, string.byte(text, index))
		-- FNV-1a em 32 bits sem perder precisão em double
		h = band(h * 403 + lshift(band(h, 0xFF), 24), 0xFFFFFFFF)
	end
	return h
end

function Rng:fork(label: string): Rng
	return Rng.new(bxor(self.seed, Rng.hash(label)))
end

return Rng
