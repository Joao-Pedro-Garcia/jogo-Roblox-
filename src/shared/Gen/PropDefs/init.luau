--!strict
--[[
	PropDefs — medidas de cada objeto (studs), separadas do visual para o gerador poder raciocinar sobre espaço.
	Cada arquivo nesta pasta devolve { [kind] = Def }. Nome repetido em dois arquivos = erro.
]]
export type Def = {
	w: number, -- largura (X local)
	d: number, -- profundidade (Z local); a frente é -Z
	h: number, -- altura
	solid: boolean, -- ocupa chão e bloqueia passagem
	top: number?, -- altura da superfície de apoio
	wall: boolean?, -- vai pendurado
}
local merged: { [string]: Def } = {}
local files = script:GetChildren()
table.sort(files, function(a, b)
	return a.Name < b.Name
end)
for _, module in files do
	if module:IsA("ModuleScript") then
		for kind, def in require(module) :: any do
			if merged[kind] then
				error(`PropDefs: "{kind}" definido duas vezes (em {module.Name})`)
			end
			merged[kind] = def
		end
	end
end
return merged
