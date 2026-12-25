--!strict
--[[
	Banco de sons: nome lógico -> definição. O resto do código só conhece o NOME.
	ESTE ARQUIVO É UM CONTRATO: nomes não podem ser removidos.

	Como tocar: def = Sounds.Bank[nome]; para cada camada de Sounds.resolve(nome) criar um Sound com
	  SoundId = camada.asset, Volume = def.volume * camada.volume, PlaybackSpeed = camada.speed * sorteio(def.pitch),
	  Looped = camada.loop, RollOffMinDistance = def.min, RollOffMaxDistance = def.max,
	  PlaybackRegion/LoopRegion = NumberRange(camada.from, camada.to) quando houver (PlaybackRegionsEnabled = true),
	  eq -> EqualizerSoundEffect (Low/Mid/HighGain em dB), reverb -> ReverbSoundEffect.DecayTime (s),
	  distortion -> DistortionSoundEffect.Level (0..1).
	As camadas tocam juntas. Sons do grupo Musica e da lista ambience são 2D (não usam min/max).

	Enquanto o áudio original (assets/audio) não for enviado, resolve() devolve o plano B com sons embutidos.
]]
local SoundIds = require(script.Parent.SoundIds)

local Sounds = {}

export type Group = "Ambiente" | "Criaturas" | "Passos" | "Equipamento" | "Interface" | "Musica"
export type Eq = { low: number, mid: number, high: number }
export type Layer = {
	asset: string,
	speed: number,
	volume: number,
	from: number?,
	to: number?,
	loop: boolean?,
	eq: Eq?,
	reverb: number?,
	distortion: number?,
}
export type Def = {
	group: Group,
	volume: number,
	min: number,
	max: number,
	loop: boolean,
	pitch: { number },
	caption: string?,
	layers: { Layer },
}

Sounds.Names = {
	ambience = {
		"amb_corredor",
		"amb_laboratorio",
		"amb_enfermaria",
		"amb_observacao",
		"amb_contencao",
		"amb_maquinas",
		"amb_subsolo",
		"amb_arquivo",
		"amb_escritorio",
		"amb_administracao",
		"amb_manutencao",
		"amb_saida",
		"amb_secreta",
		"amb_base",
		"amb_vao",
		"amb_jantar",
	},
	loops = {
		"lampada_zumbido",
		"gerador_loop",
		"ventilacao_loop",
		"radio_chiado",
		"elevador_loop",
		"vagonete_loop",
		"ambulancia_loop",
		"alarme_loop",
		"gotejo_loop",
		"relogio_tique_loop",
		"tv_zumbido_loop",
		"projetor_loop",
		"chuva_telhado_loop",
	},
	-- cada um tem variações _1.._4
	steps = { "passo_granilite", "passo_ladrilho", "passo_madeira", "passo_metal", "passo_terra", "passo_carpete", "passo_agua" },
	doors = {
		"porta_abrir",
		"porta_fechar",
		"porta_bater",
		"porta_trancada",
		"porta_arrombar",
		"porta_destrancar",
		"porta_correr",
		"portao_ferro",
		"passagem_secreta",
	},
	gear = {
		"lanterna_clique",
		"radio_ptt",
		"radio_fim",
		"sinalizador",
		"sinalizador_loop",
		"vacuometro_tique",
		"sensor_bip",
		"sensor_alerta",
		"pe_de_cabra",
		"gazua",
		"reparo",
		"corte",
		"calco",
		"metronomo",
		"metronomo_corda",
		"flash",
		"papel",
		"carimbo",
		"bandagem",
		"pilhas",
		"porcelana",
		"chaves",
		"item_pegar",
		"item_soltar",
		"item_trocar",
		"colete",
	},
	objects = {
		"disjuntor",
		"fusivel_encaixe",
		"valvula",
		"vapor",
		"relogio_acertar",
		"console_sintonia",
		"transmissao_ok",
		"pedal",
		"camara_abrir",
		"baixa_carimbo",
		"claviculario",
		"manivela",
		"catraca",
		"corrente",
		"ponto_bater",
		"gaveta",
		"telefone_toque",
		"telefone_atender",
	},
	ui = { "ui_toque", "ui_confirma", "ui_nega", "ui_papel", "ui_carimbo", "ui_tecla", "ui_aviso" },
	events = {
		"luz_apaga",
		"luz_liga",
		"luz_estoura",
		"energia_volta",
		"energia_cai",
		"alto_falante",
		"sirene",
		"trovao_subterraneo",
		"porta_longe",
		"objeto_cai",
		"estrutura_range",
		"vacancia_sobe",
	},
	creatures = {
		"surdina_abafa",
		"surdina_inspira",
		"surdina_ergue",
		"surdina_solta",
		"surdina_morte",
		"plantonista_rodinha_loop",
		"plantonista_chaves",
		"plantonista_anota",
		"plantonista_investe",
		"plantonista_lencol",
		"plantonista_correia",
		"plantonista_alta",
		"observado_zumbido_loop",
		"observado_obturador",
		"observado_investida",
		"observado_revela",
		"observado_papel",
		"observado_queima",
		"arquivista_tecla",
		"arquivista_plim",
		"arquivista_gaveta",
		"arquivista_folheia_loop",
		"arquivista_batidas_loop",
		"arquivista_arquiva",
		"acompanhante_passo",
		"acompanhante_mao",
		"acompanhante_aperta",
		"acompanhante_cantiga_loop",
		"acompanhante_solta",
		"acompanhante_leva",
		"inquilino_arrasta",
		"inquilino_estalo",
		"inquilino_braco",
		"inquilino_muda",
		"inquilino_po",
		"inquilino_devolve",
	},
	body = {
		"coracao_loop",
		"respiracao_loop",
		"respiracao_cansada",
		"zumbido_ouvido",
		"captura_golpe",
		"casca_quebra",
		"casca_cai",
		"resgate_ok",
		"ausente",
	},
	music = { "mus_menu_loop", "mus_descida", "mus_tensao_loop", "mus_extracao_loop", "mus_resultado", "mus_final" },
}
-- fim dos nomes (tools/audio/analyze.py lê a lista acima)

