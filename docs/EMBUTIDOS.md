# Recursos embutidos no cliente do Roblox (conferidos no manifesto da versão 0.751)

Só estes podem ser usados sem upload. Qualquer outro `rbxasset://` pode não existir mais.

**Sons** (`rbxasset://sounds/…`): `action_falling.ogg`, `action_footsteps_plastic.mp3`, `action_get_up.mp3`, `action_jump.mp3`,
`action_jump_land.mp3`, `action_swim.mp3`, `impact_explosion_03.mp3`, `impact_water.mp3`, `oof.ogg`, `ouch.ogg`, `volume_slider.ogg`.
Vento sintetizado: classe `AudioWindSynthesizer`.

**Partículas** (`rbxasset://textures/particles/…`): `smoke_main.dds`, `sparkles_main.dds`, `fire_main.dds`, `fire_sparks_main.dds`,
`explosion01_smoke_main.dds`, `explosion01_shockwave_main.dds`, `explosion01_implosion_main.dds`, `explosion01_core_main.dds`,
`forcefield_glow_main.dds`, `forcefield_vortex_main.dds`.

**Texturas** (`rbxasset://textures/…`): `glow.png`, `gradient.png`, `shadowblurmask.png`, `noise.dds`, `smallWhiteCircle.png`, `Blank.png`.

**Fontes** (Enum.Font): SpecialElite, Oswald, Highway, Kalam, RobotoMono, PatrickHand, IndieFlower, Michroma, Roboto, RobotoCondensed,
BuilderSans, BuilderSansMedium, BuilderSansBold, Merriweather, Garamond, Bodoni, PermanentMarker, Code.

**Malhas/imagens em tempo de execução:** `EditableMesh`/`EditableImage` só no **cliente** (não replicam do servidor). Em jogo publicado
exigem ligar *Experience Settings → Security → Allow Mesh / Image APIs*. Sempre com `pcall` e plano B em Parts.
