--!nocheck
--[[ Põe no lugar uma prévia (base + uma instalação) para o mapa aparecer já no modo de edição do Studio.
	O jogo não usa a prévia: Main.server a apaga ao iniciar e gera um mapa novo a cada partida.
	lune run tools/sim/bake.luau entrada.rbxl saida.rbxl [instalacao] [seed] ]]
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Sim = require("./Sim")
local Instance, Vector3, CFrame, Color3, UDim2, Enum = roblox.Instance, roblox.Vector3, roblox.CFrame, roblox.Color3, roblox.UDim2, roblox.Enum
local a = process.args
local sim = Sim.new({ seed = 1, quiet = true })
sim:startServer()
local S = sim.server.S
local bot = sim:addPlayer("Previa")
sim:run(2)
sim:spawnServer(function() S.Session:launch(a[3] or "barro_preto", { bot.player }, tonumber(a[4]) or 8) end)
sim:runUntil(function() return S.Session.phase == "expedition" end, 60)
assert(S.Session.exp, "a expedição da prévia não montou")
bot:leave()
sim:run(0.2)
local path = "build/_previa.json"
sim:exportWorld(sim.K.workspace, path)
local data = serde.decode("json", fs.readFile(path))
fs.removeFile(path)

local place = roblox.deserializePlace(fs.readFile(a[1]))
local workspace = place:GetService("Workspace")
local root = Instance.new("Folder")
root.Name = "PREVIA"
local note = Instance.new("StringValue")
note.Name = "LEIA"
note.Value = "Só para ver no modo de edição. O jogo apaga esta pasta ao iniciar e gera um mapa novo a cada partida."
note.Parent = root
local folders = {}
local function folder(name)
	if not folders[name] then
		local f = Instance.new("Model")
		f.Name = name
		f.Parent = root
		folders[name] = f
	end
	return folders[name]
end
local byPlace = {}
local function key(cf) return string.format("%.2f %.2f %.2f", cf[1], cf[2], cf[3]) end
local count = 0
for _, p in data.parts do
	local part = Instance.new(if p.s == "Wedge" then "WedgePart" else "Part")
	if p.s == "Cylinder" then part.Shape = Enum.PartType.Cylinder end
	part.Name = p.name
	part.Anchored = true
	part.CanCollide = false
	part.Size = Vector3.new(p.size[1], p.size[2], p.size[3])
	part.CFrame = CFrame.new(table.unpack(p.cf))
	part.Color = Color3.new(p.col[1], p.col[2], p.col[3])
	part.Material = Enum.Material[p.mat]
	part.Transparency = p.tr
	part.Reflectance = p.refl
	part.CastShadow = p.shadow
	if p.mesh == "Sphere" then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
	end
	part.Parent = folder(p.path:match("Sala_%d+") or p.path:match("Workspace%.([^%.]+)") or "Outros")
	byPlace[key(p.cf)] = part
	count += 1
end
for _, l in data.lights do
	if l.brightness > 0.05 then
		local holder = byPlace[key(l.cf)]
		if holder then
			local light = Instance.new(l.type)
			light.Color = Color3.new(l.col[1], l.col[2], l.col[3])
			light.Brightness, light.Range = l.brightness, l.range
			if l.type ~= "PointLight" then
				light.Angle = l.angle
				light.Face = Enum.NormalId[l.face]
			end
			light.Parent = holder
		end
	end
end
for _, t in data.texts do
	local holder = byPlace[key(t.cf)]
	if holder then
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId[t.face]
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 50
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.FontFace = roblox.Font.fromEnum(Enum.Font[t.font])
		label.TextColor3 = Color3.new(t.col[1], t.col[2], t.col[3])
		label.Text = t.text
		if t.scale then label.TextSize = t.scale * 50 label.TextWrapped = true else label.TextScaled = true end
		label.Parent = gui
		gui.Parent = holder
	end
end
root.Parent = workspace
fs.writeFile(a[2], roblox.serializePlace(place))
print(string.format("[prévia] %d peças em %s", count, a[2]))
