--!strict
--[[
	Api — assinaturas de TODOS os serviços do servidor. É o contrato entre os módulos.
	Cada serviço é um ModuleScript em Server/Services que devolve uma tabela com estes métodos (chamados com ":").
	Acesso: local S = require(script.Parent.Parent.Services)  -->  S.Inventory:give(player, "radio")
	Nunca faça require direto de outro serviço (evita dependência circular).

	CICLO DE VIDA (todos opcionais), chamado por Session/Main na ordem de Services.Order:
	  init(self)               uma vez, antes de tudo (criar tabelas, registrar Net.on)
	  start(self)              uma vez, depois que todos fizeram init (pode usar os outros serviços)
	  playerAdded(self, p) / playerRemoving(self, p)
	  onExpedition(self, exp)  mapa pronto, jogadores ainda na descida
	  onBegin(self, exp)       jogadores no chão, relógio correndo
	  tick(self, exp, dt)      chamado a cada `rate` segundos (campo rate, padrão 0.25) durante a expedição
	  onFinish(self, exp)      expedição terminou (antes dos resultados)
	  onCleanup(self, exp)     destruir tudo (exp.trove já limpa instâncias registradas nele)

	POSIÇÕES: em tempo de jogo, tudo é Vector3 no ESPAÇO DO MUNDO. O layout é local: use exp.world:toWorld / :toLocal.
]]
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Types = require(Shared.Types)
local Trove = require(Shared.Util.Trove)
local Signal = require(Shared.Util.Signal)
local Rng = require(Shared.Util.Rng)

export type Trove = Trove.Trove
export type AnySignal = Signal.Signal<...any>

-- Navegação (Shared/Gen/Nav): trabalha em coordenadas LOCAIS (x, z). Quem quer mundo usa S.Creatures ou converte.
export type Nav = {
	roomAt: (self: Nav, x: number, z: number) -> number, -- id da sala, 0 = fora
	floorAt: (self: Nav, x: number, z: number) -> number, -- altura do piso
	walkable: (self: Nav, x: number, z: number) -> boolean,
	nearestWalkable: (self: Nav, x: number, z: number, maxRadius: number?) -> (number?, number?),
	-- caminho em pontos locais (Vector3 com y do piso). blocked(doorId) -> true se a porta não pode ser atravessada.
	path: (self: Nav, fromX: number, fromZ: number, toX: number, toZ: number, blocked: ((doorId: number) -> boolean)?) -> { Vector3 }?,
	-- distância aproximada pelo grafo de portas (barata); math.huge se não há rota
	distance: (self: Nav, fromX: number, fromZ: number, toX: number, toZ: number, blocked: ((doorId: number) -> boolean)?) -> number,
	randomPoint: (self: Nav, roomId: number, rng: Rng.Rng) -> (number, number),
	roomPath: (self: Nav, fromRoom: number, toRoom: number, blocked: ((doorId: number) -> boolean)?) -> { number }?, -- ids de portas
	doorsOf: (self: Nav, roomId: number) -> { number },
	-- visão reta sem parede (portas fechadas bloqueiam se closed(doorId) for true)
	sees: (self: Nav, fromX: number, fromZ: number, toX: number, toZ: number, closed: ((doorId: number) -> boolean)?) -> boolean,
}

-- Mundo construído (Server/World/WorldBuilder)
export type WorldHandle = {
	layout: Types.Layout,
	origin: CFrame,
	root: Folder, -- Workspace.Expedicao
	rooms: { [number]: Folder },
	doors: { [number]: Model }, -- atributos: DoorId, Open(bool), Dir(1|-1), Locked(string|""), Occupied(bool), Kind ; tag "Porta"
	props: { [number]: Model }, -- atributos: PropId, Kind ; PrimaryPart sempre existe
	lights: { [number]: Model }, -- atributos: LightId, Mode ("on"|"flicker"|"dead"|"off"), Room ; tag "Luminaria"
	toWorld: (self: WorldHandle, localPosition: Vector3) -> Vector3,
	toLocal: (self: WorldHandle, worldPosition: Vector3) -> Vector3,
	spotCFrame: (self: WorldHandle, spotId: number) -> CFrame, -- mundo; frente = LookVector
	destroy: (self: WorldHandle) -> (),
}

