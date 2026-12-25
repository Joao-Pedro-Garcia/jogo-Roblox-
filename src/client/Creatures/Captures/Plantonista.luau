--!nonstrict
--[[
	"Internação" — ninguém é ferido: a pessoa é atendida. Tombo, maca, lençol, e o corredor visto de baixo com as lâmpadas passando.
	Os colegas veem a maca ir embora em passo de ronda e podem segui-la até o leito.
	Morte "Alta": carimbo, o lençol sobe até o rosto; quando baixa, a cama está arrumada.
]]
local C = require(script.Parent.Parent.Parent.Registry)
local Kit = require(script.Parent.Kit)
local Victim = require(script.Parent.Parent.Victim)
local P, ramp = Victim.Poses, Kit.ramp

local DECK = 3.35 -- altura do colchão da maca
local LINEN = { 206, 206, 194 }

-- deitado: cabeça para quem empurra, pés para a frente
local function onGurney(ctx: any): CFrame
	return ctx.creature() * CFrame.new(0, DECK + 0.45, -4.7) * CFrame.Angles(math.rad(-90), 0, 0) * CFrame.Angles(0, math.pi, 0)
end
local function onBed(ctx: any): CFrame
	local bed: CFrame = ctx.data.bed or ctx.base
	-- ombros em -Z
	return bed * CFrame.new(0, 0.55, 0) * CFrame.Angles(math.rad(-90), 0, 0) * CFrame.Angles(0, 0, math.pi) * CFrame.Angles(0, math.pi, 0)
end
local function riding(ctx: any): boolean
	return ctx.data.route ~= nil
end
local function rest(ctx: any): CFrame
	return if riding(ctx) then onGurney(ctx) else onBed(ctx)
end
-- deitado de costas: o olhar é o teto, com o queixo um pouco abaixado
local function ceilingEye(ctx: any, chin: number): CFrame
	local lying = rest(ctx)
	local head, up, feet = lying * CFrame.new(0, 1.75, -0.45), Vector3.yAxis, -lying.UpVector
	local direction = (up * math.cos(chin) + feet * math.sin(chin)).Unit
	return CFrame.lookAt(head.Position, head.Position + direction, -feet)
end

local function sheet(ctx: any): Part
	local part = ctx.mem.sheet
	if not part or not part.Parent then
		part = Kit.part(ctx.props, Vector3.new(2.5, 3.6, 0.7), rest(ctx), "Fabric", LINEN, { Name = "Lencol" })
		ctx.mem.sheet = part
	end
	return part
end
-- cobre: 0 = dobrado nos pés, 1 = no peito, 1.45 = por cima do rosto
local function cover(ctx: any, amount: number)
	local part = sheet(ctx)
	local length = 0.4 + 3.1 * math.min(amount, 1) + 3.4 * math.max(0, amount - 1)
	part.Size = Vector3.new(2.5, length, 0.75)
	part.CFrame = rest(ctx) * CFrame.new(0, -3.1 + length / 2, -0.28)
	part.Transparency = if ctx.me and amount < 1.05 then 0.02 else 0
end

