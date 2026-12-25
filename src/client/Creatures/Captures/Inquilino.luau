--!nonstrict
--[[
	"Mudança" — a porta bate, um braço desce do forro, e o quarto se arruma por cima da pessoa. Ela fica embaixo da mobília,
	vendo a porta por entre as pernas das cadeiras.
	Morte "Mobiliado": silêncio. Lá dentro há um móvel a mais, da cor da roupa de quem sumiu.
]]
local C = require(script.Parent.Parent.Parent.Registry)
local Kit = require(script.Parent.Kit)
local Victim = require(script.Parent.Parent.Victim)
local P, ramp = Victim.Poses, Kit.ramp

local HOIST, DROP = 0.9, 2.9
local OAK, OAK_DARK, CLOTH = { 104, 76, 50 }, { 70, 50, 34 }, { 96, 84, 66 }

-- móveis que se empilham: { tamanho, lugar final (chão da sala), giro final, instante em que assenta }
local PILE: { { any } } = {
	{ Vector3.new(6.4, 0.4, 3.2), Vector3.new(0.3, 4.1, 0.6), Vector3.new(6, 14, -9), 3.2, OAK },
	{ Vector3.new(0.4, 4, 0.4), Vector3.new(-2.4, 2, -0.5), Vector3.new(4, 14, -6), 3.1, OAK_DARK },
	{ Vector3.new(0.4, 4, 0.4), Vector3.new(2.7, 2, -1.3), Vector3.new(-3, 14, 7), 3.15, OAK_DARK },
	{ Vector3.new(0.4, 4, 0.4), Vector3.new(2.5, 1.9, 1.7), Vector3.new(5, 14, 3), 3.2, OAK_DARK },
	{ Vector3.new(3, 5.4, 1.6), Vector3.new(-2.2, 2.4, 2.6), Vector3.new(0, 38, 17), 3.5, OAK },
	{ Vector3.new(1.9, 0.3, 1.9), Vector3.new(1.2, 5, -0.5), Vector3.new(24, 60, 12), 3.75, OAK },
	{ Vector3.new(1.9, 2.3, 0.3), Vector3.new(1.7, 6, 0.4), Vector3.new(24, 60, 12), 3.75, OAK_DARK },
	{ Vector3.new(5.6, 0.9, 2.7), Vector3.new(-0.4, 5.2, 1.4), Vector3.new(-8, -22, 11), 4, CLOTH },
}

local function place(ctx: any): CFrame
	-- centro da sala, olhando para a porta
	local at: Vector3 = ctx.data.ceiling and Vector3.new(ctx.data.ceiling.X, ctx.frame.Position.Y, ctx.data.ceiling.Z) or ctx.base.Position
	local door: Vector3 = if ctx.data.door then ctx.data.door.Position else at + ctx.frame.LookVector * 8
	local flat = Vector3.new(door.X - at.X, 0, door.Z - at.Z)
	return if flat.Magnitude > 0.5 then CFrame.lookAt(at, at + flat) else CFrame.new(at)
end

local function pile(ctx: any, t: number)
	local mem = ctx.mem
	if not mem.pile then
		mem.pile = {}
		for index, item in PILE do
			mem.pile[index] = Kit.part(ctx.props, item[1], CFrame.new(Kit.STAGE), if item[5] == CLOTH then "Fabric" else "Wood", item[5], {
				Name = "Mobilia",
			})
		end
	end
	local at = place(ctx)
	for index, item in PILE do
		local w = Kit.yank((t - item[4] + 0.7) / 0.7)
		local final = at * CFrame.new(item[2]) * CFrame.Angles(math.rad(item[3].X), math.rad(item[3].Y), math.rad(item[3].Z))
		-- cada peça escorrega de um canto da sala
		local angle = index * 2.4
		local start = at * CFrame.new(math.cos(angle) * 8, item[1].Y / 2, math.sin(angle) * 8) * CFrame.Angles(0, angle, 0)
		mem.pile[index].CFrame = start:Lerp(final, w)
		mem.pile[index].Transparency = if t < item[4] - 0.7 then 1 else 0
	end
end

