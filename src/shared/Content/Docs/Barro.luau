--!strict
-- Dossiê do Dr. Heitor Valadão: o sanatório para onde iam os funcionários que voltavam acompanhados.
local C = "Barro Preto"
return {
	{
		id = "bar_admissao",
		title = "Ficha de admissão nº 1",
		chapter = C,
		order = 6,
		style = "form",
		category = "lore",
		facility = "barro_preto",
		sectors = { "enfermaria", "administracao" },
		body = [[SANATÓRIO BARRO PRETO — ADMISSÃO
12 de outubro de 1969

Paciente: auxiliar de sondagem, 34 anos
Queixa: “não consigo largar”
Exame: mão direita fechada em posição de quem conduz uma criança. Não há contratura. Se lhe entregamos um copo, a mão se abre, segura o copo, e o paciente chora de alívio.

Retirado o copo, a mão volta à posição em quatro segundos.

Conduta: manter objeto na mão, inclusive durante o sono.

Nota pessoal: a enfermeira do turno pediu transferência. Diz que ajeitou o lençol dos dois.

Dr. Heitor Valadão]],
	},
	{
		id = "bar_tese",
		title = "Rascunho de comunicação científica",
		chapter = C,
		order = 13,
		style = "memo",
		category = "lore",
		sectors = { "enfermaria", "laboratorio", "observacao" },
		body = [[“Da ocupação como sintoma: 19 casos”
H. Valadão, 1972

Sustento que os pacientes não estão acompanhados. Estão convencidos de uma falta, e o corpo, educado, cede lugar a ela.

O tratamento consiste em devolver ocupação: marcenaria, horta, coral. Nenhum paciente com as mãos ocupadas apresentou piora.

[parágrafo riscado]

O caso 14 me perguntou por que sirvo dois cafés quando ele vem sozinho. Respondi que era distração. Conferi depois as contas da copa: desde maio, para dezenove pacientes, compramos pão para trinta e oito.

[riscado com mais força]

Convém não publicar.]],
	},
	{
		id = "bar_fita",
		title = "Sessão gravada, caso 14",
		chapter = C,
		order = 18,
		style = "tape",
		category = "recording",
		facility = "barro_preto",
		sectors = { "observacao", "enfermaria" },
		body = [[VALADÃO: O senhor pode soltar a mão dele, se quiser.

PACIENTE: O senhor também, doutor.

[silêncio]

VALADÃO: Eu não estou segurando nada.

PACIENTE: É. Foi assim comigo.

[cadeira arrastada]

VALADÃO: Descreva para mim.

PACIENTE: Não é ruim. Ele não aperta. A gente anda e ele anda. O ruim é que ele sabe para onde quer ir, e é sempre lá no fundo, onde não acendem a luz.

VALADÃO: E se o senhor não for?

PACIENTE: Ele espera, ué. Ele é muito bem-educado.

[pausa]

PACIENTE: Doutor, me passa aquele peso de papel?]],
	},
	{
		id = "bar_diario",
		title = "Página de diário, sem data",
		chapter = C,
		order = 25,
		style = "handwritten",
		category = "lore",
		sectors = { "enfermaria", "escritorio", "administracao" },
		body = [[Dormi com um livro na mão. Acordei com o livro no criado-mudo, fechado, com a página marcada.

Não fui eu. Eu nunca marco.

Passei a vida ensinando que a falta está dentro da pessoa. Hoje medi: está a uns setenta centímetros, do lado esquerdo, na altura do quadril de um adulto. Tem a temperatura de uma mão.

Mandei tirar os espelhos do corredor. Não por medo. Por delicadeza: ele se abaixa para não aparecer.

H.V.]],
	},
	{
		id = "bar_alta",
		title = "Último boletim do sanatório",
		chapter = C,
		order = 33,
		style = "terminal",
		category = "lore",
		facility = "barro_preto",
		sectors = { "enfermaria", "maquinas", "arquivo" },
		body = [[SANATORIO BARRO PRETO
BOLETIM 17/08/83 03:20

LEITOS ................. 44
PACIENTES .............. 19
LEITOS OCUPADOS ........ 44

MEDICO DE PLANTAO: H. VALADAO
SITUACAO: ALTA

OBS: O DOUTOR FOI VISTO SAINDO PELA DOCA AS 03:19,
CONVERSANDO. NAO LEVAVA PASTA.

RONDA SEGUINTE: 04:00
RESPONSAVEL PELA RONDA:
RESPONSAVEL PELA RONDA:
RESPONSAVEL PELA RONDA: EU]],
	},
}
