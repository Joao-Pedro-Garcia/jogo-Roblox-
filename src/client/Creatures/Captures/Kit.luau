--!strict
--[[
	Kit — ferramentas das cenas de captura. Uma cena devolve { grab, hold, rescue, death }, cada fase com:
	  beats  = { { segundos, function(ctx) } }         acontecimentos únicos (som, efeito, luz)
	  body   = function(ctx, t) -> CFrame, Pose, escala?, achatamento?     corpo da vítima (quem assiste vê)
	  eye    = function(ctx, t) -> CFrame               câmera da vítima
	  step   = function(ctx, t, dt)                     móveis de cena, por quadro
	  look   = { yaw, pitch }                           quanto a vítima pode mover o olhar, em graus
	ctx: frame (chão no instante da captura), base (chão atual do servidor), data, duration, me, calm (reduzir clarões),
	     creature() raiz visível da criatura, joint(nome), props (pasta limpa no fim), keep (pasta que fica até o fim da expedição), mem
]]
local Kit = {}

function Kit.ease(x: number): number
	local t = math.clamp(x, 0, 1)
	return t * t * (3 - 2 * t)
end
function Kit.ramp(t: number, from: number, to: number): number
	return Kit.ease((t - from) / (to - from))
end
-- acelera como quem é puxado: devagar e de repente
function Kit.yank(x: number): number
	local t = math.clamp(x, 0, 1)
	return t * t * t
end
function Kit.wave(t: number, period: number, phase: number?): number
	return math.sin((t / period + (phase or 0)) * math.pi * 2)
end
function Kit.up(frame: CFrame, y: number): CFrame
	return frame * CFrame.new(0, y, 0)
end
function Kit.look(from: Vector3, to: Vector3, up: Vector3?): CFrame
	local delta = to - from
	if delta.Magnitude < 0.01 then
		return CFrame.new(from)
	end
	local above = up or Vector3.yAxis
	if math.abs(delta.Unit:Dot(above)) > 0.995 then
		above = Vector3.new(0.01, 0, 1).Unit
	end
	return CFrame.lookAt(from, to, above)
end
function Kit.part(parent: Instance, size: Vector3, frame: CFrame, material: string, color: { number }, props: { [string]: any }?): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
	part.Size = size
	part.CFrame = frame
	part.Material = (Enum.Material :: any)[material]
	part.Color = Color3.fromRGB(color[1], color[2], color[3])
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	for key, value in props or {} do
		(part :: any)[key] = value
	end
	part.Parent = parent
	return part
end
-- lugar de cena só da vítima (dentro da gaveta): longe do mapa, sem ninguém para ver
Kit.STAGE = Vector3.new(0, 1400, 0)
Kit.HIP = 3 -- do chão ao centro do HumanoidRootPart

return Kit
