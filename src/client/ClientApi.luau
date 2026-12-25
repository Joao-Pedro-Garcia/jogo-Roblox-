--!strict
--[[
	ClientApi — assinaturas dos controladores do cliente. Cada um é um ModuleScript em Client/Controllers.
	Acesso: local C = require(script.Parent.Parent.Controllers.Registry)? NÃO. Use:  local C = require(script.Parent.Parent.Registry)
	Ciclo: init(self) → start(self). `render(self, dt)` (opcional) é chamado por quadro, depois da câmera padrão.
	Tudo que é estado importante vem do servidor (atributos, Net). O cliente só mostra e pede.
]]
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Types = require(Shared.Types)
local Signal = require(Shared.Util.Signal)

export type AnySignal = Signal.Signal<...any>

export type State = {
	Changed: AnySignal, -- (key) : "phase" | "inventory" | "clipboard" | "profile" | "status" | "hand" | "vacancy" | "settings"
	phase: string,
	facility: string,
	inventory: Types.InventorySnapshot,
	clipboard: { [string]: any }?,
	profile: { [string]: any }?,
	settings: {
		sensitivity: number,
		headBob: number,
		captions: boolean,
		quality: string,
		reduceFlashes: boolean,
		lightScenes: boolean,
		volume: number,
		fov: number,
	},
	status: (self: State) -> string, -- atributo Status do jogador local
	inExpedition: (self: State) -> boolean,
	hand: (self: State) -> Types.ItemStack?, -- item na mão (previsto localmente)
	setSetting: (self: State, key: string, value: any) -> (),
}
export type Input = {
	-- ações: "Run" "Crouch" "UsePrimary" "UseSecondary" "Drop" "Clipboard" "Radio" "Slot1".."Slot6" "Empty" "NextSlot" "PrevSlot" "Menu" "Back"
	Began: AnySignal, -- (action)
	Ended: AnySignal, -- (action)
	DeviceChanged: AnySignal, -- (device)
	device: string, -- "touch" | "keyboard" | "gamepad"
	down: (self: Input, action: string) -> boolean,
	label: (self: Input, action: string) -> string, -- "E", "Ⓧ", "TOQUE"
	capture: (self: Input, reason: string, active: boolean) -> (), -- painel aberto: solta o mouse e trava ações de jogo
	captured: (self: Input) -> boolean,
}
export type Movement = {
	stamina: number, -- 0..1
	stance: string, -- "walk" | "run" | "crouch"
	speed: number,
	lock: (self: Movement, reason: string, locked: boolean) -> (),
	pull: (self: Movement, direction: Vector3?, strength: number) -> (), -- Acompanhante puxando
}
export type CameraFx = {
	shake: (self: CameraFx, amount: number, seconds: number) -> (),
	kick: (self: CameraFx, pitch: number, yaw: number) -> (),
	fov: (self: CameraFx, delta: number, seconds: number) -> (),
	-- cinemática: fn(t, dt) -> CFrame por quadro; nil devolve a câmera ao jogador com transição suave
	cinematic: (self: CameraFx, fn: ((t: number, dt: number) -> CFrame)?, blend: number?) -> (),
	active: (self: CameraFx) -> boolean,
}
export type Viewmodel = {
	setHidden: (self: Viewmodel, reason: string, hidden: boolean) -> (),
	play: (self: Viewmodel, animation: string) -> (), -- "use" "place" "pickup" "raise" "stamp" "wind" "throw" "give" "read"
	holdHand: (self: Viewmodel, active: boolean, grip: number?) -> (), -- a mão pálida que segura a sua
}
export type Audio = {
	play: (self: Audio, name: string, where: (Vector3 | Instance)?, options: { [string]: any }?) -> any, -- options: volume, speed, maxDistance
	loop: (self: Audio, name: string, where: (Vector3 | Instance)?, options: { [string]: any }?) -> any, -- handle: :volume(v, t) :stop(t)
	muffle: (self: Audio, reason: string, amount: number) -> (), -- 0..1 (Surdina, captura, escondido)
	duck: (self: Audio, group: string, amount: number, seconds: number) -> (),
}
export type Lights = {
	-- luzes do mapa: liga, pisca, apaga; orçamento por qualidade
	suppress: (self: Lights, position: Vector3, radius: number, seconds: number) -> (),
	roomLit: (self: Lights, roomId: number) -> boolean,
}
export type Fx = { emit: (self: Fx, kind: string, where: CFrame, data: { [string]: any }?) -> () }
export type Perception = { distort: (self: Perception, amount: number) -> () }
export type CreatureView = {
	list: (self: CreatureView) -> { { id: string, kind: string, position: Vector3, state: string, model: Model? } },
	rig: (self: CreatureView, id: string) -> any?, -- para a cinemática de captura assumir as juntas
	frame: (self: CreatureView, id: string) -> CFrame?,
}
export type CaptureView = {
	active: (self: CaptureView) -> boolean,
	victim: (self: CaptureView) -> boolean, -- sou eu quem está preso?
	victimOf: (self: CaptureView, creatureId: string) -> boolean,
	list: (
		self: CaptureView
	) -> { { userId: number, kind: string, position: Vector3, left: number, solo: boolean, t: number, last: number, batch: number } },
}
export type UI = {
	-- telas: "Menu" "Hud" "Reader" "Clipboard" "Radio" "Results" "Map" "Requisition" "Counter" "Workshop" "Collection" "Wardrobe"
	-- "TaskClock" "TaskConsole" "TaskInventory" "Settings" "Spectator" "Deploy"
	open: (self: UI, screen: string, data: any?) -> (),
	close: (self: UI, screen: string?) -> (),
	isOpen: (self: UI, screen: string?) -> boolean,
	toast: (self: UI, text: string, style: string?) -> (),
	caption: (self: UI, speaker: string?, text: string, seconds: number?) -> (),
	fade: (self: UI, target: number, seconds: number, color: Color3?) -> (), -- 0 = visível, 1 = preto
}

export type Controllers = {
	Order: { string },
	State: State,
	Input: Input,
	Movement: Movement,
	CameraFx: CameraFx,
	Viewmodel: Viewmodel,
	Audio: Audio,
	Lights: Lights,
	Fx: Fx,
	Perception: Perception,
	CreatureView: CreatureView,
	CaptureView: CaptureView,
	UI: UI,
	-- sem API pública: Interaction, DoorView, Ambience, Spectator, Crew3D (equipamento e agachar dos colegas)
}

return {}