local function sound(file: string): string
	return "rbxasset://sounds/" .. file
end

-- os únicos embutidos permitidos (docs/EMBUTIDOS.md)
local WIND = sound("action_falling.ogg")
local FEET = sound("action_footsteps_plastic.mp3")
local RISE = sound("action_get_up.mp3")
local JUMP = sound("action_jump.mp3")
local LAND = sound("action_jump_land.mp3")
local SWIM = sound("action_swim.mp3")
local BOOM = sound("impact_explosion_03.mp3")
local SPLASH = sound("impact_water.mp3")
local OOF = sound("oof.ogg")
local OUCH = sound("ouch.ogg")
local TICK = sound("volume_slider.ogg")

type Extra = { from: number?, to: number?, eq: Eq?, reverb: number?, distortion: number? }

local function layer(asset: string, speed: number, volume: number, extra: Extra?): Layer
	local e: Extra = extra or {}
	return {
		asset = asset,
		speed = speed,
		volume = volume,
		from = e.from,
		to = e.to,
		eq = e.eq,
		reverb = e.reverb,
		distortion = e.distortion,
	}
end

local function eq(low: number, mid: number, high: number): Eq
	return { low = low, mid = mid, high = high }
end

-- cortes de frequência reaproveitados
local DARK = eq(4, -12, -36)
local MUFFLED = eq(0, -18, -60)
local THIN = eq(-40, -6, 6)
local RADIO = eq(-60, 6, -24)
local AIR = eq(-18, -4, 4)

local Bank: { [string]: Def } = {}

local MUSIC_LOOPS = { mus_menu_loop = true, mus_tensao_loop = true, mus_extracao_loop = true }

local function isLoop(name: string): boolean
	return name:sub(1, 4) == "amb_"
		or name:sub(-5) == "_loop"
		or name == "lampada_zumbido"
		or name == "radio_chiado"
		or MUSIC_LOOPS[name] == true
end

local PITCH_SPREAD: { [Group]: number } =
	{ Ambiente = 0.04, Criaturas = 0.03, Passos = 0.07, Equipamento = 0.04, Interface = 0.02, Musica = 0 }

local function add(name: string, group: Group, volume: number, min: number, max: number, layers: { Layer }, caption: string?)
	local loop = isLoop(name)
	-- loops e música não sorteiam afinação: a emenda e a harmonia têm de continuar iguais
	local spread = if loop then 0 else PITCH_SPREAD[group]
	for _, item in layers do
		item.loop = loop
	end
	Bank[name] = {
		group = group,
		volume = volume,
		min = min,
		max = max,
		loop = loop,
		pitch = { 1 - spread, 1 + spread },
		caption = caption,
		layers = layers,
	}
end

-- ambiências: vento e água do cliente, muito lentos, cada setor com uma cor
local function ambience(name: string, volume: number, layers: { Layer })
	add(name, "Ambiente", volume, 20, 200, layers)
end

ambience("amb_corredor", 0.22, { layer(WIND, 0.22, 1, { eq = DARK, reverb = 3 }) })
ambience("amb_laboratorio", 0.18, {
	layer(WIND, 0.34, 0.8, { eq = DARK }),
	layer(SWIM, 0.3, 0.25, { eq = eq(-20, 0, -10), reverb = 1.5 }),
})
ambience("amb_enfermaria", 0.18, { layer(WIND, 0.29, 1, { eq = eq(-6, -8, -28), reverb = 2 }) })
ambience("amb_observacao", 0.15, {
	layer(WIND, 0.42, 0.7, { eq = DARK }),
	layer(FEET, 9, 0.05, { eq = THIN }),
})
ambience("amb_contencao", 0.3, { layer(WIND, 0.12, 1, { eq = eq(8, -16, -50), reverb = 6 }) })
ambience("amb_maquinas", 0.28, {
	layer(WIND, 0.18, 0.8, { eq = DARK, distortion = 0.3 }),
	layer(FEET, 0.28, 0.45, { eq = MUFFLED, reverb = 2 }),
})
ambience("amb_subsolo", 0.3, {
	layer(WIND, 0.16, 1, { eq = eq(6, -10, -34), reverb = 5 }),
	layer(SWIM, 0.18, 0.2, { eq = eq(-10, -6, -14), reverb = 6 }),
})
ambience("amb_arquivo", 0.14, { layer(WIND, 0.26, 1, { eq = MUFFLED, reverb = 1.2 }) })
ambience("amb_escritorio", 0.14, {
	layer(WIND, 0.38, 0.8, { eq = DARK }),
	layer(FEET, 11, 0.03, { eq = eq(-30, 8, -20) }),
})
ambience("amb_administracao", 0.17, { layer(WIND, 0.31, 1, { eq = eq(0, -14, -40), reverb = 1.8 }) })
ambience("amb_manutencao", 0.22, {
	layer(WIND, 0.2, 0.9, { eq = eq(2, -6, -30), reverb = 2.5 }),
	layer(SWIM, 0.24, 0.18, { eq = DARK, reverb = 4 }),
})
ambience("amb_saida", 0.3, { layer(WIND, 0.55, 1, { eq = eq(-4, -2, -14) }) })
ambience("amb_secreta", 0.2, { layer(WIND, 0.14, 1, { eq = eq(-4, -4, -40), reverb = 9 }) })
ambience("amb_base", 0.2, { layer(WIND, 0.47, 1, { eq = eq(-8, -10, -22), reverb = 1.4 }) })
ambience("amb_vao", 0.08, { layer(WIND, 0.08, 1, { eq = MUFFLED, reverb = 12 }) })
ambience("amb_jantar", 0.16, {
	layer(WIND, 0.36, 0.5, { eq = MUFFLED }),
	layer(SWIM, 0.55, 0.14, { eq = RADIO }),
})

