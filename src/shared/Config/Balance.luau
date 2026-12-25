--!strict
-- Números do jogo em um só lugar. Mudou aqui, mudou no servidor, no cliente e no gerador.

local Balance = {
	-- Geometria do mapa
	TILE = 5, -- studs por ladrilho
	WALL = 1, -- espessura da parede
	DOOR_CLEAR = 4.4, -- vão livre da porta simples
	DOOR_HEIGHT = 8.5,
	CEILING = 13,
	NAV_CELL = 1.25, -- resolução da malha de navegação
	AGENT_RADIUS = 1.1, -- raio do jogador para validar passagem
	EXPEDITION_ORIGIN = CFrame.new(0, 0, 4000), -- longe da base
	BASE_ORIGIN = CFrame.new(0, 0, 0),

	MAX_PLAYERS = 6,

	Move = {
		walk = 10,
		run = 16.5,
		crouch = 5.5,
		carryMultiplier = 0.72, -- objeto grande nas duas mãos
		overweightMultiplier = 0.8, -- acima do peso máximo
		stamina = 100,
		staminaDrain = 13, -- por segundo correndo
		staminaRegen = 9,
		staminaMinToRun = 18,
	},

	-- Tempo da expedição (segundos)
	Time = {
		deployMin = 6, -- duração mínima da descida
		target = 720, -- ritmo pretendido
		restless = 780, -- a partir daqui a Vacância sobe sozinha mais rápido
		sealing = 1080, -- "fechamento": alarme, última chamada
		hardLimit = 1260, -- quem ficou, ficou
		results = 25,
		lateJoin = 540, -- reforço pode entrar até aqui
	},

	Presence = 3,
	-- Mortes em que o corpo se desfaz como casca oca (sem sangue). Se a classificação etária do Roblox sair mais alta que o desejado,
	-- trocar para false: todas as mortes voltam à versão leve.
	Dismantle = true,
	RescuesPerPlayer = 3, -- resgates possíveis por pessoa por expedição
	HoldPenalty = 0.8, -- cada captura seguinte encurta o tempo de resgate

	Vacancy = {
		bands = { 25, 50, 75 },
		start = 4,
		perMinute = 3.5, -- subida natural
		perMinuteRestless = 5,
		perAbsent = 6,
		perValuable = 1.5, -- por objeto retirado (escala com o valor)
		perArtifact = 7,
		perFragment = 10,
		returnItem = -5, -- devolver algo
		taskDone = -4,
		blankCorrect = -3, -- lacuna preenchida (sem revelar se está certa: vale ao preencher a 1ª vez)
		wrongAction = 6, -- válvula errada, inventário errado...
		darkRoomPerMinute = 0.5, -- por circuito apagado
		-- equipes maiores geram mais, com retorno decrescente: 1 pessoa 1.0x ... 6 pessoas 1.35x
		crewScale = { 1.0, 1.08, 1.15, 1.22, 1.29, 1.35 },
	},

	Noise = {
		-- volume 0..100; alcance em studs = volume * reach
		reach = 1.1,
		crouch = 3,
		walk = 11,
		run = 30,
		doorOpen = 18,
		doorSlam = 45,
		radio = 24,
		voice = 20, -- mensagem rápida sem rádio
		metronome = 26,
		flareHiss = 28,
		flash = 42,
		crowbar = 60,
		cut = 38,
		generator = 52,
		alarm = 90,
		drop = 16,
		phone = 50,
		repair = 22,
	},

	Inventory = {
		slots = 4,
		maxWeight = 14,
		maxSlots = 6, -- com melhorias
	},

	Interact = {
		distance = 9,
		tolerance = 5, -- folga de latência na checagem do servidor
		perSecond = 8,
	},

	Radio = {
		voiceRange = 60, -- sem rádio, só quem está perto ouve
		cooldown = 1.2,
		callNameCooldown = 4,
	},

	Rewards = {
		xpExtract = 60,
		xpBlank = 45,
		xpTask = 40,
		xpRescue = 30,
		xpSecret = 80,
		xpDocument = 12,
		payBase = 40,
		payBlank = 90,
		payTask = 55,
		payPerfectReport = 160,
		payHazard = 90, -- adicional de insalubridade: cheio com Vacância 100. Ficar mais tempo é escolha, e paga
		lostShare = 0.35, -- fração do saque da equipe paga a quem não voltou
		emptyHandedShare = 0.5,
	},

	-- Teto de luzes com sombra por qualidade, no cliente
	Lights = {
		low = { active = 6, shadows = 0, distance = 60 },
		medium = { active = 12, shadows = 2, distance = 85 },
		high = { active = 22, shadows = 6, distance = 120 },
	},
}

return Balance