export type PersonalStats = {
	documents: number,
	artifacts: number,
	value: number,
	rescues: number,
	captures: number,
	tasks: number,
	secrets: number,
	names: number,
	distance: number,
	resourcesUsed: number,
	creaturesEscaped: { [string]: boolean },
	creaturesSeen: { [string]: boolean },
}

export type CrewMember = {
	player: Player,
	userId: number,
	name: string, -- DisplayName
	status: string, -- "active" | "captured" | "absent" | "extracted" | "left"
	presence: number,
	rescuesLeft: number,
	roomId: number, -- atualizado a 4 Hz
	position: Vector3, -- mundo, última conhecida
	look: Vector3, -- direção do olhar (enviada pelo cliente, validada)
	stance: string, -- "walk" | "run" | "crouch"
	speed: number, -- medida pelo servidor
	erased: boolean, -- nome perdido para a Arquivista (resultado mostra ▇▇▇▇)
	bandaged: boolean, -- já usou a recuperação de Presença
	joinedAt: number,
	outcome: string?, -- preenchido na extração
	stats: PersonalStats,
}

export type Expedition = {
	id: string,
	seed: number,
	facility: string,
	layout: Types.Layout,
	world: WorldHandle,
	nav: Nav,
	rng: Rng.Rng,
	trove: Trove,
	startedAt: number, -- workspace:GetServerTimeNow(); 0 até onBegin
	elapsed: (self: Expedition) -> number,
	over: boolean,
	vacancyPeak: number,
	secretFound: string?,
	finale: boolean, -- ato final ativo
	reason: string?,
}

-- ===== Serviços =====
export type Session = {
	phase: string, -- "base" | "deploying" | "expedition" | "results"
	exp: Expedition?,
	PhaseChanged: AnySignal, -- (phase)
	launch: (self: Session, facility: string, players: { Player }, seed: number?) -> boolean,
	finish: (self: Session, reason: string) -> (), -- "extracted" | "lost" | "abandoned" | "timeout"
	canJoinLate: (self: Session) -> boolean,
}

export type Interact = {
	-- cria um ProximityPrompt (Style Custom) com validação no servidor (distância, status, frequência)
	add: (self: Interact, target: Instance, spec: InteractSpec) -> InteractHandle,
}
export type InteractSpec = {
	action: string, -- verbo na etiqueta: "PEGAR"
	object: string?, -- "Máquina de Escrever"
	hold: number?, -- segundos segurando (0 = toque)
	holdFor: ((player: Player) -> number)?, -- reservado: ajuste por jogador (melhoria "mãos firmes")
	distance: number?,
	lineOfSight: boolean?,
	secondary: boolean?, -- usa a segunda tecla (F / botão B) quando há dois prompts no mesmo objeto
	place: string?, -- "expedition" (padrão) | "base"
	can: ((player: Player) -> (boolean, string?))?, -- string = motivo mostrado em Toast
	run: ((player: Player) -> ())?,
	holding: ((player: Player, isHolding: boolean) -> ())?, -- pedal, manivela, correias
	enabled: boolean?,
	freeHands: boolean?, -- precisa das mãos: o item volta sozinho para o bolso (e a mão fica vazia depois)
}
export type InteractHandle = {
	prompt: ProximityPrompt,
	setEnabled: (self: InteractHandle, enabled: boolean) -> (),
	setText: (self: InteractHandle, action: string, object: string?) -> (),
	destroy: (self: InteractHandle) -> (),
}