local function under(ctx: any): CFrame
	return place(ctx) * CFrame.new(0, 1.35, 0.3) * CFrame.Angles(math.rad(-64), 0, math.rad(8))
end
local function underEye(ctx: any, t: number): CFrame
	return place(ctx) * CFrame.new(-0.2, 1.25 + 0.03 * Kit.wave(t, 3.6), 0.4) * CFrame.Angles(math.rad(5), 0, math.rad(17))
end

-- a partir do instante em que a poltrona existe, a peça descansa no braço dela, palma para baixo, dedos para a porta
local function armrest(x: number): (ctx: any, t: number) -> CFrame?
	return function(ctx: any, t: number): CFrame?
		if t < 4 then
			return nil
		end
		return place(ctx) * CFrame.new(x, 2.62, -0.35) * CFrame.Angles(math.rad(90), 0, 0)
	end
end

return {
	grab = {
		beats = {
			{
				0,
				function(ctx: any)
					C.Audio:play("inquilino_braco", ctx.frame.Position)
					C.Fx:emit("dust", Kit.up(ctx.frame, 8), nil)
					ctx.shake(0.4, 0.7)
				end,
			},
			{
				0.55,
				function(ctx: any)
					C.Audio:play("porta_bater", (ctx.data.door or ctx.frame).Position)
					C.Lights:suppress(ctx.frame.Position, 18, 3.4)
				end,
			},
			{
				DROP - 0.3,
				function(ctx: any)
					C.Audio:play("inquilino_muda", place(ctx).Position)
					ctx.shake(0.5, 1.6)
				end,
			},
			{
				4,
				function(ctx: any)
					C.Fx:emit("dust", Kit.up(place(ctx), 3), nil)
				end,
			},
		},
		body = function(ctx: any, t: number)
			local stand = Kit.up(ctx.frame, Kit.HIP)
			local ceiling: Vector3 = ctx.data.ceiling or (ctx.frame.Position + Vector3.new(0, 9, 0))
			local top = CFrame.new(ceiling - Vector3.new(0, 2.6, 0)) * ctx.frame.Rotation * CFrame.Angles(0, t * 1.6, 0.2)
			local up, down = Kit.yank((t - 0.15) / HOIST), Kit.yank((t - DROP + 0.5) / 0.55)
			local pose = Victim.blend(Victim.blend(P.stand, P.yanked, ramp(t, 0, 0.3)), P.folded, ramp(t, DROP - 0.4, DROP + 0.3))
			return stand:Lerp(top, up):Lerp(under(ctx), down), pose
		end,
		eye = function(ctx: any, t: number)
			local stand = Kit.up(ctx.frame, 4.9)
			local ceiling: Vector3 = ctx.data.ceiling or (ctx.frame.Position + Vector3.new(0, 9, 0))
			local up, down = Kit.yank((t - 0.15) / HOIST), Kit.yank((t - DROP + 0.5) / 0.55)
			local eye = stand.Position:Lerp(ceiling - Vector3.new(0, 1.9, 0), up)
			-- o olhar vai para a mão que segurou, depois para a cara pendurada ao contrário
			local target = ctx.joint(if t < 0.7 then "handR" else "head").Position
			local seen = Kit.look(eye, target) * CFrame.Angles(0, 0, math.rad(34) * up)
			return stand:Lerp(seen, math.max(ramp(t, 0, 0.35), up)):Lerp(underEye(ctx, t), down)
		end,
		step = pile,
	},
	hold = {
		look = { 30, 12 },
		beats = {
			{
				0.4,
				function(ctx: any)
					if ctx.me then
						C.UI:caption(nil, "A porta fica logo ali. O que tiraram daqui faz falta.", 5)
					end
				end,
			},
		},
		body = function(ctx: any, t: number)
			return under(ctx) * CFrame.Angles(0.015 * Kit.wave(t, 4), 0, 0), P.folded
		end,
		eye = underEye,
		step = function(ctx: any, t: number)
			pile(ctx, 99)
			-- lá em cima ele se ajeita: tudo cede um dedo
			if t - (ctx.mem.creak or 0) > 13 then
				ctx.mem.creak = t
				C.Audio:play("inquilino_estalo", place(ctx).Position + Vector3.new(0, 8, 0), { volume = 0.6 })
				C.Fx:emit("dust", Kit.up(place(ctx), 7), nil)
				if ctx.me then
					ctx.shake(0.1, 0.5)
				end
			end
		end,
	},
	rescue = {
		beats = {
			{
				0,
				function(ctx: any)
					C.Audio:play("inquilino_devolve", place(ctx).Position)
					ctx.shake(0.25, 0.8)
				end,
			},
		},
		body = function(ctx: any, t: number)
			local up = ramp(t, 0.5, 1.9)
			return under(ctx):Lerp(Kit.up(ctx.base, Kit.HIP), up), Victim.blend(P.folded, P.stand, up)
		end,
		eye = function(ctx: any, t: number)
			return underEye(ctx, t):Lerp(Kit.up(ctx.base, 4.9), ramp(t, 0.4, 2))
		end,
		step = function(ctx: any, t: number)
			-- os móveis voltam para os cantos
			pile(ctx, math.max(0, 4 - t * 2.4))
		end,
	},
	death = {
		beats = {
			{
				0,
				function(ctx: any)
					C.Audio:play("inquilino_arrasta", place(ctx).Position)
					ctx.shake(0.2, 2.5)
				end,
			},
			{
				1.4,
				function(ctx: any)
					ctx.fade(1, 2)
				end,
			},
			{
				3.75,
				function(ctx: any)
					-- a luz falha por meio segundo; quando volta, há um móvel a mais
					if ctx.shell then
						C.Lights:suppress(place(ctx).Position, 24, 0.7)
					end
				end,
			},
		},
		body = function(ctx: any, t: number)
			return under(ctx) * CFrame.new(0, 0, 0.6 * ramp(t, 0, 2.5)), P.folded, 1 - 0.3 * ramp(t, 0.5, 2.5)
		end,
		pieces = {
			{ at = 0.5, limb = "RightHip", toss = Vector3.new(7, 3, -6) },
			{ at = 0.95, limb = "LeftHip", toss = Vector3.new(-8, 3, -4) },
			-- os braços ficam: são os da poltrona
			{ at = 1.6, limb = "LeftShoulder", toss = Vector3.new(-6, 4, -7), straight = true, follow = armrest(-1.5) },
			{ at = 2, limb = "RightShoulder", toss = Vector3.new(6, 4, -7), straight = true, follow = armrest(1.5) },
		},
		fadeShell = function(t: number)
			return ramp(t, 2.2, 2.8)
		end,
		fadeBody = function(t: number)
			return ramp(t, 1.4, 2.6)
		end,
		eye = function(ctx: any, t: number)
			return underEye(ctx, t) * CFrame.new(0, -0.7 * ramp(t, 0, 2.4), 0)
		end,
		step = function(ctx: any, t: number)
			pile(ctx, 99)
			for _, part in ctx.mem.pile do
				part.CFrame *= CFrame.new(0, -0.5 * ramp(t, 0, 2.4), 0)
			end
			if t > 4 and not ctx.mem.left then
				ctx.mem.left = true
				-- o móvel a mais: uma poltrona, virada para a porta, da cor da roupa
				local color = ctx.cloth
				local at = place(ctx)
				local function piece(size: Vector3, x: number, y: number, z: number, material: string, tone: { number })
					Kit.part(ctx.keep, size, at * CFrame.new(x, y, z), material, tone, { Name = "Poltrona", CastShadow = true })
				end
				piece(Vector3.new(2.6, 0.9, 2.5), 0, 1.1, 0, "Fabric", color)
				piece(Vector3.new(2.6, 2.9, 0.7), 0, 2.6, 1.1, "Fabric", color)
				piece(Vector3.new(0.55, 1.5, 2.5), -1.5, 1.55, 0, "Fabric", color)
				piece(Vector3.new(0.55, 1.5, 2.5), 1.5, 1.55, 0, "Fabric", color)
				for _, x in { -1.1, 1.1 } do
					piece(Vector3.new(0.25, 0.65, 0.25), x, 0.33, -0.9, "Wood", OAK_DARK)
					piece(Vector3.new(0.25, 0.65, 0.25), x, 0.33, 0.9, "Wood", OAK_DARK)
				end
			end
		end,
	},
}
