--!nonstrict
--[[
	"Arquivamento" — seis mãos dobram a pessoa como se dobra uma carta, com cuidado para não amassar, e a gaveta fecha. Plim.
	De dentro: fichas, cheiro de papel, uma fresta de luz do tamanho de uma etiqueta.
	Morte "Baixa": carimbo. O nome some dos resultados de todos.
]]
local C = require(script.Parent.Parent.Parent.Registry)
local Kit = require(script.Parent.Kit)
local Victim = require(script.Parent.Parent.Victim)
local P, ramp = Victim.Poses, Kit.ramp

local CLOSED = 4.1 -- a gaveta bate

local function drawer(ctx: any): CFrame
	local at: CFrame = ctx.data.drawer or ctx.base
	return at * CFrame.new(0, 2.8, 0)
end

-- o interior: caixa de aço, fichas em pé, a fresta
local function inside(ctx: any): any
	local mem = ctx.mem
	if mem.stage then
		return mem.stage
	end
	local base = CFrame.new(Kit.STAGE)
	local steel, paper = { 34, 38, 36 }, { 150, 138, 108 }
	local function wall(size: Vector3, at: Vector3)
		Kit.part(ctx.props, size, base * CFrame.new(at), "Metal", steel)
	end
	wall(Vector3.new(3, 0.2, 8), Vector3.new(0, -1.1, 0))
	wall(Vector3.new(3, 0.2, 8), Vector3.new(0, 1.15, 0))
	wall(Vector3.new(0.2, 2.4, 8), Vector3.new(-1.45, 0, 0))
	wall(Vector3.new(0.2, 2.4, 8), Vector3.new(1.45, 0, 0))
	wall(Vector3.new(3, 2.4, 0.2), Vector3.new(0, 0, 3.9))
	wall(Vector3.new(3, 1.7, 0.2), Vector3.new(0, -0.32, -3.9))
	wall(Vector3.new(3, 0.42, 0.2), Vector3.new(0, 0.95, -3.9))
	local slit = Kit.part(ctx.props, Vector3.new(2.6, 0.17, 0.1), base * CFrame.new(0, 0.62, -3.95), "Neon", { 150, 122, 74 })
	local light = Instance.new("SurfaceLight")
	light.Face = Enum.NormalId.Back
	light.Angle = 70
	light.Range = 11
	light.Brightness = 0.7
	light.Color = Color3.fromRGB(240, 214, 160)
	light.Parent = slit
	local cards = {}
	for index = 1, 11 do
		local tall = 0.8 + 0.3 * math.abs(math.sin(index * 2.7))
		table.insert(
			cards,
			Kit.part(
				ctx.props,
				Vector3.new(2.3, tall, 0.04),
				base
					* CFrame.new(0.12 * math.sin(index * 5), -0.95 + tall / 2, -3.3 + index * 0.2)
					* CFrame.Angles(math.rad(8 + 5 * math.sin(index)), 0, 0),
				"Cardboard",
				paper
			)
		)
	end
	mem.stage = { base = base, slit = slit, light = light, cards = cards }
	return mem.stage
end
local function insideEye(ctx: any, t: number): CFrame
	local stage = inside(ctx)
	return stage.base * CFrame.new(0.05 * Kit.wave(t, 5), 0.5 + 0.03 * Kit.wave(t, 3.4), 1.9) * CFrame.Angles(math.rad(-3), 0, math.rad(13))
end

