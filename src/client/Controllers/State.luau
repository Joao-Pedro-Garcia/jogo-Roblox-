--!strict
--[[
	State — o que o servidor contou, num lugar só. O único palpite local é QUAL item está na mão:
	trocar de item responde na hora e é desfeito se o servidor não confirmar.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Signal = require(Shared.Util.Signal)
local Types = require(Shared.Types)

local player = Players.LocalPlayer

local PREDICTION_TIMEOUT = 1.2 -- segundos à espera do servidor antes de desfazer a troca prevista
local SETTING_DELAY = 0.35 -- arrastar um controle deslizante vira uma mensagem só
local PLAYER_KEYS: { [string]: string } = {
	Status = "status",
	Presence = "status",
	HeldBy = "status",
	MutedUntil = "status",
	Hand = "hand",
	HandUid = "hand",
	HandOn = "hand",
	Battery = "hand",
	Uniform = "hand",
	Lamp = "hand",
	NameMask = "status",
}

-- padrão e limites de cada ajuste; o que vier do perfil fora disso é ignorado
local SETTINGS: { [string]: { default: any, min: number?, max: number?, options: { string }? } } = {
	sensitivity = { default = 1, min = 0.2, max = 3 },
	headBob = { default = 1, min = 0, max = 1 },
	captions = { default = true },
	quality = { default = "auto", options = { "auto", "low", "medium", "high" } },
	reduceFlashes = { default = false },
	lightScenes = { default = false },
	volume = { default = 0.8, min = 0, max = 1 },
	fov = { default = 72, min = 60, max = 95 },
}

local State: any = {
	Changed = Signal.new(),
	phase = "base",
	facility = "",
	startedAt = 0,
	inventory = { slots = {}, selected = 0, carry = nil, weight = 0, maxWeight = 1 } :: Types.InventorySnapshot,
	clipboard = nil,
	profile = nil,
	settings = {},
	Settings = SETTINGS,
	_predicted = nil :: number?,
	_predictedAt = 0,
	_dirty = {} :: { [string]: boolean },
	_touched = {} :: { [string]: boolean },
	_flushing = false,
}
for key, spec in SETTINGS do
	State.settings[key] = spec.default
end

local function sanitize(key: string, value: any): any
	local spec = SETTINGS[key]
	if not spec or type(value) ~= type(spec.default) then
		return nil
	end
	if type(value) == "number" then
		if value ~= value then
			return nil
		end
		return math.clamp(value, spec.min or -math.huge, spec.max or math.huge)
	elseif spec.options and not table.find(spec.options, value) then
		return nil
	end
	return value
end

function State:_setPhase(phase: string?, facility: string?)
	if phase then
		self.phase = phase
	end
	if facility then
		self.facility = facility
	end
	self.Changed:Fire("phase")
end

function State:_setInventory(snapshot: Types.InventorySnapshot?)
	if type(snapshot) ~= "table" then
		return
	end
	self.inventory = snapshot
	if self._predicted == snapshot.selected or os.clock() - self._predictedAt > PREDICTION_TIMEOUT then
		self._predicted = nil
	end
	self.Changed:Fire("inventory")
	self.Changed:Fire("hand")
end

function State:_setProfile(profile: { [string]: any }?)
	if type(profile) ~= "table" then
		return
	end
	self.profile = profile
	local changed = false
	if type(profile.settings) == "table" then
		for key, value in profile.settings do
			-- o que a pessoa mexeu nesta sessão vale mais que o perfil que ainda estava a caminho
			local clean = if self._touched[key] then nil else sanitize(key, value)
			if clean ~= nil and self.settings[key] ~= clean then
				self.settings[key] = clean
				changed = true
			end
		end
	end
	self.Changed:Fire("profile")
	if changed then
		self.Changed:Fire("settings")
	end
end

function State:init()
	Net.listen("State", function(snapshot: any)
		if type(snapshot) ~= "table" then
			return
		end
		self.startedAt = snapshot.startedAt or 0
		self:_setProfile(snapshot.profile)
		self:_setInventory(snapshot.inventory)
		self.clipboard = snapshot.clipboard
		self.Changed:Fire("clipboard")
		self:_setPhase(snapshot.phase, snapshot.facility)
	end)
	Net.listen("Phase", function(phase: string, data: any)
		if phase == "base" then
			self.clipboard = nil
			self.Changed:Fire("clipboard")
		end
		self:_setPhase(phase, if type(data) == "table" then data.facility else nil)
	end)
	Net.listen("Profile", function(profile: any)
		self:_setProfile(profile)
	end)
	Net.listen("Inventory", function(snapshot: any)
		self:_setInventory(snapshot)
	end)
	Net.listen("Clipboard", function(clipboard: any)
		self.clipboard = clipboard
		self.Changed:Fire("clipboard")
	end)
	for attribute, key in PLAYER_KEYS do
		player:GetAttributeChangedSignal(attribute):Connect(function()
			self.Changed:Fire(key)
		end)
	end
	local shared = ReplicatedStorage:FindFirstChild("State")
	if shared then
		for _, attribute in { "Vacancy", "Band", "Alarm" } do
			shared:GetAttributeChangedSignal(attribute):Connect(function()
				self.Changed:Fire("vacancy")
			end)
		end
	end
end

function State:status(): string
	return player:GetAttribute("Status") or "active"
end

function State:inExpedition(): boolean
	return player:GetAttribute("Phase") == "expedition"
end

-- Slot efetivo (previsto enquanto o servidor não responde)
function State:selected(): number
	if self._predicted then
		if os.clock() - self._predictedAt <= PREDICTION_TIMEOUT then
			return self._predicted
		end
		self._predicted = nil
	end
	return self.inventory.selected
end

function State:hand(): Types.ItemStack?
	local inventory = self.inventory
	if inventory.carry then
		return inventory.carry
	end
	local stack = inventory.slots[self:selected()]
	return if stack then stack else nil
end

-- Troca de item: 0 = mãos vazias. Repetir o mesmo número guarda o item.
function State:select(slot: number)
	local inventory = self.inventory
	if inventory.carry or slot < 0 or slot > #inventory.slots then
		return
	end
	local current = self:selected()
	if slot == current then
		slot = 0
	end
	if slot == current or (slot > 0 and not inventory.slots[slot]) then
		return
	end
	self._predicted = slot
	self._predictedAt = os.clock()
	Net.send("HandSelect", slot)
	self.Changed:Fire("hand")
	task.delay(PREDICTION_TIMEOUT + 0.05, function()
		if self._predicted == slot and os.clock() - self._predictedAt > PREDICTION_TIMEOUT then
			self._predicted = nil
			self.Changed:Fire("hand")
		end
	end)
end

-- Próximo slot ocupado na direção dada, passando pelas mãos vazias.
function State:cycle(direction: number)
	local count = #self.inventory.slots
	local index = self:selected()
	for _ = 1, count do
		index = (index + direction) % (count + 1)
		if index == 0 or self.inventory.slots[index] then
			break
		end
	end
	if index ~= self:selected() then
		self:select(index)
	end
end

function State:setSetting(key: string, value: any)
	local clean = sanitize(key, value)
	if clean == nil or self.settings[key] == clean then
		return
	end
	self.settings[key] = clean
	self._touched[key] = true
	self._dirty[key] = true
	self.Changed:Fire("settings")
	if self._flushing then
		return
	end
	self._flushing = true
	task.delay(SETTING_DELAY, function()
		self._flushing = false
		local dirty = self._dirty
		self._dirty = {}
		for name in dirty do
			Net.send("Setting", name, self.settings[name])
		end
	end)
end

return State
