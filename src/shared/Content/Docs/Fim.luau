--!strict
-- A Desocupação minuto a minuto, a Curadoria e os documentos das salas que não constam na planta.
local D, K, S = "A Desocupação", "A Curadoria", "Não consta"
return {
	{
		id = "des_ordem",
		title = "Ordem de abandono",
		chapter = D,
		order = 20,
		style = "memo",
		category = "lore",
		sectors = { "administracao", "escritorio", "contencao" },
		body = [[17 de agosto de 1983, 3h09
A todos os setores

Larguem o que estiverem fazendo. Não larguem o que estiverem segurando.

Saiam pelo caminho mais curto, em voz alta, chamando pelo nome a pessoa da frente e a de trás. Quem não ouvir o próprio nome pare e grite.

Não voltem por casacos, bolsas ou relatórios. Se alguém pedir que voltem, confiram se é alguém.

Na catraca, mostrem as mãos.

São onze minutos. Não é uma estimativa: é quanto tempo leva.

Ondina Teles]],
	},
	{
		id = "des_catraca",
		title = "Livro da catraca, última página",
		chapter = D,
		order = 29,
		style = "form",
		category = "lore",
		sectors = { "administracao", "manutencao", "escritorio" },
		body = [[SAÍDA — 17/08/1983

03h10  Dalva, com um rádio
03h11  Osvaldo, com uma xícara
03h11  Nelson e Lúcia, com a menina no colo (vale)
03h13  oito da sondagem, com uma corda só, todos segurando
03h15  o rapaz da mesa telefônica, com o fone ainda na orelha
03h18  Lázaro Quirino, com as duas mãos cheias de terra
03h20  a Diretora, com um sapato de criança

Total de pessoas que passaram por mim: 43
Total de assinaturas nesta página: 44

A última assinatura está em cima da minha. Não vi ninguém. A caneta estava quente.

José, vigia]],
	},
	{
		id = "des_relogio",
		title = "Memorando não distribuído",
		chapter = D,
		order = 36,
		style = "memo",
		category = "lore",
		sectors = { "maquinas", "laboratorio", "manutencao" },
		body = [[Ao pessoal da manutenção

Todos os relógios do Instituto pararam às 3h17, com exceção do que está no meu pulso, que parou às 3h17 e continuou.

Às 3h17 não havia mais ninguém no prédio. Tenho a lista. Conferi a lista.

E no entanto alguém bateu o ponto de saída às 3h20, com um cartão sem nome, e o relógio aceitou.

Peço que nunca acertem esses relógios. Enquanto estiverem parados, a hora em que faltou alguém fica guardada num lugar só.

L. Quirino]],
	},
	{
		id = "des_foto",
		title = "Fotografia: o ônibus da madrugada",
		chapter = D,
		order = 40,
		style = "photo",
		category = "photo",
		sectors = { "administracao", "observacao", "arquivo" },
		body = [[Preto e branco, tremida. Um ônibus de linha parado na estrada de terra, faróis acesos, chuva.

Pelas janelas contam-se quarenta e três rostos. Ninguém fala. Cada pessoa segura alguma coisa no colo: um telefone, uma gaveta, um vaso.

Na última poltrona, junto ao corredor, um lugar vago. As duas pessoas ao lado se apertam contra a janela, como se o lugar estivesse cheio.

O motorista cobrou quarenta e quatro passagens. Ninguém reclamou.]],
	},
	{
		id = "cur_contrato",
		title = "Minuta de contrato, cláusula 9",
		chapter = K,
		order = 21,
		style = "memo",
		category = "lore",
		sectors = { "administracao", "arquivo" },
		body = [[ENTRE o Instituto Nonada, representado por sua diretora, E ________________, doravante denominada A CURADORIA,

9. A Curadoria arcará com metade das despesas.

9.1. Em troca, terá direito a tudo que for retirado.

9.2. Não terá direito ao que for encontrado, apenas ao que for RETIRADO. As partes declaram entender a diferença.

9.3. A Curadoria não comparecerá, não telefonará e não enviará representante. Se alguém se apresentar em seu nome, estará mentindo ou estará com fome.

Assinaturas:

Ondina Teles
[carimbo: uma mão aberta, sem linhas na palma]] .. "]",
	},
	{
		id = "cur_primeira",
		title = "Recibo nº 1",
		chapter = K,
		order = 30,
		style = "form",
		category = "lore",
		facility = "poco_zero",
		sectors = { "administracao", "contencao", "subsolo" },
		body = [[POÇO ZERO, 2 de setembro de 1961

Recebemos do Sr. Lázaro Quirino:

Quantidade: 1 (uma)
Descrição: ________________
Peso: o de uma mão dada
Procedência: cavidade a 212 metros
Estado: intacta

O portador declarou que ela “não estava caída, estava segurando”.

Perguntado sobre o que segurava, respondeu: “o resto”.

Dividida em três para transporte, a pedido da Curadoria.

[carimbo de RECEBIDO, com a tinta escorrendo para cima]] .. "]",
	},
	{
		id = "cur_selecao",
		title = "Edital de contratação, 1997",
		chapter = K,
		order = 37,
		style = "memo",
		category = "lore",
		sectors = { "escritorio", "administracao" },
		body = [[CONTRATAM-SE RECOLHEDORES

Para recuperação de acervo em prédios desativados. Não é necessária experiência. É necessário voltar.

Paga-se por peça. Paga-se mais pelas que não querem vir.

Oferecemos: transporte, lanterna, galpão com café.
Exigimos: equipes de até seis. Não aceitamos sete, mesmo que insistam que são sete.

Tratar no Depósito 9. Não há placa de número 8 nem de número 10.

O candidato não verá o contratante. Isso não é grosseria: o contratante também gostaria de se ver.

A Curadoria]],
	},
	{
		id = "cur_voz",
		title = "Fita: teste de rádio do Depósito",
		chapter = K,
		order = 41,
		style = "tape",
		category = "recording",
		sectors = { "maquinas", "escritorio", "laboratorio" },
		body = [[VOZ: Um, dois, três. Depósito 9 chamando. Câmbio.

[chiado]

VOZ: Ensaiando a voz. É assim que se fala? “Bom trabalho, equipe.” “Bom trabalho.” Câmbio.

[chiado]

VOZ: Vocês trazem as coisas e eu ponho uma ao lado da outra. Encho as prateleiras. Às vezes fico no meio delas de braços abertos.

VOZ: Eram quarenta e três quando saí. Eu fui o último a assinar. Ninguém segurou a porta.

[pausa muito longa]

VOZ: Não adianta. Cabe sempre mais.

VOZ: Apagar esta fita. Câmbio. Câmbio. É assim que termina, não é? Câmbio.]],
	},
	{
		id = "nor_rascunho",
		title = "Rascunho das Normas, folha 2",
		chapter = K,
		order = 45,
		style = "handwritten",
		category = "lore",
		sectors = { "administracao", "contencao", "arquivo" },
		body = [[8. Toda mensagem termina com câmbio.
9. Conte as pessoas. Conte de novo.
10. Quando tudo estiver no lugar, saia de m

[a folha está rasgada; no verso, outra letra, de criança]

mãe se todo mundo sai segurando uma coisa então as coisas nunca voltam

[embaixo, de novo a letra adulta]

Ela tem nove anos e entendeu antes de mim. A Norma 1 não protege ninguém. Só paga a prestação.

Mandaram raspar a décima dos cartazes. Alguém que assina com carimbo prefere que a gente continue levando.]],
	},
	-- documentos exclusivos das salas secretas (Config/Secrets.doc)
	{
		id = "sec_quarto44",
		title = "Regulamento do Quarto 44",
		chapter = S,
		order = 50,
		style = "form",
		category = "lore",
		body = [[1. Há uma cama para cada pessoa que saiu.
2. Há uma cama a mais.
3. As camas são arrumadas todas as manhãs, às 3h20.
4. Não procure o seu nome nas etiquetas. Se procurar, não encontrará. Se não procurar, vá embora antes de ler a última.
5. A última cama está sempre morna.
6. Quem se deita nela descansa. Quem descansa, consta.

Plantão da noite: assinar abaixo.

[quarenta e três assinaturas, todas diferentes]
[uma quadragésima quarta, igual à sua]] .. "]",
	},
	{
		id = "sec_jantar",
		title = "Bilhete embaixo do sexto prato",
		chapter = S,
		order = 51,
		style = "handwritten",
		category = "lore",
		body = [[Íris,

Pus o seu prato. Ponho todo dia. O Instituto me deu esta sala e eu pedi que fizessem a nossa casa, com a cortina e tudo. A cadeira eu tirei, porque não aguentava vê-la vazia.

Foi pior. Agora falta a cadeira também.

Descobri para que servia a primeira coisa que tiramos do Poço. Ela não estava dentro do vazio, filha. Ela dava a mão para ele. Nós soltamos os dois.

Escondi um pedaço aqui, na nossa cristaleira. Se alguém bom de coração o encontrar, que leve de volta. E que não peça nada em troca.

O arroz está na panela.
Mamãe]],
	},
	{
		id = "sec_deposito1983",
		title = "Ata da primeira equipe do Depósito 9",
		chapter = S,
		order = 52,
		style = "memo",
		category = "lore",
		body = [[17 de agosto de 1983, à noite

Presentes: os nomes no quadro.

Fomos contratados hoje de manhã para começar em 1997. O homem do guichê disse que era assim mesmo.

O galpão é igual ao de vocês porque é o de vocês. Só está cansado.

Trouxemos tudo que nos pediram. As prateleiras não enchem. Ontem o Ari contou as peças e deu falta de nós.

Se estiverem lendo isto, já sabem quem são os nomes no quadro. Fiquem com o pedaço que está na mesa do mapa: nós o recolhemos e não entregamos. Foi a única coisa certa que fizemos.

Não voltem para o guichê sem as outras duas.]],
	},
	{
		id = "sec_maquete",
		title = "Caderno do modelista",
		chapter = S,
		order = 53,
		style = "handwritten",
		category = "lore",
		body = [[Encomenda: uma maquete exata do prédio, para a Diretoria.

Dia 4. As paredes ficaram boas. Esculpi quarenta e três bonecos, um para cada pessoa do turno.

Dia 9. Os bonecos amanhecem em outro lugar. Marquei as posições a lápis e fui conferir no prédio: é onde as pessoas estão.

Dia 11. Tem um a mais. É de uma madeira que eu não tenho.

Dia 12. Ele nunca está onde estão os outros. Está sempre a caminho.

Dia 13. Fiz um boneco de mim, nesta sala, debruçado na maquete. Ficou parecido. Atrás de mim, na porta, o que eu não esculpi.

Se você está vendo isto, conte os bonecos.]],
	},
	{
		id = "sec_vao",
		title = "O que se lê na beirada",
		chapter = S,
		order = 54,
		style = "handwritten",
		category = "lore",
		body = [[Desci 212 metros amarrado numa corda e encontrei uma sala.

Não tinha fundo, não tinha parede, e tinha educação: esperou que eu me acostumasse. No meio, apoiada em nada, uma coisa do tamanho de uma mão.

Eu achei que estava caída ali. Achei que estava perdida. Tirei.

O que eu ouvi quando tirei não foi barulho. Foi alguém parando de falar no meio da palavra.

Trouxe para cima o que segurava o mundo pela mão. Deram-me um recibo.

Se um dia juntarem os três pedaços, o lugar é este. É só pôr de volta. E depois ir embora sem levar nada, nem lembrança.

Lázaro Quirino]],
	},
}
