--!strict
--[[
	Types — contratos de dados usados por servidor, cliente e gerador.

	ESPAÇO LOCAL DO MAPA
	  * Unidade: studs. Um ladrilho (tile) mede Balance.TILE (5) studs.
	  * O canto do terreno é (0, 0, 0); +X para a direita ("leste"), +Z para baixo ("sul").
	  * O ladrilho (tx, tz), com índice a partir de 1, cobre [ (tx-1)*5, tx*5 ] x [ (tz-1)*5, tz*5 ].
	  * Parede tem 1 stud de espessura, centrada na divisa entre ladrilhos (0.5 para cada lado).
	  * Rotação `rot` em graus ao redor de Y. Com rot = 0 a FRENTE do objeto aponta para -Z (LookVector).
	  * `y` de objeto e ponto é medido a partir do espaço local (já inclui o floorY da sala).
]]

export type Rect = { x0: number, z0: number, x1: number, z1: number } -- ladrilhos, inclusivo

export type RoomKind = "room" | "corridor" | "stairs" | "secret"

export type Room = {
	id: number,
	kind: RoomKind,
	typeId: string, -- chave em Config.RoomTypes
	sector: string, -- chave em Config.Sectors
	rect: Rect,
	floorY: number, -- altura do piso
	floorY2: number?, -- só em "stairs": altura do piso na ponta oposta (z1 ou x1)
	stairsAxis: string?, -- "x" | "z": eixo ao longo do qual a escada desce
	height: number, -- pé-direito em studs
	doors: { number }, -- ids de portas
	depth: number, -- distância em portas até a entrada
	label: string, -- texto da placa ("ENFERMARIA B")
	number: number, -- número de porta (214)
	circuit: string, -- "A" | "B" | "C": circuito elétrico
	parent: number?, -- sala que contém esta (suítes, secretas)
	tags: { [string]: boolean },
	seed: number, -- semente própria, para variação visual
}

export type DoorKind = "open" | "swing" | "double" | "sliding" | "gate" | "hidden"
export type LockKind = "key" | "crowbar" | "chain" | "power" | "code"

export type Door = {
	id: number,
	a: number, -- sala
	b: number, -- sala
	x: number, -- centro da abertura
	z: number,
	axis: string, -- "x" | "z": eixo ao longo do qual CORRE a parede que contém a porta
	width: number,
	height: number,
	floorY: number,
	kind: DoorKind,
	lock: LockKind?,
	keyId: string?, -- para lock == "key"
	code: string?, -- para lock == "code"
}

export type Prop = {
	id: number,
	kind: string, -- chave em Gen.PropDefs
	roomId: number,
	x: number,
	y: number,
	z: number,
	rot: number,
	variant: number, -- 0..999, semente de variação visual
	text: string?, -- texto exibido (placa, quadro, etiqueta)
	data: any?,
}

export type SpotKind =
	"paper" -- papel, fita, foto: superfície ao alcance
	| "loot" -- objeto pequeno/médio
	| "bigloot" -- objeto grande (duas mãos), no chão
	| "artifact" -- pedestal/vitrine de peça anômala
	| "supply" -- pilha, bandagem, fusível
	| "poster" -- parede: norma
	| "hide" -- esconderijo (armário, embaixo de cama)
	| "cabinet" -- arquivo/fichário: domínio da Arquivista
	| "bed" -- leito: Plantonista interna aqui
	| "vantage" -- ponto de aparição do Observado (vidro, fim de corredor)
	| "corner" -- canto fundo e escuro: Acompanhante leva para cá
	| "ambush" -- ponto de espera genérico de criatura
	| "task" -- ponto de tarefa; `tag` diz qual
	| "exit" -- ponto da saída; `tag` diz qual peça
	| "spawn" -- chegada dos jogadores
	| "gauge" -- medidor de Vacância na parede

export type Spot = {
	id: number,
	kind: SpotKind,
	roomId: number,
	x: number,
	y: number,
	z: number,
	rot: number,
	propId: number?,
	tag: string?,
}

export type LightFixture = "tube" | "bulb" | "cage" | "lamp" | "emergency" | "panel" | "industrial"
export type LightMode = "on" | "flicker" | "dead" | "off"

export type LightDef = {
	id: number,
	roomId: number,
	x: number,
	y: number,
	z: number,
	rot: number,
	fixture: LightFixture,
	color: { number }, -- r, g, b (0..255)
	brightness: number,
	range: number,
	mode: LightMode,
	circuit: string, -- "A" | "B" | "C" | "E" (E = emergência, bateria própria)
}

export type PlacementCategory = "evidence" | "lore" | "rule" | "valuable" | "artifact" | "fragment" | "supply" | "key" | "fuse"

export type Placement = {
	id: number,
	category: PlacementCategory,
	ref: string, -- id do documento, item, norma, pista...
	spotId: number,
	roomId: number,
	data: any?,
}

export type TaskPlan = {
	id: string, -- chave em Config.Tasks
	-- pontos usados: cada um aponta para um Spot de kind "task"
	points: { { role: string, spotId: number, roomId: number } },
	data: { [string]: any }, -- solução e parâmetros (nunca enviar ao cliente inteiro)
}

export type ExitPlan = {
	id: string, -- chave em Config.Exits
	roomId: number,
	official: boolean,
	data: { [string]: any },
}

