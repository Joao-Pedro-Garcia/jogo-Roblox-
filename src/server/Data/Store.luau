--!strict
--[[
	Store — motor de salvamento. Uma chave por jogador, com TRAVA DE SESSÃO: só um servidor por vez grava um perfil.

	REGISTRO GUARDADO: { data = perfil, rev = número da gravação, lock = { server, session, beat }?, stamp = id da última gravação }

	GARANTIAS
	  * Nada é gravado sem ter sido carregado: gravação só acontece com a sessão "active", dona da trava.
	  * Trava viva de outro servidor nunca é tomada. Trava sem batimento por LOCK_EXPIRES segundos (servidor que caiu) pode ser.
	  * Se a trava for perdida, este servidor para de gravar na hora (o UpdateAsync confere antes de escrever).
	  * Uma chamada que "falhou" pode ter gravado mesmo assim: `stamp` reconhece a própria escrita na repetição.
	  * Sem conseguir abrir, a sessão vira "unsaved": dá para jogar, nada é gravado, e o motor continua tentando reabrir.
	    Ao reabrir, o que foi feito fica se ninguém gravou nesse meio-tempo (mesma `rev`); senão vale o que está guardado.

	O relógio, a espera e o DataStore entram por fora para o motor ser testado com tempo virtual.
]]
local Types = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Types)
local Template = require(script.Parent.Template)

export type DataStoreLike = {
	UpdateAsync: (self: any, key: string, transform: (old: any) -> ...any) -> ...any,
	SetAsync: (self: any, key: string, value: any, userIds: { number }?) -> any,
}
export type Env = {
	dataStore: DataStoreLike,
	serverId: string,
	clock: () -> number, -- monotônico, para esperas
	time: () -> number, -- hora do mundo em segundos, comparável entre servidores
	wait: (seconds: number) -> (),
	spawn: (fn: () -> ()) -> (),
	budget: () -> number, -- pedidos de leitura+escrita que ainda cabem neste minuto
	log: (level: string, message: string) -> (),
}
export type Session = {
	userId: number,
	key: string,
	id: string,
	status: string, -- "loading" | "active" | "unsaved" | "closed"
	reason: string?, -- por que está "unsaved": "locked" | "offline" | "future" | "backup" | "lost"
	data: Types.Profile?,
	rev: number,
	baseKnown: boolean, -- `rev` corresponde a algo realmente lido
	dirty: boolean,
	due: number, -- próximo salvamento (ou próxima tentativa de reabrir)
	lastSave: number,
	busy: boolean,
	leaving: boolean,
	writes: number,
	onWaiting: (() -> ())?,
	onChanged: ((session: Session, what: string) -> ())?, -- "active" | "unsaved" | "reloaded"
}

local Store = {}
Store.__index = Store

Store.AUTOSAVE = 90
Store.SPREAD = 30 -- desvio máximo por jogador, para não gravar todo mundo junto
Store.LOCK_EXPIRES = 600
Store.OPEN_LIMIT = 45 -- quanto tempo o jogador espera antes de entrar no modo "sem salvar"
Store.CLOSE_LIMIT = 25 -- o Roblox dá 30 s no fechamento
Store.REOPEN_EVERY = 60
Store.RETRY_SAVE = 20
Store.SOON = 15 -- intervalo mínimo entre gravações pedidas por mudanças importantes
local DELAYS = { 1, 2, 4, 8, 10 }
local SAVE_TRIES = 5
local CLOSING_DELAY = 0.75
local BUDGET_WAIT = 12
local POLL = 0.25

type Envelope = { data: any, rev: number, lock: { server: string, session: string, beat: number }?, stamp: string? }

function Store.new(env: Env): any
	return setmetatable({
		env = env,
		sessions = {} :: { [number]: Session },
		serial = 0,
		closeAt = nil :: number?,
	}, Store)
end

function Store.key(userId: number): string
	return tostring(userId)
end

-- Interpreta o que está na chave. O que não tem o formato do registro é tratado como dado bruto, jamais descartado.
local function envelope(old: any): Envelope
	if type(old) ~= "table" or type(old.rev) ~= "number" then
		return { data = old, rev = 0 }
	end
	local lock = old.lock
	if type(lock) ~= "table" or type(lock.server) ~= "string" or type(lock.session) ~= "string" or type(lock.beat) ~= "number" then
		lock = nil
	end
	return { data = old.data, rev = old.rev, lock = lock, stamp = if type(old.stamp) == "string" then old.stamp else nil }
end

local function isFuture(data: any): boolean
	return type(data) == "table" and type(data.version) == "number" and data.version > Template.VERSION
end

