--!strict
--[[
	O que se recolhe. `valuable` = acervo comum (só peso e valor). `anomalous` = peça com regra própria (campo effect).
	big = precisa das duas mãos (não dá para segurar lanterna; mas também não deixa as mãos vazias).
]]
export type Artifact = {
	id: string,
	name: string,
	label: string,
	desc: string,
	kind: string, -- "valuable" | "anomalous" | "fragment"
	weight: number,
	value: number, -- vales
	big: boolean,
	sectors: { string }?, -- onde costuma aparecer (nil = qualquer)
	effect: string?, -- lógica no servidor (Equipment/Noise/criaturas)
	rule: string?, -- aviso em etiqueta, legível ao examinar
	model: string, -- construtor visual em Props (loot_*)
}
local A: { [string]: Artifact } = {}
local function v(id, name, label, weight, value, big, sectors, desc)
	A[id] = {
		id = id,
		name = name,
		label = label,
		desc = desc,
		kind = "valuable",
		weight = weight,
		value = value,
		big = big,
		sectors = sectors,
		model = "loot_" .. id,
	}
end
local function x(id, name, label, weight, value, big, effect, rule, desc)
	A[id] = {
		id = id,
		name = name,
		label = label,
		desc = desc,
		kind = "anomalous",
		weight = weight,
		value = value,
		big = big,
		effect = effect,
		rule = rule,
		model = "loot_" .. id,
	}
end

v(
	"maquina_escrever",
	"Máquina de Escrever",
	"MÁQ. ESCREVER",
	7,
	62,
	true,
	{ "escritorio", "administracao" },
	"A fita ainda guarda a última carta."
)
v("microscopio", "Microscópio", "MICROSCÓPIO", 4, 48, false, { "laboratorio" }, "Uma lâmina esquecida: alguém amostrou ar.")
v(
	"radio_valvulado",
	"Rádio Valvulado",
	"RÁDIO VÁLVULA",
	6,
	54,
	true,
	{ "manutencao", "maquinas", "administracao" },
	"Sintonizado numa estação que saiu do ar em 1983."
)
v("garrafa_termica", "Garrafa Térmica", "TÉRMICA", 1.2, 16, false, { "manutencao", "escritorio" }, "O café dentro ainda está morno.")
v(
	"estetoscopio",
	"Estetoscópio",
	"ESTETOSCÓPIO",
	0.5,
	20,
	false,
	{ "enfermaria" },
	"Alguém ouviu parede com ele: há gesso na campânula."
)
v("projetor_slides", "Projetor de Slides", "PROJETOR", 5.5, 52, true, { "observacao" }, "Oitenta slides do mesmo corredor.")
v(
	"fita_rolo",
	"Fita de Rolo",
	"FITA ROLO",
	1,
	28,
	false,
	{ "laboratorio", "observacao", "maquinas" },
	"Etiqueta: SILÊNCIO, 40 MIN, NÃO REPRODUZIR."
)
v("telefone_disco", "Telefone de Disco", "TELEFONE", 1.8, 24, false, { "escritorio", "administracao" }, "Ramal riscado do disco.")
v("caixa_lentes", "Caixa de Lentes", "LENTES", 1.5, 38, false, { "laboratorio", "observacao" }, "Todas côncavas.")
v("barometro", "Barômetro", "BARÔMETRO", 1.6, 34, false, { "laboratorio", "maquinas" }, "Marca zero. Funciona perfeitamente.")
v(
	"balanca",
	"Balança de Precisão",
	"BALANÇA",
	3.5,
	44,
	false,
	{ "laboratorio", "enfermaria" },
	"Pesou a mesma caixa 200 vezes: cada vez mais leve."
)
v(
	"placa_bronze",
	"Placa de Bronze",
	"PLACA BRONZE",
	4,
	40,
	false,
	{ "administracao", "entrada" },
	"“Aos 212 funcionários.” O último algarismo foi refeito."
)
v(
	"trofeu",
	"Troféu Funcionário do Mês",
	"TROFÉU",
	1.4,
	26,
	false,
	{ "administracao", "escritorio" },
	"Doze meses seguidos, o mesmo sorriso, nomes diferentes."
)
v("calculadora", "Calculadora Mecânica", "CALCULADORA", 3, 36, false, { "escritorio", "administracao" }, "Emperrada em 213.")
v(
	"maleta",
	"Maleta de Couro",
	"MALETA",
	2.2,
	30,
	false,
	{ "administracao", "escritorio", "enfermaria" },
	"Pronta para ir embora. Ninguém foi buscar."
)
v("cofre", "Cofre Portátil", "COFRE", 8, 88, true, { "administracao", "arquivo" }, "Pesa mais do que deveria um cofre vazio.")
v(
	"globo",
	"Globo Terrestre",
	"GLOBO",
	2.4,
	32,
	false,
	{ "administracao", "arquivo", "escritorio" },
	"Há um ponto furado a alfinete no interior do Brasil."
)
v(
	"ventilador",
	"Ventilador de Mesa",
	"VENTILADOR",
	2.6,
	22,
	false,
	{ "escritorio", "manutencao" },
	"Gira sozinho por alguns segundos quando largado."
)
v(
	"fichario_sigiloso",
	"Fichário Sigiloso",
	"FICHÁRIO",
	2,
	46,
	false,
	{ "arquivo", "contencao" },
	"Metade das fichas é do mesmo funcionário, com nomes diferentes."
)
v(
	"retrato_ondina",
	"Retrato da Fundadora",
	"RETRATO",
	3.2,
	58,
	true,
	{ "administracao", "entrada" },
	"Ondina Teles olhando para fora do quadro."
)
v(
	"relogio_mesa",
	"Relógio de Mesa",
	"RELÓGIO",
	1.8,
	33,
	false,
	{ "administracao", "escritorio", "observacao" },
	"Parado em 03:17, como todos."
)
v(
	"instrumental",
	"Bandeja Cirúrgica",
	"INSTRUMENTAL",
	1.6,
	30,
	false,
	{ "enfermaria" },
	"Falta uma peça. A bandeja tem o molde do que falta."
)
v("cilindro_gas", "Cilindro de Gás", "CILINDRO", 9, 70, true, { "maquinas", "subsolo", "manutencao" }, "Rotulado: NADA, 99,9%.")
v(
	"ferramenta_sonda",
	"Broca de Sondagem",
	"BROCA",
	8.5,
	76,
	true,
	{ "subsolo", "contencao" },
	"O diamante da ponta está intacto. Não encostou em nada."
)

