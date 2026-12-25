--!strict
--[[
	Molas analíticas (estáveis em qualquer dt): o corpo em primeira pessoa inteiro se move com elas.
	Solução fechada do oscilador amortecido — nada de integração por Euler, que explode quando o jogo engasga.
]]
export type Spring<T> = {
	position: T,
	velocity: T,
	target: T,
	frequency: number, -- Hz
	damping: number, -- 1 = crítica (sem passar do ponto), < 1 balança
	step: (self: Spring<T>, dt: number) -> T,
	impulse: (self: Spring<T>, velocity: T) -> (),
	snap: (self: Spring<T>, value: T) -> (),
}

local Spring = {} :: any
Spring.__index = Spring

local MAX_DT = 0.25 -- depois de um engasgo longo, a mola assenta em vez de saltar

-- Serve para number e Vector3: só usa +, - e multiplicação por escalar.
function Spring.new<T>(initial: T, frequency: number, damping: number): Spring<T>
	return setmetatable({
		position = initial,
		velocity = (initial :: any) * 0,
		target = initial,
		frequency = frequency,
		damping = damping,
	}, Spring) :: any
end

function Spring:step(dt: number): any
	local d = self.damping
	local w = self.frequency * 2 * math.pi
	local h = math.clamp(dt, 0, MAX_DT)
	local offset = self.position - self.target
	local v = self.velocity
	local decay = math.exp(-d * w * h)
	if math.abs(d - 1) < 1e-3 then
		local k = v + offset * w
		self.position = self.target + (offset + k * h) * decay
		self.velocity = (v - k * (w * h)) * decay
	elseif d < 1 then
		local wd = w * math.sqrt(1 - d * d)
		local s, c = math.sin(wd * h), math.cos(wd * h)
		local k = (v + offset * (d * w)) * (1 / wd)
		self.position = self.target + (offset * c + k * s) * decay
		self.velocity = ((k * wd - offset * (d * w)) * c - (offset * wd + k * (d * w)) * s) * decay
	else
		local root = w * math.sqrt(d * d - 1)
		local r1, r2 = -d * w + root, -d * w - root
		local b = (v - offset * r1) * (1 / (r2 - r1))
		local a = offset - b
		local e1, e2 = math.exp(r1 * h), math.exp(r2 * h)
		self.position = self.target + a * e1 + b * e2
		self.velocity = a * (r1 * e1) + b * (r2 * e2)
	end
	return self.position
end

function Spring:impulse(velocity: any)
	self.velocity += velocity
end

function Spring:snap(value: any)
	self.position = value
	self.target = value
	self.velocity = value * 0
end

return Spring