-- loops de cenário (posicionais)
local function scenery(name: string, volume: number, min: number, max: number, layers: { Layer }, caption: string?)
	add(name, "Ambiente", volume, min, max, layers, caption)
end

scenery("lampada_zumbido", 0.12, 3, 24, { layer(FEET, 12, 1, { from = 0, to = 0.4, eq = THIN }) })
scenery("gerador_loop", 0.55, 8, 90, {
	layer(FEET, 2.6, 1, { eq = DARK, distortion = 0.55 }),
	layer(WIND, 0.3, 0.6, { eq = DARK }),
}, "Gerador funcionando")
scenery("ventilacao_loop", 0.3, 6, 60, { layer(WIND, 0.62, 1, { eq = eq(2, -6, -26), reverb = 0.8 }) })
scenery("radio_chiado", 0.25, 4, 30, { layer(WIND, 2.4, 1, { eq = RADIO, distortion = 0.8 }) }, "Chiado de rádio")
scenery("elevador_loop", 0.45, 8, 70, {
	layer(WIND, 0.24, 1, { eq = DARK, distortion = 0.2 }),
	layer(FEET, 0.45, 0.3, { eq = MUFFLED, reverb = 2 }),
})
scenery("vagonete_loop", 0.55, 8, 100, {
	layer(FEET, 1.35, 1, { eq = eq(2, 2, -16), reverb = 2.2, distortion = 0.4 }),
	layer(WIND, 0.4, 0.5, { eq = DARK }),
}, "Vagonete nos trilhos")
scenery("ambulancia_loop", 0.5, 10, 120, {
	layer(FEET, 2.1, 0.8, { eq = DARK, distortion = 0.6 }),
	layer(SWIM, 1.6, 0.3, { eq = RADIO }),
}, "Ambulância ligada")
scenery("alarme_loop", 0.6, 15, 160, { layer(TICK, 0.55, 1, { from = 0, to = 0.12, distortion = 0.75, reverb = 1.5 }) }, "Alarme")
scenery("gotejo_loop", 0.3, 4, 40, { layer(SWIM, 0.5, 1, { from = 0, to = 0.6, eq = THIN, reverb = 3 }) })
scenery("relogio_tique_loop", 0.28, 3, 32, { layer(TICK, 0.7, 1, { from = 0, to = 1, eq = eq(-20, 2, -4) }) })
scenery("tv_zumbido_loop", 0.18, 3, 30, { layer(WIND, 3.6, 1, { eq = THIN }) })
scenery("projetor_loop", 0.35, 5, 40, { layer(FEET, 3.4, 1, { eq = eq(-14, 0, -6) }) }, "Projetor rodando")
scenery("chuva_telhado_loop", 0.3, 20, 200, { layer(WIND, 1.7, 1, { eq = AIR, reverb = 1 }) })

-- passos: quatro variações por piso, mudando velocidade e trecho do mesmo material
type Surface = { speed: number, volume: number, eq: Eq?, reverb: number?, extra: Layer? }
local SURFACES: { [string]: Surface } = {
	passo_granilite = { speed = 1.05, volume = 0.3, eq = eq(-4, 0, -4), reverb = 0.7 },
	passo_ladrilho = { speed = 1.3, volume = 0.3, eq = eq(-12, 0, 6), reverb = 0.9 },
	passo_madeira = { speed = 0.78, volume = 0.36, eq = eq(4, -2, -14) },
	passo_metal = { speed = 1.15, volume = 0.34, eq = eq(-6, 6, 2), reverb = 1.3, extra = layer(TICK, 0.42, 0.18) },
	passo_terra = { speed = 0.7, volume = 0.3, eq = eq(2, -8, -20) },
	passo_carpete = { speed = 0.85, volume = 0.18, eq = DARK },
	passo_agua = { speed = 1.0, volume = 0.34, eq = eq(-4, 0, -2), extra = layer(SPLASH, 1.7, 0.3, { from = 0, to = 0.35 }) },
}
local VARIATION_SPEED = { 1, 0.93, 1.08, 0.97 }
local VARIATIONS = #VARIATION_SPEED
local STEP_CUT = 0.16 -- segundos do laço de passos que formam um único apoio

for surface, spec in SURFACES do
	for variation, factor in VARIATION_SPEED do
		local from = (variation - 1) * STEP_CUT
		local layers = {
			layer(FEET, spec.speed * factor, 1, { from = from, to = from + STEP_CUT, eq = spec.eq, reverb = spec.reverb }),
		}
		local extra = spec.extra
		if extra then
			local copy = table.clone(extra)
			copy.speed *= factor
			table.insert(layers, copy)
		end
		add(`{surface}_{variation}`, "Passos", spec.volume, 5, 55, layers)
	end
	-- o nome sem número também existe: resolve() alterna as variações
	add(surface, "Passos", spec.volume, 5, 55, table.clone(Bank[`{surface}_1`].layers))
