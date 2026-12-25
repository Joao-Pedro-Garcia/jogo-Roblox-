--!strict
--[[
	ItemModels — modelo visual de tudo que cabe na mão: equipamentos, acervo, peças anômalas, papéis e cartazes.
	    local model = ItemModels.build("lanterna", cframe, { simplified = true, text = "...", variant = 12 })
	Origem (e pivô do Model) = centro da base; frente em -Z. Vale no servidor (chão, estante) e no cliente (mãos).
	Tudo ancorado e sem colisão. O Model volta sem Parent: quem pediu decide onde ele vive.

	Atributos do Model
	  ItemId      id pedido
	  GripOffset  CFrame: model:PivotTo(cframeDaMao * GripOffset). A mão olha para -Z, com +Y para cima; o ajuste já vira
	              para o jogador o que precisa ser lido (mostrador, rádio, telefone).
	  Radius      raio horizontal (studs), para espaçar objetos no chão
	  TwoHands    true quando é objeto grande
	  LightKind   "beam" | "flood" | "lantern" | "dark" (também na peça "Lente"/"Chama"); ausente em quem não ilumina

	Peças com nome fixo: Lente, Ponteiro, Luz, Feixe, Haste, Peso, Refletor, Ponta, Chama, Gancho.
	Ponteiro e Haste têm atributo Pivot (Vector3 relativo à peça) = centro do giro.
]]
local CollectionService = game:GetService("CollectionService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Kitbash = require(Shared.Models.Kitbash)
local Artifacts = require(Shared.Config.Artifacts)

export type Recipe = {
	size: { number }, -- largura, altura, profundidade
	grip: { number }, -- ponto da pega no espaço do modelo (x, y, z)
	turn: { number }?, -- graus: como o modelo gira na mão
	light: string?,
	mechanism: boolean?, -- recebe a tag Mecanismo (cliente anima Turn/Spin quando Active)
	build: (b: Kitbash.Builder, options: Options) -> (), -- silhueta e peças com nome
	detail: ((b: Kitbash.Builder, options: Options) -> ())?, -- desgaste, etiqueta: fica de fora no simplificado
}
export type Options = { simplified: boolean?, text: string?, variant: number? }

local ItemModels = {}
local recipes: { [string]: Recipe } = {}
for _, name in { "Aparelhos", "Acervo", "Anomalos", "Papeis" } do
	for id, recipe in require(script.Parent:WaitForChild("Items"):WaitForChild(name)) :: any do
		if recipes[id] then
			error(`ItemModels: "{id}" modelado duas vezes (em {name})`)
		end
		recipes[id] = recipe
	end
end

function ItemModels.has(id: string): boolean
	return recipes[id] ~= nil
end

function ItemModels.size(id: string): Vector3
	local recipe = recipes[id]
	if not recipe then
		error(`ItemModels: id sem modelo: "{id}"`, 2)
	end
	return Vector3.new(recipe.size[1], recipe.size[2], recipe.size[3])
end

local function gripOf(recipe: Recipe): CFrame
	local turn = recipe.turn or { 0, 0, 0 }
	return CFrame.Angles(math.rad(turn[1]), math.rad(turn[2]), math.rad(turn[3]))
		* CFrame.new(-recipe.grip[1], -recipe.grip[2], -recipe.grip[3])
end

function ItemModels.build(id: string, cframe: CFrame, options: Options?): Model
	local recipe = recipes[id]
	if not recipe then
		error(`ItemModels: id sem modelo: "{id}"`, 2)
	end
	local o: Options = options or {}
	local b = Kitbash.new(id, cframe, { variant = o.variant or 1 })
	local w, h, d = recipe.size[1], recipe.size[2], recipe.size[3]
	local base = b:box(
		{ w, h, d },
		{ 0, h / 2, 0 },
		"SmoothPlastic",
		{ 128, 128, 128 },
		{ name = "Base", transparency = 1, shadow = false }
	)
	base.PivotOffset = CFrame.new(0, -h / 2, 0) -- pivô do Model = centro da base, sem conta para quem usa
	base.CanQuery = true -- clique, mira e ProximityPrompt acertam o volume, não o detalhe
	b.model.PrimaryPart = base

	recipe.build(b, o)
	if recipe.detail and not o.simplified then
		recipe.detail(b, o)
	end

	local model = b.model
	model:SetAttribute("ItemId", id)
	model:SetAttribute("GripOffset", gripOf(recipe))
	model:SetAttribute("Radius", math.sqrt(w * w + d * d) / 2)
	local artifact = Artifacts[id]
	model:SetAttribute("TwoHands", artifact ~= nil and artifact.big)
	if recipe.light then
		model:SetAttribute("LightKind", recipe.light)
	end
	if recipe.mechanism then
		model:SetAttribute("Active", false)
		CollectionService:AddTag(model, "Mecanismo")
	end
	return model
end

return ItemModels
