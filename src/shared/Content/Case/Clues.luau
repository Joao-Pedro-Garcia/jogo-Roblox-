--!strict
--[[
	Banco de frases das evidências, separado da lógica (CaseMaker). Regra da casa: toda característica aqui é
	verdadeira no GDD para TODAS as criaturas de `fits` e falsa para as outras — é isso que torna a dedução honesta.
	Nenhum texto usa o nome de uma criatura.
]]
export type Feature = {
	id: string,
	fits: { string },
	seen: { string }?, -- quem conta viu
	heard: { string }?, -- quem conta só ouviu (fita, telefone)
}

local Clues = {}

Clues.Features = {
	{
		id = "anda",
		fits = { "surdina", "plantonista", "acompanhante" },
		seen = {
			"Veio andando. Atravessou o corredor de uma ponta à outra, sem pular pedaço, no passo de quem tem para onde ir.",
			"Eu vi o caminho inteiro que aquilo fez: porta por porta, a pé, até a curva da escada.",
			"Andava. Não apareceu: chegou, que é diferente.",
		},
		heard = {
			"O microfone da esquerda pega primeiro, o do meio depois, o da direita por último. Atravessou o corredor a pé.",
			"Pelo que se escuta, vem de longe e chega perto sem falhar um metro.",
			"Dá para seguir com o dedo na planta: passou pela copa, pela escada, pela porta. Caminhou.",
		},
	},
	{
		id = "cortes",
		fits = { "observado", "arquivista", "inquilino" },
		seen = {
			"Não veio de lugar nenhum. Num instante o canto estava vazio, no outro não estava.",
			"Entre um lugar e o outro não houve caminho. Pus farinha no chão na noite seguinte: nenhuma marca.",
			"Ninguém viu aquilo andar. Mudava de lugar como mudam as coisas que a gente jura ter deixado noutra mesa.",
		},
		heard = {
			"Ora está junto do primeiro microfone, ora junto do terceiro. Pelo do meio, não passou.",
			"Muda de lugar entre uma frase e outra, sem trajeto.",
		},
	},
	{
		id = "coisa",
		fits = { "plantonista", "arquivista", "inquilino" },
		heard = {
			"Fazia barulho de coisa, não de gente: ferro, madeira ou tecla, a chuva não deixou separar.",
			"Antes de tudo há um ruído de peça trabalhando. Objeto, com certeza. Voz, nenhuma.",
			"O que se escuta é serviço: alguma coisa sendo empurrada, batida ou posta no lugar, com método.",
		},
	},
	{
		id = "limpo",
		fits = { "surdina", "observado", "acompanhante" },
		heard = {
			"Nenhuma roda, nenhuma tecla, nenhum móvel. Procurei do começo ao fim.",
			"Não se arrastou nada, não se bateu nada, não se abriu gaveta. O que chegou não trazia objeto.",
			"Se havia ferro ou madeira naquela história, não fez barulho. Escutei três vezes.",
		},
	},
	{
		id = "grande",
		fits = { "surdina", "plantonista", "observado", "inquilino" },
		seen = {
			"Medi depois, com a trena: para estar ali do jeito que estava, tinha de passar da verga da porta.",
			"Era grande demais para o pé-direito. A casa é que parecia encolhida.",
			"A parte de cima eu não vi. Estava acima da luz.",
		},
	},
	{
		id = "baixo",
		fits = { "arquivista", "acompanhante" },
		seen = {
			"Não era alto. Regulava com uma pessoa, e passaria pela porta sem abaixar.",
			"Tamanho de gente. Por isso ninguém estranhou logo.",
		},
	},
	{
		id = "papel",
		fits = { "plantonista", "arquivista" },
		seen = {
			"No lugar do rosto havia papel. Papel com coisa escrita, que eu não quis ler.",
			"Deixou um formulário preenchido, com letra melhor do que a de qualquer um de nós.",
			"O que tinha de cara era coberto de folha, presa com capricho, uma beirada sobre a outra.",
		},
	},
	{
		id = "liso",
		fits = { "surdina", "observado", "acompanhante" },
		seen = {
			"Rosto, tinha. O que não tinha era nada nele.",
			"Onde ficam olho, nariz e boca estava liso, como parede recém-pintada.",
			"Procurei a cara para reconhecer. Era um lugar vago em cima do pescoço.",
		},
	},
	{
		id = "muitos",
		fits = { "surdina", "arquivista", "inquilino" },
		seen = {
			"Contei os braços duas vezes. Não vou escrever o número, mas não era dois.",
			"Uma pessoa segura a porta ou segura a luz. Aquilo fez as duas coisas e ainda sobrou mão.",
			"Havia cotovelos a mais, e todos sabiam o que estavam fazendo.",
		},
	},
	{
		id = "dois",
		fits = { "plantonista", "acompanhante" },
		seen = {
			"Usava roupa de gente, com manga e botão, mas a roupa era de outro tamanho.",
			"De longe era um colega qualquer: dois braços, pano, gola. De perto a roupa não era dele.",
		},
	},
	{
		id = "levado",
		fits = { "plantonista", "acompanhante" },
		seen = {
			"Quem sumiu não sumiu ali. Foi levado pelo corredor, devagar, e não resistiu.",
			"Vi os dois irem embora juntos até a luz acabar. Só um estava indo por vontade.",
		},
		heard = {
			"A respiração se afasta do microfone no passo de um passeio. Está sendo levada, e vai.",
			"A voz some por distância, não por corte. Alguém a conduziu para longe.",
		},
	},
	{
		id = "ficou",
		fits = { "surdina", "observado", "arquivista", "inquilino" },
		seen = {
			"Não saiu dali. Eu estava no corredor, só havia uma porta, e por ela ninguém passou.",
			"Os sapatos estavam no lugar, um ao lado do outro, virados para dentro. Ninguém foi levado: acabou ali.",
		},
		heard = {
			"A voz termina no mesmo lugar em que começou. Não se afasta. Termina.",
			"Quem fala não dá um passo durante a gravação inteira, e no fim não está mais.",
		},
	},
	{
		id = "luzes",
		fits = { "plantonista", "acompanhante" },
		seen = {
			"As lâmpadas do trecho foram apagando uma a uma, na ordem, conforme a coisa passava.",
			"Atrás dele o corredor ia ficando escuro, como quem fecha a casa antes de dormir.",
		},
	},
} :: { Feature }