return {
	grab = {
		beats = {
			{
				0,
				function(ctx: any)
					C.Audio:play("plantonista_investe", ctx.frame.Position)
					C.Audio:play("captura_golpe", ctx.frame.Position)
					ctx.shake(0.6, 0.5)
				end,
			},
			{
				1.3,
				function(ctx: any)
					C.Audio:play("plantonista_lencol", ctx.frame.Position)
				end,
			},
			{
				3.2,
				function(ctx: any)
					C.Audio:play("plantonista_correia", ctx.frame.Position)
					ctx.shake(0.12, 0.25)
				end,
			},
			{
				4,
				function(ctx: any)
					C.Audio:play("plantonista_correia", ctx.frame.Position)
					ctx.shake(0.12, 0.25)
				end,
			},
			{
				4.8,
				function(ctx: any)
					C.Audio:play("plantonista_anota", ctx.frame.Position)
				end,
			},
		},
		body = function(ctx: any, t: number)
			local stand = Kit.up(ctx.frame, Kit.HIP)
			local tip = Kit.yank(t / 0.8)
			local fallen = Kit.up(ctx.frame, 1.6) * CFrame.Angles(math.rad(80), 0, 0)
			local root = stand:Lerp(fallen, tip):Lerp(onGurney(ctx), ramp(t, 0.8, 1.7))
			local flail = Victim.blend(P.stand, P.yanked, ramp(t, 0, 0.3))
			return root, Victim.blend(flail, P.lying, ramp(t, 0.9, 2.2))
		end,
		eye = function(ctx: any, t: number)
			local tip = Kit.yank(t / 0.7)
			local stand = Kit.look(Kit.up(ctx.frame, 4.9).Position, ctx.joint("head").Position)
			local down = ceilingEye(ctx, 0.35 + 0.35 * Kit.ramp(t, 4.4, 5.2) - 0.45 * ramp(t, 2.2, 3))
			return stand:Lerp(down, math.max(tip * 0.7, ramp(t, 0.7, 1.6)))
		end,
		step = function(ctx: any, t: number)
			if t > 1 then
				cover(ctx, ramp(t, 1.4, 3))
			end
		end,
	},
	hold = {
		look = { 34, 20 },
		beats = {
			{
				0,
				function(ctx: any)
					if riding(ctx) then
						C.UI:caption(
							nil,
							if ctx.me then "Você está sendo atendido. Fique calmo." else "Ele está levando alguém. Siga a maca.",
							4
						)
					end
				end,
			},
		},
		body = function(ctx: any, t: number)
			local jolt = if riding(ctx) then 0.02 * Kit.wave(t, 0.31) else 0
			return rest(ctx) * CFrame.new(0, 0, jolt), P.lying
		end,
		eye = function(ctx: any, t: number)
			local jolt = if riding(ctx) then CFrame.Angles(0.006 * Kit.wave(t, 0.29), 0, 0.008 * Kit.wave(t, 0.53)) else CFrame.new()
			return ceilingEye(ctx, if riding(ctx) then 0.16 + 0.08 * Kit.wave(t, 7) else 0.5) * jolt
		end,
		step = function(ctx: any)
			cover(ctx, 1)
			-- as correias existem enquanto alguém não as solta
			if not riding(ctx) and not ctx.mem.straps then
				ctx.mem.straps = {}
				for index, along in { -1.7, 1.7 } do
					ctx.mem.straps[index] = Kit.part(
						ctx.props,
						Vector3.new(2.9, 0.34, 1.1),
						(ctx.data.bed or ctx.base) * CFrame.new(0, 0.62, along) * CFrame.Angles(math.rad(90), 0, 0),
						"Leather",
						{ 92, 62, 42 },
						{ Name = "Correia" }
					)
				end
			end
		end,
	},
	rescue = {
		beats = {
			{
				0,
				function(ctx: any)
					C.Audio:play("plantonista_lencol", ctx.base.Position)
					ctx.shake(0.2, 0.4)
				end,
			},
		},
		body = function(ctx: any, t: number)
			local from = ctx.mem.from or Kit.up(ctx.base, 2)
			local up = ramp(t, 0.3, 1.9)
			return from:Lerp(Kit.up(ctx.base, Kit.HIP), up), Victim.blend(P.lying, P.stand, up)
		end,
		eye = function(ctx: any, t: number)
			local from: CFrame = ctx.mem.eye or Kit.up(ctx.base, 3)
			return from:Lerp(Kit.up(ctx.base, 4.9), ramp(t, 0.2, 2))
		end,
		step = function(ctx: any, t: number)
			for _, strap in ctx.mem.straps or {} do
				strap.CFrame *= CFrame.new(0, 0, 0.04)
				strap.Transparency = ramp(t, 0, 0.4)
			end
			if ctx.mem.sheet then
				ctx.mem.sheet.Transparency = ramp(t, 0.1, 0.7)
			end
		end,
	},
	death = {
		beats = {
			{
				0.2,
				function(ctx: any)
					C.Audio:play("plantonista_anota", ctx.base.Position)
				end,
			},
			{
				1,
				function(ctx: any)
					C.Audio:play("plantonista_alta", ctx.base.Position)
					C.Audio:play("plantonista_lencol", ctx.base.Position)
				end,
			},
			{
				2.6,
				function(ctx: any)
					ctx.fade(1, 0.8)
				end,
			},
		},
		body = function(ctx: any)
			return rest(ctx), P.lying
		end,
		-- "amputações de rotina": saem de baixo do lençol, limpas, uma de cada vez
		pieces = {
			{ at = 0.7, limb = "RightHip", toss = Vector3.new(8, 5, 1) },
			{ at = 1.3, limb = "LeftShoulder", toss = Vector3.new(-8, 6, -2) },
			{ at = 1.8, limb = "LeftHip", toss = Vector3.new(-6, 4, 3) },
			{ at = 2.3, limb = "RightShoulder", toss = Vector3.new(7, 6, -3) },
		},
		fadeShell = function(t: number)
			return if t > 2.6 then 1 else 0
		end,
		-- debaixo do lençol, deixa de haver alguém
		fadeBody = function(t: number)
			return if t > 2.6 then 1 else 0
		end,
		eye = function(ctx: any, t: number)
			return ceilingEye(ctx, 0.5 - 0.3 * ramp(t, 0.4, 1.6))
		end,
		step = function(ctx: any, t: number)
			cover(ctx, 1 + 0.5 * ramp(t, 1, 2.4))
			local part = sheet(ctx)
			local settle = ramp(t, 2.8, 4.4)
			if settle > 0 then
				-- o pano assenta: não havia ninguém embaixo
				part.Size = Vector3.new(2.7, part.Size.Y + 0.6 * settle, 0.75 - 0.6 * settle)
				part.CFrame *= CFrame.new(0, 0, 0.36 * settle)
			end
			for _, strap in ctx.mem.straps or {} do
				strap.Transparency = settle
			end
			if t > 4.6 and not ctx.mem.left then
				ctx.mem.left = true
				local bed = part:Clone()
				bed.Name = "LeitoArrumado"
				bed.Parent = ctx.keep
			end
		end,
	},
}