export type Inventory = {
	HandChanged: AnySignal, -- (player, ItemStack?)
	snapshot: (self: Inventory, player: Player) -> Types.InventorySnapshot,
	equipLoadout: (self: Inventory, player: Player) -> (), -- no início da expedição
	hand: (self: Inventory, player: Player) -> Types.ItemStack?, -- o que está NAS MÃOS (slot selecionado ou objeto grande)
	emptyHanded: (self: Inventory, player: Player) -> boolean,
	has: (self: Inventory, player: Player, id: string) -> Types.ItemStack?,
	hasEffect: (self: Inventory, player: Player, effect: string) -> boolean, -- carrega artefato com este effect
	items: (self: Inventory, player: Player) -> { Types.ItemStack }, -- inclui o objeto grande
	give: (self: Inventory, player: Player, stack: Types.ItemStack) -> (boolean, string?), -- respeita espaço; string = motivo
	newStack: (self: Inventory, id: string) -> Types.ItemStack,
	remove: (self: Inventory, player: Player, uid: string) -> Types.ItemStack?,
	transfer: (self: Inventory, from: Player, to: Player, uid: string) -> boolean, -- "Dar objeto": entra direto na mão
	useCharge: (self: Inventory, player: Player, uid: string, uses: number?) -> boolean, -- gasta uso; false se acabou
	drop: (self: Inventory, player: Player, slot: number) -> (),
	dropAll: (self: Inventory, player: Player, position: Vector3) -> (),
	weight: (self: Inventory, player: Player) -> (number, number),
	clear: (self: Inventory, player: Player) -> (),
	sync: (self: Inventory, player: Player) -> (),
}

export type Equipment = {
	-- efeito de cada item ao usar; bateria; objetos colocados no chão
	isOn: (self: Equipment, player: Player, id: string) -> boolean, -- ligado e com carga (na mão, ou no bolso se for rádio)
	turnOff: (self: Equipment, player: Player, id: string?) -> (),
	lightsNear: (self: Equipment, position: Vector3, radius: number) -> number, -- lanternas/lampiões/sinalizadores acesos no raio
	placedNear: (self: Equipment, position: Vector3, id: string, radius: number) -> Instance?,
	showingBadge: (self: Equipment, player: Player) -> boolean,
	stampedUntil: (self: Equipment, player: Player) -> number, -- server time até quando o nome está carimbado
}

export type Loot = {
	remaining: (self: Loot, roomId: number) -> number, -- objetos ainda no lugar
	taken: (self: Loot, roomId: number) -> number, -- objetos retirados da sala (líquido de devoluções)
	dropAt: (self: Loot, stack: Types.ItemStack, position: Vector3, by: Player?) -> Instance,
	-- devolver na sala (soleira do Inquilino, vaga da estante). Baixa a Vacância. true se aceito.
	giveBack: (self: Loot, player: Player, stack: Types.ItemStack, roomId: number) -> boolean,
}

export type Radio = {
	say: (self: Radio, player: Player, lineId: string, target: Player?) -> (),
	curator: (self: Radio, text: string, delay: number?) -> (), -- a Curadoria fala com quem tem rádio ligado (ou alto-falante)
	fake: (self: Radio, listener: Player, asPlayer: Player?, text: string) -> (), -- sem “Câmbio.”
	loudspeaker: (self: Radio, text: string, position: Vector3?) -> (),
}

export type Doors = {
	Changed: AnySignal, -- (doorId)
	isOpen: (self: Doors, id: number) -> boolean,
	isLocked: (self: Doors, id: number) -> boolean,
	open: (self: Doors, id: number, by: Player?) -> boolean,
	close: (self: Doors, id: number, by: Player?, slam: boolean?) -> boolean,
	lock: (self: Doors, id: number, kind: string) -> (),
	unlock: (self: Doors, id: number) -> (),
	wedged: (self: Doors, id: number) -> boolean, -- com calço
	setOccupied: (self: Doors, roomId: number, occupied: boolean, truth: boolean?) -> (), -- muda a placa LIVRE/OCUPADO
	blockedFor: (self: Doors, creatureKind: string) -> (doorId: number) -> boolean, -- para nav:path
	closedForSight: (self: Doors) -> (doorId: number) -> boolean, -- para nav:sees
	force: (self: Doors, id: number, seconds: number) -> boolean, -- criatura força a porta (yield); true se cedeu
	near: (self: Doors, position: Vector3, radius: number) -> number?,
}

export type Power = {
	isOn: (self: Power, circuit: string) -> boolean,
	set: (self: Power, circuit: string, on: boolean) -> (),
	roomLit: (self: Power, roomId: number) -> boolean,
	setRoom: (self: Power, roomId: number, on: boolean) -> (), -- interruptor
	flicker: (self: Power, roomId: number, seconds: number) -> (),
	blackout: (self: Power, roomIds: { number }, seconds: number) -> (),
	alarm: (self: Power, on: boolean) -> (),
}