-- O sintoma, contado por quem não sabe o que viu. A primeira frase é sempre a de Config.Creatures.symptom.
Clues.Symptoms = {
	surdina = {
		"Parei de ouvir a geladeira da copa. Depois a chuva. Depois a mim.",
		"Falei o nome da minha mãe em voz alta, para testar, e não saiu nem o ar.",
		"O silêncio tinha um lado. Vinha da esquerda.",
		"Bati a colher na xícara. Vi bater. Foi só o que houve: vi.",
	},
	plantonista = {
		"Alguém conferia as portas, uma por uma, e anotava. Era a melhor ronda que já tivemos. Não era de ninguém.",
		"Ouvi chave. Muita chave, de quem tem todas.",
		"Uma rodinha precisava de óleo. Parava em cada porta o tempo de ler um nome.",
		"Deitaram a pessoa com todo o cuidado e prenderam o lençol dos dois lados.",
	},
	observado = {
		"Se eu piscava, estava mais perto. Se eu não piscava, também.",
		"Tinha largura e não tinha lado. Quando virei a cabeça, virou um risco.",
		"Um apito fino, de televisão ligada em sala vazia, e um clique.",
		"Ficou na parede uma mancha clara com a altura e os ombros de uma pessoa.",
	},
	arquivista = {
		"Fui chamar pelo primeiro nome e não achei o primeiro nome.",
		"Batiam à máquina no escuro. Quando a linha acabava, a campainha tocava, muito limpa.",
		"A plaqueta da porta dizia uma coisa quando entrei e outra quando saí.",
		"Abriram e fecharam gavetas até achar uma do tamanho certo.",
	},
	acompanhante = {
		"Eu ouvia quatro pés. Quando eu parava, dois ainda davam mais um passo.",
		"Ia com o braço meio estendido, como quem leva criança para atravessar a rua. Ao lado não havia criança.",
		"Disse boa-noite e completou: “boa noite para nós dois”.",
		"A mão estava fechada em volta de nada, com cuidado, para não apertar.",
	},
	inquilino = {
		"Arrastavam um guarda-roupa no andar de cima. O prédio, ali, não tem andar de cima.",
		"Caiu pó do forro em cima do meu café, depois um pedacinho de reboco, depois a porta se fechou por dentro.",
		"Abri a sala para guardar o balde e pedi desculpa. Só no corredor perguntei a quem.",
		"No dia seguinte a sala tinha um armário que não consta na relação.",
	},
} :: { [string]: { string } }

