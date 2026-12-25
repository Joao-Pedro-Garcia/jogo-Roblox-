--!strict
--[[
	Arms — junta repouso, movimento e cena da mão em duas poses prontas para HandRig. Função pura do quadro atual.
	Braço esquerdo é calculado no espelho (x positivo = lado esquerdo da tela); quem desenha espelha de volta.
]]
local HandRig = require(script.Parent.HandRig)
local HoldScene = require(script.Parent.HoldScene)
local Poses = require(script.Parent.Poses)

local Arms = {}

export type Item = { style: Poses.Style, radius: number, base: Vector3, rest: Poses.Rest }
export type Input = {
	item: Item?,
	at: Vector3, -- deslocamento somado (corpo, balanço, inércia)
	turn: Vector3, -- graus
	leftAt: Vector3, -- balanço próprio da mão esquerda, já no espelho
	stow: number, -- 0 na mão, 1 fora da tela
	sample: Poses.Sample?,
	hold: HoldScene.Frame?,
	tremble: Vector3,
}
export type Output = { frame: CFrame, right: HandRig.Pose, left: HandRig.Pose, pale: HandRig.Pose? }

local v = Vector3.new
local SHOULDER = v(0.66, -1.5, 0.3)
local POLE = v(0.75, -0.75, 0.35) -- cotovelo para fora e para baixo
local LEFT_BASE = CFrame.lookAt(Vector3.zero, v(-0.28, 0.1, -1), Vector3.yAxis)
local EMPTY = Poses.Rest.empty

-- cena da mão (espaço da câmera, sem espelho)
local HELD_WRIST = v(-0.62, -0.66, -1.22)
local HELD_FORWARD, HELD_DORSAL = v(-0.1, 0.1, -1), v(0.12, 1, 0.3)
local PALE_CONTACT = v(-0.19, -0.125, -0.04) -- palma dela em relação ao centro da sua
local PALE_FORWARD, PALE_DORSAL = v(1, 0.02, -0.16), v(0.02, -1, 0.12)
local PALE_PALM = v(0, -0.06, -0.3)
local PALE_AWAY = v(-1.55, -0.34, 0.3) -- de onde ela vem: fora da borda esquerda, por baixo
local PALE_SHOULDER, PALE_POLE = v(-4.4, -1.1, -0.3), v(0, -0.6, 1)
local PALE_JOINTS = v(0.34, 1.02, 0.86) -- fecha pelas pontas, não pela base: dedos que passam por baixo e sobem
local PALE_OPEN, PALE_CLOSED, PALE_CRUSH = 0.04, 0.94, 1.06
local FLINCH = v(0.05, 0.07, 0.1)
local HELD_ENTER = 0.55 -- a sua mão só sobe quando a dela já está quase lá

local function scaled(curl: { number }, extra: number, factor: number): { number }
	local out = table.create(5, 0)
	for index = 1, 5 do
		out[index] = curl[index] * factor + extra
	end
	return out
end

local function smooth(x: number): number
	local t = math.clamp(x, 0, 1)
	return t * t * (3 - 2 * t)
end

