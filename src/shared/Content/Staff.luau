--!strict
--[[
	Quadro de pessoal das três instalações (dezesseis por lugar). Todo cartão responde às MESMAS três perguntas,
	na mesma ordem — mão, vista, cigarro — para que qualquer pista sobre elas possa ser conferida na prancheta.
	Crachás até NON-0212: o Instituto tinha 212 funcionários. Ramais pessoais vão de 1xx a 5xx; os de parede são 6xx.
]]
export type Person = {
	id: string,
	name: string,
	role: string,
	badge: string,
	extension: string,
	traits: { string },
	female: boolean,
	lefty: boolean,
	glasses: boolean,
	smokes: boolean,
}

local function person(
	id: string,
	name: string,
	gender: string,
	role: string,
	badge: string,
	extension: string,
	hand: string,
	sight: string,
	smoke: string
): Person
	return {
		id = id,
		name = name,
		role = role,
		badge = "NON-" .. badge,
		extension = extension,
		traits = { hand, sight, smoke },
		female = gender == "f",
		lefty = hand:sub(1, 6) == "Canhot",
		glasses = sight:sub(1, 4) == "Usa ",
		smokes = smoke:sub(1, 4) == "Fuma",
	}
end

local Staff: { [string]: { Person } } = {
	barro_preto = {
		person(
			"bp_adalgisa",
			"Adalgisa Brandão",
			"f",
			"Enfermeira-chefe",
			"0031",
			"114",
			"Destra; letra de professora",
			"Usa óculos presos num cordão",
			"Não fuma; chupa bala de anis"
		),
		person(
			"bp_benedito",
			"Benedito Fontoura",
			"m",
			"Vigia noturno",
			"0047",
			"131",
			"Canhoto; usa o relógio na direita",
			"Não usa óculos",
			"Fuma cigarro de palha"
		),
		person(
			"bp_cleonice",
			"Cleonice Paiva",
			"f",
			"Atendente de enfermagem",
			"0052",
			"142",
			"Destra; anota na palma da mão",
			"Não usa óculos",
			"Não fuma; masca cravo"
		),
		person(
			"bp_djalma",
			"Djalma Rezende",
			"m",
			"Motorista da ambulância",
			"0068",
			"157",
			"Destro; dirige com uma mão só",
			"Usa óculos escuros até de noite",
			"Fuma mentolado"
		),
		person(
			"bp_eunice",
			"Eunice Sampaio",
			"f",
			"Datilógrafa",
			"0079",
			"168",
			"Canhota; borra o que escreve",
			"Usa óculos de aro de tartaruga",
			"Não fuma; toma café frio"
		),
		person(
			"bp_florisvaldo",
			"Florisvaldo Nunes",
			"m",
			"Caldeireiro",
			"0083",
			"213",
			"Destro; falta-lhe a unha do polegar",
			"Não usa óculos",
			"Fuma e guarda a guimba no bolso"
		),
		person(
			"bp_gilda",
			"Gilda Monteiro",
			"f",
			"Telefonista",
			"0095",
			"224",
			"Destra; enrola o fio no dedo",
			"Usa óculos só para o serviço",
			"Fuma na escada de serviço"
		),
		person(
			"bp_herminio",
			"Hermínio Tavares",
			"m",
			"Farmacêutico",
			"0106",
			"236",
			"Canhoto; conta comprimido de três em três",
			"Usa óculos com uma lente trincada",
			"Não fuma; diz que já fumou por todos"
		),
		person(
			"bp_iracema",
			"Iracema Duarte",
			"f",
			"Lavadeira",
			"0112",
			"247",
			"Destra; mãos rachadas de anil",
			"Não usa óculos",
			"Fuma cachimbo no domingo"
		),
		person(
			"bp_joaquim",
			"Joaquim Sertório",
			"m",
			"Porteiro",
			"0127",
			"259",
			"Destro; assina com cruz caprichada",
			"Usa óculos de farmácia",
			"Não fuma; coleciona as carteiras"
		),
		person(
			"bp_leocadia",
			"Leocádia Freire",
			"f",
			"Arquivista auxiliar",
			"0133",
			"312",
			"Canhota; corrigida na escola, voltou",
			"Não usa óculos",
			"Não fuma; espirra com fumaça"
		),
		person(
			"bp_mauro",
			"Mauro Pestana",
			"m",
			"Médico residente",
			"0149",
			"326",
			"Destro; receita que ninguém lê",
			"Usa óculos sem armação",
			"Fuma um atrás do outro"
		),
		person(
			"bp_nair",
			"Nair Quintão",
			"f",
			"Cozinheira",
			"0154",
			"338",
			"Destra; marca de queimadura no pulso",
			"Não usa óculos",
			"Não fuma; acha que gruda no feijão"
		),
		person(
			"bp_osvaldo",
			"Osvaldo Bittencourt",
			"m",
			"Eletricista",
			"0165",
			"341",
			"Canhoto; alicate feito sob medida",
			"Não usa óculos",
			"Fuma na casa do gerador, escondido"
		),
		person(
			"bp_palmira",
			"Palmira Godói",
			"f",
			"Assistente social",
			"0178",
			"417",
			"Destra; traz sempre dois lápis",
			"Usa óculos de leitura na testa",
			"Fuma quando a visita não vem"
		),
		person(
			"bp_raimundo",
			"Raimundo Catarino",
			"m",
			"Maqueiro",
			"0191",
			"425",
			"Destro; aperta a mão com força demais",
			"Não usa óculos",
			"Não fuma; sobe morro correndo"
		),
	},
	morro_do_eco = {
		person(
			"me_alcides",
			"Alcides Varela",
			"m",
			"Técnico de som",
			"0036",
			"117",
			"Canhoto; inverte os fios do fone",
			"Não usa óculos",
			"Não fuma; poupa o ouvido e o fôlego"
		),
		person(
			"me_berenice",
			"Berenice Lacerda",
			"f",
			"Física assistente",
			"0046",
			"128",
			"Destra; escreve número em coluna",
			"Usa óculos de grau forte",
			"Fuma piteira"
		),
		person(
			"me_cicero",
			"Cícero Montanha",
			"m",
			"Operador de gerador",
			"0055",
			"139",
			"Destro; mão pesada de chave inglesa",
			"Não usa óculos",
			"Fuma de costas para o tanque"
		),
		person(
			"me_dalva",
			"Dalva Assunção",
			"f",
			"Escriturária",
			"0063",
			"145",
			"Destra; carimba sem olhar",
			"Usa óculos de gatinho",
			"Não fuma; reclama de quem fuma"
		),
		person(
			"me_eurico",
			"Eurico Siqueira",
			"m",
			"Fotógrafo",
			"0071",
			"152",
			"Canhoto; dedos manchados de revelador",
			"Não usa óculos",
			"Fuma com a mão em concha"
		),
		person(
			"me_filomena",
			"Filomena Prates",
			"f",
			"Copeira",
			"0087",
			"214",
			"Destra; serve sem derramar",
			"Usa óculos embaçados de vapor",
			"Não fuma; mente que parou"
		),
		person(
			"me_geraldo",
			"Geraldo Vilhena",
			"m",
			"Vigia noturno",
			"0098",
			"227",
			"Destro; canivete no cinto",
			"Usa óculos remendados com esparadrapo",
			"Fuma um por ronda, contado"
		),
		person(
			"me_hilda",
			"Hilda Carneiro",
			"f",
			"Fonoaudióloga",
			"0103",
			"235",
			"Canhota; fala com as duas mãos",
			"Usa óculos leves, de aro fino",
			"Não fuma; traz pastilha de hortelã"
		),
		person(
			"me_ismael",
			"Ismael Toledo",
			"m",
			"Radiotécnico",
			"0118",
			"248",
			"Destro; queimadura de solda no indicador",
			"Não usa óculos",
			"Não fuma; bebe água de moringa"
		),
		person(
			"me_jurema",
			"Jurema Bastos",
			"f",
			"Servente",
			"0124",
			"316",
			"Destra; molho de panos na cintura",
			"Não usa óculos",
			"Fuma no intervalo da cera"
		),
		person(
			"me_laerte",
			"Laerte Fagundes",
			"m",
			"Almoxarife",
			"0139",
			"323",
			"Destro; confere tudo com o dedo",
			"Usa óculos bifocais",
			"Fuma cigarrilha de Natal o ano inteiro"
		),
		person(
			"me_marlene",
			"Marlene Couto",
			"f",
			"Operadora de console",
			"0142",
			"334",
			"Canhota; troca a caneta de bolso",
			"Não usa óculos",
			"Fuma filtro branco"
		),
		person(
			"me_nelson",
			"Nelson Uchoa",
			"m",
			"Desenhista técnico",
			"0156",
			"347",
			"Canhoto; prancheta virada ao contrário",
			"Usa óculos sujos de nanquim",
			"Fuma e esquece aceso"
		),
		person(
			"me_odete",
			"Odete Salgado",
			"f",
			"Enfermeira de plantão",
			"0167",
			"419",
			"Destra; relógio preso no bolso",
			"Não usa óculos",
			"Não fuma; reza baixinho"
		),
		person(
			"me_plinio",
			"Plínio Caldas",
			"m",
			"Mecânico",
			"0175",
			"428",
			"Destro; estala os dedos um a um",
			"Não usa óculos",
			"Não fuma; tem palito sempre na boca"
		),
		person(
			"me_rute",
			"Rute Camargo",
			"f",
			"Secretária da direção",
			"0188",
			"433",
			"Destra; taquigrafa mais rápido que fala",
			"Usa óculos escolhidos em Campinas",
			"Fuma só depois das seis"
		),
	},
	poco_zero = {
		person(
			"pz_abilio",
			"Abílio Rocha",
			"m",
			"Sondador",
			"0022",
			"119",
			"Destro; perdeu a ponta do anular",
			"Não usa óculos",
			"Fuma de palha, apaga na bota"
		),
		person(
			"pz_antonia",
			"Antônia Mourão",
			"f",
			"Geóloga",
			"0034",
			"126",
			"Canhota; martelo pendurado à esquerda",
			"Usa óculos de proteção com grau",
			"Não fuma; morde a haste da lupa"
		),
		person(
			"pz_belmiro",
			"Belmiro Cordeiro",
			"m",
			"Guincheiro",
			"0041",
			"137",
			"Destro; luva furada no polegar",
			"Não usa óculos",
			"Fuma a noite inteira na cabine"
		),
		person(
			"pz_conceicao",
			"Conceição Aleixo",
			"f",
			"Cozinheira do refeitório",
			"0058",
			"144",
			"Destra; conta prato em voz alta",
			"Usa óculos escorregados no nariz",
			"Não fuma; benze a panela"
		),
		person(
			"pz_dirceu",
			"Dirceu Pimenta",
			"m",
			"Topógrafo",
			"0066",
			"153",
			"Canhoto; caderneta de trás para a frente",
			"Usa óculos de lente verde",
			"Fuma quando faz conta"
		),
		person(
			"pz_elza",
			"Elza Negrão",
			"f",
			"Apontadora",
			"0074",
			"218",
			"Destra; risca o dia com régua",
			"Usa óculos com fita azul",
			"Fuma e sopra para cima"
		),
		person(
			"pz_fausto",
			"Fausto Medeiros",
			"m",
			"Contador",
			"0089",
			"229",
			"Destro; lápis atrás da orelha",
			"Usa óculos de aro dourado",
			"Não fuma; toma antiácido"
		),
		person(
			"pz_guiomar",
			"Guiomar Leal",
			"f",
			"Enfermeira do poço",
			"0097",
			"231",
			"Destra; dá ponto sem tremer",
			"Não usa óculos",
			"Fuma encostada na ambulância"
		),
		person(
			"pz_honorio",
			"Honório Batista",
			"m",
			"Capataz",
			"0109",
			"246",
			"Destro; aponta com o queixo",
			"Não usa óculos",
			"Não fuma; promessa de 1970"
		),
		person(
			"pz_ivone",
			"Ivone Serpa",
			"f",
			"Telefonista",
			"0115",
			"254",
			"Canhota; anota ramal no pulso",
			"Não usa óculos",
			"Fuma longe da mesa, por ordem"
		),
		person(
			"pz_juvenal",
			"Juvenal Pires",
			"m",
			"Ferreiro",
			"0121",
			"317",
			"Canhoto; marreta de cabo curto",
			"Não usa óculos",
			"Não fuma; já respira fumaça de forja"
		),
		person(
			"pz_lourdes",
			"Lourdes Falcão",
			"f",
			"Lavadeira",
			"0136",
			"325",
			"Destra; prende pregador na blusa",
			"Não usa óculos",
			"Não fuma; diz que amarela lençol"
		),
		person(
			"pz_manoel",
			"Manoel Teixeira",
			"m",
			"Vigia da boca do poço",
			"0143",
			"332",
			"Destro; lampião sempre na esquerda",
			"Usa óculos herdados do pai",
			"Fuma mascando o filtro"
		),
		person(
			"pz_noemia",
			"Noêmia Valente",
			"f",
			"Desenhista de mapas",
			"0158",
			"349",
			"Canhota; nanquim no punho da manga",
			"Usa óculos e lupa por cima",
			"Não fuma; tem medo de queimar o mapa"
		),
		person(
			"pz_otacilio",
			"Otacílio Braga",
			"m",
			"Operador de bombas",
			"0169",
			"415",
			"Destro; ouvido encostado no cano",
			"Usa óculos amarrados com barbante",
			"Não fuma; assobia no lugar"
		),
		person(
			"pz_zulmira",
			"Zulmira Peixoto",
			"f",
			"Almoxarife",
			"0186",
			"424",
			"Destra; dedo cortado de lata",
			"Não usa óculos",
			"Fuma e anota quantos"
		),
	},
}

return Staff
