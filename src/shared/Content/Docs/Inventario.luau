--!strict
-- Dossiê de Celeste Amparo e da Noite do Inventário (1978), e da Ala Residencial (1981).
local C, R = "A Noite do Inventário", "Ala Residencial"
return {
	{
		id = "inv_metodo",
		title = "Como se arquiva uma pessoa",
		chapter = C,
		order = 5,
		style = "memo",
		category = "lore",
		sectors = { "arquivo", "escritorio" },
		body = [[Instruções da arquivista Celeste Amparo aos auxiliares novos, 1968

Cada funcionário é uma ficha. A ficha tem nome, cargo, ramal, tipo sanguíneo e a quem avisar.

Escrevam o nome por último. Parece bobagem, mas quem começa pelo nome acha que já conhece a pessoa.

Não dobrem o canto. Não usem clipe, que enferruja e marca. Se cair café, copiem de novo e guardem as duas: a manchada também é verdade.

Quando alguém se desliga, a ficha muda de gaveta. Não sai do prédio. Ninguém sai inteiro de um lugar onde foi bem anotado.

Gosto de passar a mão nas lombadas no fim do dia. São duzentas e poucas pessoas e cabem num móvel.

C. Amparo]],
	},
	{
		id = "inv_contagem",
		title = "Contagem de 14 de julho de 1978",
		chapter = C,
		order = 12,
		style = "form",
		category = "lore",
		sectors = { "arquivo", "administracao" },
		body = [[INVENTÁRIO ANUAL — FOLHA DE CONFERÊNCIA

Funcionários constantes na folha de pagamento: 212
Fichas na gaveta de ativos: 213

Primeira recontagem (21h10): 213
Segunda recontagem (22h40), de trás para a frente: 213
Terceira recontagem (0h15), em voz alta, com o vigia por testemunha: 213

O vigia pediu para parar. Disse que eu tinha lido um nome e que ele respondeu “presente” sem querer.

Procedimento: conferir ficha por ficha até localizar a que não corresponde a ninguém.

Responsável: Celeste Amparo
Testemunha: ________]],
	},
	{
		id = "inv_fita",
		title = "Fita de bordo, Arquivo, 3h02",
		chapter = C,
		order = 17,
		style = "tape",
		category = "recording",
		sectors = { "arquivo", "observacao" },
		body = [[[ruído de gavetas]

CELESTE: Abreu. Confere. Alencar. Confere. Almada… confere.

[máquina de escrever, ao fundo]

CELESTE: Quem está aí? O expediente acabou.

[a máquina para]

CELESTE: Amaral. Confere. Am…

[papel]

CELESTE: Que engraçado. Esta é a minha letra.

[longa pausa]

CELESTE: Cargo, arquivista. Ramal, trinta e um. Avisar em caso de… Avisar a quem?

CELESTE: O nome está em branco. Eu nunca deixo o nome em branco.

[máquina de escrever: seis teclas. uma campainha.]

[a fita segue por quarenta minutos. ouve-se alguém folheando com muito cuidado.]] .. "]",
	},
	{
		id = "inv_bilhete",
		title = "Bilhete preso na garrafa de café",
		chapter = C,
		order = 24,
		style = "handwritten",
		category = "lore",
		sectors = { "manutencao", "arquivo" },
		body = [[Para a moça do Arquivo, que faz o café bom:

Fui agradecer e ninguém soube me dizer o seu nome. O pessoal ficou me olhando. A Dalva disse “a gente sempre tomou café daqui, não foi?”, e foi mudando de assunto.

Procurei na lista de ramais. O 31 está em branco, mas quando disco alguém atende e fica folheando.

O café continua aparecendo às quatro. Hoje tinha uma ficha embaixo da garrafa, com o meu nome escrito bem bonito, e uma letra faltando.

Achei que era brincadeira. Agora assino e fico contando.

Osvald]],
	},
	{
		id = "inv_parecer",
		title = "Parecer da Direção sobre a ficha excedente",
		chapter = C,
		order = 32,
		style = "memo",
		category = "lore",
		sectors = { "administracao" },
		body = [[Ministério, atenção: Setor de Pessoal
9 de agosto de 1978

O inventário foi encerrado com 212 fichas para 212 funcionários. A diferença não existe mais.

Peço que não perguntem como foi resolvida. Eu perguntei. Consta, na gaveta onde havia sobra, agora uma falta, do tamanho exato de uma ficha, e nenhuma das outras se inclina para ocupá-la.

Contratem outra arquivista. Não digam a ela por que a cadeira está quente.

Determino ainda que ninguém trabalhe sozinho com listas de nomes depois das dezoito horas, e que se chamem uns aos outros em voz alta ao trocar de sala.

Ondina Teles]],
	},
	{
		id = "res_mudanca",
		title = "Carta da moradora do bloco B",
		chapter = R,
		order = 15,
		style = "handwritten",
		category = "lore",
		sectors = { "manutencao", "enfermaria", "administracao" },
		body = [[Mamãe,

A casa funcional é pequena mas tem cobogó e bate sol de manhã. O Nelson pendurou a rede.

A única coisa esquisita é o vizinho de cima. Toda noite ele muda os móveis de lugar. Arrasta, para, arrasta. O Nelson subiu para reclamar e voltou rindo: a nossa casa é a última, em cima é telha.

Desde que emprestamos a cômoda, o quarto dos fundos ficou menor. Medi com o cabo da vassoura. Antes cabia um cabo e meio.

Ontem apareceu na porta do quarto uma plaquinha dessas de banheiro. OCUPADO. As crianças acharam graça e agora batem antes de entrar.

Hoje alguém bateu de volta.

Beijo da Lúcia]],
	},
	{
		id = "res_vistoria",
		title = "Laudo de vistoria, Ala Residencial",
		chapter = R,
		order = 28,
		style = "form",
		category = "lore",
		sectors = { "manutencao", "maquinas", "subsolo" },
		body = [[ENGENHARIA PREDIAL — 3 de março de 1981

Unidade 7, quarto dos fundos
Medida em planta: 3,60 x 4,00
Medida no local: 3,10 x 3,45
Medida no local, uma hora depois: 2,90 x 3,45

Pé-direito: não foi possível medir. A trena toca em algo antes do forro. O algo cede e volta.

Observações: a família havia retirado a cama e o guarda-roupa na véspera. O morador insiste em que “quando a gente tira, ele se ajeita”.

Recomendo recolocar os móveis e desocupar o bloco.

Recomendo também que se desocupe primeiro e se recolham os móveis nunca.

Eng. L. Quirino]],
	},
	{
		id = "res_foto",
		title = "Fotografia: churrasco do bloco B",
		chapter = R,
		order = 35,
		style = "photo",
		category = "photo",
		sectors = { "escritorio", "observacao", "manutencao" },
		body = [[Colorida, desbotada para o laranja. Domingo, dezembro de 1980.

Onze adultos e quatro crianças em volta de uma mesa de porta velha. Todos olham para a câmera, menos uma menina, que olha para cima.

Ao fundo, as janelas da Unidade 7. Na do quarto vazio vê-se a cortina, e atrás da cortina o encosto de uma cadeira, e outra cadeira por cima, e a dobra de alguma coisa que não é cadeira, encostada no vidro como quem dormiu sentado.

No verso, com letra de mulher: “todo mundo que mora aqui”. E, depois, com outra caneta: “todo mundo mesmo”.]],
	},
}
