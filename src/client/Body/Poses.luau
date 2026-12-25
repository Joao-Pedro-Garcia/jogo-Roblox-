--!strict
--[[
	Poses — onde as mãos ficam e como se mexem. Só dados e contas puras (testável no Lune, sem Instance).

	"Quadro da pega" (G): o ponto do objeto que a mão segura, no espaço da câmera (-Z para a frente, +Y para cima).
	O objeto é desenhado em G * GripOffset; a mão se encaixa em volta de G conforme o estilo da pega.
]]
local Poses = {}

export type Style = "barrel" | "post" | "bar" | "rail" | "knob" | "pinch" | "tray" | "two" | "empty"
export type Rest = { at: Vector3, turn: Vector3 }
export type Key = { t: number, at: Vector3?, turn: Vector3?, curl: number?, left: LeftKey? }
export type LeftKey = { weight: number, at: Vector3, turn: Vector3, curl: number }
export type Track = { seconds: number, keys: { Key }, hideAt: number? }
export type Sample = { at: Vector3, turn: Vector3, curl: number, leftWeight: number, leftAt: Vector3, leftTurn: Vector3, leftCurl: number }

local v = Vector3.new

-- Estilo por objeto; o que não está aqui é decidido pelo tamanho em styleOf().
local STYLE = {
	lanterna = "barrel",
	sinalizador = "barrel",
	pe_de_cabra = "barrel",
	alicate = "barrel",
	holofote = "rail",
	lampiao = "bar",
	kit_reparo = "bar",
	bandagem = "bar",
	radio = "post",
	vacuometro = "post",
	metronomo = "post",
	flash = "post",
	sensor = "post",
	pilhas = "post",
	fusivel = "post",
	carimbo = "knob",
	cracha = "pinch",
	gazua = "pinch",
	chave_ambulancia = "pinch",
	chave_porta = "pinch",
} :: { [string]: Style }
-- meia espessura do objeto no ponto da pega
local RADIUS: { [string]: number } = {
	lanterna = 0.14,
	sinalizador = 0.085,
	pe_de_cabra = 0.055,
	alicate = 0.2,
	holofote = 0.055,
	lampiao = 0.03,
	kit_reparo = 0.045,
	bandagem = 0.03,
	radio = 0.21,
	vacuometro = 0.12,
	metronomo = 0.28,
	flash = 0.11,
	sensor = 0.21,
	pilhas = 0.27,
	fusivel = 0.15,
	carimbo = 0.13,
}

Poses.Rest = {
	barrel = { at = v(0.6, -0.55, -1.3), turn = v(4, 5, 0) },
	post = { at = v(0.56, -0.6, -1.3), turn = v(0, 14, -4) },
	bar = { at = v(0.72, -0.42, -1.45), turn = v(0, 10, 0) },
	rail = { at = v(0.7, -0.34, -1.25), turn = v(2, 5, 0) },
	knob = { at = v(0.6, -0.45, -1.35), turn = v(0, 12, 0) },
	pinch = { at = v(0.52, -0.5, -1.2), turn = v(8, 8, 0) },
	tray = { at = v(0.55, -0.55, -1.35), turn = v(0, 10, 0) },
	two = { at = v(0, -0.78, -1.75), turn = v(0, 0, 0) },
	empty = { at = v(0.86, -0.92, -1.35), turn = v(0, 0, 0) },
} :: { [string]: Rest }

-- Aparelhos que se leem de perto ficam um pouco mais altos e centrais
Poses.RestFor = {
	vacuometro = { at = v(0.44, -0.62, -1.2), turn = v(0, 12, -2) },
	cracha = { at = v(0.55, -0.62, -1.2), turn = v(-10, 0, -6) },
	metronomo = { at = v(0.6, -0.78, -1.45), turn = v(0, 14, 0) },
	sensor = { at = v(0.66, -0.62, -1.5), turn = v(0, 8, 0) },
} :: { [string]: Rest }

-- Deslocamentos de corpo inteiro somados ao repouso
Poses.Body = {
	run = { at = v(-0.1, -0.2, 0.14), turn = v(-14, 16, 6) },
	crouch = { at = v(-0.04, 0.05, 0.08), turn = v(0, 3, 4) },
	stowed = { at = v(0.12, -1.15, 0.35), turn = v(-38, 0, 0) }, -- fora da tela: trocar, guardar
	on_cracha = { at = v(-0.22, 0.26, -0.28), turn = v(6, 0, 4) }, -- crachá erguido enquanto está sendo mostrado
	wall = { at = v(0.02, -0.12, 0.42), turn = v(16, 10, 0) }, -- parede perto: recolhe em vez de atravessar
} :: { [string]: Rest }

