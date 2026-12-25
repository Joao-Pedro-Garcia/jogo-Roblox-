--!nocheck
-- Todos os objetos: constroem sem erro, cabem nas medidas que o gerador usa, têm peças coerentes, luz com moderação.
local Sim = require("../tools/sim/Sim")
local roblox = require("@lune/roblox")
return function(t)
	local sim = Sim.new({ seed = 1, quiet = true })
	sim:startServer()
	-- folhas abertas, varais e pano caem para fora da medida de propósito; o colisor respeita a reserva
	local LOOSE = { abismo = true, frente_cela = true, ambulancia = true, escada_ferro = true, claviculario = true, circ_maca = true, circ_telefone = true }
	t.test("todo objeto do catálogo tem forma e cabe na medida", function()
		local out = {}
		sim:spawnServer(function()
			local ctx = sim.K.server
			local SSS, RS = sim.K.services.ServerScriptService, sim.K.services.ReplicatedStorage
			local req = function(m) return sim:_require(m, ctx) end
			local Kitbash = req(RS.Shared.Models.Kitbash)
			local Defs = req(RS.Shared.Gen.PropDefs)
			local Rng = req(RS.Shared.Util.Rng)
			local builders = {}
			for _, m in SSS.Server.World.Props:GetChildren() do for k, fn in req(m) do if builders[k] then table.insert(out, k .. " repetido") end builders[k] = fn end end
			local total, count = 0, 0
			for kind, def in Defs do
				if not builders[kind] then table.insert(out, kind .. ": sem construtor") continue end
				for variant = 1, 3 do
					local b = Kitbash.new(kind, roblox.CFrame.new(), { variant = variant * 7, prop = { id = 1, kind = kind, variant = variant, data = nil }, def = def })
					local ok, err = pcall(builders[kind], b)
					if not ok then table.insert(out, kind .. ": " .. tostring(err):sub(1, 160)) break end
					local model = b:finish()
					local parts, lights = 0, 0
					local low, high = roblox.Vector3.one * 1e9, roblox.Vector3.one * -1e9
					for _, item in model:GetDescendants() do
						if item:IsA("BasePart") then
							parts += 1
							local s, cf = item.Size / 2, item.CFrame
							local r = cf.RightVector * s.X local u = cf.UpVector * s.Y local l = cf.LookVector * s.Z
							local e = roblox.Vector3.new(math.abs(r.X) + math.abs(u.X) + math.abs(l.X), math.abs(r.Y) + math.abs(u.Y) + math.abs(l.Y), math.abs(r.Z) + math.abs(u.Z) + math.abs(l.Z))
							low, high = low:Min(cf.Position - e), high:Max(cf.Position + e)
						elseif item:IsA("Light") then lights += 1 end
					end
					total += parts count += 1
					local size = high - low
					if parts > 70 then table.insert(out, kind .. ": " .. parts .. " peças") end
					if lights > 1 then table.insert(out, kind .. ": " .. lights .. " luzes") end
					if low.Y < -0.55 and not LOOSE[kind] then table.insert(out, string.format("%s: afunda %.2f", kind, low.Y)) end
					if LOOSE[kind] then elseif size.X > def.w + 1.9 or size.Z > def.d + 1.9 or high.Y > def.h + 0.8 then
						table.insert(out, string.format("%s: mede %.1f x %.1f x %.1f, reserva %.1f x %.1f x %.1f", kind, size.X, high.Y, size.Z, def.w, def.h, def.d))
					end
					if def.solid and not model:FindFirstChild("Colisor") then table.insert(out, kind .. ": sólido sem colisor") end
				end
			end
			print(string.format("      média de %.1f peças por objeto", total / count))
		end)
		sim:run(0.5)
		local seen, list = {}, {}
		for _, m in out do if not seen[m] then seen[m] = true table.insert(list, m) end end
		for i, m in list do if i <= 45 then print("      " .. m) end end
		for _, e in sim:errors() do print(e.text:sub(1, 300)) end
		t.eq(#list, 0)
	end)
end