-- Cada coisa precisa do SEU vazio. Estas frases provam que aquele vazio, naquela noite, estava preenchido.
-- Cada grupo é UM fato contado de três jeitos: num mesmo caso só se usa um grupo por criatura, e ninguém se contradiz.
Clues.Filled = {
	surdina = {
		{
			"O rádio de pilha do corredor ficou ligado a noite inteira, numa estação de moda de viola. Silêncio não houve.",
			"Tinha música: o rádio do corredor, alto, sem dono, da hora do jantar ao amanhecer.",
			"Pedi três vezes que abaixassem aquele rádio. Ainda bem que ninguém me obedeceu.",
		},
		{
			"As bombas não pararam um minuto. Para conversar, só gritando.",
			"O barulho das bombas foi contínuo: consta no registro da máquina, sem uma falha.",
			"Com a bomba ligada ali do lado, sossego foi coisa que não existiu naquela noite.",
		},
		{
			"Chovia em telha de zinco: não se teve um segundo de quietude.",
			"A chuva batia no zinco desde as nove. Era preciso repetir tudo duas vezes.",
			"Choveu tanto no telhado que ninguém ouviu o próprio pensamento, quanto mais o silêncio.",
		},
	},
	plantonista = {
		{
			"O quadro da noite estava completo, com suplente em cada folga. Nenhum posto ficou descoberto.",
			"Para cada folga havia um substituto presente. Conferi cadeira por cadeira.",
			"Naquela noite sobrou gente de plantão. Dois até dividiram a mesma mesa.",
		},
		{
			"A ronda foi feita por gente de carne, com nome e assinatura, sem um intervalo.",
			"O vigia passou de hora em hora. Eu conheço o andar dele, a tosse e o sapato.",
			"As dez assinaturas da ronda são da mesma pessoa, e essa pessoa almoçou comigo no dia seguinte.",
		},
		{
			"O substituto chegou antes de o titular sair. O posto não ficou vago nem o tempo de um café.",
			"Na troca de turno os dois se cumprimentaram na porta. Não houve minuto sem ninguém.",
			"Um só levantou da cadeira quando o outro já estava com a mão no encosto.",
		},
	},
	observado = {
		{
			"Quem sumiu andava olhando para o chão, como manda o cartaz. Não encarou coisa alguma.",
			"Tinha o costume de contar ladrilho: nunca levantava a vista no corredor. Nem naquela noite.",
			"Se havia alguém para ser visto, não foi visto. A pessoa só olhava onde pisava.",
		},
		{
			"Estava de costas para o corredor desde a meia-noite. Não viu, não encarou, não teve como.",
			"Pelo que se apurou, ficou o tempo todo de frente para a parede. Olhar, não olhou.",
			"Nem se virou. Quem se vira olha; e a pessoa, sabemos, não se virou.",
		},
		{
			"Descansava a vista com os olhos fechados, por ordem médica. Vinte minutos a cada hora.",
			"De olhos fechados, contando baixinho. Foi assim que todos viram a pessoa pela última vez.",
			"Enxaqueca. Não abria os olhos desde a janta. Nada foi olhado por muito tempo ali.",
		},
	},
	arquivista = {
		{
			"O nome está certo em tudo: na porta, na ficha, no holerite. Não falta uma letra.",
			"Conferi letra por letra, da ficha ao armário. O nome continua inteiro.",
			"A plaqueta com o nome amanheceu no lugar, legível, até um pouco mais limpa.",
		},
		{
			"Todos chamaram pelo nome inteiro até o fim, e ainda hoje ninguém tropeça nele.",
			"A copa inteira ainda diz o nome sem precisar pensar.",
			"Perguntei o nome a seis pessoas. Seis respostas iguais, na hora, com sobrenome.",
		},
		{
			"A ficha funcional foi conferida duas vezes: completa, sem rasura, sem falha de tecla.",
			"O arquivo confirma: a ficha da pessoa está na gaveta certa, na ordem certa, com foto.",
			"Ficha íntegra. Admissão, férias, filhos, tudo preenchido. Nenhuma linha em branco.",
		},
	},
	acompanhante = {
		{
			"Levava uma bandeja nas duas mãos. Foi achada no chão, com os copos em pé.",
			"As mãos estavam ocupadas: a bandeja da ceia, cheia, até o último instante em que foi vista.",
			"Ofereci ajuda com a bandeja. Disse que não, que assim ia com as mãos cheias.",
		},
		{
			"Não largou a prancheta em momento nenhum, nem para abrir a porta.",
			"Tinha a prancheta apertada contra o peito, com os dois braços, como manda o protocolo.",
			"A prancheta ficou. Está marcada nas duas bordas, de tanto que foi segurada.",
		},
		{
			"Passou por mim com a garrafa térmica numa mão e os copos na outra.",
			"Mão vazia, não tinha: numa o café, na outra os copos. Eu mesma enchi a garrafa.",
			"A garrafa térmica foi achada de pé, tampada, morna, com o feitio de uma mão na pintura.",
		},
	},
	inquilino = {
		{
			"O cômodo estava mobiliado e em uso. Conferiram pela relação: não faltava uma cadeira.",
			"Ninguém tinha retirado nada dali, nem um cinzeiro. Quarto cheio, como deve ser.",
			"A mobília toda estava no lugar, com a poeira toda no lugar. Nada saiu daquela sala.",
		},
		{
			"A plaqueta dizia LIVRE e estava certa: entrei e saí três vezes naquela noite.",
			"Li a placa antes, durante e depois. LIVRE, LIVRE, LIVRE. E estava mesmo.",
			"A placa não mudou. Olho para ela desde 1970, eu saberia.",
		},
		{
			"Dormia gente naquela sala toda noite, com cobertor e retrato na parede. Vaga ela nunca esteve.",
			"O lugar tinha morador: meia no varal, livro marcado, chinelo. Não sobrava espaço para outro.",
			"Era sala de muita gente. Ficar vazia, não ficou nem no Carnaval.",
		},
	},
} :: { [string]: { { string } } }