export type Noise = {
	Emitted: AnySignal, -- ({ position, loudness, kind, source: Player?, at })
	emit: (self: Noise, position: Vector3, loudness: number, kind: string, source: Player?) -> (),
	continuous: (self: Noise, getPosition: () -> Vector3?, loudness: number, kind: string, source: Player?) -> () -> (), -- devolve função que para
	level: (self: Noise, position: Vector3) -> number, -- volume percebido agora (contínuos + últimos 1.5 s)
	silence: (self: Noise, player: Player) -> number, -- segundos seguidos em silêncio
}

export type Vacancy = {
	BandChanged: AnySignal, -- (band 0..3, previous)
	value: number,
	add: (self: Vacancy, amount: number, reason: string, player: Player?) -> (),
	band: (self: Vacancy) -> number,
}

export type Crew = {
	StatusChanged: AnySignal, -- (member, status, previous)
	member: (self: Crew, player: Player) -> CrewMember?,
	all: (self: Crew) -> { CrewMember },
	active: (self: Crew) -> { CrewMember }, -- status "active"
	setStatus: (self: Crew, player: Player, status: string) -> (),
	losePresence: (self: Crew, player: Player) -> number,
	restorePresence: (self: Crew, player: Player) -> boolean,
	stat: (self: Crew, player: Player, key: string, delta: number) -> (),
	escaped: (self: Crew, player: Player, creatureKind: string) -> (), -- sobreviveu a um encontro
	teleport: (self: Crew, player: Player, cframe: CFrame) -> (), -- único jeito legítimo de mover jogador (avisa o Guard)
	freeze: (self: Crew, player: Player, cframe: CFrame?) -> (), -- ancora (captura)
	unfreeze: (self: Crew, player: Player, cframe: CFrame?) -> (),
	hidden: (self: Crew, player: Player) -> number?, -- id do spot "hide" onde está escondido
	alone: (self: Crew, player: Player, radius: number) -> boolean,
	anyoneSees: (self: Crew, position: Vector3, angle: number, range: number) -> { Player }, -- olhar + linha de visão
}

export type CaptureSpec = {
	creature: string,
	creatureId: string,
	cframe: CFrame, -- referência da cena no chão, frente = para onde a vítima olha
	grabData: { [string]: any }?, -- vai no evento "grab" para as cinemáticas
	-- depois da cinemática de captura: posicionar a vítima e criar a condição de resgate. Pode definir state.data.
	onHold: (state: CaptureState) -> (),
	onDeath: ((state: CaptureState) -> ())?, -- a cinemática de morte começou
	onEnd: ((state: CaptureState, outcome: string) -> ())?, -- "rescued" | "death" | "cancelled"
	hold: number?, -- sobrepõe Config.Creatures[kind].hold
}
export type CaptureState = {
	player: Player,
	member: CrewMember,
	spec: CaptureSpec,
	phase: string, -- "grab" | "hold" | "rescue" | "death"
	t0: number,
	deadline: number,
	cframe: CFrame, -- onde a vítima está presa
	trove: Trove,
	data: { [string]: any },
	helpers: { [Player]: boolean },
}
export type Capture = {
	begin: (self: Capture, player: Player, spec: CaptureSpec) -> boolean, -- false se já capturado/ausente
	of: (self: Capture, player: Player) -> CaptureState?,
	hold: (self: Capture, player: Player, cframe: CFrame, data: { [string]: any }?) -> (), -- move o cativo e reenvia o evento "hold"
	rescue: (self: Capture, player: Player, by: { Player }) -> (),
	kill: (self: Capture, player: Player) -> (),
	cancel: (self: Capture, player: Player) -> (),
}