end

local function gear(name: string, volume: number, max: number, layers: { Layer }, caption: string?)
	add(name, "Equipamento", volume, 5, max, layers, caption)
end

-- portas
gear("porta_abrir", 0.5, 60, {
	layer(RISE, 0.6, 1, { eq = eq(0, -4, -12), reverb = 1 }),
	layer(TICK, 0.5, 0.6),
})
gear("porta_fechar", 0.55, 60, { layer(LAND, 0.55, 1, { reverb = 1.2 }), layer(TICK, 0.62, 0.5) })
gear("porta_bater", 0.9, 140, { layer(BOOM, 1.7, 1, { from = 0, to = 0.9, eq = eq(4, -4, -18), reverb = 2 }) }, "Porta bate")
gear("porta_trancada", 0.5, 50, { layer(TICK, 0.38, 1, { distortion = 0.4 }), layer(LAND, 1.5, 0.35) }, "Porta trancada")
gear("porta_arrombar", 0.85, 130, {
	layer(BOOM, 2.3, 0.7, { from = 0, to = 0.8, eq = eq(0, 2, -14) }),
	layer(LAND, 0.42, 1, { distortion = 0.5 }),
}, "Porta arrombada")
gear("porta_destrancar", 0.45, 45, { layer(TICK, 0.85, 1, { reverb = 0.6 }), layer(JUMP, 2.4, 0.2, { eq = THIN }) })
gear("porta_correr", 0.55, 70, { layer(WIND, 1.3, 0.8, { from = 0, to = 0.9, eq = eq(-10, 4, -20) }), layer(LAND, 0.7, 0.5) })
gear("portao_ferro", 0.75, 110, {
	layer(RISE, 0.32, 0.8, { eq = eq(2, 4, -10), reverb = 2.4, distortion = 0.5 }),
	layer(TICK, 0.22, 1, { reverb = 2 }),
}, "Portão de ferro")
gear("passagem_secreta", 0.65, 70, {
	layer(WIND, 0.19, 1, { from = 0, to = 0.7, eq = eq(8, -8, -30), distortion = 0.6, reverb = 2 }),
	layer(LAND, 0.34, 0.8, { reverb = 2 }),
}, "Pedra arrastando")

-- equipamento
gear("lanterna_clique", 0.35, 25, { layer(TICK, 1.9, 1, { eq = eq(-14, 0, 4) }) })
gear("radio_ptt", 0.4, 30, { layer(TICK, 1.25, 1, { eq = RADIO, distortion = 0.7 }) })
gear("radio_fim", 0.4, 30, {
	layer(WIND, 2.8, 0.6, { from = 0, to = 0.45, eq = RADIO, distortion = 0.8 }),
	layer(TICK, 0.95, 0.8, { eq = RADIO }),
})
gear("sinalizador", 0.7, 90, {
	layer(BOOM, 3.4, 0.4, { from = 0, to = 0.6, eq = THIN }),
	layer(WIND, 3.1, 0.8, { from = 0, to = 1, eq = AIR }),
}, "Sinalizador aceso")
gear("sinalizador_loop", 0.45, 70, { layer(WIND, 2.9, 1, { eq = AIR, distortion = 0.6 }) })
gear("vacuometro_tique", 0.3, 20, { layer(TICK, 1.45, 1, { from = 0, to = 0.06 }) })
gear("sensor_bip", 0.3, 40, { layer(TICK, 2.6, 1, { from = 0, to = 0.15, distortion = 0.3 }) })
gear("sensor_alerta", 0.55, 60, { layer(TICK, 3.2, 1, { distortion = 0.9, reverb = 0.8 }) }, "Sensor disparou")
gear("pe_de_cabra", 0.7, 90, {
	layer(RISE, 0.45, 0.7, { distortion = 0.6 }),
	layer(LAND, 0.66, 1, { eq = eq(0, 6, -6) }),
}, "Madeira cedendo")
gear("gazua", 0.3, 20, { layer(TICK, 2.2, 1, { eq = THIN }), layer(FEET, 4.5, 0.2, { from = 0.1, to = 0.6, eq = THIN }) })
gear("reparo", 0.45, 35, { layer(FEET, 2.9, 0.7, { from = 0, to = 0.9, eq = eq(-10, 8, -4) }), layer(TICK, 0.75, 0.5) })
gear("corte", 0.55, 50, { layer(TICK, 1.6, 1, { distortion = 0.8 }), layer(LAND, 2.2, 0.4, { eq = THIN }) })
gear("calco", 0.45, 30, { layer(LAND, 1.15, 1, { eq = eq(2, -2, -18) }), layer(TICK, 0.48, 0.3) })
gear("metronomo", 0.6, 80, { layer(TICK, 1.05, 1, { from = 0, to = 0.08, reverb = 0.5 }) }, "Metrônomo")
gear("metronomo_corda", 0.35, 25, { layer(FEET, 6, 0.8, { from = 0, to = 1.1, eq = eq(-24, 4, 0) }) })
gear("flash", 0.7, 80, {
	layer(TICK, 1.75, 1),
	layer(BOOM, 4.5, 0.45, { from = 0, to = 0.4, eq = THIN }),
}, "Clarão de flash")
gear("papel", 0.3, 18, { layer(WIND, 3.3, 0.7, { from = 0, to = 0.35, eq = THIN }), layer(RISE, 2.6, 0.3, { eq = THIN }) })
gear("carimbo", 0.6, 40, { layer(LAND, 0.82, 1, { eq = eq(6, -4, -20) }), layer(TICK, 0.55, 0.35) })
gear("bandagem", 0.35, 18, { layer(RISE, 1.6, 1, { eq = eq(-20, 2, 2) }), layer(RISE, 2.1, 0.6, { eq = THIN }) })
gear("pilhas", 0.35, 18, { layer(TICK, 1.15, 1), layer(TICK, 1.55, 0.8, { reverb = 0.4 }) })
gear("porcelana", 0.4, 40, { layer(TICK, 3.6, 1, { reverb = 1.8, eq = eq(-30, -4, 8) }) }, "Louça tilinta")
gear("chaves", 0.45, 45, {
	layer(TICK, 4.2, 0.8, { reverb = 0.7 }),
	layer(TICK, 3.1, 0.7, { eq = THIN }),
}, "Chaves")
gear("item_pegar", 0.3, 20, { layer(JUMP, 1.6, 0.8, { eq = DARK }), layer(TICK, 0.9, 0.4) })
gear("item_soltar", 0.45, 35, { layer(LAND, 1.3, 1) })
gear("item_trocar", 0.25, 15, { layer(JUMP, 2.1, 1, { eq = eq(-12, -2, -6) }) })
gear("colete", 0.35, 20, { layer(RISE, 1.15, 1, { eq = DARK }), layer(TICK, 0.68, 0.5) })