local SIZE_ONE_HAND, SIZE_TWO_HANDS = 1.35, 1.75

function Poses.styleOf(id: string, size: Vector3, twoHands: boolean): Style
	if twoHands then
		return "two"
	end
	local known: Style? = STYLE[id]
	if known then
		return known
	end
	if string.sub(id, 1, 4) == "doc_" or id == "poster_rule" or size.Y < 0.16 then
		return "pinch"
	end
	return if size.Y > math.max(size.X, size.Z) * 1.05 and size.X < 0.62 then "post" else "tray"
end

function Poses.radiusOf(id: string, style: Style, size: Vector3): number
	return RADIUS[id] or (if style == "two" then size.X / 2 elseif style == "pinch" then 0.02 else math.clamp(size.X / 2, 0.05, 0.3))
end

-- Objetos maiores que o campo de visão encolhem só na sua mão
function Poses.scaleFor(size: Vector3, twoHands: boolean): number
	local biggest = math.max(size.X, size.Y, size.Z)
	return math.min(1, (if twoHands then SIZE_TWO_HANDS else SIZE_ONE_HAND) / math.max(biggest, 0.01))
end

local PALM = v(0, -0.1, -0.24) -- centro do lado de dentro da palma, no espaço da mão

local function orient(forward: Vector3, dorsal: Vector3, contact: Vector3): CFrame
	local rotation = CFrame.lookAt(Vector3.zero, forward, dorsal)
	return rotation + (contact - rotation:VectorToWorldSpace(PALM))
end

-- Mão direita em volta da pega. base: centro da base do objeto no quadro G (para apoiar por baixo).
function Poses.handOn(style: Style, radius: number, base: Vector3): CFrame
	if style == "barrel" then
		return orient(v(-0.08, -0.5, -0.86), v(1, 0.12, 0), v(radius, -0.01, 0))
	elseif style == "post" then
		return orient(v(-0.12, 0.16, -1), v(1, 0.05, 0.1), v(radius, 0, 0.02))
	elseif style == "bar" then
		return orient(v(-0.1, 0.1, -1), v(0, 1, 0.1), v(0, radius, 0.01))
	elseif style == "rail" then
		return orient(v(-0.72, 0.08, -0.7), v(0.1, 1, 0), v(0.02, radius, 0))
	elseif style == "knob" then
		return orient(v(-0.1, -0.25, -1), v(0, 1, -0.2), v(0, radius * 0.9, 0.03))
	elseif style == "pinch" then
		return orient(v(-0.22, 0.86, -0.46), v(0.35, 0.3, -0.9), v(0.04, -0.12, -0.02))
	elseif style == "tray" then
		return orient(v(-0.2, 0.14, -1), v(0.18, -1, -0.12), base + v(0.02, -0.01, 0.04))
	elseif style == "two" then
		return orient(v(-0.3, 0.12, -1), v(0.86, -0.5, 0), v(radius, base.Y + 0.28, 0.05))
	end
	return CFrame.lookAt(Vector3.zero, v(-0.3, -0.12, -1), v(0.35, 1, 0.1))
end

export type Grip = { curl: { number }, thumbIn: number, spread: number }
function Poses.gripOf(style: Style, radius: number): Grip
	local wrap = math.clamp(0.9 - radius * 1.55, 0.36, 0.86)
	if style == "pinch" then
		return { curl = { 0.25, 0.42, 0.5, 0.56, 0.6 }, thumbIn = 0.75, spread = 0.1 }
	elseif style == "tray" then
		return { curl = { 0.05, 0.16, 0.14, 0.17, 0.22 }, thumbIn = 0.05, spread = 0.7 }
	elseif style == "two" then
		return { curl = { 0.1, 0.3, 0.32, 0.34, 0.36 }, thumbIn = 0.1, spread = 0.4 }
	elseif style == "empty" then
		return { curl = { 0.18, 0.26, 0.33, 0.39, 0.44 }, thumbIn = 0.25, spread = 0.3 }
	end
	return { curl = { 0.5, wrap * 0.94, wrap, wrap * 1.03, wrap * 1.08 }, thumbIn = 0.62, spread = 0.1 }
end

-- ===== movimentos =====
local L = function(weight: number, at: Vector3, turn: Vector3, curl: number): LeftKey
	return { weight = weight, at = at, turn = turn, curl = curl }
