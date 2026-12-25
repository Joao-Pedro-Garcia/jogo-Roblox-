--!strict
-- Junta os dossiês de Content/Docs em um índice por id. Id repetido é erro de conteúdo e aparece na hora.
export type Document = {
	id: string,
	title: string,
	body: string,
	style: string,
	category: string,
	chapter: string,
	order: number,
	facility: string?,
	sectors: { string }?,
}
local merged: { [string]: Document } = {}
for _, module in (script.Parent :: any).Docs:GetChildren() do
	if module:IsA("ModuleScript") then
		for _, document in (require :: any)(module) do
			if merged[document.id] then
				error(`Documents: "{document.id}" repetido`)
			end
			merged[document.id] = document
		end
	end
end
return merged