-- objetos do cenário
gear("disjuntor", 0.7, 90, {
	layer(TICK, 0.3, 1, { reverb = 1.4, distortion = 0.4 }),
	layer(LAND, 0.6, 0.8),
}, "Disjuntor acionado")
gear("fusivel_encaixe", 0.5, 40, { layer(TICK, 1.35, 1), layer(LAND, 1.9, 0.35, { eq = THIN }) })
gear("valvula", 0.55, 60, {
	layer(RISE, 0.38, 1, { eq = eq(-4, 6, -12), distortion = 0.65, reverb = 1.2 }),
}, "Válvula girando")
gear("vapor", 0.5, 70, { layer(WIND, 3.8, 1, { from = 0, to = 1, eq = AIR }) }, "Vapor escapando")
gear("relogio_acertar", 0.4, 25, { layer(FEET, 5.2, 0.6, { from = 0.2, to = 1, eq = THIN }), layer(TICK, 0.88, 0.7) })
gear("console_sintonia", 0.45, 45, { layer(WIND, 1.9, 0.8, { from = 0, to = 1, eq = RADIO, distortion = 0.9 }) })
gear("transmissao_ok", 0.45, 40, { layer(TICK, 1.5, 1, { eq = RADIO, reverb = 1.6 }) }, "Transmissão enviada")
gear("pedal", 0.5, 50, { layer(LAND, 0.95, 0.8, { eq = eq(-6, 6, -8) }), layer(TICK, 0.58, 0.8, { reverb = 1 }) })
gear("camara_abrir", 0.7, 80, {
	layer(WIND, 1.1, 0.7, { from = 0, to = 1, eq = eq(-14, -2, -6) }),
	layer(BOOM, 0.7, 0.35, { from = 0, to = 1.2, eq = MUFFLED }),
}, "Câmara se abrindo")
gear("baixa_carimbo", 0.85, 90, { layer(BOOM, 2, 0.6, { from = 0, to = 0.9, eq = MUFFLED, reverb = 2.5 }), layer(LAND, 0.5, 1) })
gear("claviculario", 0.4, 30, { layer(TICK, 2.9, 0.8, { reverb = 0.9 }), layer(RISE, 1.3, 0.3, { eq = THIN }) })
gear("manivela", 0.5, 45, { layer(FEET, 1.7, 1, { from = 0, to = 1.2, eq = eq(-12, 8, -18), distortion = 0.5 }) })
gear("catraca", 0.55, 60, { layer(TICK, 0.45, 1, { reverb = 1.3 }), layer(TICK, 0.66, 0.7, { distortion = 0.3 }) })
gear("corrente", 0.55, 60, {
	layer(FEET, 4, 0.8, { from = 0, to = 1.2, eq = eq(-30, 6, 6), reverb = 1.1, distortion = 0.4 }),
}, "Corrente")
gear("ponto_bater", 0.55, 40, { layer(LAND, 1.05, 0.9), layer(TICK, 2.4, 0.5, { reverb = 1.2 }) })
gear("gaveta", 0.45, 35, { layer(WIND, 1.5, 0.6, { from = 0, to = 0.5, eq = eq(-12, 6, -24) }), layer(LAND, 1.25, 0.7) })
gear("telefone_toque", 0.6, 100, {
	layer(FEET, 7, 0.7, { from = 0, to = 0.9, eq = eq(-40, 8, 4), distortion = 0.85, reverb = 1 }),
}, "Telefone tocando")
gear("telefone_atender", 0.4, 25, { layer(TICK, 0.72, 1, { eq = RADIO }) })

-- interface (2D, só para o próprio jogador)
local function interface(name: string, volume: number, layers: { Layer }, caption: string?)
	add(name, "Interface", volume, 10, 100, layers, caption)
end

interface("ui_toque", 0.2, { layer(TICK, 1.2, 1) })
interface("ui_confirma", 0.3, { layer(TICK, 1.65, 1, { reverb = 0.5 }) })
interface("ui_nega", 0.3, { layer(TICK, 0.5, 1, { eq = eq(0, 0, -20), distortion = 0.6 }) })
interface("ui_papel", 0.2, { layer(WIND, 3.5, 0.8, { from = 0, to = 0.2, eq = THIN }) })
interface("ui_carimbo", 0.35, { layer(LAND, 1.4, 1, { eq = eq(4, -8, -24) }) })
interface("ui_tecla", 0.18, { layer(TICK, 2.3, 1, { from = 0, to = 0.05 }) })
interface("ui_aviso", 0.4, { layer(TICK, 0.8, 1, { reverb = 2 }) }, "Aviso")