-- Trava viva de OUTRO servidor. A deste mesmo servidor só pode ser sobra de uma sessão já encerrada (`open` espera a anterior).
function Store:_foreign(lock: any): boolean
	if not lock or lock.server == self.env.serverId then
		return false
	end
	-- diferença absoluta: um batimento "no futuro" além do prazo é lixo, não uma trava viva
	return math.abs(self.env.time() - lock.beat) < Store.LOCK_EXPIRES
end

function Store:_notify(session: Session, what: string)
	if session.onChanged then
		session.onChanged(session, what)
	end
end

function Store:_delay(attempt: number): number
	if self.closeAt then
		return CLOSING_DELAY
	end
	return DELAYS[math.min(attempt, #DELAYS)] * (0.85 + 0.3 * ((self.serial * 7 + attempt * 3) % 10) / 10)
end

-- Espera caber no orçamento de pedidos. No fechamento não espera: a fila do próprio Roblox é a última chance.
function Store:_afford(): boolean
	local limit = self.env.clock() + BUDGET_WAIT
	while self.env.budget() < 1 do
		if self.closeAt then
			return true
		end
		if self.env.clock() >= limit then
			return false
		end
		self.env.wait(1)
	end
	return true
end

-- Uma tentativa de tomar a trava. "ok" | "locked" | "future" | "error"
function Store:_acquire(session: Session): (string, Envelope?)
	if not self:_afford() then
		return "error", nil
	end
	local outcome, found = "error", nil :: Envelope?
	local ok, err = pcall(function()
		self.env.dataStore:UpdateAsync(session.key, function(old: any): ...any
			local current = envelope(old)
			found = current
			if isFuture(current.data) then
				outcome = "future"
				return nil
			end
			if self:_foreign(current.lock) then
				outcome = "locked"
				return nil
			end
			outcome = "ok"
			return {
				data = current.data,
				rev = current.rev,
				stamp = current.stamp,
				lock = { server = self.env.serverId, session = session.id, beat = self.env.time() },
			}, { session.userId }
		end)
	end)
	if not ok then
		self.env.log("warn", `abrir {session.key}: {err}`)
		return "error", nil
	end
	return outcome, if found then { data = Template.copy(found.data), rev = found.rev, lock = found.lock, stamp = found.stamp } else nil
end

function Store:_backup(session: Session, raw: any, damaged: { string }): boolean
	local key = `{session.key}_avaria_{self.env.time()}`
	for attempt = 1, SAVE_TRIES do
		if self:_afford() then
			local ok, err = pcall(function()
				self.env.dataStore:SetAsync(key, { raw = raw, damaged = damaged }, { session.userId })
			end)
			if ok then
				self.env.log("warn", `perfil {session.key} avariado ({table.concat(damaged, ", ")}); cópia em {key}`)
				return true
			end
			self.env.log("warn", `cópia do perfil avariado {session.key}: {err}`)
		end
		if self:_expired() then
			return false
		end
		self.env.wait(self:_delay(attempt))
	end
	return false
end

function Store:_expired(): boolean
	return self.closeAt ~= nil and self.env.clock() >= self.closeAt
end

-- Trava na mão: decide quais dados valem e ativa a sessão.
function Store:_activate(session: Session, record: Envelope)
	local profile, report = Template.open(record.data, self.env.time())
	local keepLocal = session.data ~= nil and (record.data == nil or (session.baseKnown and session.rev == record.rev))
	local hadLocal = session.data ~= nil
	session.status = "active"
	session.rev = record.rev
	session.baseKnown = true
	if #report.damaged > 0 and not self:_backup(session, record.data, report.damaged) then
		-- sem cópia de segurança, gravar por cima apagaria a única prova do que havia: solta a trava e não grava
		self:_unlock(session)
		session.data = session.data or profile
		self:_suspend(session, "backup")
		return
	end
	if not keepLocal then
		session.data = profile
	end
	session.reason = nil
	session.dirty = keepLocal or report.migrated or #report.damaged > 0
	session.lastSave = self.env.clock()
	session.due = self.env.clock() + (if session.dirty then Store.SOON else Store.AUTOSAVE + session.userId % Store.SPREAD)
	self:_notify(session, if hadLocal and not keepLocal then "reloaded" else "active")
end

function Store:_suspend(session: Session, reason: string)
	session.status = "unsaved"
	session.reason = reason
	session.due = if reason == "future" then math.huge else self.env.clock() + Store.REOPEN_EVERY
	self:_notify(session, "unsaved")
end

-- Abre o perfil (demora). Devolve a sessão já "active" ou "unsaved"; nil se o jogador saiu antes.
function Store:open(userId: number, onWaiting: (() -> ())?, onChanged: ((session: Session, what: string) -> ())?): Session?
	-- quem sai e volta depressa espera a gravação da sessão anterior terminar neste mesmo servidor
	while self.sessions[userId] do
		self.env.wait(POLL)
	end
	if self.closeAt then
		return nil
	end
	self.serial += 1
	local now = self.env.clock()
	local session: Session = {
		userId = userId,
		key = Store.key(userId),
		id = `{self.env.serverId}/{self.serial}`,
		status = "loading",
		rev = 0,
		baseKnown = false,
		dirty = false,
		due = math.huge,
		lastSave = now,
		busy = true,
		leaving = false,
		writes = 0,
		onWaiting = onWaiting,
		onChanged = onChanged,
	}
	self.sessions[userId] = session

	local limit, attempt, last, seen = now + Store.OPEN_LIMIT, 0, "error", nil :: Envelope?
	while true do
		attempt += 1
		local outcome, record = self:_acquire(session)
		last = outcome
		seen = record or seen
		if outcome == "ok" and record then
			self:_activate(session, record)
			break
		end
		if session.leaving or outcome == "future" then
			break
		end
		if outcome == "locked" and session.onWaiting then
			session.onWaiting()
			session.onWaiting = nil
		end
		local pause = self:_delay(attempt)
		if self.env.clock() + pause >= limit then
			break
		end
		self.env.wait(pause)
		if session.leaving then
			break
		end
	end
	if session.status == "loading" and not session.leaving then
		-- joga com uma cópia do que foi lido (ou um registro em branco), sem gravar nada
		session.data = (Template.open(if seen then seen.data else nil, self.env.time()))
		session.baseKnown = seen ~= nil
		session.rev = if seen then seen.rev else 0
		self:_suspend(session, if last == "error" then "offline" else last)
	end
	session.busy = false
	if session.leaving then
		return nil
	end
	return session
end

function Store:get(userId: number): Session?
	local session = self.sessions[userId]
	return if session and session.data and session.status ~= "closed" then session else nil
end

-- Troca os dados da sessão e pede uma gravação breve. false se a pessoa já está saindo: a última cópia já foi tirada.
function Store:commit(session: Session, data: Types.Profile): boolean
	if session.leaving or session.status == "closed" then
		return false
	end
	session.data = data
	session.dirty = true
	if session.status == "active" then
		session.due = math.min(session.due, math.max(self.env.clock() + 1, session.lastSave + Store.SOON))
	end
	return true
end

-- Escrita com conferência da trava. "ok" | "lost" | "error"
function Store:_write(session: Session, data: any, stamp: string, release: boolean): string
	local outcome = "error"
	local rev = session.rev
	local ok, err = pcall(function()
		self.env.dataStore:UpdateAsync(session.key, function(old: any): ...any
			local current = envelope(old)
			if current.stamp == stamp then
				outcome = "ok" -- a tentativa anterior tinha gravado
				rev = current.rev
				return nil
			end
			local lock = current.lock
			local mine = lock ~= nil and lock.session == session.id
			if (lock and not mine) or (not lock and current.rev ~= session.rev) then
				outcome = "lost"
				return nil
			end
			outcome = "ok"
			-- maior que a guardada: a `rev` nunca se repete com conteúdo diferente
			rev = math.max(current.rev, session.rev) + 1
			return {
				data = Template.copy(data),
				rev = rev,
				stamp = stamp,
				lock = if release then nil else { server = self.env.serverId, session = session.id, beat = self.env.time() },
			}, { session.userId }
		end)
	end)
	if not ok then
		self.env.log("warn", `gravar {session.key}: {err}`)
		return "error"
	end
	if outcome == "ok" then
		session.rev = rev
	end
	return outcome
end

-- Solta a trava sem mexer nos dados (perfil avariado cuja cópia não pôde ser feita).
function Store:_unlock(session: Session)
	local ok, err = pcall(function()
		self.env.dataStore:UpdateAsync(session.key, function(old: any): ...any
			local current = envelope(old)
			if not current.lock or current.lock.session ~= session.id then
				return nil
			end
			return { data = current.data, rev = current.rev, stamp = current.stamp }, { session.userId }
		end)
	end)
	if not ok then
		self.env.log("warn", `soltar {session.key}: {err}`)
	end
end

function Store:_saveLocked(session: Session, release: boolean): boolean
	local data = Template.copy(session.data)
	data.updatedAt = self.env.time()
	session.writes += 1
	session.dirty = false
	local stamp = `{session.id}#{session.writes}`
	for attempt = 1, SAVE_TRIES do
		if self:_afford() then
			local outcome = self:_write(session, data, stamp, release)
			if outcome == "ok" then
				session.lastSave = self.env.clock()
				return true
			elseif outcome == "lost" then
				self.env.log("error", `perfil {session.key}: a trava passou para outro servidor; gravação interrompida`)
				if not release then
					self:_suspend(session, "lost")
				end
				return false
			end
		elseif not release then
			break -- sem orçamento: o próximo ciclo tenta de novo
		end
		if attempt == SAVE_TRIES or self:_expired() then
			break
		end
		self.env.wait(self:_delay(attempt))
	end
	session.dirty = true
	self.env.log("error", `perfil {session.key}: não foi possível gravar agora`)
	return false
end

function Store:_enter(session: Session): boolean
	while session.busy do
		self.env.wait(POLL)
	end
	if session.status == "closed" then
		return false
	end
	session.busy = true
	return true
end

-- Grava já (demora). false se a sessão não pode gravar ou se todas as tentativas falharam.
function Store:save(session: Session): boolean
	if not self:_enter(session) then
		return false
	end
	local saved = false
	if session.status == "active" and not session.leaving then
		saved = self:_saveLocked(session, false)
		if session.status == "active" then
			session.due = self.env.clock() + (if saved then Store.AUTOSAVE else Store.RETRY_SAVE)
			if saved and session.dirty then
				session.due = self.env.clock() + Store.SOON -- mudou durante a gravação
			end
		end
	end
	session.busy = false
	return saved
end

-- Tenta sair do modo "sem salvar".
function Store:reopen(session: Session)
	if session.busy or session.status ~= "unsaved" or session.leaving then
		return
	end
	session.busy = true
	local outcome, record = self:_acquire(session)
	if outcome == "ok" and record then
		self:_activate(session, record)
	else
		session.due = if outcome == "future" then math.huge else self.env.clock() + Store.REOPEN_EVERY
	end
	session.busy = false
end

-- Última gravação e entrega da trava (demora). Pode ser chamado mais de uma vez.
function Store:close(userId: number): boolean
	local session = self.sessions[userId]
	if not session then
		return true
	end
	if session.leaving then
		while self.sessions[userId] == session do
			self.env.wait(POLL)
		end
		return true
	end
	session.leaving = true
	local saved = true
	if self:_enter(session) then
		if session.status == "active" then
			saved = self:_saveLocked(session, true)
		end
		session.status = "closed"
		session.busy = false
	end
	if self.sessions[userId] == session then
		self.sessions[userId] = nil
	end
	return saved
end

-- Chamado uma vez por segundo: salvamentos vencidos e tentativas de reabrir.
function Store:step()
	if self.closeAt then
		return
	end
	local now = self.env.clock()
	for _, session in self.sessions do
		if now >= session.due and not session.busy and not session.leaving then
			session.due = math.huge -- `save`/`reopen` remarcam ao terminar
			self.env.spawn(function()
				if session.status == "active" then
					self:save(session)
				else
					self:reopen(session)
				end
			end)
		end
	end
end

-- Fechamento do servidor: grava todos ao mesmo tempo e volta quando terminar ou quando o prazo acabar.
function Store:closeAll(): boolean
	self.closeAt = self.env.clock() + Store.CLOSE_LIMIT
	for userId in table.clone(self.sessions) do
		self.env.spawn(function()
			self:close(userId)
		end)
	end
	while next(self.sessions) do
		if self.env.clock() >= self.closeAt then
			self.env.log("error", "o servidor fechou antes de gravar todos os perfis")
			return false
		end
		self.env.wait(POLL)
	end
	return true
end

-- Altera o perfil de quem já saiu (pagamento atrasado) num único UpdateAsync. `fn` não pode esperar e precisa ser
-- repetível: o Roblox pode chamar a função de novo. false se o perfil está aberto em algum servidor ou não pôde ser lido.
function Store:edit(userId: number, fn: (profile: Types.Profile) -> ()): boolean
	-- a última gravação de quem está saindo tem de terminar antes, senão uma apagaria a outra
	while self.sessions[userId] and self.sessions[userId].leaving do
		self.env.wait(POLL)
	end
	if self.sessions[userId] then
		return false
	end
	for attempt = 1, SAVE_TRIES do
		local outcome = "error"
		local ok, err = false, "sem orçamento" :: any
		if self:_afford() then
			ok, err = pcall(function()
				self.env.dataStore:UpdateAsync(Store.key(userId), function(old: any): ...any
					local current = envelope(old)
					local lock = current.lock
					if current.data == nil or isFuture(current.data) or self.sessions[userId] or self:_foreign(lock) then
						outcome = "refused"
						return nil
					end
					local profile, report = Template.open(current.data, self.env.time())
					if #report.damaged > 0 then
						outcome = "refused" -- conserto só acontece com cópia de segurança, na próxima abertura
						return nil
					end
					fn(profile)
					profile.updatedAt = self.env.time()
					outcome = "ok"
					return { data = profile, rev = current.rev + 1, stamp = `edit/{current.rev + 1}` }, { userId }
				end)
			end)
		end
		if ok then
			return outcome == "ok"
		end
		self.env.log("warn", `ajustar perfil {userId}: {err}`)
		if attempt < SAVE_TRIES and not self:_expired() then
			self.env.wait(self:_delay(attempt))
		else
			break
		end
	end
	return false
end

return Store