x(
	"pote_silencio",
	"Pote de Silêncio",
	"POTE SILÊNCIO",
	1.4,
	120,
	false,
	"silence",
	"NÃO ABRIR. NÃO ENCOSTAR O OUVIDO.",
	"Abafa 70% do barulho de quem o carrega. A Surdina se interessa muito mais."
)
x(
	"vela_escura",
	"Vela que Escurece",
	"VELA",
	0.6,
	110,
	false,
	"darkness",
	"APAGAR DE DIA.",
	"A chama ilumina ao contrário. Quem a segura é difícil de ver, inclusive para os amigos."
)
x(
	"telefone_vivo",
	"Telefone que Toca",
	"TELEFONE",
	2,
	135,
	false,
	"ringing",
	"ATENDER ATÉ O TERCEIRO TOQUE.",
	"Não tem fio. Toca de tempos em tempos. Atenda ou todos vão saber onde você está."
)
x(
	"relogio_atrasado",
	"Relógio Atrasado",
	"RELÓGIO",
	3.5,
	150,
	false,
	"slowVacancy",
	"NÃO DAR CORDA.",
	"Perto dele a Vacância sobe 30% mais devagar. Resgates também demoram mais."
)
x(
	"espelho_vazio",
	"Espelho sem Reflexo",
	"ESPELHO",
	4.5,
	165,
	true,
	"unseen",
	"TRANSPORTAR COBERTO.",
	"O Observado não consegue ver quem o carrega. O Acompanhante, sim."
)
x(
	"chave_nenhuma",
	"Chave de Porta Nenhuma",
	"CHAVE",
	0.2,
	125,
	false,
	"anyLock",
	"USO ÚNICO POR PORTADOR.",
	"Abre uma porta qualquer. Outra, em algum lugar, se tranca."
)
x(
	"boneca_ramal",
	"Boneca do Ramal 44",
	"BONECA",
	0.9,
	130,
	false,
	"namer",
	"NÃO DEIXAR SOZINHA NA RECEPÇÃO.",
	"Sussurra nomes: letras voltam. De vez em quando chama a enfermagem."
)
x(
	"pedra_morna",
	"Pedra Morna",
	"PEDRA",
	2,
	175,
	false,
	"heavier",
	"PESAR A CADA HORA.",
	"Fica mais pesada a cada minuto longe do lugar. Vale mais quanto mais pesa."
)
x(
	"fita_ontem",
	"Fita de Ontem",
	"FITA",
	0.7,
	140,
	false,
	"echo",
	"NÃO GRAVAR POR CIMA.",
	"Repete seus passos na última sala em que você esteve."
)
x(
	"cadeira_visita",
	"Cadeira da Visita",
	"CADEIRA",
	6,
	190,
	true,
	"seat",
	"SEMPRE OFERECER.",
	"Enquanto estiver numa sala, a sala não está vaga: o Inquilino não entra."
)

A.fragmento_a = {
	id = "fragmento_a",
	name = "Fragmento da Primeira Peça (I)",
	label = "FRAGMENTO I",
	desc = "Tem temperatura de mão. Falta alguma coisa nele, e a falta tem forma.",
	kind = "fragment",
	weight = 1.5,
	value = 0,
	big = false,
	model = "loot_fragmento",
	rule = "NÃO CONSTA.",
}
A.fragmento_b = {
	id = "fragmento_b",
	name = "Fragmento da Primeira Peça (II)",
	label = "FRAGMENTO II",
	desc = "Encaixa no primeiro sem que as bordas combinem.",
	kind = "fragment",
	weight = 1.5,
	value = 0,
	big = false,
	model = "loot_fragmento",
	rule = "NÃO CONSTA.",
}
A.fragmento_c = {
	id = "fragmento_c",
	name = "Fragmento da Primeira Peça (III)",
	label = "FRAGMENTO III",
	desc = "Quando se apaga a luz, ele continua visível: um recorte no escuro.",
	kind = "fragment",
	weight = 1.5,
	value = 0,
	big = false,
	model = "loot_fragmento",
	rule = "NÃO CONSTA.",
}

return A