-- acontecimentos do lugar
local function event(name: string, volume: number, min: number, max: number, layers: { Layer }, caption: string?)
	add(name, "Ambiente", volume, min, max, layers, caption)
end

event("luz_apaga", 0.45, 6, 60, { layer(TICK, 0.34, 1, { eq = DARK }) }, "Luz se apaga")
event("luz_liga", 0.4, 6, 60, { layer(TICK, 1.1, 1, { reverb = 0.8 }), layer(FEET, 8, 0.1, { from = 0, to = 0.8, eq = THIN }) })
event("luz_estoura", 0.7, 8, 90, {
	layer(BOOM, 5, 0.6, { from = 0, to = 0.3, eq = THIN }),
	layer(SPLASH, 2.6, 0.5, { eq = THIN }),
}, "Lâmpada estoura")
event("energia_volta", 0.7, 30, 300, {
	layer(RISE, 0.22, 1, { eq = DARK, distortion = 0.4, reverb = 3 }),
	layer(TICK, 0.26, 0.7, { reverb = 3 }),
}, "A energia voltou")
event("energia_cai", 0.75, 30, 300, {
	layer(BOOM, 0.55, 0.8, { from = 0, to = 1.6, eq = MUFFLED, reverb = 3 }),
	layer(TICK, 0.24, 0.6),
}, "A energia caiu")
event("alto_falante", 0.55, 15, 140, { layer(TICK, 0.92, 1, { eq = RADIO, reverb = 2.2, distortion = 0.6 }) }, "Alto-falante")
event("sirene", 0.6, 40, 400, { layer(WIND, 0.9, 1, { from = 0, to = 1, eq = eq(-30, 10, -16), distortion = 0.95, reverb = 4 }) }, "Sirene")
event("trovao_subterraneo", 0.8, 40, 400, {
	layer(BOOM, 0.3, 1, { from = 0, to = 1.4, eq = eq(10, -20, -60), reverb = 5 }),
}, "Trovão debaixo da terra")
event("porta_longe", 0.4, 20, 220, { layer(LAND, 0.47, 1, { eq = MUFFLED, reverb = 4.5 }) }, "Porta batendo ao longe")
event("objeto_cai", 0.55, 8, 90, { layer(LAND, 1.7, 1, { reverb = 1.6 }), layer(TICK, 1.3, 0.4, { reverb = 1.6 }) }, "Algo caiu")
event("estrutura_range", 0.45, 15, 140, {
	layer(RISE, 0.2, 1, { eq = eq(4, -6, -28), distortion = 0.55, reverb = 4 }),
}, "A estrutura range")
event("vacancia_sobe", 0.6, 30, 300, {
	layer(BOOM, 0.4, 0.5, { from = 0, to = 1.2, eq = MUFFLED, reverb = 6 }),
	layer(WIND, 0.1, 0.8, { from = 0, to = 0.4, eq = DARK, reverb = 8 }),
}, "O vazio aumenta")

-- criaturas: cada assinatura precisa ser reconhecível mesmo no plano B
local function creature(name: string, volume: number, min: number, max: number, layers: { Layer }, caption: string?)
	add(name, "Criaturas", volume, min, max, layers, caption)
end

creature("surdina_abafa", 0.6, 10, 80, { layer(WIND, 0.1, 1, { from = 0, to = 0.5, eq = MUFFLED }) }, "O som morre")
creature("surdina_inspira", 0.7, 8, 70, {
	layer(WIND, 0.21, 1, { from = 0.1, to = 0.6, eq = eq(6, -10, -34), reverb = 0.6 }),
}, "Uma inspiração longa")
creature("surdina_ergue", 0.9, 8, 90, {
	layer(BOOM, 0.35, 0.8, { from = 0, to = 1.6, eq = MUFFLED }),
	layer(WIND, 0.13, 1, { from = 0, to = 0.6, eq = DARK }),
}, "Alguém emudeceu")
creature("surdina_solta", 0.6, 8, 70, { layer(WIND, 0.3, 1, { from = 0, to = 0.8, eq = eq(0, -8, -20), reverb = 1 }) })
creature("surdina_morte", 0.8, 10, 100, {
	layer(TICK, 0.17, 1, { eq = MUFFLED, reverb = 5 }),
	layer(FEET, 0.4, 0.5, { eq = MUFFLED, reverb = 3 }),
}, "Passos abafados continuam")

