--!nocheck
-- Exporta os rigs (juntas em repouso, e poses reais do Animator) para o Blender. lune run tools/sim/rigs.luau saida.json
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Load = require("./Load")
local CFrame, Vector3 = roblox.CFrame, roblox.Vector3
local Animator = Load.file("src/client/Creatures/Animator")
local FILES = { surdina = "Surdina", plantonista = "Plantonista", observado = "Observado", arquivista = "Arquivista", acompanhante = "Acompanhante", inquilino = "Inquilino" }
local POSES = { surdina = { "listen", 4, 0 }, plantonista = { "round", 3, 3.4 }, observado = { "pose", 2, 0 }, arquivista = { "type", 4, 0 }, acompanhante = { "follow", 3, 3 }, inquilino = { "settled", 4, 0 } }
local function ang(r) return if r then CFrame.fromEulerAnglesXYZ(math.rad(r[1]), math.rad(r[2]), math.rad(r[3])) else CFrame.new() end
local out = {}
for kind, file in FILES do
	local data = Load.file("src/client/Creatures/Rigs/" .. file)
	local rig = { kind = kind, height = data.height, count = #data.joints, names = {}, index = {}, parent = {}, rest = {}, limit = {}, bones = {}, segments = {} }
	for i, j in data.joints do
		local p = if j.parent then rig.index[j.parent] else 0
		rig.names[i], rig.index[j.name], rig.parent[i] = j.name, i, p
		rig.rest[i] = CFrame.new(j.offset[1], j.offset[2], j.offset[3]) * ang(j.rot)
		rig.limit[i] = if j.limit then math.rad(j.limit) else math.pi
		if p > 0 and not rig.bones[j.parent] then rig.bones[j.parent] = rig.rest[i].Position.Magnitude end
	end
	local rest = {}
	for i, n in rig.names do rest[i] = if rig.parent[i] > 0 then rest[rig.parent[i]] * rig.rest[i] else rig.rest[i] end
	local body = Animator.new(rig, 11)
	local pose = POSES[kind]
	local at = CFrame.new()
	for f = 1, pose[2] * 60 do
		at *= CFrame.new(0, 0, -pose[3] / 60)
		body:step({ dt = 1 / 60, clock = f / 60, root = at, velocity = Vector3.new(0, 0, -pose[3]), state = pose[1], time = f / 60, look = (at * CFrame.new(2, 5, -14)).Position, ceiling = 13 })
	end
	local function list(frames) local o = {} for i, n in rig.names do o[n] = { frames[i]:GetComponents() } end return o end
	local segs = {}
	for _, s in data.segments do table.insert(segs, { name = s.name, joint = s.joint, material = s.material, color = s.color, size = s.size, offset = s.offset, rot = s.rot or { 0, 0, 0 }, shape = s.shape }) end
	out[kind] = { file = file, height = data.height, rest = list(rest), pose = list(body.world), segments = segs }
end
fs.writeFile(process.args[1], serde.encode("json", out))