export type Layout = {
	seed: number,
	facility: string,
	players: number,
	width: number, -- ladrilhos
	depth: number,
	grid: { number }, -- [(tx-1)*depth + tz] = id da sala, 0 = fora
	rooms: { Room }, -- indexado por id
	doors: { Door }, -- indexado por id
	props: { Prop }, -- indexado por id
	spots: { Spot }, -- indexado por id
	lights: { LightDef }, -- indexado por id
	placements: { Placement },
	tasks: { TaskPlan },
	exits: { ExitPlan },
	secret: { id: string, roomId: number, hostRoomId: number, doorId: number }?,
	entranceRoomId: number,
	case: Case,
	attempts: number,
}

-- ===== CASO (investigação) =====
export type Staff = {
	id: string,
	name: string,
	role: string,
	badge: string, -- número do crachá
	traits: { string },
	extension: string?, -- ramal
}

export type Evidence = {
	id: string, -- único na expedição
	kind: string, -- "ponto" | "escala" | "ramal" | "ligacao" | "relato" | "foto" | "fita" | "objeto"
	title: string,
	body: string, -- texto pronto
	speaks: { string }, -- quais lacunas esclarece: "who" | "where" | "what"
	style: string, -- estilo de papel: "form" | "memo" | "handwritten" | "tape" | "photo" | "terminal"
	-- dedução feita pela pista, para o validador provar que o caso tem solução
	excludesWho: { string }?, -- ids de Staff eliminados
	excludesWhere: { string }?, -- setores eliminados
	excludesWhat: { string }?, -- criaturas eliminadas
}

export type Case = {
	id: string,
	number: string, -- "OCORRÊNCIA 1983/044"
	briefing: string, -- lido no rádio na descida
	candidates: { Staff }, -- opções de QUEM
	places: { string }, -- opções de ONDE (setores)
	entities: { string }, -- opções de O QUE (criaturas)
	time: string, -- hora do ocorrido "03:17" (usada pela tarefa dos relógios)
	answer: { who: string, where: string, what: string },
	evidence: { Evidence },
}

export type Report = { who: string?, where: string?, what: string? }

-- ===== INVENTÁRIO =====
export type ItemStack = {
	uid: string,
	id: string, -- chave em Config.Items ou Config.Artifacts
	charge: number?, -- 0..1 para itens com bateria
	uses: number?, -- para itens com usos
	on: boolean?, -- ligado
	placement: number?, -- de onde saiu (saque): id do Placement, para "repor"
	room: number?, -- sala de onde saiu
}

export type InventorySnapshot = {
	slots: { ItemStack | false }, -- 1..#slots
	selected: number, -- 0 = mãos vazias
	carry: ItemStack?, -- objeto grande nas duas mãos (ocupa as mãos)
	weight: number,
	maxWeight: number,
}

-- ===== CAPTURA =====
export type CapturePhase = "grab" | "hold" | "rescue" | "death"

export type CaptureEvent = {
	phase: CapturePhase,
	kind: string, -- criatura
	creatureId: string,
	victim: number, -- UserId
	t0: number, -- workspace:GetServerTimeNow() do começo da fase
	duration: number,
	cframe: CFrame, -- referência da cena (chão, onde a vítima estava/está)
	data: { [string]: any }?, -- específico: rota da maca, parede do retrato, gaveta...
	left: number?, -- segundos até a morte (fase "hold")
	solo: boolean?, -- ninguém pode ajudar: a vítima precisa se debater
	by: { number }?, -- UserIds dos resgatadores (fase "rescue")
}

-- ===== RESULTADOS =====
export type PersonalResult = {
	userId: number,
	name: string,
	outcome: string, -- "extracted" | "emptyHanded" | "accompanied" | "absent" | "left"
	erased: boolean, -- nome levado pela Arquivista
	documents: number,
	artifacts: number,
	value: number,
	rescues: number,
	captures: number,
	tasks: number,
	secrets: number,
	names: number, -- vezes que chamou alguém pelo nome
	distance: number,
	resourcesUsed: number,
	commendation: string, -- elogio individual (nunca ranking)
	pay: number, -- vales
	xp: number, -- tempo de casa
}

export type ResultPayload = {
	expeditionId: string,
	facility: string,
	outcome: string, -- "complete" | "partial" | "lost"
	duration: number,
	vacancyPeak: number,
	report: { who: boolean, where: boolean, what: boolean, answer: { who: string, where: string, what: string } },
	tasksDone: number,
	tasksTotal: number,
	documents: number,
	secretFound: string?,
	crew: { PersonalResult },
	teamValue: number,
	countAtExit: number, -- "pessoas que saíram" (às vezes, uma a mais)
	finale: boolean?,
}

-- ===== PERFIL PERSISTENTE =====
export type Profile = {
	version: number,
	vales: number,
	xp: number,
	unlocked: { [string]: boolean }, -- itens de Config.Items
	upgrades: { [string]: number }, -- Config.Upgrades
	expansions: { [string]: boolean }, -- Config.Expansions
	cosmetics: { [string]: boolean },
	titles: { [string]: boolean },
	trophies: { [string]: number },
	equipped: { uniform: string, lamp: string, patch: string, title: string, decor: string },
	loadout: { string },
	stash: { { uid: string, id: string } }, -- objetos trazidos e ainda não vendidos
	collection: { [string]: number }, -- id -> quantas vezes trouxe
	docs: { [string]: number }, -- id -> timestamp
	rules: { [string]: boolean }, -- "1".."10"
	secrets: { [string]: boolean },
	creatures: { [string]: { seen: number, captured: number, escaped: number } },
	fragments: { [string]: boolean },
	finale: number, -- quantas vezes concluiu o ato final
	stats: { [string]: number },
	processed: { string }, -- últimas expedições já pagas (anti-duplicação)
	settings: { [string]: any },
	createdAt: number,
	updatedAt: number,
}

return {}