-- Como a triagem se refere a cada uma sem escrever o nome. Completa “não é caso de…”.
Clues.Aliases = {
	surdina = { "silêncio", "quietude", "ouvido" },
	plantonista = { "posto vago", "ronda", "turno descoberto" },
	observado = { "olhar", "retrato", "vidro" },
	arquivista = { "nome", "ficha", "gaveta" },
	acompanhante = { "mão vazia", "visita", "companhia" },
	inquilino = { "quarto", "cômodo vago", "mudança" },
} :: { [string]: { string } }

Clues.FirstYear = {
	surdina = 1966,
	acompanhante = 1971,
	observado = 1973,
	plantonista = 1976,
	arquivista = 1978,
	inquilino = 1981,
} :: { [string]: number }

-- ===== ONDE =====
-- Leitura do ambiente. As chaves são as de Config.Sectors: o que a pista descreve é o que o jogador vê no chão e no teto.
Clues.Floor = {
	granilite = {
		seen = "O piso é de granilite, com junta de latão.",
		heard = "Sola em granilite: passo seco, curto.",
		grit = "grão de granilite na sola",
	},
	ladrilho = {
		seen = "O piso é de ladrilho, com ralo no meio.",
		heard = "Passo em ladrilho, com aquele estalo úmido.",
		grit = "rejunte de ladrilho na sola",
	},
	madeira = {
		seen = "O piso é de tábua corrida, encerada.",
		heard = "Tábua rangendo sob o peso: chão de madeira.",
		grit = "cera de assoalho na sola",
	},
	metal = {
		seen = "O piso é de chapa de metal, daquela com relevo.",
		heard = "O passo tine: é chapa de metal.",
		grit = "limalha de chapa na sola",
	},
	terra = { seen = "O piso é de chão batido, quase terra.", heard = "Passo em terra: não soa, afunda.", grit = "terra úmida na sola" },
	carpete = {
		seen = "O piso é de carpete, com marca de roda de cadeira.",
		heard = "O passo quase não existe: é carpete.",
		grit = "fiapo de carpete na sola",
	},
	agua = { seen = "O piso está debaixo de dois dedos de água.", heard = "Passo na água, sem pressa.", grit = "sola ainda molhada" },
} :: { [string]: { seen: string, heard: string, grit: string } }
Clues.Ceiling = {
	forro = "Em cima, forro liso de estuque.",
	laje = "Em cima, laje de concreto aparente, sem forro.",
	tubos = "Em cima, o teto é só cano e conduíte.",
	rocha = "Em cima, a rocha está à mostra.",
} :: { [string]: string }
Clues.Fixture = {
	tube = "A luz é de lâmpada comprida, fluorescente.",
	bulb = "A luz é de uma lâmpada só, pendurada pelo fio.",
	cage = "A luz vem de uma lâmpada com grade de ferro.",
	lamp = "A luz é de abajur, amarela, baixa.",
	panel = "A luz vem de um painel leitoso embutido no teto.",
	industrial = "A luz é de luminária de galpão, das de campânula.",
} :: { [string]: string }