creature("plantonista_rodinha_loop", 0.7, 8, 120, {
	layer(FEET, 0.55, 0.8, { eq = eq(-4, 2, -18), reverb = 1.5 }),
	layer(TICK, 2.05, 0.35, { from = 0, to = 0.7, distortion = 0.7, reverb = 1.5 }),
}, "Rodinha de maca rangendo")
creature("plantonista_chaves", 0.55, 6, 80, {
	layer(TICK, 3.8, 1, { reverb = 1.2 }),
	layer(TICK, 4.7, 0.7, { eq = THIN, reverb = 1.2 }),
}, "Molho de chaves")
creature("plantonista_anota", 0.4, 5, 45, { layer(FEET, 4.8, 0.8, { from = 0, to = 1, eq = THIN }) }, "Caneta no prontuário")
creature("plantonista_investe", 0.95, 12, 150, {
	layer(FEET, 1.9, 1, { eq = eq(2, 4, -8), distortion = 0.7 }),
	layer(BOOM, 2.6, 0.5, { from = 0, to = 0.6, eq = eq(0, 2, -16) }),
}, "A maca dispara")
creature("plantonista_lencol", 0.45, 5, 40, { layer(WIND, 1.45, 1, { from = 0, to = 0.8, eq = eq(-16, 0, -8) }) })
creature("plantonista_correia", 0.5, 5, 45, {
	layer(RISE, 0.9, 0.7, { eq = eq(-6, 6, -14), distortion = 0.4 }),
	layer(TICK, 1.0, 1, { reverb = 0.7 }),
}, "Correia se solta")
creature("plantonista_alta", 0.85, 8, 90, {
	layer(LAND, 0.4, 1, { eq = eq(8, -6, -26), reverb = 2.5 }),
	layer(WIND, 0.8, 0.4, { from = 0, to = 1.2, eq = eq(-12, -4, -12) }),
}, "Carimbo de alta")

creature("observado_zumbido_loop", 0.45, 6, 70, { layer(WIND, 5.5, 1, { eq = THIN, distortion = 0.5 }) }, "Zumbido de tubo de TV")
creature(
	"observado_obturador",
	0.6,
	8,
	90,
	{ layer(TICK, 1.85, 1, { reverb = 0.9 }), layer(LAND, 2.8, 0.3, { eq = THIN }) },
	"Clique de obturador"
)
creature("observado_investida", 0.85, 10, 110, {
	layer(WIND, 4.4, 0.8, { from = 0, to = 1, eq = THIN, distortion = 0.9 }),
	layer(TICK, 1.55, 1, { distortion = 0.4 }),
}, "O zumbido dispara")
creature("observado_revela", 0.9, 10, 110, {
	layer(BOOM, 3, 0.7, { from = 0, to = 1, eq = eq(-10, 2, 4), reverb = 2 }),
	layer(TICK, 1.68, 1, { reverb = 3 }),
}, "Clarão de revelação")
creature("observado_papel", 0.4, 5, 40, { layer(RISE, 3.1, 1, { eq = THIN }) }, "Papel fotográfico estala")
creature("observado_queima", 0.75, 8, 70, {
	layer(WIND, 3.7, 0.8, { from = 0, to = 1, eq = eq(-30, -4, 8), distortion = 1 }),
}, "A fotografia envelhece")

creature("arquivista_tecla", 0.55, 8, 80, { layer(TICK, 2.05, 1, { from = 0, to = 0.07, reverb = 0.6 }) }, "Tec")
creature("arquivista_plim", 0.65, 10, 100, { layer(TICK, 2.75, 1, { reverb = 3.5, eq = eq(-30, 4, 4) }) }, "Plim de máquina de escrever")
creature("arquivista_gaveta", 0.6, 8, 70, {
	layer(WIND, 1.2, 0.6, { from = 0, to = 0.45, eq = eq(-8, 8, -28) }),
	layer(LAND, 0.86, 1, { reverb = 1.3 }),
}, "Gaveta de arquivo")
creature("arquivista_folheia_loop", 0.3, 5, 45, { layer(FEET, 3.8, 1, { eq = THIN, reverb = 0.7 }) }, "Fichas sendo folheadas")
creature("arquivista_batidas_loop", 0.6, 5, 50, {
	layer(FEET, 0.36, 1, { eq = MUFFLED, reverb = 0.8 }),
}, "Batidas dentro da gaveta")
creature("arquivista_arquiva", 0.85, 8, 90, {
	layer(LAND, 0.52, 1, { reverb = 2 }),
	layer(TICK, 2.5, 0.6, { reverb = 3 }),
}, "Uma gaveta se fecha")

creature("acompanhante_passo", 0.35, 4, 35, { layer(FEET, 0.92, 1, { from = 0.32, to = 0.5, eq = DARK }) }, "Passos atrasados")
creature("acompanhante_mao", 0.5, 4, 30, {
	layer(RISE, 0.72, 0.8, { eq = MUFFLED }),
	layer(OOF, 0.45, 0.12, { eq = MUFFLED, reverb = 3 }),
}, "Uma mão segura a sua")
creature("acompanhante_aperta", 0.55, 4, 30, { layer(RISE, 0.5, 1, { eq = eq(2, -4, -30), distortion = 0.3 }) })
creature("acompanhante_cantiga_loop", 0.4, 6, 60, {
	layer(OOF, 0.32, 0.5, { eq = eq(-6, -6, -40), reverb = 7 }),
	layer(WIND, 0.17, 0.4, { eq = MUFFLED, reverb = 5 }),
}, "Cantiga de ninar")
creature("acompanhante_solta", 0.45, 4, 35, { layer(OUCH, 0.4, 0.2, { eq = MUFFLED, reverb = 4 }), layer(RISE, 0.95, 0.6, { eq = DARK }) })
creature("acompanhante_leva", 0.75, 8, 90, {
	layer(FEET, 0.62, 0.8, { eq = DARK, reverb = 4 }),
	layer(OOF, 0.28, 0.25, { eq = MUFFLED, reverb = 6 }),
}, "Dois passos se afastam")

