--!strict
--[[
	Occurrence — a ocorrência do dia em ação. Sorteada pela semente da expedição (mesma semente, mesma ocorrência).
	Tudo que ela faz é avisado em voz alta segundos antes: a equipe perde por distração, não por surpresa injusta.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Occurrences)
local Lines: any = require(Shared.Content.Lines)
local Net = require(Shared.Net)
local Rng = require(Shared.Util.Rng)
local Api = require(script.Parent.Parent.Api)
local S = require(script.Parent.Parent.Services)
local Sfx = require(script.Parent.Parent.Sfx)

local WARNING = 9 -- segundos entre o aviso e o acontecimento
local COUNT_TIME = 7 -- duração da chamada
local STILL = 1.4 -- studs/s: abaixo disto a pessoa está parada
local GRACE = 2 -- reflexo, rede e a velocidade medida, que leva quase um segundo para baixar
local VETERAN = 2 -- expedições antes de a rotina ganhar surpresas
local ABSENCE, PRESENT = 4, -5 -- Vacância por falta; e quando todos respondem
local OUTAGE = 22

local Occurrence: any = { rate = 0.25, current = nil :: Config.Occurrence?, _exp = nil :: Api.Expedition? }

function Occurrence:pick(seed: number): Config.Occurrence?
	local rng = Rng.new(seed):fork("ocorrencia")
	if not rng:chance(Config.Chance) then
		return nil
	end
	return Config.List[rng:pick(Config.Order)]
end

-- com gente nova na equipe, dia comum: as regras do jogo já são novidade bastante
function Occurrence:seasoned(): boolean
	for _, member in S.Crew:all() do
		local profile = S.Profiles:get(member.player)
		if not profile or (profile.stats.expeditions or 0) < VETERAN then
			return false
		end
	end
	return true
end

function Occurrence:is(id: string): boolean
	return self.current ~= nil and self.current.id == id
end

-- multiplicador do pagamento de quem volta
function Occurrence:bonus(): number
	return 1 + (if self.current then self.current.bonus else 0)
end

local Run: { [string]: { warn: string, act: (self: any, exp: Api.Expedition) -> () } } = {
	chamada = {
		warn = "Chamada nominal em instantes. Fiquem onde estão.",
		act = function(self, exp)
			Sfx.all("sirene", { volume = 0.35 })
			S.Radio:loudspeaker("Contagem. Ninguém se mexe.")
			self._count = { from = exp:elapsed() + GRACE, to = exp:elapsed() + COUNT_TIME, missed = {} }
			Net.fireAll("Occurrence", { id = "chamada", seconds = COUNT_TIME })
		end,
	},
	racionamento = {
		warn = "Corte de energia em dez segundos. Quem estiver no meio do caminho, encoste na parede.",
		act = function(_self, exp)
			local ids = {}
			for id in exp.layout.rooms do
				table.insert(ids, id)
			end
			Sfx.all("energia_cai")
			S.Power:blackout(ids, OUTAGE)
		end,
	},
	corrente_de_ar = {
		warn = "Corrente de ar nos corredores. Cuidado com as mãos.",
		act = function(_self, exp)
			local shut = 0
			for id in exp.layout.doors do
				if S.Doors:isOpen(id) and exp.layout.doors[id].kind ~= "open" and not S.Doors:wedged(id) then
					if S.Doors:close(id, nil, true) then
						shut += 1
					end
				end
			end
			if shut == 0 then
				Sfx.all("estrutura_range", { volume = 0.6 })
			end
		end,
	},
	linha_cruzada = {
		warn = "",
		act = function(_self, exp)
			local crew = S.Crew:active()
			if #crew > 0 then
				S.Radio:fake(exp.rng:pick(crew).player, nil, exp.rng:pick(Lines.FakeRadio))
			end
		end,
	},
	visita = {
		warn = "",
		act = function(_self, exp)
			local crew = S.Crew:active()
			if #crew == 0 then
				return
			end
			local member = exp.rng:pick(crew)
			if member.roomId > 0 and exp.rng:chance(0.6) then
				local x, z = exp.nav:randomPoint(member.roomId, exp.rng)
				local at = exp.world:toWorld(Vector3.new(x, exp.nav:floorAt(x, z), z))
				if (at - member.position).Magnitude >= 12 then
					local face = Vector3.new(member.position.X, at.Y, member.position.Z)
					Net.fire(member.player, "Perceive", "alguem_a_mais", { cframe = CFrame.lookAt(at, face), seconds = 9 })
					return
				end
			end
			S.Radio:loudspeaker((string.gsub(exp.rng:pick(Lines.Loudspeaker), "%%s", (string.gsub(member.name, "%%", "%%%%")))))
		end,
	},
}

-- a chamada: basta ficar parado. Quem está preso, escondido ou caído não falta
function Occurrence:_watchCount(exp: Api.Expedition)
	local count = self._count
	local now = exp:elapsed()
	if now >= count.from and now < count.to then
		for _, member in S.Crew:active() do
			if member.speed > STILL and not S.Crew:hidden(member.player) and S.Creatures:threat(member.player) < 0.6 then
				count.missed[member.userId] = member
			end
		end
	elseif now >= count.to then
		self._count = nil
		local names = {}
		for _, member in count.missed do
			table.insert(names, member.name)
			S.Vacancy:add(ABSENCE, "falta", member.player)
		end
		if #names == 0 then
			S.Vacancy:add(PRESENT, "chamada", nil)
			S.Radio:loudspeaker("Todos presentes. Podem continuar.")
		else
			table.sort(names)
			S.Radio:loudspeaker(`Falta registrada: {table.concat(names, ", ")}. A cadeira fica vaga.`)
		end
		Net.fireAll("Occurrence", { id = "chamada", seconds = 0, missed = #names })
	end
end

function Occurrence:tick(exp: Api.Expedition, _dt: number)
	local day = self.current
	if not day or exp.over then
		return
	end
	if self._count then
		self:_watchCount(exp)
	end
	local run = Run[day.id]
	if not run then
		return
	end
	local now = exp:elapsed()
	if not self._warned and now >= self._at - WARNING then
		self._warned = true
		if run.warn ~= "" then
			S.Radio:loudspeaker(run.warn)
		end
	end
	if now >= self._at then
		self._at = now + math.max(WARNING + 1, exp.rng:range(day.every[1], day.every[2]))
		self._warned = false
		self.happened += 1
		run.act(self, exp)
	end
end

function Occurrence:onExpedition(exp: Api.Expedition)
	self._exp, self._count, self._warned, self.happened = exp, nil, false, 0
	self.current = if exp.finale or not self:seasoned() then nil else self:pick(exp.seed)
	self._at = if self.current then self.current.first else math.huge
	local state = ReplicatedStorage:FindFirstChild("State")
	if state then
		state:SetAttribute("Occurrence", if self.current then self.current.id else "")
	end
end

function Occurrence:onBegin(_exp: Api.Expedition)
	if self.current then
		S.Radio:curator(`Ocorrência do dia: {string.lower(self.current.name)}. {self.current.order}`, 9)
	end
end

function Occurrence:onCleanup(_exp: Api.Expedition)
	self._exp, self._count, self.current = nil, nil, nil
end

return Occurrence
