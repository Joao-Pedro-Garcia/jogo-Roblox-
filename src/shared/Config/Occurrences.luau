--!strict
--[[
	Occurrences — a "ocorrência do dia". Metade ou mais das expedições tem uma: uma regra a mais, anunciada antes de descer, que muda o jeito
	de jogar a partida inteira (e paga por isso). Nunca é escondida e nunca é só um número maior.
]]
export type Occurrence = { id: string, name: string, order: string, bonus: number, first: number, every: { number } }

local Occurrences = {}
Occurrences.Chance = 0.7

local function add(id: string, name: string, order: string, bonus: number, first: number, every: { number })
	Occurrences.List[id] = { id = id, name = name, order = order, bonus = bonus, first = first, every = every }
	table.insert(Occurrences.Order, id)
end
Occurrences.List = {} :: { [string]: Occurrence }
Occurrences.Order = {} :: { string }

add(
	"chamada",
	"Chamada nominal",
	"Quando a sirene curta tocar, parem onde estiverem. Quem se mexer durante a contagem consta como falta.",
	0.15,
	95,
	{ 110, 160 }
)
add(
	"racionamento",
	"Racionamento de energia",
	"A luz do prédio cai de tempos em tempos. O alto-falante avisa antes. Tenham onde estar.",
	0.2,
	100,
	{ 95, 140 }
)
add(
	"corrente_de_ar",
	"Corrente de ar",
	"As portas deste turno se fecham sozinhas, todas de uma vez. Calcem as que importam.",
	0.12,
	80,
	{ 70, 115 }
)
add(
	"linha_cruzada",
	"Linha cruzada",
	"O rádio pega conversas que não são de vocês. Combinem uma palavra: quem não souber, não é da equipe.",
	0.12,
	60,
	{ 45, 80 }
)
add(
	"inventario_vivo",
	"Inventário em curso",
	"O acervo está sendo contado. Cada peça retirada é sentida em dobro, e vale metade a mais.",
	0,
	0,
	{ 0, 0 }
)
add(
	"visita",
	"Dia de visita",
	"Há mais gente no prédio do que consta. Se chamarem pelo nome, respondam só a quem estiverem vendo.",
	0.18,
	70,
	{ 60, 100 }
)

return Occurrences