end
-- mão esquerda é descrita no espelho: x positivo = lado esquerdo da tela
Poses.Tracks = {
	toggle = {
		seconds = 0.3,
		keys = { { t = 0 }, { t = 0.1, at = v(0, -0.015, 0.02), turn = v(4, 0, 0), curl = 0.25 }, { t = 0.3 } },
	},
	use = {
		seconds = 0.5,
		keys = { { t = 0 }, { t = 0.18, at = v(-0.08, 0.05, -0.22), turn = v(-6, 4, 0), curl = 0.1 }, { t = 0.5 } },
	},
	talk = {
		seconds = 1.5,
		keys = {
			{ t = 0 },
			{ t = 0.28, at = v(-0.36, 0.16, 0.34), turn = v(-10, 16, 8), curl = 0.12 },
			{ t = 1.15, at = v(-0.35, 0.15, 0.34), turn = v(-9, 15, 8), curl = 0.12 },
			{ t = 1.5 },
		},
	},
	show = {
		seconds = 0.7,
		keys = { { t = 0 }, { t = 0.2, at = v(-0.06, 0.08, -0.16), turn = v(-5, 0, 0) }, { t = 0.7 } },
	},
	stamp = {
		seconds = 1.05,
		keys = {
			{ t = 0 },
			{ t = 0.3, at = v(-0.28, 0.32, 0.02), turn = v(16, 0, 0), left = L(1, v(0.16, -0.6, -1.25), v(0, 0, 178), 0.12) },
			{
				t = 0.42,
				at = v(-0.42, -0.02, -0.02),
				turn = v(-8, 0, 0),
				curl = 0.15,
				left = L(1, v(0.16, -0.66, -1.25), v(0, 0, 178), 0.2),
			},
			{
				t = 0.62,
				at = v(-0.42, -0.02, -0.02),
				turn = v(-8, 0, 0),
				curl = 0.15,
				left = L(1, v(0.16, -0.64, -1.25), v(0, 0, 178), 0.16),
			},
			{ t = 1.05 },
		},
	},
	wind = {
		seconds = 1.7,
		keys = {
			{ t = 0 },
			{ t = 0.3, at = v(-0.22, 0.12, 0), turn = v(0, -10, 0), left = L(1, v(-0.02, -0.42, -1.3), v(10, -70, 20), 0.55) },
			{ t = 0.55, at = v(-0.22, 0.12, 0), turn = v(0, -10, 2), left = L(1, v(-0.02, -0.42, -1.3), v(10, -70, -50), 0.55) },
			{ t = 0.75, at = v(-0.22, 0.12, 0), turn = v(0, -10, 0), left = L(1, v(-0.02, -0.42, -1.3), v(10, -70, 25), 0.45) },
			{ t = 1.0, at = v(-0.22, 0.12, 0), turn = v(0, -10, 2), left = L(1, v(-0.02, -0.42, -1.3), v(10, -70, -50), 0.55) },
			{ t = 1.2, at = v(-0.22, 0.12, 0), turn = v(0, -10, 0), left = L(1, v(-0.02, -0.42, -1.3), v(10, -70, 25), 0.45) },
			{ t = 1.7 },
		},
	},
	flash = {
		seconds = 0.8,
		keys = {
			{ t = 0 },
			{ t = 0.09, at = v(-0.26, 0.3, -0.12), turn = v(0, -8, 0), curl = 0.15 },
			{ t = 0.16, at = v(-0.24, 0.36, 0.16), turn = v(18, -6, 4), curl = 0.15 },
			{ t = 0.42, at = v(-0.2, 0.22, 0), turn = v(3, -4, 0) },
			{ t = 0.8 },
		},
	},
	throw = {
		seconds = 0.95,
		hideAt = 0.44,
		keys = {
			{ t = 0 },
			{ t = 0.26, at = v(0.16, 0.42, 0.62), turn = v(62, -12, -10), curl = 0.1 },
			{ t = 0.44, at = v(-0.3, 0.34, -0.62), turn = v(-34, 8, 0), curl = -0.5 },
			{ t = 0.62, at = v(-0.38, -0.02, -0.46), turn = v(-52, 10, 0), curl = -0.4 },
			{ t = 0.95 },
		},
	},
	force = {
		seconds = 1.8,
		keys = {
			{ t = 0 },
			{ t = 0.3, at = v(-0.34, 0.16, -0.3), turn = v(10, 30, 60), left = L(1, v(0.08, -0.5, -1.35), v(-10, 0, 80), 0.75) },
			{ t = 0.6, at = v(-0.46, 0.1, -0.12), turn = v(4, 55, 64), curl = 0.1, left = L(1, v(0.16, -0.52, -1.2), v(-10, 0, 80), 0.85) },
			{ t = 0.85, at = v(-0.36, 0.15, -0.3), turn = v(10, 34, 60), left = L(1, v(0.08, -0.5, -1.35), v(-10, 0, 80), 0.75) },
			{
				t = 1.25,
				at = v(-0.55, 0.06, 0.02),
				turn = v(2, 72, 66),
				curl = 0.15,
				left = L(1, v(0.24, -0.54, -1.08), v(-10, 0, 80), 0.9),
			},
			{ t = 1.8 },
		},
	},
	cut = {
		seconds = 0.95,
		keys = {
			{ t = 0 },
			{ t = 0.28, at = v(-0.34, 0.12, -0.3), turn = v(2, 4, 0), curl = -0.2, left = L(1, v(0.06, -0.52, -1.4), v(-20, 0, 60), 0.55) },
			{
				t = 0.42,
				at = v(-0.36, 0.06, -0.22),
				turn = v(-4, 4, 0),
				curl = 0.25,
				left = L(1, v(0.0, -0.54, -1.34), v(-20, 0, 60), 0.85),
			},
			{
				t = 0.6,
				at = v(-0.36, 0.07, -0.22),
				turn = v(-3, 4, 0),
				curl = 0.25,
				left = L(1, v(0.0, -0.54, -1.34), v(-20, 0, 60), 0.85),
			},
			{ t = 0.95 },
		},
	},
	pick = {
		seconds = 1.6,
		keys = {
			{ t = 0 },
			{ t = 0.3, at = v(-0.3, 0.12, -0.22), turn = v(0, 6, 8), left = L(1, v(0.06, -0.42, -1.4), v(24, 10, 40), 0.6) },
			{ t = 0.6, at = v(-0.3, 0.13, -0.24), turn = v(2, 6, -10), left = L(1, v(0.06, -0.41, -1.41), v(24, 10, 34), 0.62) },
			{ t = 0.95, at = v(-0.3, 0.12, -0.23), turn = v(-1, 5, 14), left = L(1, v(0.06, -0.42, -1.4), v(24, 10, 44), 0.58) },
			{ t = 1.25, at = v(-0.3, 0.13, -0.24), turn = v(1, 6, -4), left = L(1, v(0.06, -0.42, -1.41), v(24, 10, 36), 0.62) },
			{ t = 1.6 },
		},
	},
	repair = {
		seconds = 1.6,
		keys = {
			{ t = 0 },
			{ t = 0.3, at = v(0, -0.22, 0), turn = v(0, 10, 0), left = L(1, v(0.12, -0.35, -1.5), v(16, 8, 20), 0.7) },
			{ t = 0.6, at = v(0, -0.22, 0), turn = v(0, 10, 0), left = L(1, v(0.1, -0.34, -1.58), v(16, 8, 70), 0.75) },
			{ t = 0.9, at = v(0, -0.22, 0), turn = v(0, 10, 0), left = L(1, v(0.12, -0.35, -1.5), v(16, 8, 15), 0.7) },
			{ t = 1.2, at = v(0, -0.22, 0), turn = v(0, 10, 0), left = L(1, v(0.1, -0.34, -1.58), v(16, 8, 75), 0.75) },
			{ t = 1.6 },
		},
	},
	bandage = {
		seconds = 1.8,
		keys = {
			{ t = 0 },
			{ t = 0.35, at = v(-0.2, -0.05, 0.05), turn = v(0, 8, 0), left = L(1, v(0.1, -0.5, -1.25), v(20, -20, 60), 0.3) },
			{ t = 0.7, at = v(-0.24, 0.02, 0.05), turn = v(0, 8, 6), left = L(1, v(-0.06, -0.34, -1.3), v(30, -20, 100), 0.45) },
			{ t = 1.05, at = v(-0.2, -0.05, 0.05), turn = v(0, 8, 0), left = L(1, v(0.1, -0.52, -1.2), v(20, -20, 60), 0.3) },
			{ t = 1.4, at = v(-0.24, 0.02, 0.05), turn = v(0, 8, 6), left = L(1, v(-0.06, -0.34, -1.3), v(30, -20, 100), 0.45) },
			{ t = 1.8 },
		},
	},
	place = {
		seconds = 0.75,
		hideAt = 0.42,
		keys = {
			{ t = 0 },
			{ t = 0.4, at = v(-0.32, -0.36, -0.5), turn = v(-16, 4, 0) },
			{ t = 0.52, at = v(-0.3, -0.28, -0.42), turn = v(-12, 4, 0), curl = -0.45 },
			{ t = 0.75 },
		},
	},
	pickup = {
		seconds = 0.55,
		keys = {
			{ t = 0 },
			{ t = 0.2, left = L(1, v(0.28, -0.42, -1.75), v(-8, 0, 20), 0.05) },
			{ t = 0.32, left = L(1, v(0.28, -0.44, -1.7), v(-6, 0, 24), 0.75) },
			{ t = 0.55 },
		},
	},
	give = {
		seconds = 0.85,
		keys = {
			{ t = 0 },
			{ t = 0.32, at = v(-0.4, 0.14, -0.46), turn = v(4, 14, 0) },
			{ t = 0.55, at = v(-0.4, 0.13, -0.46), turn = v(4, 14, 0), curl = -0.4 },
			{ t = 0.85 },
		},
	},
	read = {
		seconds = 1.1,
		keys = {
			{ t = 0 },
			{ t = 0.3, at = v(-0.32, 0.22, 0.14), turn = v(8, 10, 4) },
			{ t = 0.8, at = v(-0.32, 0.22, 0.14), turn = v(8, 10, 4) },
			{ t = 1.1 },
		},
	},
	raise = {
		seconds = 0.45,
		keys = { { t = 0, at = v(0.05, -0.7, 0.2), turn = v(-30, 0, 0) }, { t = 0.3, at = v(0, 0.03, 0), turn = v(4, 0, 0) }, { t = 0.45 } },
	},
} :: { [string]: Track }

