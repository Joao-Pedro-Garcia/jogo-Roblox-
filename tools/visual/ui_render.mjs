#!/usr/bin/env node
// Desenha uma árvore de GUI exportada do motor simulado (sim:exportGui) em PNG. Uso e limites: tools/visual/README.md
import { execFileSync } from 'node:child_process'
import { existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import { dirname, extname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const HERE = dirname(fileURLToPath(import.meta.url))
const TOPBAR_INSET = 58 // altura da barra superior do Roblox; ScreenGui sem IgnoreGuiInset começa abaixo dela
const HELP = `uso: node tools/visual/ui_render.mjs entrada.json saida.png [opções]
  --viewport 1280x720      tamanho da tela (padrão 1280x720)
  --device touch|mouse     touch confere botões de 44 px e desenha os controles do Roblox (padrão: touch se a altura < 500)
  --annotate               marca em vermelho os problemas
  --only Nome[,Nome]       só estas ScreenGuis (mesmo SurfaceGui/BillboardGui)      --all  inclui as desligadas (Enabled = false)
  --bg imagem.png|#cor     fundo (padrão: penumbra)                                --inset N  barra superior (padrão ${TOPBAR_INSET})
  --scale N                densidade de pixels da imagem (padrão 1)
  --report saida.json      grava o relatório em arquivo (também sai no terminal)    --dump  inclui a caixa calculada de cada objeto`

function parse(argv) {
	const out = { files: [], viewport: [1280, 720], inset: TOPBAR_INSET, scale: 1 }
	for (let i = 0; i < argv.length; i++) {
		const a = argv[i]
		if (!a.startsWith('--')) { out.files.push(a); continue }
		const [name, inline] = a.slice(2).split('=')
		if (['annotate', 'all', 'dump', 'help'].includes(name)) { out[name] = true; continue }
		const value = inline ?? argv[++i]
		if (value === undefined) throw new Error(`falta o valor de --${name}`)
		if (name === 'viewport') out.viewport = value.toLowerCase().split('x').map(Number)
		else if (name === 'only') out.only = value.split(',')
		else if (name === 'inset' || name === 'scale') out[name] = Number(value)
		else if (['device', 'bg', 'report'].includes(name)) out[name] = value
		else throw new Error(`opção desconhecida: --${name}`)
	}
	if (out.viewport.length !== 2 || out.viewport.some((n) => !(n > 0))) throw new Error('--viewport precisa ser LARGURAxALTURA')
	out.device ??= out.viewport[1] < 500 ? 'touch' : 'mouse'
	return out
}

function loadPlaywright() {
	const local = createRequire(import.meta.url)
	try {
		return local('playwright')
	} catch {
		const root = execFileSync('npm', ['root', '-g'], { encoding: 'utf8' }).trim()
		return createRequire(join(root, 'x.js'))('playwright')
	}
}

function fontCss() {
	const dir = join(HERE, 'fonts')
	const faces = readdirSync(dir).filter((f) => f.endsWith('.woff2')).map((f) => {
		const [, family, weight, italic] = f.match(/^(.*)-(\d+)(i?)\.woff2$/)
		return `@font-face{font-family:"${family}";font-weight:${weight};font-style:${italic ? 'italic' : 'normal'};src:url(data:font/woff2;base64,${readFileSync(join(dir, f)).toString('base64')}) format("woff2")}`
	})
	return faces.join('\n')
}

function background(bg) {
	if (!bg) return 'radial-gradient(ellipse at 55% 40%,#3a4038 0%,#1a1d1b 55%,#0b0c0b 100%)'
	if (!existsSync(bg)) return bg
	const type = extname(bg).slice(1).replace('jpg', 'jpeg')
	return `url(data:image/${type};base64,${readFileSync(bg).toString('base64')}) center/cover`
}

// Direcional e botão de pulo que o Roblox põe por cima do jogo no celular: a interface não pode ficar embaixo deles.
function touchControls([w, h]) {
	const small = Math.min(w, h) <= 500
	const jump = small ? 70 : 120
	const [jx, jy] = small ? [w - (jump * 1.5 - 10), h - jump - 20] : [w - (jump * 1.5 - 10), h - jump * 1.75]
	const ring = 'position:absolute;border-radius:50%;border:2px solid #fff5;background:#fff1;'
	return `<div style="${ring}left:${jx}px;top:${jy}px;width:${jump}px;height:${jump}px"></div>
		<div style="${ring}left:${small ? 40 : 90}px;top:${h - (small ? 130 : 210)}px;width:${small ? 90 : 120}px;height:${small ? 90 : 120}px"></div>`
}

async function main() {
	const options = parse(process.argv.slice(2))
	const [input, output] = options.files
	if (options.help || !input || !output) {
		console.log(HELP)
		process.exit(options.help ? 0 : 2)
	}
	const tree = JSON.parse(readFileSync(input, 'utf8'))
	;(function fix(n) { if (!Array.isArray(n.children)) n.children = []; n.children.forEach(fix) })(tree) // tabela vazia do Luau vira {}
	const [width, height] = options.viewport
	const browser = await loadPlaywright().chromium.launch()
	try {
		const page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: options.scale })
		await page.route('**/*', (route) => route.abort()) // nada da rede: tudo vem do JSON e desta pasta
		await page.setContent(`<!doctype html><html lang="pt-BR"><meta charset="utf-8"><style>${fontCss()}
			@font-face{font-family:reserva;src:local("DejaVu Sans"),local("Noto Sans")}
			html,body{margin:0;overflow:hidden;background:#111}*{-webkit-font-smoothing:antialiased}</style>
			<div id="fundo" style='position:absolute;inset:0;background:${background(options.bg)}'></div>
			${options.device === 'touch' ? touchControls(options.viewport) : ''}
			<div id="tela" style="position:absolute;left:0;top:0;width:${width}px;height:${height}px"></div>
			<div id="marcas" style="position:absolute;inset:0;pointer-events:none"></div><div id="regua"></div></html>`)
		await page.evaluate(() => Promise.all([...document.fonts].map((f) => f.load().catch(() => null))))
		await page.addScriptTag({ content: readFileSync(join(HERE, 'ui_engine.js'), 'utf8') })
		const fonts = JSON.parse(readFileSync(join(HERE, 'fonts', 'fontes.json'), 'utf8'))
		const { annotate, all, dump, only, device, viewport, inset } = options
		const result = await page.evaluate(([t, o]) => window.renderGui(t, o), [tree, { annotate, all, dump, only, device, viewport, inset, fonts }])
		mkdirSync(dirname(resolve(output)), { recursive: true })
		await page.screenshot({ path: output })
		const text = JSON.stringify({ imagem: output, viewport: `${width}x${height}`, aparelho: device, ...result }, null, 1)
		if (options.report) writeFileSync(options.report, text)
		console.log(text)
	} finally {
		await browser.close()
	}
}

main().catch((error) => {
	console.error(`ui_render: ${error.message}`)
	process.exit(1)
})
