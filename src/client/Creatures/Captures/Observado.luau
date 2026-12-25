--!nonstrict
--[[
	"Revelação" — um clarão, e a parede tem um retrato em tamanho real. A pessoa vê a sala de dentro da fotografia.
	Morte "Fixador": a imagem amarela e envelhece trinta anos em quatro segundos. O retrato fica na parede até o fim.
]]
local C = require(script.Parent.Parent.Parent.Registry)
local Kit = require(script.Parent.Kit)
local Victim = require(script.Parent.Parent.Victim)
local P, ramp = Victim.Poses, Kit.ramp

local GREY, SEPIA = Color3.fromRGB(150, 148, 142), Color3.fromRGB(146, 118, 74)
local DEVELOP = 1.1 -- instante do clarão

local function onWall(ctx: any): CFrame
	local wall: CFrame = ctx.data.wall or ctx.base
	return wall * CFrame.new(0, 3.35, -0.24)
end

local function frame(ctx: any, amount: number)
	local mem = ctx.mem
	if not mem.paper then
		local wall: CFrame = ctx.data.wall or ctx.base
		local folder = Instance.new("Model")
		folder.Name = "Retrato"
		folder.Parent = ctx.props
		mem.frame = folder
		mem.paper = Kit.part(folder, Vector3.new(4.6, 7, 0.05), wall * CFrame.new(0, 3.6, -0.05), "SmoothPlastic", { 226, 222, 210 })
		mem.image = Kit.part(folder, Vector3.new(4, 6.1, 0.05), wall * CFrame.new(0, 3.75, -0.08), "SmoothPlastic", { 62, 62, 60 })
	end
	mem.paper.Transparency, mem.image.Transparency = 1 - amount, 1 - amount
end

