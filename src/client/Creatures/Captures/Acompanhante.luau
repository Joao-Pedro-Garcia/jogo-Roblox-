--!nonstrict
--[[
	"Levado pela mão" — ninguém luta. O corpo começa a andar. A vítima vê o corredor, a própria mão e outra mão; não vê de quem é.
	Não consegue olhar para trás: a cabeça vira até onde ele deixa, e volta.
	Morte: as luzes do trecho apagam uma a uma. Sobram dois rastros de passos, depois um só.
]]
local C = require(script.Parent.Parent.Parent.Registry)
local Kit = require(script.Parent.Kit)
local Victim = require(script.Parent.Parent.Victim)
local P, ramp = Victim.Poses, Kit.ramp

local CADENCE = 0.42 -- ciclos por segundo

-- a vítima anda onde o servidor diz; entre um aviso e outro, segue ao lado de quem a leva
local function walking(ctx: any, dt: number): CFrame
	local target: CFrame = ctx.base
	if ctx.creatureAlive() and ctx.data.route and not ctx.data.arrived then
		-- ele caminha à esquerda, meio passo à frente
		target = ctx.creature() * CFrame.new(1.9, 0, 0.7)
	end
	local now: CFrame = ctx.mem.walk or ctx.frame
	now = now:Lerp(target, 1 - math.exp(-5 * dt))
	ctx.mem.walk = now
	return now
end