return {
	grab = {
		beats = {
			{
				0,
				function(ctx: any)
					C.Audio:play("arquivista_arquiva", ctx.frame.Position)
					ctx.shake(0.14, 2.5)
				end,
			},
			{
				0.5,
				function(ctx: any)
					C.Fx:emit("paper", Kit.up(ctx.frame, 4), nil)
					C.Audio:play("arquivista_gaveta", drawer(ctx).Position)
				end,
			},
			{
				CLOSED,
				function(ctx: any)
					C.Audio:play("arquivista_gaveta", drawer(ctx).Position, { speed = 1.2 })
					ctx.shake(0.4, 0.3)
				end,
			},
			{
				CLOSED + 0.45,
				function(ctx: any)
					C.Audio:play("arquivista_plim", drawer(ctx).Position)
				end,
			},
		},
		body = function(ctx: any, t: number)
			local lift = ramp(t, 0.3, 1.8)
			local go = ramp(t, 1.9, CLOSED)
			local stand = Kit.up(ctx.frame, Kit.HIP + 1.1 * lift) * CFrame.Angles(0, 0.5 * Kit.wave(t, 1.4) * lift * (1 - go), 0)
			local pose = Victim.blend(Victim.blend(P.stand, P.hang, ramp(t, 0.1, 0.7)), P.folded, ramp(t, 0.9, 2.4))
			return stand:Lerp(drawer(ctx), go), pose, 1 - 0.86 * ramp(t, 2.2, CLOSED)
		end,
		fadeBody = function(t: number)
			return if t >= CLOSED then 1 else 0
		end,
		eye = function(ctx: any, t: number)
			if t >= CLOSED then
				return insideEye(ctx, t)
			end
			local lift, go = ramp(t, 0.3, 1.8), ramp(t, 1.9, CLOSED)
			local eye = Kit.up(ctx.frame, 4.9 + 1.1 * lift).Position:Lerp(drawer(ctx).Position, go)
			local face = ctx.joint("head").Position
			-- a cabeça dela fica olhando, curiosa, enquanto tudo em volta cresce
			return Kit.look(eye, face) * CFrame.Angles(0, 0, math.rad(20) * go)
		end,
		step = function(ctx: any, t: number)
			if ctx.me and t >= CLOSED - 0.2 then
				inside(ctx)
			end
		end,
	},
	hold = {
		look = { 24, 12 },
		beats = {
			{
				0.4,
				function(ctx: any)
					if ctx.me then
						C.UI:caption(nil, "Bata. Alguém pode ouvir.", 4)
					end
				end,
			},
		},
		fadeBody = function()
			return 1
		end,
		eye = insideEye,
		step = function(ctx: any, t: number)
			if not ctx.me then
				return
			end
			local stage = inside(ctx)
			-- alguém passa lá fora: a fresta escurece por um instante
			local shade = if (t % 11) > 9.6 then math.abs(Kit.wave(t % 11 - 9.6, 2.8)) else 0
			stage.light.Brightness = 0.7 * (1 - 0.85 * shade)
			for index, card in stage.cards do
				card.CFrame *= CFrame.Angles(0.0006 * Kit.wave(t, 6 + index), 0, 0)
			end
			if t - (ctx.mem.knock or 0) > 4.2 then
				ctx.mem.knock = t
				ctx.shake(0.07, 0.3)
			end
		end,
	},
	rescue = {
		beats = {
			{
				0,
				function(ctx: any)
					C.Audio:play("arquivista_gaveta", drawer(ctx).Position)
					C.Fx:emit("paper", drawer(ctx), nil)
					ctx.shake(0.3, 0.5)
				end,
			},
		},
		body = function(ctx: any, t: number)
			local out = ramp(t, 0.1, 1.3)
			return drawer(ctx):Lerp(Kit.up(ctx.base, Kit.HIP), out), Victim.blend(P.folded, P.stand, ramp(t, 0.6, 2)), 0.14 + 0.86 * out
		end,
		eye = function(ctx: any, t: number)
			local out = ramp(t, 0.1, 1.4)
			local stand = Kit.up(ctx.base, 4.9)
			local from = CFrame.new(drawer(ctx).Position) * stand.Rotation
			return from:Lerp(stand, out) * CFrame.Angles(0, 0, math.rad(20) * (1 - out))
		end,
	},
	death = {
		beats = {
			{
				0.4,
				function(ctx: any)
					C.Audio:play("arquivista_folheia_loop", drawer(ctx).Position, { volume = 0.8 })
				end,
			},
			{
				1.8,
				function(ctx: any)
					C.Audio:play("baixa_carimbo", drawer(ctx).Position)
					ctx.shake(0.5, 0.25)
				end,
			},
			{
				2.6,
				function(ctx: any)
					C.Audio:play("arquivista_plim", drawer(ctx).Position, { speed = 0.8 })
					ctx.fade(1, 1.4)
				end,
			},
		},
		-- o que não cabe na ficha é devolvido
		body = function(ctx: any)
			return drawer(ctx) * CFrame.new(0, 0, -0.6), P.folded, 0.3
		end,
		pieces = {
			{ at = 0.6, limb = "LeftShoulder", toss = Vector3.new(-3, 5, -8) },
			{ at = 1.1, limb = "RightHip", toss = Vector3.new(2, 4, -9) },
			{ at = 1.5, limb = "RightShoulder", toss = Vector3.new(4, 6, -7) },
			{ at = 2.6, limb = "LeftHip", toss = Vector3.new(-1, 3, -6) },
		},
		fadeShell = function()
			return 1
		end,
		fadeBody = function()
			return 1
		end,
		eye = insideEye,
		step = function(ctx: any, t: number)
			if ctx.me then
				inside(ctx).light.Brightness = 0.7 * (1 - ramp(t, 1.8, 2.2))
			end
		end,
	},
}
