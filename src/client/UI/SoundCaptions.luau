--!strict
-- Sons que avisam de perigo ou mudança, descritos em palavras para quem não ouve. Só os que mudam o que a pessoa deve fazer.
local SoundCaptions = {}

SoundCaptions.Text = {
	plantonista_chaves = "um molho de chaves",
	plantonista_anota = "alguém anotando numa prancheta",
	plantonista_investe = "a maca dispara",
	observado_obturador = "um clique de câmera",
	observado_investida = "o zumbido da TV grita",
	arquivista_tecla = "uma máquina de escrever",
	arquivista_plim = "plim da máquina de escrever",
	acompanhante_passo = "passos no ritmo dos seus",
	acompanhante_mao = "uma mão segura a sua",
	inquilino_arrasta = "móveis arrastando no andar de cima",
	inquilino_estalo = "o forro estala",
	surdina_abafa = "os sons estão sumindo",
	telefone_toque = "um telefone toca",
	sirene = "a sirene dispara",
	porta_arrombar = "alguma coisa força uma porta",
	porta_longe = "uma porta bate ao longe",
	energia_cai = "a energia cai",
	energia_volta = "a energia volta",
	trovao_subterraneo = "um estrondo embaixo do chão",
	metronomo_corda = "a corda do metrônomo acabou",
} :: { [string]: string }

local COOLDOWN = 9 -- segundos até descrever o mesmo som de novo
local last: { [string]: number } = {}

function SoundCaptions.take(name: any, now: number): string?
	if type(name) ~= "string" then
		return nil
	end
	local text = SoundCaptions.Text[name]
	if not text or (last[name] and now - last[name] < COOLDOWN) then
		return nil
	end
	last[name] = now
	return text
end

return SoundCaptions