-- Movimento de "usar" próprio de cada aparelho
Poses.UseFor = {
	lanterna = "toggle",
	holofote = "toggle",
	lampiao = "toggle",
	vacuometro = "toggle",
	radio = "talk",
	cracha = "show",
	carimbo = "stamp",
	metronomo = "wind",
	flash = "flash",
	sinalizador = "throw",
	pe_de_cabra = "force",
	alicate = "cut",
	gazua = "pick",
	kit_reparo = "repair",
	bandagem = "bandage",
	pilhas = "repair",
	sensor = "place",
	calco = "place",
} :: { [string]: string }

local function ease(x: number): number
	return x * x * (3 - 2 * x)
end

function Poses.sample(track: Track, t: number): Sample
	local keys = track.keys
	local a, b = keys[1], keys[#keys]
	for index = 1, #keys - 1 do
		if t >= keys[index].t and t <= keys[index + 1].t then
			a, b = keys[index], keys[index + 1]
			break
		end
	end
	if t >= keys[#keys].t then
		a = keys[#keys]
		b = a
	end
	local alpha = if b.t > a.t then ease(math.clamp((t - a.t) / (b.t - a.t), 0, 1)) else 0
	local zero = Vector3.zero
	-- a mão esquerda só ganha peso: chave sem `left` herda a posição da vizinha, para não cruzar a tela ao entrar
	local la, lb = a.left or b.left, b.left or a.left
	return {
		at = (a.at or zero):Lerp(b.at or zero, alpha),
		turn = (a.turn or zero):Lerp(b.turn or zero, alpha),
		curl = (a.curl or 0) + ((b.curl or 0) - (a.curl or 0)) * alpha,
		leftWeight = (if a.left then a.left.weight else 0) * (1 - alpha) + (if b.left then b.left.weight else 0) * alpha,
		leftAt = if la and lb then la.at:Lerp(lb.at, alpha) else zero,
		leftTurn = if la and lb then la.turn:Lerp(lb.turn, alpha) else zero,
		leftCurl = if la and lb then la.curl + (lb.curl - la.curl) * alpha else 0,
	}
end

function Poses.frame(at: Vector3, turn: Vector3): CFrame
	return CFrame.new(at) * CFrame.Angles(math.rad(turn.X), math.rad(turn.Y), math.rad(turn.Z))
end

-- Qual movimento tocar para um pedido vindo do servidor ou de outro controlador
function Poses.resolve(animation: string, itemId: string?): string
	if animation == "use" and itemId and Poses.UseFor[itemId] then
		return Poses.UseFor[itemId]
	elseif Poses.Tracks[animation] then
		return animation
	end
	return Poses.UseFor[animation] or "use"
end

return Poses