creature("inquilino_arrasta", 0.75, 12, 130, {
	layer(RISE, 0.26, 1, { eq = eq(8, -10, -40), distortion = 0.8, reverb = 2 }),
	layer(FEET, 0.22, 0.6, { from = 0, to = 0.5, eq = MUFFLED, reverb = 2 }),
}, "Móveis arrastando no andar de cima")
creature("inquilino_estalo", 0.65, 8, 70, { layer(TICK, 0.6, 1, { distortion = 0.6, reverb = 1.4 }) }, "Estalo no forro")
creature("inquilino_braco", 0.85, 8, 90, {
	layer(WIND, 0.95, 0.6, { from = 0, to = 0.6, eq = DARK }),
	layer(BOOM, 1.3, 0.8, { from = 0, to = 0.8, eq = eq(4, -6, -30) }),
}, "Algo desce do forro")
creature("inquilino_muda", 0.95, 10, 120, {
	layer(BOOM, 0.85, 1, { from = 0, to = 2, eq = eq(6, -8, -30), reverb = 2.5 }),
	layer(RISE, 0.3, 0.8, { eq = DARK, distortion = 0.7 }),
}, "A mobília muda de lugar")
creature("inquilino_po", 0.25, 5, 35, { layer(WIND, 2.6, 1, { from = 0, to = 0.7, eq = eq(-50, -12, 0) }) }, "Pó caindo do forro")
creature("inquilino_devolve", 0.6, 8, 70, {
	layer(LAND, 0.72, 0.8, { eq = DARK, reverb = 1.5 }),
	layer(RISE, 0.42, 0.7, { eq = MUFFLED }),
}, "A porta cede")

-- corpo do próprio jogador (2D)
interface("coracao_loop", 0.5, { layer(LAND, 0.32, 1, { from = 0, to = 0.3, eq = MUFFLED }) })
interface("respiracao_loop", 0.25, { layer(WIND, 0.5, 1, { from = 0, to = 0.8, eq = eq(-24, -2, -28) }) })
interface("respiracao_cansada", 0.4, { layer(WIND, 0.75, 1, { from = 0, to = 1, eq = eq(-20, 2, -20) }) })
interface("zumbido_ouvido", 0.2, { layer(TICK, 4.9, 1, { eq = THIN, reverb = 8 }) })
creature("captura_golpe", 0.9, 10, 100, {
	layer(BOOM, 0.75, 1, { from = 0, to = 1.8, eq = eq(6, -6, -24), reverb = 2 }),
	layer(OOF, 0.55, 0.5, { reverb = 2 }),
}, "Captura")
creature("casca_quebra", 0.8, 8, 90, {
	layer(TICK, 0.42, 1, { eq = eq(4, 4, 2), reverb = 2 }),
	layer(BOOM, 1.7, 0.45, { from = 0, to = 0.5, eq = eq(-10, 4, 0) }),
}, "Estalo de louça")
creature("casca_cai", 0.6, 7, 70, {
	layer(LAND, 1.35, 0.9, { eq = eq(-6, 5, -2), reverb = 2 }),
	layer(TICK, 0.6, 0.4, { reverb = 3 }),
}, "Algo oco bate no chão")
creature("resgate_ok", 0.55, 10, 80, { layer(RISE, 1.35, 0.7, { reverb = 2 }), layer(TICK, 2.15, 0.6, { reverb = 3 }) }, "Resgate")
creature("ausente", 0.7, 10, 100, {
	layer(BOOM, 0.24, 0.7, { from = 0, to = 1.2, eq = MUFFLED, reverb = 8 }),
	layer(TICK, 0.2, 0.5, { eq = DARK, reverb = 8 }),
}, "Uma ausência é registrada")

-- música: sem o áudio original, um leito grave discreto evita melodias falsas
local function music(name: string, volume: number, layers: { Layer })
	add(name, "Musica", volume, 20, 200, layers)
end

music("mus_menu_loop", 0.12, { layer(WIND, 0.11, 1, { eq = eq(2, -8, -30), reverb = 10 }) })
music("mus_descida", 0.3, { layer(WIND, 0.15, 1, { eq = eq(6, -12, -40), distortion = 0.25, reverb = 7 }) })
music("mus_tensao_loop", 0.25, {
	layer(WIND, 0.09, 1, { eq = eq(10, -14, -50), distortion = 0.4 }),
	layer(LAND, 0.25, 0.4, { from = 0, to = 0.3, eq = MUFFLED, reverb = 4 }),
})
music("mus_extracao_loop", 0.3, {
	layer(FEET, 0.5, 0.7, { eq = DARK, reverb = 3 }),
	layer(WIND, 0.13, 0.8, { eq = DARK, distortion = 0.5 }),
})
music("mus_resultado", 0.25, { layer(TICK, 0.15, 1, { eq = DARK, reverb = 12 }) })
music("mus_final", 0.3, { layer(TICK, 0.4, 1, { eq = eq(0, 0, -18), reverb = 15 }) })

Sounds.Bank = Bank

local nextVariation: { [string]: number } = {}

-- Camadas a tocar. Passos aceitam o número da variação; sem ele, alternam sozinhos.
function Sounds.resolve(name: string, variation: number?): { Layer }
	local file = name
	if SURFACES[name] then
		local pick = variation or nextVariation[name] or 1
		nextVariation[name] = pick % VARIATIONS + 1
		file = `{name}_{(pick - 1) % VARIATIONS + 1}`
	end
	local def = Bank[file]
	if not def then
		return {}
	end
	local id = SoundIds[file]
	if id and id > 0 then
		return { { asset = `rbxassetid://{id}`, speed = 1, volume = 1, loop = def.loop } }
	end
	-- cópias: quem toca pode ajustar a camada sem estragar o banco
	local layers: { Layer } = {}
	for index, item in def.layers do
		layers[index] = table.clone(item)
	end
	return layers
end

return Sounds
