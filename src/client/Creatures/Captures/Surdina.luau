--!nonstrict
--[[
	"Emudecer" — as mãos descem das orelhas dela e se fecham em volta da cabeça da vítima. Ela ergue a pessoa devagar,
	quase com carinho. O mundo inteiro perde o som por quatro segundos: não é efeito na vítima, é em todos.
	Morte: um dedo sobre a boca, a silhueta apagada como quem abafa um sino; ficam os passos.
]]
local C = require(script.Parent.Parent.Parent.Registry)
local Kit = require(script.Parent.Kit)
local Victim = require(script.Parent.Parent.Victim)
local P, ramp = Victim.Poses, Kit.ramp

-- onde as mãos dela se encontram, no espaço da raiz
local GRIP = CFrame.new(0, 6.35, -3.15)

local function held(ctx: any): CFrame
	local at = ctx.creature() * GRIP
	-- de frente para ela
	return at * CFrame.Angles(0, math.pi, 0) * CFrame.new(0, -1.55, 0)
end
local function face(ctx: any): Vector3
	return ctx.joint("head").Position
end

return {
	grab = {
		look = { 10, 8 },
		beats = {
			{
				0,
				function(ctx: any)
					C.Audio:play("surdina_inspira", ctx.frame.Position)
					ctx.muffle(0.55, 1)
				end,
			},
			{
				1.5,
				function(ctx: any)
					C.Audio:play("surdina_abafa", ctx.frame.Position)
					ctx.shake(0.16, 0.5)
				end,
			},
			{
				1.9,
				function(ctx: any)
					ctx.muffle(1, 0.25) -- 4 s sem som para todo mundo
					C.Lights:suppress(ctx.frame.Position, 26, 2.4)
				end,
			},
			{
				4.6,
				function(ctx: any)
					ctx.muffle(if ctx.me then 0.86 else 0.35, 0.9)
					C.Audio:play("surdina_ergue", ctx.frame.Position)
				end,
			},
		},
		body = function(ctx: any, t: number)
			local stand = Kit.up(ctx.frame, Kit.HIP)
			local up = ramp(t, 1.7, 4.4)
			local struggle = Kit.wave(t, 0.42) * 0.09 * (1 - ramp(t, 3.4, 5)) * up
			local root = stand:Lerp(held(ctx), up) * CFrame.Angles(struggle, 0, struggle * 1.4)
			local pose = Victim.blend(P.stand, P.grasp, ramp(t, 1.1, 2.1))
			return root, Victim.blend(pose, P.hang, ramp(t, 3.9, 5.4))
		end,
		eye = function(ctx: any, t: number)
			local up = ramp(t, 1.7, 4.4)
			local eye = Kit.up(ctx.frame, 4.9).Position:Lerp((held(ctx) * CFrame.new(0, 1.7, 0)).Position, up)
			local target = face(ctx)
			-- primeiro sobe os olhos por ela inteira, depois só há o rosto
			local chest = target - Vector3.new(0, 3.4 * (1 - ramp(t, 0.2, 1.6)), 0)
			return Kit.look(eye, chest) * CFrame.Angles(0, 0, 0.05 * Kit.wave(t, 0.5) * (1 - ramp(t, 3, 4.6)))
		end,
	},
	hold = {
		look = { 26, 18 },
		beats = {},
		body = function(ctx: any, t: number)
			return held(ctx) * CFrame.Angles(0.04 * Kit.wave(t, 4.1), 0.06 * Kit.wave(t, 6.3), 0.03 * Kit.wave(t, 5)), P.hang
		end,
		eye = function(ctx: any, t: number)
			local eye = (held(ctx) * CFrame.new(0.05 * Kit.wave(t, 6.3), 1.7 + 0.05 * Kit.wave(t, 4.1), 0)).Position
			return Kit.look(eye, face(ctx) + Vector3.new(0, 0.3 * Kit.wave(t, 9), 0))
		end,
	},
	rescue = {
		beats = {
			{
				0,
				function(ctx: any)
					C.Audio:play("surdina_solta", ctx.creature().Position)
					ctx.muffle(0, 1.4)
					ctx.shake(0.3, 0.6)
				end,
			},
			{
				0.75,
				function(ctx: any)
					C.Fx:emit("dust", ctx.base, nil)
				end,
			},
		},
		body = function(ctx: any, t: number)
			local from = ctx.mem.from or Kit.up(ctx.base, 5)
			local down = Kit.yank(t / 0.75)
			local crouch = 1 - ramp(t, 1.1, 2.1)
			local root = from:Lerp(Kit.up(ctx.base, Kit.HIP - 1.3 * crouch * down), down)
			return root, Victim.blend(Victim.blend(P.hang, P.folded, down * 0.55), P.stand, 1 - crouch)
		end,
		eye = function(ctx: any, t: number)
			local from: CFrame = ctx.mem.eye or Kit.up(ctx.base, 6)
			local down = Kit.yank(t / 0.75)
			local rise = ramp(t, 1, 2.1)
			local ground = Kit.up(ctx.base, 1.9 + 3 * rise) * CFrame.Angles(math.rad(-46 * (1 - rise)), 0, math.rad(7 * (1 - rise)))
			return from:Lerp(ground, down)
		end,
	},
	death = {
		beats = {
			{
				0,
				function(ctx: any)
					C.Audio:play("surdina_morte", ctx.creature().Position)
					ctx.muffle(1, 1.2)
				end,
			},
			{
				0.15,
				function(ctx: any)
					if ctx.shell and ctx.me then
						C.UI:caption(nil, "Ela quer saber o que faz barulho dentro de você.", 3)
					end
				end,
			},
			{
				1.6,
				function(ctx: any)
					if not ctx.shell then
						C.Lights:suppress(ctx.base.Position, 30, 3)
						ctx.fade(1, 1.6)
					end
				end,
			},
			{
				3.1,
				function(ctx: any)
					if ctx.shell then
						ctx.fade(1, 1)
						ctx.muffle(0, 0.05) -- o som volta de uma vez, na hora do tombo
					end
				end,
			},
			{
				3.4,
				function(ctx: any)
					-- o que sobra dela: os passos, que continuam
					ctx.muffle(0.2, 0.4)
					local step = ctx.base.LookVector * 3
					for index = 0, 3 do
						task.delay(index * 0.42, function()
							C.Audio:play("passo_ladrilho", ctx.base.Position + step * index, { volume = 0.5 - index * 0.1 })
						end)
					end
				end,
			},
		},
		body = function(ctx: any, t: number)
			if not ctx.shell then
				return held(ctx), P.hang, 1 - 0.12 * ramp(t, 1, 3)
			end
			-- cada puxão a sacode; no fim ela abre as mãos e o tronco vazio cai
			local jolt = 0
			for _, at in { 0.7, 1.4, 2, 2.4 } do
				jolt += 0.3 * math.exp(-6 * math.max(0, t - at)) * (if t >= at then 1 else 0)
			end
			local drop = math.clamp((t - 3) / 0.38, 0, 1)
			local lying = Kit.up(ctx.base, 0.75) * CFrame.Angles(math.rad(-84), 0, math.rad(12))
			return (held(ctx) * CFrame.Angles(jolt, 0, jolt * 0.7)):Lerp(lying, drop * drop), P.hang
		end,
		pieces = {
			{ at = 0.7, limb = "LeftShoulder", toss = Vector3.new(-7, 7, 4) },
			{ at = 1.4, limb = "RightShoulder", toss = Vector3.new(8, 8, 3) },
			{ at = 2, limb = "LeftHip", toss = Vector3.new(-3, 1, 5) },
			{ at = 2.4, limb = "RightHip", toss = Vector3.new(4, 1, 3) },
		},
		fadeBody = function(t: number)
			return ramp(t, 1.2, 3.2)
		end,
		eye = function(ctx: any, t: number)
			local eye = (held(ctx) * CFrame.new(0, 1.7, 0)).Position
			return Kit.look(eye:Lerp(face(ctx), 0.35 * ramp(t, 0, 2.6)), face(ctx))
		end,
	},
}
