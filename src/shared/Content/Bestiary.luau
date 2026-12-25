--!strict
--[[
	Bestiário do Acervo: quatro níveis por criatura.
	seen = visto de perto; escaped = sobreviveu a um encontro; captured = esteve com ela; complete = os três.
]]
export type Entry = { fills: string, seen: string, escaped: string, captured: string, complete: string }
return {
	surdina = {
		fills = "Preenche o silêncio.",
		seen = "Três metros, cotovelos abertos. As mãos ficam em concha onde deveria haver orelhas. Perto dela a ventilação some, depois os passos, depois o rádio.",
		escaped = "Não enxerga. Procura quem está quieto há mais tempo. Barulho contínuo a segura longe; um barulho forte a empurra. Cuidado: quem ouve o barulho é o Plantonista.",
		captured = "As mãos descem das orelhas e fecham em volta da cabeça. Três sons fortes, um depois do outro, e ela larga. A voz demora um minuto para voltar.",
		complete = "Câmara do Silêncio, 1966. Mediram quarenta minutos sem som algum. Aos quarenta e um, a fita registra alguém agradecendo.",
	},
	plantonista = {
		fills = "Preenche o posto vago.",
		seen = "Curvado para caber na porta. Jaleco esticado, máscara costurada com papel de eletrocardiograma. Empurra uma maca que nunca larga. Ouve-se a rodinha antes.",
		escaped = "Faz a ronda, confere salas e apaga luzes. Atende quem corre. Um crachá erguido o satisfaz por alguns segundos. Quem está acompanhado, ele deixa em paz: é horário de visita.",
		captured = "Deitado, veem-se as lâmpadas do teto passarem. No leito são duas correias. Duas pessoas soltam na metade do tempo.",
		complete = "Onze noites sem ninguém escalado, em 1976. Na décima segunda o livro de ponto traz uma rubrica que ninguém reconhece, e todas as camas arrumadas.",
	},
	observado = {
		fills = "Preenche o olhar.",
		seen = "Largo de frente; de lado, um risco. O rosto é côncavo como uma lente. Está sempre virado para quem o olha.",
		escaped = "Só avança quando é visto, e muda de lugar quando ninguém vê. Passe olhando para o chão. O flash o queima por algum tempo.",
		captured = "Um clarão, e a parede fica fria nas costas. Para tirar alguém da fotografia, apaguem todas as luzes por perto e puxem.",
		complete = "Ensaio de observação contínua, 1973: seis pessoas olhando uma cadeira vazia em turnos. No nono dia, a cadeira pediu licença.",
	},
	arquivista = {
		fills = "Preenche o nome.",
		seen = "Baixa e larga, o tronco feito de gavetas, braços demais folheando sozinhos. Antes dela vem a máquina de escrever: tec, tec, tec.",
		escaped = "Cada tecla apaga uma letra sua. Colegas devolvem letras chamando pelo nome. Carimbo fresco ela respeita. Perto dela, placas mentem.",
		captured = "Uma gaveta escura, cheiro de papel. Bata: alguém pode ouvir. A etiqueta certa tem a inicial da pessoa.",
		complete = "Celeste Amparo contou 213 fichas para 212 funcionários e foi conferir de quem era a que sobrava. Desde então, não há ficha de Celeste.",
	},
	acompanhante = {
		fills = "Preenche a mão vazia.",
		seen = "Um casaco grande demais, um braço comprido demais, sempre estendido. Anda meio passo atrás de alguém. Só os outros veem.",
		escaped = "Vem quando você está sem nada nas mãos e longe dos colegas. Nos primeiros segundos, segure um objeto. Depois, só um colega resolve: que ponha algo na sua mão.",
		captured = "Ele leva a pessoa pela mão até o canto mais fundo e a deixa de cara para a parede. Não aperta. Isso é o pior.",
		complete = "Íris, nove anos, saiu do Instituto de mãos vazias uma única vez. A mãe jurava que ela vinha conversando.",
	},
	inquilino = {
		fills = "Preenche o quarto.",
		seen = "Móveis arrastando no andar de cima, e não há andar de cima. Pó caindo do forro. A placa: OCUPADO.",
		escaped = "Muda-se para salas de onde se tirou muita coisa. Avisa antes: um estalo, pó. Recue. Um objeto deixado na sala o faz ir embora.",
		captured = "Um braço desce do forro e a porta bate. Ele troca a pessoa por algo que vocês tenham recolhido, entregue na soleira.",
		complete = "Ala residencial, 1981: evacuada numa tarde. Voltaram para buscar os móveis e encontraram os quartos menores, e habitados.",
	},
} :: { [string]: Entry }