export type Creature = {
	id: string,
	kind: string,
	root: BasePart, -- Workspace.Criaturas/<id>. Atributos: Kind, State, StateAt, Target(UserId|0), Seed, Data(JSON opcional)
	position: Vector3,
	facing: Vector3,
	state: string,
	stateAt: number,
	alive: boolean,
	trove: Trove,
	data: { [string]: any },
}
export type Creatures = {
	spawn: (self: Creatures, kind: string, position: Vector3?) -> Creature?,
	despawn: (self: Creatures, id: string) -> (),
	list: (self: Creatures) -> { Creature },
	find: (self: Creatures, kind: string) -> Creature?,
	near: (self: Creatures, position: Vector3, radius: number) -> { Creature },
	-- avisa os cérebros. Eventos: "itemTaken"{roomId, player, stack}, "itemReturned"{roomId, player}, "flash"{player, position, direction},
	-- "flare"{position}, "nameCalled"{target, by}, "stamped"{player}, "itemGiven"{from, to, stack}, "badge"{player}, "doorOpened"{doorId, by},
	-- "documentRead"{player, roomId}, "hid"{player, spotId}, "metronome"{position, on}, "extraction"{roomId}
	event: (self: Creatures, name: string, data: { [string]: any }) -> (),
	-- 0..1: quão perigosa está a situação do jogador agora (música, coração)
	threat: (self: Creatures, player: Player) -> number,
}

export type Investigation = {
	report: Types.Report,
	collect: (self: Investigation, player: Player, placement: Types.Placement) -> (),
	setBlank: (self: Investigation, player: Player, field: string, value: string) -> boolean,
	grade: (self: Investigation) -> { who: boolean, where: boolean, what: boolean },
	count: (self: Investigation) -> number, -- documentos coletados na expedição
	hasRule: (self: Investigation, number: number) -> boolean,
	clipboard: (self: Investigation) -> { [string]: any },
	sync: (self: Investigation, player: Player?) -> (),
}

export type Tasks = {
	Completed: AnySignal, -- (taskId, players)
	list: (self: Tasks) -> { { id: string, done: boolean, progress: string } },
	isDone: (self: Tasks, id: string) -> boolean,
	doneCount: (self: Tasks) -> number,
}

export type Extraction = {
	exits: (self: Extraction) -> { { id: string, roomId: number, official: boolean, state: string, eta: number? } },
	-- estados: "locked" | "ready" | "calling" | "open" | "departing" | "gone"
}

export type Secrets = { found: (self: Secrets) -> string? }
export type Director = { tension: (self: Director) -> number } -- 0..1; ritmo da expedição, eventos ambientes

export type Results = {
	build: (self: Results, exp: Expedition) -> Types.ResultPayload, -- calcula e PAGA (idempotente por exp.id)
}

export type Profiles = {
	Loaded: AnySignal, -- (player)
	get: (self: Profiles, player: Player) -> Types.Profile?, -- nil enquanto carrega ou se falhou
	update: (self: Profiles, player: Player, fn: (profile: Types.Profile) -> ()) -> boolean, -- altera e agenda salvamento
	snapshot: (self: Profiles, player: Player) -> { [string]: any }, -- resumo para o cliente
	upgrade: (self: Profiles, player: Player, id: string) -> number, -- nível de uma melhoria (0 se nenhuma)
	saveNow: (self: Profiles, player: Player) -> boolean,
}

export type Base = {
	spawn: (self: Base, player: Player) -> (), -- carrega/teleporta o personagem para o Depósito 9
	host: (self: Base) -> Player?, -- dono da base exibida
	selected: string, -- instalação escolhida
}

export type Guard = {
	allowTeleport: (self: Guard, player: Player, seconds: number?) -> (),
	flag: (self: Guard, player: Player, what: string, weight: number?) -> (),
}

export type World = {
	build: (self: World, layout: Types.Layout, origin: CFrame) -> WorldHandle, -- faz task.wait() em fatias
}

export type Log = {
	info: (self: Log, tag: string, message: string) -> (),
	warn: (self: Log, tag: string, message: string) -> (),
	error: (self: Log, tag: string, message: string) -> (),
}

export type Services = {
	Order: { string },
	Log: Log,
	Profiles: Profiles,
	Guard: Guard,
	World: World,
	Session: Session,
	Interact: Interact,
	Power: Power,
	Doors: Doors,
	Noise: Noise,
	Vacancy: Vacancy,
	Crew: Crew,
	Inventory: Inventory,
	Equipment: Equipment,
	Loot: Loot,
	Radio: Radio,
	Investigation: Investigation,
	Tasks: Tasks,
	Secrets: Secrets,
	Capture: Capture,
	Creatures: Creatures,
	Director: Director,
	Extraction: Extraction,
	Results: Results,
	Base: Base,
}

return {}