function Arms.compose(input: Input): Output
	local item = input.item
	local sample = input.sample
	local style: Poses.Style = if item then item.style else "empty"
	local rest = if item then item.rest else EMPTY
	local at = rest.at + input.at + input.tremble
	local turn = rest.turn + input.turn
	local extra = 0
	if input.stow > 0 then
		at += Poses.Body.stowed.at * input.stow
		turn += Poses.Body.stowed.turn * input.stow
	end
	if sample then
		at += sample.at
		turn += sample.turn
		extra = sample.curl
	end
	local frame = Poses.frame(at, turn)
	local radius = if item then item.radius else 0
	local base = if item then item.base else Vector3.zero
	local grip = Poses.gripOf(style, radius)
	local right: HandRig.Pose = {
		hand = frame * Poses.handOn(style, radius, base),
		shoulder = SHOULDER,
		pole = POLE,
		curl = scaled(grip.curl, extra, 1),
		thumbIn = grip.thumbIn,
		spread = grip.spread,
	}

	-- esquerda: vazia na borda, apoiando objeto grande, ou ajudando no movimento
	local loose = Poses.gripOf("empty", 0)
	local leftFrame = Poses.frame(EMPTY.at + input.leftAt, EMPTY.turn)
	local left: HandRig.Pose = {
		hand = leftFrame * Poses.handOn("empty", 0, Vector3.zero),
		shoulder = SHOULDER,
		pole = POLE,
		curl = loose.curl,
		thumbIn = loose.thumbIn,
		spread = loose.spread,
	}
	if style == "two" then
		left.hand = HandRig.mirror(frame) * Poses.handOn("two", radius, v(-base.X, base.Y, base.Z))
		left.curl = right.curl
		left.thumbIn = right.thumbIn
		left.spread = right.spread
	end
	if sample and sample.leftWeight > 0 then
		local target = Poses.frame(sample.leftAt, sample.leftTurn) * LEFT_BASE
		left.hand = left.hand:Lerp(target, sample.leftWeight)
		local curl = table.create(5, 0)
		for index = 1, 5 do
			curl[index] = left.curl[index] + (sample.leftCurl - left.curl[index]) * sample.leftWeight
		end
		left.curl = curl
		left.thumbIn += (sample.leftCurl - left.thumbIn) * sample.leftWeight
	end

	local pale: HandRig.Pose? = nil
	local hold = input.hold
	if hold then
		-- a sua mão sobe ao encontro da dela sem você ter mandado
		local offer = smooth((hold.reach - HELD_ENTER) / (1 - HELD_ENTER))
		local wrist = HELD_WRIST + FLINCH * hold.flinch + input.tremble * (0.4 + hold.squeeze)
		local held = CFrame.lookAt(wrist, wrist + HELD_FORWARD, HELD_DORSAL)
		held *= CFrame.new(v(input.leftAt.X * -0.4, input.leftAt.Y * 0.4, 0))
		left.hand = left.hand:Lerp(HandRig.mirror(held), offer)
		local closing = (hold.fingers[2] + hold.fingers[3] + hold.fingers[4]) / 3
		local target = 0.2 + 0.14 * closing + 0.2 * hold.squeeze - 0.22 * hold.flinch
		local curl = table.create(5, 0)
		for index = 1, 5 do
			curl[index] = left.curl[index] + (target + (index - 3) * 0.015 - left.curl[index]) * offer
		end
		left.curl = curl
		left.spread = left.spread * (1 - offer) + (0.35 * hold.flinch - 0.4 * hold.squeeze) * offer

		local palm = held * CFrame.new(0, 0, -0.2)
		local contact = palm.Position + PALE_CONTACT + v(0, 0.018 * hold.squeeze, 0) + PALE_AWAY * (1 - hold.reach)
		-- quando ela ainda vem, a palma está meio virada para cima, oferecendo-se
		local rotation = CFrame.lookAt(Vector3.zero, PALE_FORWARD, PALE_DORSAL)
			* CFrame.Angles(math.rad(10 * (1 - hold.reach)), 0, math.rad(-16 * (1 - hold.reach)))
		local curls = table.create(5, 0)
		for index = 1, 5 do
			local waiting = PALE_OPEN + 0.05 * math.abs(index - 3)
			local closed = PALE_CLOSED + (PALE_CRUSH - PALE_CLOSED) * hold.squeeze
			curls[index] = waiting + (closed - waiting) * hold.fingers[index]
		end
		curls[1] = 0.1 + 0.75 * hold.fingers[1] + 0.12 * hold.stroke
		pale = {
			hand = rotation + (contact - rotation:VectorToWorldSpace(PALE_PALM)),
			shoulder = PALE_SHOULDER,
			pole = PALE_POLE,
			curl = curls,
			joints = PALE_JOINTS,
			thumbIn = 0.15 + 0.5 * hold.fingers[1] + 0.08 * hold.stroke,
			spread = 0.75 - 0.45 * hold.reach,
		}
	end
	return { frame = frame, right = right, left = left, pale = pale }
end

return Arms