return {
	grab = {
		beats = {
			{
				0,
				function(ctx: any)
					C.Audio:play("observado_investida", ctx.frame.Position)
					ctx.shake(0.35, 1)
				end,
			},
			{
				DEVELOP,
				function(ctx: any)
					C.Audio:play("observado_revela", ctx.frame.Position)
					ctx.flash()
					C.Fx:emit("flash", Kit.up(ctx.frame, 4), { position = ctx.frame.Position })
				end,
			},
			{
				2.4,
				function(ctx: any)
					C.Audio:play("observado_papel", (ctx.data.wall or ctx.frame).Position)
				end,
			},
		},
		body = function(ctx: any, t: number)
			if t < DEVELOP then
				local recoil = ramp(t, 0.1, 0.6)
				return Kit.up(ctx.frame, Kit.HIP) * CFrame.new(0, 0, 0.8 * recoil) * CFrame.Angles(0.12 * recoil, 0, 0),
					Victim.blend(P.stand, P.grasp, recoil * 0.6)
			end
			if ctx.victim and not ctx.mem.grey then
				ctx.mem.grey = true
				ctx.victim:tint(GREY, 0.82)
			end
			return onWall(ctx), P.portrait, 1, 1
		end,
		eye = function(ctx: any, t: number)
			if t < DEVELOP then
				return Kit.look(Kit.up(ctx.frame, 4.9).Position, ctx.joint("head").Position)
			end
			-- de dentro da imagem: a sala fica plana, distante e um pouco torta
			local out = ctx.data.wall or ctx.base
			return out * CFrame.new(0, 5, -0.35) * CFrame.Angles(math.rad(-7), 0, math.rad(4))
		end,
		step = function(ctx: any, t: number)
			if t >= DEVELOP then
				frame(ctx, 1)
				if ctx.me then
					ctx.grade(0.95, 0.12)
				end
			end
		end,
	},
	hold = {
		look = { 38, 16 },
		beats = {
			{
				0.5,
				function(ctx: any)
					if ctx.me then
						C.UI:caption(nil, "Você está na fotografia. A luz mantém você nela.", 5)
					end
				end,
			},
		},
		body = function(ctx: any, t: number)
			-- só repara quem fica olhando: a imagem respira
			return onWall(ctx) * CFrame.new(0, 0.02 * Kit.wave(t, 5), 0), P.portrait, 1, 1
		end,
		eye = function(ctx: any, t: number)
			local out = ctx.data.wall or ctx.base
			return out * CFrame.new(0, 5, -0.35) * CFrame.Angles(math.rad(-7 + 0.5 * Kit.wave(t, 8)), 0, math.rad(4))
		end,
		step = function(ctx: any)
			frame(ctx, 1)
			if ctx.me then
				ctx.grade(0.95, 0.12)
			end
		end,
	},
	rescue = {
		beats = {
			{
				0,
				function(ctx: any)
					C.Audio:play("observado_papel", (ctx.data.wall or ctx.base).Position)
					C.Fx:emit("paper", Kit.up(ctx.data.wall or ctx.base, 3.5), nil)
					ctx.shake(0.25, 0.5)
				end,
			},
		},
		body = function(ctx: any, t: number)
			if ctx.victim then
				if t < 0.3 then
					ctx.victim:tint(GREY, 0.82)
				else
					ctx.victim:untint() -- as cores e as roupas voltam de uma vez, com o papel rasgando
				end
			end
			local out = ramp(t, 0.1, 1.2)
			return onWall(ctx):Lerp(Kit.up(ctx.base, Kit.HIP), out), Victim.blend(P.portrait, P.stand, out), 1, 1 - out
		end,
		eye = function(ctx: any, t: number)
			local from: CFrame = ctx.mem.eye or Kit.up(ctx.base, 4.9)
			return from:Lerp(Kit.up(ctx.base, 4.9), ramp(t, 0.1, 1.6))
		end,
		step = function(ctx: any, t: number)
			frame(ctx, 1 - ramp(t, 0.4, 1.4))
			if ctx.me then
				ctx.grade(0.95 * (1 - ramp(t, 0.3, 1.9)), 0)
			end
		end,
	},
	death = {
		beats = {
			{
				0,
				function(ctx: any)
					C.Audio:play("observado_papel", (ctx.data.wall or ctx.base).Position, { speed = 0.7 })
				end,
			},
			{
				2.8,
				function(ctx: any)
					ctx.fade(1, 1.8)
				end,
			},
		},
		body = function(ctx: any, t: number)
			if ctx.victim then
				ctx.victim:tint(GREY:Lerp(SEPIA, ramp(t, 0, 2.6)), 0.82 + 0.18 * ramp(t, 1, 4))
			end
			return onWall(ctx), P.portrait, 1, 1
		end,
		-- os membros se soltam da fotografia e caem na sala, de volta ao tamanho de verdade
		pieces = {
			{ at = 1, limb = "RightShoulder", toss = Vector3.new(1.5, 1, -5) },
			{ at = 1.9, limb = "LeftHip", toss = Vector3.new(-1, 0, -6) },
			{ at = 2.6, limb = "LeftShoulder", toss = Vector3.new(-2, 1, -4) },
		},
		keepBody = true,
		eye = function(ctx: any)
			local out = ctx.data.wall or ctx.base
			return out * CFrame.new(0, 5, -0.35) * CFrame.Angles(math.rad(-7), 0, math.rad(4))
		end,
		step = function(ctx: any, t: number)
			frame(ctx, 1)
			local age = ramp(t, 0.2, 3.8)
			ctx.mem.paper.Color = Color3.fromRGB(226, 222, 210):Lerp(Color3.fromRGB(172, 140, 88), age)
			ctx.mem.image.Color = Color3.fromRGB(62, 62, 60):Lerp(Color3.fromRGB(92, 68, 40), age)
			if ctx.me then
				ctx.grade(0.95, 0.12 - 0.4 * age)
			end
			if t > 4.4 and not ctx.mem.left then
				ctx.mem.left = true
				ctx.mem.frame.Parent = ctx.keep
			end
		end,
	},
}
