--!strict
-- As Dez Normas: texto oficial do cartaz + anotação a lápis de quem passou por ali. A décima foi apagada.
export type Rule = { text: string, note: string }
return {
	{ text = "Não saia com as mãos vazias.", note = "a lápis: “qualquer coisa serve. eu levei um grampeador onze anos.”" },
	{ text = "Não deixe o silêncio se instalar.", note = "a lápis: “rádio, assobio, tosse. ela não gosta de tosse.”" },
	{ text = "Durante o plantão, mantenha o crachá visível.", note = "a lápis: “não corra. ele confere quem corre.”" },
	{ text = "Não sustente o olhar.", note = "a lápis: “passe olhando o chão. ele só chega perto quando a gente quer ver.”" },
	{ text = "Chame pelo nome quem não responde.", note = "a lápis: “chame de novo. as letras voltam.”" },
	{
		text = "Confira a placa. LIVRE é LIVRE. OCUPADO é OCUPADO.",
		note = "a lápis: “perto do Arquivo, não acredite nem na placa.”",
	},
	{ text = "Do que tirar, reponha.", note = "a lápis: “deixei uma xícara na soleira e ele largou o Osvaldo.”" },
	{
		text = "Toda mensagem de rádio termina com “câmbio”.",
		note = "a lápis: “se não terminar, não responda. nem que seja a sua voz.”",
	},
	{
		text = "Conte as pessoas. Conte de novo.",
		note = "a lápis: “éramos cinco. contei seis três vezes. ninguém quis ser o que sobrava.”",
	},
	{
		text = "▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇▇",
		note = "raspada com lâmina. embaixo, outra letra: “a que falta é a única que importa.”",
	},
} :: { Rule }