-- ===== QUEM (sobre cada pessoa) =====
-- {n} nomes, {h} hora do ocorrido, {r} lugar, {a} o que faziam, {s} hora da saída, {singular|plural} concorda com {n}.
-- Num mesmo caso, todos os que ficaram no prédio estavam juntos no mesmo lugar: relatos diferentes nunca se desmentem à toa.
Clues.Refuges = {
	{ place = "na copa", doing = "esperando a água ferver" },
	{ place = "na portaria", doing = "de olho no tabuleiro de damas" },
	{ place = "no vestiário", doing = "cochilando de sapato e tudo" },
	{ place = "no refeitório", doing = "descascando laranja numa tira só" },
	{ place = "no almoxarifado", doing = "contando lâmpada para o balanço" },
	{ place = "na capela", doing = "se abrigando da goteira do corredor" },
}
Clues.Stayed = {
	"Às {h}, {n} {estava|estavam} {r}, {a}. Vi com estes olhos.",
	"Ponho a mão no fogo por {n}: às {h}, {r}, {a}.",
	"Passei {r} quando batia {h}. Lá {estava|estavam} {n}, {a}.",
	"{n}? {r}, {a}. Olhei o relógio de lá: {h}.",
}
Clues.Left = {
	"{n} já {tinha|tinham} ido embora. O portão fui eu que abri.",
	"{n} {pegou|pegaram} a condução antes da meia-noite. Dei boa-noite pela janela.",
	"Com {n} dividi o guarda-chuva até o ponto. Isso foi antes, bem antes.",
}
Clues.Off = {
	{ short = "FÉRIAS", long = "{n} estava de férias desde o dia primeiro." },
	{ short = "FOLGA", long = "{n} estava de folga, na missa de sétimo dia de uma tia." },
	{ short = "LICENÇA MÉDICA", long = "{n} ligou de casa, com febre, antes de o turno começar." },
	{ short = "DISPENSA", long = "{n} tinha dispensa assinada: batizado do sobrinho." },
	{ short = "SERVIÇO EXTERNO", long = "{n} tinha ido levar o malote a Brasília e só voltou no outro dia." },
}

Clues.TraitObject = {
	lefty = {
		[true] = {
			"Uma tesoura de costura feita para a mão esquerda, com o anel gasto.",
			"Um caderno com a tinta borrada sempre no mesmo sentido: quem escreve arrasta a mão esquerda por cima.",
		},
		[false] = {
			"Uma luva só, a direita, gasta na pinça dos dedos de escrever. A perícia conclui: pessoa destra.",
			"Um caderno sem um borrão sequer, a letra caída para a direita. A perícia conclui: pessoa destra.",
		},
	},
	glasses = {
		[true] = {
			"Um par de óculos dobrado sobre um lenço. Uma das hastes está mordida.",
			"Um estojo de óculos com a flanela dentro. Os óculos, não.",
		},
		[false] = {
			"Metade de um exame admissional, rasgado na altura do nome: “vista perfeita, dispensa lentes”.",
			"Uma guia do oculista, sem o canto do nome: “não necessita de óculos”.",
		},
	},
	smokes = {
		[true] = {
			"Uma guimba apagada com cuidado, para acender depois.",
			"Uma caixa de fósforos com dois palitos queimados devolvidos à caixa.",
		},
		[false] = {
			"O vale de cigarros do mês, intacto, carimbado NÃO FUMANTE. O nome ficou no canto rasgado.",
			"Um cartão do ambulatório sem a parte do nome: “pulmão limpo, nunca fumou”.",
		},
	},
} :: { [string]: { [boolean]: { string } } }

Clues.TraitPhoto = {
	lefty = { [true] = "Escreve com a mão esquerda.", [false] = "Escreve com a mão direita." },
	glasses = {
		[true] = "A haste dos óculos aparece atrás da orelha.",
		[false] = "Não usa óculos: lê sem eles a etiqueta miúda do frasco.",
	},
	smokes = {
		[true] = "Há um cigarro aceso entre os dedos, e a fumaça sobe reta.",
		[false] = "O maço oferecido por alguém fora do quadro é recusado com a palma aberta. No verso: “não fuma”.",
	},
} :: { [string]: { [boolean]: string } }

return Clues