return {
	grab = {
		look = { 24, 8 },
		beats = {
			{
				0,
				function(ctx: any)
					C.Audio:play("acompanhante_aperta", ctx.frame.Position)
					ctx.shake(0.08, 0.8)
				end,
			},
			{
				1.2,
				function(ctx: any)
					if ctx.me then
						C.UI:caption(nil, "Suas pernas começam a andar.", 3)
					end
					C.Audio:loop("acompanhante_cantiga_loop", ctx.frame.Position, { volume = 0.5 }):stop(9)
				end,
			},
			{
				3.4,
				function(ctx: any)
					C.Lights:suppress(ctx.frame.Position, 22, 3)
					C.Audio:play("acompanhante_leva", ctx.frame.Position)
				end,
			},
		},
		body = function(ctx: any, t: number)
			local yield = ramp(t, 0.3, 1.7)
			return Kit.up(ctx.frame, Kit.HIP) * CFrame.new(0, -0.1 * yield, 0), Victim.blend(P.stand, P.led, yield)
		end,
		eye = function(ctx: any, t: number)
			local eye = Kit.up(ctx.frame, 4.9)
			-- os olhos descem até a mão, demoram nela, e sobem para o fundo do corredor
			local down = ramp(t, 0.2, 1.1) * (1 - ramp(t, 2.6, 3.8))
			return eye * CFrame.Angles(math.rad(-42 * down), math.rad(34 * down), math.rad(-5 * down))
		end,
	},
	hold = {
		look = { 30, 14 },
		beats = {
			{
				0.2,
				function(ctx: any)
					if not ctx.data.route then
						ctx.mem.arrivedAt = true
						if ctx.me then
							C.UI:caption(nil, "Ele pediu para você não se virar.", 5)
						end
					end
				end,
			},
		},
		body = function(ctx: any, t: number)
			local at: CFrame = ctx.mem.walk or ctx.base
			if ctx.data.route then
				return Kit.up(at, Kit.HIP + 0.05 * math.abs(Kit.wave(t, 1 / CADENCE))), Victim.walk(P.led, t * CADENCE, 1)
			end
			return Kit.up(ctx.base, Kit.HIP) * CFrame.Angles(0, 0, 0.02 * Kit.wave(t, 6)), P.led
		end,
		eye = function(ctx: any, t: number)
			if ctx.data.route then
				local at: CFrame = ctx.mem.walk or ctx.base
				local bob = 0.09 * math.abs(Kit.wave(t, 1 / CADENCE))
				return Kit.up(at, 4.75 + bob)
					* CFrame.Angles(math.rad(-6 + 1.5 * Kit.wave(t, 5)), 0, math.rad(1.6 * Kit.wave(t, 1 / CADENCE)))
			end
			return Kit.up(ctx.base, 4.7) * CFrame.Angles(math.rad(-9), 0, 0)
		end,
		step = function(ctx: any, _t: number, dt: number)
			if ctx.data.route then
				walking(ctx, dt)
			else
				ctx.mem.walk = ctx.base
			end
		end,
	},
	rescue = {
		beats = {
			{
				0,
				function(ctx: any)
					C.Audio:play("acompanhante_solta", ctx.base.Position)
				end,
			},
		},
		body = function(ctx: any, t: number)
			return Kit.up(ctx.base, Kit.HIP), Victim.blend(P.led, P.stand, ramp(t, 0.2, 1.6))
		end,
		eye = function(ctx: any, t: number)
			-- olha para a mão: tem um objeto nela
			local down = ramp(t, 0, 0.7) * (1 - ramp(t, 1.3, 2.1))
			local from: CFrame = ctx.mem.eye or Kit.up(ctx.base, 4.7)
			return from:Lerp(Kit.up(ctx.base, 4.9), ramp(t, 0, 0.8)) * CFrame.Angles(math.rad(-38 * down), math.rad(-16 * down), 0)
		end,
	},
	death = {
		beats = {
			{
				0,
				function(ctx: any)
					local back = -ctx.base.LookVector
					for index = 0, 3 do
						task.delay(index * 1.05, function()
							local at = ctx.base.Position + back * (33 - index * 11)
							C.Lights:suppress(at, 9, 6)
							C.Audio:play("disjuntor", at + Vector3.new(0, 8, 0), { volume = 0.5, speed = 0.8 })
						end)
					end
				end,
			},
			{
				3.2,
				function(ctx: any)
					ctx.fade(1, 1.4)
				end,
			},
			{
				4.6,
				function(ctx: any)
					-- no chão, dois pares de pegadas que viram um
					local function print3(at: CFrame, small: boolean)
						Kit.part(
							ctx.keep,
							Vector3.new(if small then 0.34 else 0.5, 0.02, if small then 0.8 else 1.15),
							at,
							"Slate",
							{ 24, 23, 22 },
							{
								Name = "Pegada",
								Transparency = 0.35,
							}
						)
					end
					for index = 0, 7 do
						local side = if index % 2 == 0 then 0.35 else -0.35
						local at = ctx.base * CFrame.new(side, 0.03, 1.5 + index * 1.7)
						print3(at, false)
						if index >= 4 then
							print3(at * CFrame.new(-1.9, 0, 0.6), true)
						end
					end
				end,
			},
		},
		body = function(ctx: any, t: number)
			local stand = Kit.up(ctx.base, Kit.HIP)
			if not ctx.shell then
				return stand, P.led
			end
			-- puxado, soltou; fica um instante de pé sem entender; desmonta
			local tug = 0.25 * math.exp(-4 * math.max(0, t - 0.9)) * (if t >= 0.9 then 1 else 0)
			local drop = math.clamp((t - 2.7) / 0.42, 0, 1)
			local lying = Kit.up(ctx.base, 0.75) * CFrame.Angles(math.rad(-86), 0, math.rad(-9))
			return (stand * CFrame.Angles(0, 0, tug)):Lerp(lying, drop * drop), P.led
		end,
		pieces = {
			-- a mão continua de mãos dadas com ele, sem o resto
			{
				at = 0.9,
				limb = "LeftShoulder",
				straight = true,
				toss = Vector3.zero,
				follow = function(ctx: any, t: number): CFrame?
					if not ctx.creatureAlive() or t > 4.3 then
						return nil
					end
					local hand: Vector3 = ctx.joint("handR").Position
					return CFrame.new(hand - Vector3.new(0, 1.1, 0)) * CFrame.Angles(math.rad(8 * math.sin(t * 2.6)), 0, math.rad(180))
				end,
			},
			{ at = 2.7, limb = "RightHip", toss = Vector3.new(3, 1, 2) },
			{ at = 2.8, limb = "LeftHip", toss = Vector3.new(-4, 1, 1) },
			{ at = 3, limb = "RightShoulder", toss = Vector3.new(5, 3, -2) },
		},
		fadeBody = function(t: number)
			return ramp(t, 3, 4.6)
		end,
		eye = function(ctx: any, t: number)
			return Kit.up(ctx.base, 4.7) * CFrame.Angles(math.rad(-9 + 9 * ramp(t, 1, 4)), 0, 0) * CFrame.new(0, 0, -0.5 * ramp(t, 2, 5))
		end,
	},
}
