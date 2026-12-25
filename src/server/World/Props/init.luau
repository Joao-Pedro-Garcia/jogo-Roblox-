--!strict
-- Construtores visuais: cada arquivo devolve { [kind] = function(b: Kitbash.Builder) end }.
local merged: { [string]: (b: any) -> () } = {}
for _, module in script:GetChildren() do
	if module:IsA("ModuleScript") then
		for kind, build in require(module) :: any do
			if merged[kind] then
				error(`Props: "{kind}" construído em dois arquivos (em {module.Name})`)
			end
			merged[kind] = build
		end
	end
end
return merged
