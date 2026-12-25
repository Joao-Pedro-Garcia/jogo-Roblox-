// Motor de leiaute de interface do Roblox, executado DENTRO da página (ver ui_render.mjs). Calcula retângulos em pixels e pinta em DOM.
// Expõe window.renderGui(raizes, opcoes) -> relatório.
/* global document, window */
(() => {
	const TEXT = new Set(['TextLabel', 'TextButton', 'TextBox'])
	const BUTTON = new Set(['TextButton', 'ImageButton'])
	const IMAGE = new Set(['ImageLabel', 'ImageButton'])
	const OBJECT = new Set(['Frame', 'CanvasGroup', 'ScrollingFrame', 'ViewportFrame', 'VideoFrame', ...TEXT, ...IMAGE])
	const DEFAULTS = {
		Size: [0, 0, 0, 0], Position: [0, 0, 0, 0], AnchorPoint: [0, 0], Rotation: 0, ZIndex: 1, LayoutOrder: 0, Visible: true,
		BackgroundColor3: [163, 162, 165], BackgroundTransparency: 0, BorderColor3: [27, 42, 53], BorderSizePixel: 1, ClipsDescendants: false,
		AutomaticSize: 'None', SizeConstraint: 'RelativeXY', BorderMode: 'Outline',
		TextSize: 8, TextColor3: [27, 42, 53], TextTransparency: 0, TextStrokeTransparency: 1, TextStrokeColor3: [0, 0, 0],
		TextWrapped: false, TextScaled: false, TextXAlignment: 'Center', TextYAlignment: 'Center', LineHeight: 1, RichText: false,
		TextTruncate: 'None', MaxVisibleGraphemes: -1, PlaceholderText: '', PlaceholderColor3: [128, 128, 128],
		Image: '', ImageColor3: [255, 255, 255], ImageTransparency: 0, ScaleType: 'Stretch', TileSize: [1, 0, 1, 0], SliceScale: 1,
		GroupTransparency: 0, GroupColor3: [255, 255, 255],
		CanvasSize: [0, 0, 2, 0], AutomaticCanvasSize: 'None', CanvasPosition: [0, 0], ScrollBarThickness: 12, ScrollBarImageColor3: [255, 255, 255],
		ScrollBarImageTransparency: 0, VerticalScrollBarInset: 'None', HorizontalScrollBarInset: 'None', ScrollingDirection: 'XY',
	}
	// Padrões de Instance.new (conferidos no banco de reflexão do Lune): texto esquecido aparece como no Roblox.
	const DEFAULT_TEXT = { TextLabel: 'Label', TextButton: 'Button', TextBox: 'TextBox' }
	const TOLERANCE = 1.5
	let fonts, touch, report, canvasLayer, ruler
	let nextId = 0

	// ---------- leitura tolerante de valores ----------
	const prop = (node, key, fallback) => {
		const value = node.props?.[key]
		if (value !== undefined && value !== null) return value
		return fallback !== undefined ? fallback : DEFAULTS[key]
	}
	const en = (value) => String(typeof value === 'object' && value ? value.name ?? value.Name ?? '' : value).split('.').pop()
	const enumOf = (node, key, fallback) => en(prop(node, key, fallback))
	const udim2 = (v) => (Array.isArray(v) ? (Array.isArray(v[0]) ? [...v[0], ...v[1]] : v) : [v.X?.Scale ?? 0, v.X?.Offset ?? 0, v.Y?.Scale ?? 0, v.Y?.Offset ?? 0])
	const udim = (v) => (Array.isArray(v) ? v : typeof v === 'number' ? [0, v] : [v?.Scale ?? 0, v?.Offset ?? 0])
	const vec2 = (v) => (Array.isArray(v) ? v : [v?.X ?? v?.x ?? 0, v?.Y ?? v?.y ?? 0])
	// Cor em 0..1 (Color3) ou 0..255. Branco/preto e tons só com 0 e 1 são lidos como 0..1.
	const rgb = (v) => {
		const c = Array.isArray(v) ? v : [v?.R ?? v?.r ?? 0, v?.G ?? v?.g ?? 0, v?.B ?? v?.b ?? 0]
		return c.some((n) => n > 1) ? c.map((n) => n / 255) : c
	}
	const css = (c, alpha = 1) => `rgba(${c.map((n) => Math.round(Math.max(0, Math.min(1, n)) * 255)).join(',')},${Math.max(0, Math.min(1, alpha))})`
	const mul = (a, b) => a.map((n, i) => n * b[i])
	const px = (n) => `${n.toFixed(3)}px`
	const number = (v) => (Number.isFinite(v) ? v : Infinity)

	const childrenOf = (node) => {
		// Folder e Model são transparentes para o leiaute só na raiz; dentro de GuiObject não são percorridos pelo Roblox
		return node.children ?? []
	}
	const find = (node, cls) => childrenOf(node).find((c) => c.class === cls && prop(c, 'Enabled', true) !== false)
	const guiChildren = (node) => childrenOf(node).filter((c) => OBJECT.has(c.class) && prop(c, 'Visible') !== false)

	// ---------- fontes ----------
	const WEIGHTS = { Thin: 100, ExtraLight: 200, Light: 300, Regular: 400, Medium: 500, SemiBold: 600, Bold: 700, ExtraBold: 800, Heavy: 900 }
	const resolveFont = (name, weight, italic) => {
		const key = String(name).split('/').pop().replace('.json', '')
		let entry = fonts.fontes[key]
		if (!entry) {
			report.note('fonte-desconhecida', key)
			entry = fonts.padrao
		}
		const [file, bold] = entry.split(':')
		const m = fonts.arquivos[file]
		return { family: file, weight: bold ? 700 : (weight ?? 400), italic: italic || key.endsWith('Italic'), em: 1 / (m.asc + m.desc) }
	}
	const fontOf = (node) => {
		const face = node.props?.FontFace
		const legacy = node.props?.Font !== undefined ? enumOf(node, 'Font') : null
		if (legacy && legacy !== 'Unknown') return resolveFont(legacy)
		if (face) {
			const family = typeof face === 'string' ? face : face.family ?? face.Family ?? face[0]
			const w = en(face.weight ?? face.Weight ?? face[1] ?? 'Regular')
			return resolveFont(family, WEIGHTS[w] ?? (Number(w) || 400), en(face.style ?? face.Style ?? face[2] ?? '') === 'Italic')
		}
		return resolveFont('LegacyArial')
	}

	// ---------- texto ----------
	const escape = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
	const attr = (text, name) => (text.match(new RegExp(`${name}\\s*=\\s*["']([^"']*)["']`, 'i')) ?? [])[1]
	const cssColor = (v) => (/^#[0-9a-f]{3,8}$|^rgb\([\d ,.]+\)$/i.test(v ?? '') ? v : null)
	const richToHtml = (source, unit) => {
		let out = ''
		const stack = []
		const parts = source.replace(/<!--[\s\S]*?-->/g, '').split(/(<[^>]*>)/)
		for (const part of parts) {
			if (!part.startsWith('<')) {
				out += escape(part.replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&amp;/g, '&'))
				continue
			}
			const tag = (part.match(/^<\/?\s*([a-z]+)/i) ?? [])[1]?.toLowerCase()
			if (tag === 'br') out += '\n'
			else if (part.startsWith('</')) out += stack.pop() ? '</span>' : ''
			else {
				let style = { b: 'font-weight:700', i: 'font-style:italic', u: 'text-decoration:underline', s: 'text-decoration:line-through', uppercase: 'text-transform:uppercase', uc: 'text-transform:uppercase', smallcaps: 'font-variant:small-caps', sc: 'font-variant:small-caps' }[tag]
				if (tag === 'font' || tag === 'mark' || tag === 'stroke') {
					const bits = []
					const color = cssColor(attr(part, 'color'))
					if (tag === 'font') {
						if (color) bits.push(`color:${color}`)
						const face = attr(part, 'face') ?? attr(part, 'family')
						const own = face ? resolveFont(face) : null
						if (own) bits.push(`font-family:"${own.family}",reserva;font-weight:${own.weight}`)
						const size = Number(attr(part, 'size'))
						if (size) bits.push(`font-size:${size * unit}px`)
						const weight = attr(part, 'weight')
						if (weight) bits.push(`font-weight:${WEIGHTS[Object.keys(WEIGHTS).find((w) => w.toLowerCase() === weight.toLowerCase())] ?? (Number(weight) || 400)}`)
						const alpha = Number(attr(part, 'transparency') ?? 0)
						if (alpha) bits.push(`opacity:${1 - alpha}`)
					} else if (tag === 'mark') bits.push(`background:${color ?? '#ff0'};opacity:${1 - Number(attr(part, 'transparency') ?? 0)}`)
					else bits.push(`-webkit-text-stroke:${2 * Number(attr(part, 'thickness') ?? 1)}px ${color ?? '#000'};paint-order:stroke fill`)
					style = bits.join(';') || 'x-vazio:1'
				}
				if (!style) report.note('richtext-desconhecido', part)
				stack.push(true)
				out += `<span style='${style ?? ''}'>`
			}
		}
		return out + '</span>'.repeat(stack.length)
	}
	const visibleText = (node) => {
		const text = String(prop(node, 'Text', DEFAULT_TEXT[node.class]))
		return node.class === 'TextBox' && text === '' ? String(prop(node, 'PlaceholderText')) : text
	}
	const textHtml = (node, scale) => {
		const text = visibleText(node)
		const font = fontOf(node)
		const limit = prop(node, 'MaxVisibleGraphemes')
		if (enumOf(node, 'RichText') === 'true') return richToHtml(text, scale * font.em)
		if (limit >= 0) {
			// a parte ainda não datilografada ocupa lugar, como no Roblox
			const chars = [...text]
			return `${escape(chars.slice(0, limit).join(''))}<span style="visibility:hidden">${escape(chars.slice(limit).join(''))}</span>`
		}
		return escape(text)
	}
	const textStyle = (node, size, wrapped) => {
		const font = fontOf(node)
		return `font-family:"${font.family}",reserva;font-weight:${font.weight};font-style:${font.italic ? 'italic' : 'normal'};font-size:${size * font.em}px;` +
			`line-height:${size * prop(node, 'LineHeight')}px;white-space:${wrapped ? 'pre-wrap' : 'pre'};overflow-wrap:${wrapped ? 'break-word' : 'normal'};font-kerning:normal;`
	}
	const measured = new Map()
	// width = null: sem limite. Devolve largura e altura ocupadas e a maior palavra.
	const measureText = (node, size, width, scale) => {
		const wrapped = width !== null
		const key = `${node.id}|${size}|${width === null ? '' : width.toFixed(1)}`
		if (measured.has(key)) return measured.get(key)
		ruler.setAttribute('style', `position:absolute;visibility:hidden;left:0;top:0;${textStyle(node, size, wrapped)}width:${wrapped ? px(Math.max(1, width + 0.05)) : 'max-content'}`)
		ruler.innerHTML = `<span>${textHtml(node, scale) || '\u200b'}</span>`
		const box = ruler.firstChild.getBoundingClientRect()
		const result = { w: box.width, h: ruler.getBoundingClientRect().height, word: 0 }
		if (wrapped) {
			ruler.style.overflowWrap = 'normal'
			ruler.style.width = 'min-content'
			result.word = ruler.getBoundingClientRect().width
		}
		measured.set(key, result)
		return result
	}
	const wrapsOf = (node) => prop(node, 'TextWrapped') || prop(node, 'TextScaled')
	const MAX_SCALED = 100
	const textSizeOf = (node, w, h, scale) => {
		const limits = find(node, 'UITextSizeConstraint')
		const min = limits ? prop(limits, 'MinTextSize', 1) * scale : 1
		const max = limits ? prop(limits, 'MaxTextSize', MAX_SCALED) * scale : MAX_SCALED
		if (!prop(node, 'TextScaled')) return Math.min(limits ? max : Infinity, Math.max(limits ? min : 0, prop(node, 'TextSize') * scale))
		let low = Math.floor(min)
		let high = Math.floor(Math.min(max, Math.max(1, h)))
		while (low < high) {
			const mid = Math.ceil((low + high) / 2)
			const m = measureText(node, mid, w, scale)
			if (m.h <= h + 0.5 && m.w <= w + 0.5 && m.word <= w + 0.5) low = mid
			else high = mid - 1
		}
		return Math.max(low, 1)
	}

	// ---------- tamanho ----------
	const paddingOf = (node, w, h, s) => {
		const p = find(node, 'UIPadding')
		if (!p) return { l: 0, r: 0, t: 0, b: 0 }
		const side = (key, axis) => { const u = udim(prop(p, key, [0, 0])); return u[0] * axis + u[1] * s }
		return { l: side('PaddingLeft', w), r: side('PaddingRight', w), t: side('PaddingTop', h), b: side('PaddingBottom', h) }
	}
	const sizeCache = new Map()
	const constrain = (node, w, h, pw, ph, s) => {
		const ratio = find(node, 'UIAspectRatioConstraint')
		if (ratio) {
			const a = prop(ratio, 'AspectRatio', 1)
			const widthLeads = enumOf(ratio, 'DominantAxis', 'Width') === 'Width'
			if (enumOf(ratio, 'AspectType', 'FitWithinMaxSize') === 'ScaleWithParentSize') {
				if (widthLeads) { w = Math.min(w, pw); h = w / a } else { h = Math.min(h, ph); w = h * a }
			} else if (w / a <= h) h = w / a
			else w = h * a
		}
		const limits = find(node, 'UISizeConstraint')
		if (limits) {
			const min = vec2(prop(limits, 'MinSize', [0, 0]))
			const max = vec2(prop(limits, 'MaxSize', [Infinity, Infinity])).map(number)
			w = Math.max(min[0] * s, Math.min(max[0] * s, w))
			h = Math.max(min[1] * s, Math.min(max[1] * s, h))
		}
		return [w, h]
	}
	const ownScale = (node) => { const u = find(node, 'UIScale'); return u ? prop(u, 'Scale', 1) : 1 }
	// Devolve [w, h, escala acumulada]. pw/ph = área do pai em pixels; S = escala herdada.
	const sizeOf = (node, pw, ph, S, forced) => {
		const key = `${node.id}|${pw.toFixed(2)}|${ph.toFixed(2)}|${S}|${forced ?? ''}`
		if (sizeCache.has(key)) return sizeCache.get(key)
		const s = S * ownScale(node)
		const u = udim2(prop(node, 'Size'))
		const mode = enumOf(node, 'SizeConstraint')
		const refX = mode === 'RelativeYY' ? ph : pw
		const refY = mode === 'RelativeXX' ? pw : ph
		let w = forced ? forced[0] : (u[0] * refX + u[1] * S) * ownScale(node)
		let h = forced ? forced[1] : (u[2] * refY + u[3] * S) * ownScale(node)
		;[w, h] = constrain(node, Math.max(0, w), Math.max(0, h), pw, ph, s)
		const auto = enumOf(node, 'AutomaticSize')
		if (auto !== 'None') {
			const [ax, ay] = [auto.includes('X'), auto.includes('Y')]
			const limits = find(node, 'UISizeConstraint')
			const maxW = limits ? number(vec2(prop(limits, 'MaxSize', [Infinity, Infinity]))[0]) * s : Infinity
			let content = contentOf(node, w, h, s, ax, ay, maxW)
			if (ax) w = Math.max(w, Math.min(maxW, content[0]))
			if (ax && ay && !TEXT.has(node.class)) content = contentOf(node, w, h, s, false, true, maxW)
			if (ay) h = Math.max(h, content[1])
			;[w, h] = constrain(node, w, h, pw, ph, s)
		}
		const result = [w, h, s]
		sizeCache.set(key, result)
		return result
	}
	// Espaço pedido pelo conteúdo (texto e filhos), já com UIPadding.
	const contentOf = (node, w, h, s, ax, ay, maxW) => {
		const p = paddingOf(node, w, h, s)
		const iw = Math.max(0, w - p.l - p.r)
		const ih = Math.max(0, h - p.t - p.b)
		let cw = 0
		let ch = 0
		if (TEXT.has(node.class) && visibleText(node) !== '') {
			const size = prop(node, 'TextScaled') ? textSizeOf(node, iw, ih, s) : prop(node, 'TextSize') * s
			const width = !wrapsOf(node) ? null : ax ? (maxW === Infinity ? null : Math.max(iw, maxW - p.l - p.r)) : iw
			const m = measureText(node, size, width, s)
			cw = Math.ceil(m.w)
			ch = Math.ceil(m.h - 0.01)
		}
		const kids = arrange(node, iw, ih, s, true)
		cw = Math.max(cw, kids.w)
		ch = Math.max(ch, kids.h)
		return [cw + p.l + p.r, ch + p.t + p.b]
	}

	// ---------- arranjo dos filhos ----------
	const START = { Left: 0, Center: 0.5, Right: 1, Top: 0, Bottom: 1 }
	const ordered = (layout, kids) => {
		const byName = enumOf(layout, 'SortOrder', 'Name') === 'Name'
		return kids.map((k, i) => [k, i]).sort((a, b) => (byName
			? (a[0].name < b[0].name ? -1 : a[0].name > b[0].name ? 1 : a[1] - b[1])
			: prop(a[0], 'LayoutOrder') - prop(b[0], 'LayoutOrder') || a[1] - b[1])).map((x) => x[0])
	}
	const listLayout = (layout, kids, w, h, s, measuring) => {
		const horizontal = enumOf(layout, 'FillDirection', 'Vertical') === 'Horizontal'
		const [mainSpace, crossSpace] = horizontal ? [w, h] : [h, w]
		const pad = udim(prop(layout, 'Padding', [0, 0]))
		const gap = pad[0] * mainSpace + pad[1] * s
		const mainAlign = START[enumOf(layout, horizontal ? 'HorizontalAlignment' : 'VerticalAlignment', horizontal ? 'Left' : 'Top')]
		const crossAlign = START[enumOf(layout, horizontal ? 'VerticalAlignment' : 'HorizontalAlignment', horizontal ? 'Top' : 'Left')]
		const flexMode = enumOf(layout, horizontal ? 'HorizontalFlex' : 'VerticalFlex', 'None')
		const crossFlex = enumOf(layout, horizontal ? 'VerticalFlex' : 'HorizontalFlex', 'None')
		const lineAlign = enumOf(layout, 'ItemLineAlignment', 'Automatic')
		const items = ordered(layout, kids).map((node) => {
			const size = sizeOf(node, w, h, s)
			const flex = find(node, 'UIFlexItem')
			const mode = flex ? enumOf(flex, 'FlexMode', 'None') : 'None'
			return {
				node, main: horizontal ? size[0] : size[1], cross: horizontal ? size[1] : size[0],
				grow: mode === 'Grow' || mode === 'Fill' ? 1 : mode === 'Custom' ? prop(flex, 'GrowRatio', 0) : flexMode === 'Fill' && !flex ? 1 : 0,
				shrink: mode === 'Shrink' || mode === 'Fill' ? 1 : mode === 'Custom' ? prop(flex, 'ShrinkRatio', 0) : flexMode === 'Fill' && !flex ? 1 : 0,
				line: flex ? enumOf(flex, 'ItemLineAlignment', 'Automatic') : 'Automatic',
			}
		})
		const lines = [[]]
		let used = 0
		for (const item of items) {
			const line = lines[lines.length - 1]
			if (prop(layout, 'Wraps', false) && line.length && used + gap + item.main > mainSpace + 0.01) {
				lines.push([item])
				used = item.main
			} else {
				used += (line.length ? gap : 0) + item.main
				line.push(item)
			}
		}
		const out = []
		let crossAt = 0
		let mainMax = 0
		const lineCross = lines.map((line) => Math.max(0, ...line.map((i) => i.cross)))
		const crossTotal = lineCross.reduce((a, b) => a + b, 0) + gap * (lines.length - 1)
		const stretchLine = crossFlex === 'Fill' ? Math.max(0, crossSpace - crossTotal) / lines.length : 0
		crossAt = (crossSpace - crossTotal - stretchLine * lines.length) * crossAlign
		lines.forEach((line, index) => {
			let total = line.reduce((a, i) => a + i.main, 0) + gap * Math.max(0, line.length - 1)
			mainMax = Math.max(mainMax, total)
			const free = mainSpace - total
			if (!measuring && free > 0.01) {
				const weight = line.reduce((a, i) => a + i.grow, 0)
				if (weight) line.forEach((i) => { i.main += (free * i.grow) / weight })
			} else if (!measuring && free < -0.01) {
				const weight = line.reduce((a, i) => a + i.shrink * i.main, 0)
				if (weight) line.forEach((i) => { i.main = Math.max(0, i.main + (free * i.shrink * i.main) / weight) })
			}
			total = line.reduce((a, i) => a + i.main, 0) + gap * Math.max(0, line.length - 1)
			let extra = 0
			let at = (mainSpace - total) * mainAlign
			const spare = Math.max(0, mainSpace - total)
			if (flexMode === 'SpaceBetween') { extra = line.length > 1 ? spare / (line.length - 1) : 0; at = line.length > 1 ? 0 : at }
			else if (flexMode === 'SpaceAround') { extra = spare / line.length; at = extra / 2 }
			else if (flexMode === 'SpaceEvenly') { extra = spare / (line.length + 1); at = extra }
			const room = lines.length === 1 && lineAlign === 'Stretch' ? crossSpace : lineCross[index] + stretchLine
			const base = lines.length === 1 && lineAlign === 'Stretch' ? 0 : crossAt
			for (const item of line) {
				const own = item.line !== 'Automatic' ? item.line : lineAlign
				const factor = { Start: 0, Center: 0.5, End: 1, Stretch: 0 }[own] ?? crossAlign
				if (own === 'Stretch') item.cross = room
				const c = base + (room - item.cross) * factor
				out.push(horizontal ? { node: item.node, x: at, y: c, w: item.main, h: item.cross } : { node: item.node, x: c, y: at, w: item.cross, h: item.main })
				at += item.main + gap + extra
			}
			crossAt += lineCross[index] + stretchLine + gap
		})
		if (!kids.length) return { items: [], w: 0, h: 0 }
		return { items: out, w: horizontal ? mainMax : crossTotal, h: horizontal ? crossTotal : mainMax }
	}
	const gridLayout = (layout, kids, w, h, s) => {
		if (!kids.length) return { items: [], w: 0, h: 0 }
		const cell = udim2(prop(layout, 'CellSize', [0, 100, 0, 100]))
		const pad = udim2(prop(layout, 'CellPadding', [0, 5, 0, 5]))
		const [cw, chh] = [cell[0] * w + cell[1] * s, cell[2] * h + cell[3] * s]
		const [gx, gy] = [pad[0] * w + pad[1] * s, pad[2] * h + pad[3] * s]
		const horizontal = enumOf(layout, 'FillDirection', 'Horizontal') === 'Horizontal'
		const limit = prop(layout, 'FillDirectionMaxCells', 0) || Infinity
		const fit = horizontal ? Math.floor((w + gx + 0.01) / (cw + gx)) : Math.floor((h + gy + 0.01) / (chh + gy))
		const along = Math.max(1, Math.min(limit, fit, kids.length))
		const across = Math.ceil(kids.length / along)
		const [cols, rows] = horizontal ? [along, across] : [across, along]
		const tw = cols * cw + (cols - 1) * gx
		const th = rows * chh + (rows - 1) * gy
		const ox = (w - tw) * START[enumOf(layout, 'HorizontalAlignment', 'Left')]
		const oy = (h - th) * START[enumOf(layout, 'VerticalAlignment', 'Top')]
		const corner = enumOf(layout, 'StartCorner', 'TopLeft')
		const items = ordered(layout, kids).map((node, i) => {
			let col = horizontal ? i % along : Math.floor(i / along)
			let row = horizontal ? Math.floor(i / along) : i % along
			if (corner.includes('Right')) col = cols - 1 - col
			if (corner.includes('Bottom')) row = rows - 1 - row
			const [iw, ih] = constrain(node, cw, chh, w, h, s)
			return { node, x: ox + col * (cw + gx) + (cw - iw) / 2, y: oy + row * (chh + gy) + (chh - ih) / 2, w: iw, h: ih }
		})
		return { items, w: tw, h: th }
	}
	const tableLayout = (layout, kids, w, h, s) => {
		const pad = udim2(prop(layout, 'Padding', [0, 0, 0, 0]))
		const [gx, gy] = [pad[0] * w + pad[1] * s, pad[2] * h + pad[3] * s]
		const rows = ordered(layout, kids).map((row) => ({ row, cells: ordered(layout, guiChildren(row)) }))
		const count = Math.max(1, ...rows.map((r) => r.cells.length))
		const widths = Array.from({ length: count }, (_, i) => Math.max(0, ...rows.map((r) => (r.cells[i] ? sizeOf(r.cells[i], w, h, s)[0] : 0))))
		if (prop(layout, 'FillEmptySpaceColumns', false)) widths.fill((w - gx * (count - 1)) / count)
		let y = 0
		const items = rows.map(({ row, cells }) => {
			const height = prop(layout, 'FillEmptySpaceRows', false)
				? (h - gy * (rows.length - 1)) / rows.length
				: Math.max(sizeOf(row, w, h, s)[1] * (cells.length ? 0 : 1), ...cells.map((c) => sizeOf(c, w, h, s)[1]))
			let x = 0
			const placed = cells.map((node, i) => { const r = { node, x, y: 0, w: widths[i], h: height }; x += widths[i] + gx; return r })
			const item = { node: row, x: 0, y, w: widths.reduce((a, b) => a + b, 0) + gx * (count - 1), h: height, kids: placed }
			y += height + gy
			return item
		})
		return { items, w: items[0]?.w ?? 0, h: Math.max(0, y - gy) }
	}
	// Retângulos dos filhos relativos à área interna (w x h) e o espaço que ocupam.
	const arrange = (node, w, h, s, measuring) => {
		const kids = guiChildren(node)
		const list = find(node, 'UIListLayout')
		if (list) return listLayout(list, kids, w, h, s, measuring)
		const grid = find(node, 'UIGridLayout')
		if (grid) return gridLayout(grid, kids, w, h, s)
		const table = find(node, 'UITableLayout')
		if (table) return tableLayout(table, kids, w, h, s)
		const pages = find(node, 'UIPageLayout')
		let [mw, mh] = [0, 0]
		const items = (pages ? ordered(pages, kids).slice(0, 1) : kids).map((child) => {
			const [cw, ch] = sizeOf(child, w, h, s)
			const p = udim2(prop(child, 'Position'))
			const a = vec2(prop(child, 'AnchorPoint'))
			const x = pages ? (w - cw) / 2 : p[0] * w + p[1] * s - a[0] * cw
			const y = pages ? (h - ch) / 2 : p[2] * h + p[3] * s - a[1] * ch
			mw = Math.max(mw, x + cw)
			mh = Math.max(mh, y + ch)
			return { node: child, x, y, w: cw, h: ch }
		})
		return { items, w: mw, h: mh }
	}

	// ---------- árvore de caixas ----------
	const layoutTree = (item, S, path, scrolled) => {
		const { node, w, h } = item
		const s = S * ownScale(node)
		const box = { node, x: item.x, y: item.y, w, h, s, path: `${path}/${node.name || node.class}`, kids: [], shiftX: 0, shiftY: 0, scrolled }
		const p = paddingOf(node, w, h, s)
		box.pad = p
		let [iw, ih] = [w, h]
		if (node.class === 'ScrollingFrame') {
			const bar = prop(node, 'ScrollBarThickness') * s
			const canvas = udim2(prop(node, 'CanvasSize'))
			let [cw, ch] = [canvas[0] * w + canvas[1] * s, canvas[2] * h + canvas[3] * s]
			const auto = enumOf(node, 'AutomaticCanvasSize')
			const measureCanvas = () => {
				const inner = arrange(node, Math.max(0, Math.max(iw, cw) - p.l - p.r), Math.max(0, Math.max(ih, ch) - p.t - p.b), s, true)
				return [auto.includes('X') ? Math.max(cw, inner.w + p.l + p.r) : cw, auto.includes('Y') ? Math.max(ch, inner.h + p.t + p.b) : ch]
			}
			const insetV = enumOf(node, 'VerticalScrollBarInset')
			let real = measureCanvas()
			if (insetV === 'Always' || (insetV !== 'None' && real[1] > h + 0.5)) { iw -= bar; real = measureCanvas() }
			const insetH = enumOf(node, 'HorizontalScrollBarInset')
			if (insetH === 'Always' || (insetH !== 'None' && real[0] > w + 0.5)) ih -= bar
			box.canvas = [Math.max(iw, real[0]), Math.max(ih, real[1])]
			box.window = [iw, ih]
			box.bar = bar
			const at = vec2(prop(node, 'CanvasPosition'))
			box.shiftX = -Math.max(0, Math.min(box.canvas[0] - iw, at[0]))
			box.shiftY = -Math.max(0, Math.min(box.canvas[1] - ih, at[1]))
			iw = Math.max(iw, cw)
			ih = Math.max(ih, ch)
		}
		const inner = item.kids ? { items: item.kids } : arrange(node, Math.max(0, iw - p.l - p.r), Math.max(0, ih - p.t - p.b), s, false)
		box.kids = inner.items.map((k) => layoutTree({ ...k, x: k.x + p.l, y: k.y + p.t }, s, box.path, scrolled || node.class === 'ScrollingFrame'))
		box.kids.forEach((k) => { k.parent = box })
		return box
	}

	// ---------- pintura ----------
	const sequence = (value, isColor) => {
		const convert = (v) => (isColor ? rgb(v) : Number(v))
		if (typeof value === 'number') return [[0, value], [1, value]]
		const list = value?.Keypoints ?? value?.keypoints ?? value
		if (isColor && Array.isArray(list) && list.length === 3 && typeof list[0] === 'number') return [[0, convert(list)], [1, convert(list)]]
		return list.map((k) => (Array.isArray(k)
			? [k[0], convert(isColor && k.length >= 4 ? k.slice(1, 4) : k[1])]
			: [k.Time ?? k.time ?? k.t ?? 0, convert(k.Value ?? k.value ?? k.v ?? k.c)]))
	}
	const sample = (keys, t) => {
		if (t <= keys[0][0]) return keys[0][1]
		for (let i = 1; i < keys.length; i++) {
			if (t <= keys[i][0]) {
				const [t0, a] = keys[i - 1]
				const [t1, b] = keys[i]
				const k = t1 > t0 ? (t - t0) / (t1 - t0) : 1
				return Array.isArray(a) ? a.map((n, j) => n + (b[j] - n) * k) : a + (b - a) * k
			}
		}
		return keys[keys.length - 1][1]
	}
	// Preenchimento CSS de uma cor + UIGradient do elemento (o Roblox multiplica os dois).
	const fill = (owner, color, alpha, w, h) => {
		const g = find(owner, 'UIGradient')
		if (!g) return css(color, alpha)
		const colors = sequence(prop(g, 'Color', [[0, [1, 1, 1]], [1, [1, 1, 1]]]), true)
		const alphas = sequence(prop(g, 'Transparency', 0), false)
		const times = [...new Set([...colors, ...alphas].map((k) => k[0]))].sort((a, b) => a - b)
		const stop = (t) => css(mul(color, sample(colors, t)), alpha * (1 - sample(alphas, t)))
		const angle = prop(g, 'Rotation', 0)
		const off = vec2(prop(g, 'Offset', [0, 0]))
		if (enumOf(g, 'Type', 'Linear') === 'Radial') {
			return `radial-gradient(ellipse farthest-side at ${50 + off[0] * 100}% ${50 + off[1] * 100}%,${times.map((t) => `${stop(t)} ${t * 100}%`).join(',')})`
		}
		const r = (angle * Math.PI) / 180
		const length = Math.abs(w * Math.cos(r)) + Math.abs(h * Math.sin(r)) || 1
		const shift = (off[0] * w * Math.cos(r) + off[1] * h * Math.sin(r)) / length
		return `linear-gradient(${angle + 90}deg,${times.map((t) => `${stop(t)} ${((t + shift) * 100).toFixed(2)}%`).join(',')})`
	}
	const radii = (node, w, h, s) => {
		const c = find(node, 'UICorner')
		if (!c) return null
		const all = prop(c, 'CornerRadius', [0, 8])
		const one = (key) => { const u = udim(c.props?.[key] ?? all); return Math.max(0, Math.min(Math.min(w, h) / 2, u[0] * Math.min(w, h) + u[1] * s)) }
		return ['TopLeftRadius', 'TopRightRadius', 'BottomRightRadius', 'BottomLeftRadius'].map(one)
	}
	const div = (style, parent) => {
		const el = document.createElement('div')
		el.setAttribute('style', `position:absolute;box-sizing:border-box;${style}`)
		parent?.appendChild(el)
		return el
	}
	// Texturas embutidas aproximadas por máscaras de opacidade geradas aqui.
	const masks = {}
	const mask = (kind) => {
		if (masks[kind]) return masks[kind]
		const n = 128
		const c = document.createElement('canvas')
		c.width = c.height = n
		const g = c.getContext('2d')
		const img = g.createImageData(n, n)
		let seed = 7
		for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) {
			const [u, v] = [(x + 0.5) / n, (y + 0.5) / n]
			const d = Math.hypot(u - 0.5, v - 0.5) * 2
			seed = (seed * 1103515245 + 12345) % 2147483648
			const edge = Math.min(u, v, 1 - u, 1 - v)
			const a = { brilho: Math.max(0, 1 - d) ** 1.6, gradiente: 1 - v, sombra: Math.min(1, edge / 0.24) ** 1.5, ruido: (seed / 2147483648) ** 2, circulo: d < 0.97 ? 1 : 0 }[kind]
			img.data.set([255, 255, 255, a * 255], (y * n + x) * 4)
		}
		g.putImageData(img, 0, 0)
		return (masks[kind] = c.toDataURL())
	}
	const textureOf = (uri) => {
		const name = String(uri).toLowerCase()
		if (!name.startsWith('rbxasset://')) return null
		if (name.includes('shadowblur')) return 'sombra'
		if (name.includes('noise')) return 'ruido'
		if (name.includes('gradient')) return 'gradiente'
		if (name.includes('circle')) return 'circulo'
		if (name.includes('blank')) return 'vazio'
		if (/glow|smoke|spark|fire|explosion|forcefield/.test(name)) return 'brilho'
		return null
	}
	const paintImage = (box, el, radius) => {
		const { node, w, h, s } = box
		const uri = prop(node, 'Image') || node.props?.ImageContent?.Uri || ''
		const alpha = 1 - prop(node, 'ImageTransparency')
		if (!uri || alpha <= 0) return
		const kind = textureOf(uri)
		if (kind === 'vazio') return
		const round = radius ? `border-radius:${radius.map(px).join(' ')};` : ''
		if (!kind) {
			report.issue('imagem-desconhecida', box, { imagem: uri })
			div(`inset:0;${round}opacity:${alpha};background:repeating-conic-gradient(#b0208a 0 25%,#222 0 50%) 0 0/16px 16px`, el)
			return
		}
		const type = enumOf(node, 'ScaleType')
		const url = `url(${mask(kind)})`
		let how = `-webkit-mask:${url} center/100% 100% no-repeat;`
		if (type === 'Slice') {
			const cut = 48
			const edge = Math.min(cut * prop(node, 'SliceScale') * s, w / 2, h / 2)
			how = `-webkit-mask-box-image:${url} ${cut} fill/${px(edge)} stretch;`
		} else if (type === 'Tile') {
			const t = udim2(prop(node, 'TileSize'))
			how = `-webkit-mask:${url} 0 0/${px(Math.max(1, t[0] * w + t[1] * s))} ${px(Math.max(1, t[2] * h + t[3] * s))};`
		} else if (type === 'Fit') how = `-webkit-mask:${url} center/contain no-repeat;`
		else if (type === 'Crop') how = `-webkit-mask:${url} center/cover no-repeat;`
		div(`inset:0;${round}background:${fill(node, rgb(prop(node, 'ImageColor3')), alpha, w, h)};${how}`, el)
	}
	const paintBorder = (box, el, stroke, radius, isText) => {
		const { w, h, s } = box
		const sizing = enumOf(stroke, 'StrokeSizingMode', 'FixedSize')
		const t = prop(stroke, 'Thickness', 1) * (sizing === 'ScaledSize' ? Math.min(w, h) : s)
		const alpha = 1 - prop(stroke, 'Transparency', 0)
		if (t <= 0 || alpha <= 0) return
		const place = isText ? 'Outer' : enumOf(stroke, 'BorderStrokePosition', 'Outer')
		const offset = udim(prop(stroke, 'BorderOffset', [0, 0]))
		const out = { Outer: t, Center: t / 2, Inner: 0 }[place] + offset[0] * Math.min(w, h) + offset[1] * s
		const join = enumOf(stroke, 'LineJoinMode', 'Round')
		const curve = (radius ?? [0, 0, 0, 0]).map((r) => (r > 0 ? r + out : join === 'Round' ? out : 0))
		const color = rgb(prop(stroke, 'Color', [0, 0, 0]))
		const base = `left:${px(-out)};top:${px(-out)};width:${px(w + 2 * out)};height:${px(h + 2 * out)};border-radius:${curve.map(px).join(' ')};pointer-events:none;`
		if (find(stroke, 'UIGradient')) {
			div(`${base}padding:${px(t)};background:${fill(stroke, color, alpha, w, h)};-webkit-mask:linear-gradient(#000 0 0) content-box,linear-gradient(#000 0 0);-webkit-mask-composite:xor;mask-composite:exclude`, el)
		} else div(`${base}border:${px(t)} solid ${css(color, alpha)}`, el)
	}
	const paintText = (box, el) => {
		const { node, w, h, s, pad } = box
		const text = visibleText(node)
		if (text.trim() === '') return
		const iw = Math.max(0, w - pad.l - pad.r)
		const ih = Math.max(0, h - pad.t - pad.b)
		const wrapped = wrapsOf(node)
		const size = textSizeOf(node, iw, ih, s)
		const alpha = 1 - prop(node, 'TextTransparency')
		if (alpha <= 0) return
		const isPlaceholder = node.class === 'TextBox' && prop(node, 'Text', 'TextBox') === ''
		const color = rgb(prop(node, isPlaceholder ? 'PlaceholderColor3' : 'TextColor3'))
		const ax = enumOf(node, 'TextXAlignment')
		const ay = enumOf(node, 'TextYAlignment')
		const m = measureText(node, size, wrapped ? iw : null, s)
		const area = div(`left:${px(pad.l)};top:${px(pad.t)};width:${px(iw)};height:${px(ih)};display:flex;flex-direction:column;` +
			`justify-content:${{ Top: 'flex-start', Center: 'center', Bottom: 'flex-end' }[ay]};align-items:${{ Left: 'flex-start', Center: 'center', Right: 'flex-end' }[ax]}`, el)
		const line = document.createElement('div')
		const truncate = enumOf(node, 'TextTruncate') !== 'None'
		const overW = m.w > iw + TOLERANCE
		const overH = m.h > ih + TOLERANCE
		let style = `flex:none;text-align:${ax.toLowerCase()};${textStyle(node, size, wrapped)}${wrapped ? `width:${px(iw + 0.05)};` : ''}`
		if (truncate && (overW || overH)) {
			style += wrapped
				? `display:-webkit-box;-webkit-box-orient:vertical;overflow:hidden;-webkit-line-clamp:${Math.max(1, Math.floor((ih + 0.5) / (size * prop(node, 'LineHeight'))))};`
				: 'max-width:100%;overflow:hidden;text-overflow:ellipsis;'
			report.issue('texto-abreviado', box, { cabe: [iw, ih], precisa: [m.w, m.h] })
		} else if (overW || overH) {
			report.issue('texto-estoura', box, { cabe: [iw, ih], precisa: [m.w, m.h], tamanho: size })
			box.bad = true
		}
		if (wrapped && m.word > iw + TOLERANCE) {
			report.issue('palavra-quebrada', box, { cabe: [iw, ih], precisa: [m.word, m.h] })
			box.bad = true
		}
		if (size < 9 && text.length > 1) report.issue('texto-minusculo', box, { tamanho: size })
		const gradient = find(node, 'UIGradient')
		if (gradient) {
			// o degradê do Roblox ocupa a caixa do objeto; aqui ele é deslocado para coincidir com ela
			style += `background:${fill(node, color, alpha, iw, ih)};-webkit-background-clip:text;color:transparent;`
		} else style += `color:${css(color, alpha)};`
		const stroke = childrenOf(node).find((c) => c.class === 'UIStroke' && prop(c, 'Enabled', true) && enumOf(c, 'ApplyStrokeMode', 'Contextual') === 'Contextual')
		const legacy = 1 - prop(node, 'TextStrokeTransparency')
		if (stroke) style += `-webkit-text-stroke:${2 * prop(stroke, 'Thickness', 1) * s}px ${css(rgb(prop(stroke, 'Color', [0, 0, 0])), (1 - prop(stroke, 'Transparency', 0)) * alpha)};paint-order:stroke fill;`
		else if (legacy > 0) style += `-webkit-text-stroke:2px ${css(rgb(prop(node, 'TextStrokeColor3')), legacy * alpha)};paint-order:stroke fill;`
		line.setAttribute('style', style)
		line.innerHTML = `<span>${textHtml(node, s)}</span>`
		area.appendChild(line)
		box.textEl = line.firstChild
		box.textSize = size
	}
	const zOrder = (kids) => kids.map((k, i) => [k, i]).sort((a, b) => prop(a[0].node, 'ZIndex') - prop(b[0].node, 'ZIndex') || a[1] - b[1]).map((x) => x[0])
	const all = []
	// Pinta o próprio objeto e devolve o elemento onde os filhos entram.
	const paintBox = (box, parentEl, x, y, rotation, tilted) => {
		const { node, w, h, s } = box
		all.push(box)
		const radius = radii(node, w, h, s)
		const round = radius ? `border-radius:${radius.map(px).join(' ')};` : ''
		const group = node.class === 'CanvasGroup'
		const el = div(`left:${px(x)};top:${px(y)};width:${px(w)};height:${px(h)};${rotation ? `transform:rotate(${rotation}deg);` : ''}`, parentEl)
		box.el = el
		let host = el
		if (group) {
			host = div(`inset:0;overflow:hidden;isolation:isolate;${round}opacity:${1 - prop(node, 'GroupTransparency')};`, el)
			const g = find(node, 'UIGradient')
			if (g) {
				const alphaOnly = { class: 'x', props: {}, children: [{ class: 'UIGradient', props: { ...g.props, Color: [[0, [1, 1, 1]], [1, [1, 1, 1]]] } }] }
				host.style.webkitMaskImage = fill(alphaOnly, [0, 0, 0], 1, w, h)
			}
		}
		const alpha = 1 - prop(node, 'BackgroundTransparency')
		const border = prop(node, 'BorderSizePixel')
		if (alpha > 0) {
			const edge = border > 0 && !radius ? `box-shadow:0 0 0 ${border}px ${css(rgb(prop(node, 'BorderColor3')), alpha)};` : ''
			div(`inset:0;${round}${edge}background:${group ? css(rgb(prop(node, 'BackgroundColor3')), alpha) : fill(node, rgb(prop(node, 'BackgroundColor3')), alpha, w, h)}`, host)
		}
		if (IMAGE.has(node.class)) paintImage(box, host, radius)
		if (node.class === 'ViewportFrame' || node.class === 'VideoFrame') {
			div(`inset:0;${round}background:repeating-linear-gradient(45deg,#6664 0 8px,#8884 8px 16px);color:#ddd;font:11px reserva,sans-serif;display:flex;align-items:center;justify-content:center`, host).textContent = node.class
		}
		if (TEXT.has(node.class)) paintText(box, host)
		for (const stroke of childrenOf(node).filter((c) => c.class === 'UIStroke' && prop(c, 'Enabled', true))) {
			const contextual = enumOf(stroke, 'ApplyStrokeMode', 'Contextual') === 'Contextual'
			if (!TEXT.has(node.class) || !contextual) paintBorder(box, el, stroke, radius, false)
		}
		const scroll = node.class === 'ScrollingFrame'
		// Fora do CanvasGroup, o Roblox não recorta conteúdo de objetos girados.
		if ((scroll || prop(node, 'ClipsDescendants')) && !group) {
			box.clips = !tilted
			host = div(`left:0;top:0;width:${px(scroll ? box.window[0] : w)};height:${px(scroll ? box.window[1] : h)};${tilted ? '' : 'overflow:hidden;'}`, host)
			box.clipEl = host
		} else if (group) { box.clips = true; box.clipEl = host }
		return host
	}
	const paintBar = (box) => {
		const { node, w, h, bar, canvas, window: view } = box
		const color = css(rgb(prop(node, 'ScrollBarImageColor3')), 1 - prop(node, 'ScrollBarImageTransparency'))
		if (bar > 0 && canvas[1] > view[1] + 0.5) {
			const size = Math.max(bar, (view[1] * view[1]) / canvas[1])
			div(`right:0;top:${px((-box.shiftY / (canvas[1] - view[1])) * (view[1] - size))};width:${px(bar)};height:${px(size)};background:${color};border-radius:${px(bar / 2)}`, box.el)
		}
		if (bar > 0 && canvas[0] > view[0] + 0.5) {
			const size = Math.max(bar, (view[0] * view[0]) / canvas[0])
			div(`bottom:0;left:${px((-box.shiftX / (canvas[0] - view[0])) * (view[0] - size))};height:${px(bar)};width:${px(size)};background:${color};border-radius:${px(bar / 2)}`, box.el)
		}
	}
	const paintSibling = (box, parentEl, dx, dy, tilt) => {
		const rotation = prop(box.node, 'Rotation')
		const tilted = Math.abs(tilt + rotation) > 0.01
		const host = paintBox(box, parentEl, box.x + dx, box.y + dy, rotation, tilted)
		for (const kid of zOrder(box.kids)) paintSibling(kid, host, box.shiftX, box.shiftY, tilt + rotation)
		if (box.canvas) paintBar(box)
	}
	// ZIndexBehavior.Global: todos os objetos da tela disputam a mesma ordem, sem respeitar pai e filho.
	const paintGlobal = (roots, layer) => {
		const flat = []
		const walk = (box, cx, cy, tilt, clip) => {
			const total = tilt + prop(box.node, 'Rotation')
			flat.push({ box, cx, cy, tilt: total, clip })
			if (box.node.class === 'CanvasGroup') return
			const clips = (box.canvas || prop(box.node, 'ClipsDescendants')) && Math.abs(total) < 0.01
			const own = { l: cx - box.w / 2, t: cy - box.h / 2, r: cx + box.w / 2, b: cy + box.h / 2 }
			const next = clips ? { l: Math.max(clip.l, own.l), t: Math.max(clip.t, own.t), r: Math.min(clip.r, own.r), b: Math.min(clip.b, own.b) } : clip
			const rad = (total * Math.PI) / 180
			for (const kid of box.kids) {
				const dx = kid.x + box.shiftX + kid.w / 2 - box.w / 2
				const dy = kid.y + box.shiftY + kid.h / 2 - box.h / 2
				walk(kid, cx + dx * Math.cos(rad) - dy * Math.sin(rad), cy + dx * Math.sin(rad) + dy * Math.cos(rad), total, next)
			}
		}
		const everything = { l: -1e5, t: -1e5, r: 1e5, b: 1e5 }
		roots.forEach((b) => walk(b, b.x + b.w / 2, b.y + b.h / 2, 0, everything))
		flat.map((f, i) => [f, i]).sort((a, b) => prop(a[0].box.node, 'ZIndex') - prop(b[0].box.node, 'ZIndex') || a[1] - b[1]).forEach(([f]) => {
			const { box, clip } = f
			const wrap = div(`left:${px(clip.l)};top:${px(clip.t)};width:${px(Math.max(0, clip.r - clip.l))};height:${px(Math.max(0, clip.b - clip.t))};overflow:${clip.l > -1e5 ? 'hidden' : 'visible'}`, layer)
			const host = paintBox(box, wrap, f.cx - box.w / 2 - clip.l, f.cy - box.h / 2 - clip.t, f.tilt, Math.abs(f.tilt) > 0.01)
			if (box.node.class === 'CanvasGroup') for (const kid of zOrder(box.kids)) paintSibling(kid, host, 0, 0, f.tilt)
			if (box.canvas) paintBar(box)
		})
	}

	// ---------- conferência ----------
	const MIN_TOUCH = 44
	const round = (r) => [r.left ?? r.x, r.top ?? r.y, r.width, r.height].map((n) => Math.round(n))
	const inspect = (viewport) => {
		const texts = []
		for (const box of all) {
			const rect = box.el.getBoundingClientRect()
			box.rect = round(rect)
			if (touch && BUTTON.has(box.node.class) && prop(box.node, 'Active', true) !== false && (box.w < MIN_TOUCH - 0.5 || box.h < MIN_TOUCH - 0.5) && box.w > 0 && box.h > 0) {
				report.issue('botao-pequeno', box, { tamanho: [box.w, box.h], minimo: MIN_TOUCH })
				box.bad = true
			}
			const seen = box.textEl?.getBoundingClientRect() ?? (BUTTON.has(box.node.class) ? rect : null)
			if (!seen || seen.width < 1) continue
			if (!box.scrolled && (seen.left < -2 || seen.top < -2 || seen.right > viewport[0] + 2 || seen.bottom > viewport[1] + 2)) {
				report.issue('fora-da-tela', box, { visto: round(seen) })
				box.bad = true
			}
			for (let up = box; up; up = up.parent) {
				if (!up.clips || up.canvas || (up === box && !box.textEl)) continue
				const limit = up.clipEl.getBoundingClientRect()
				if (seen.left < limit.left - 2 || seen.top < limit.top - 2 || seen.right > limit.right + 2 || seen.bottom > limit.bottom + 2) {
					report.issue('cortado-pelo-pai', box, { pai: up.path, visto: round(seen), limite: round(limit) })
					box.bad = true
					break
				}
			}
			if (box.textEl) texts.push({ box, seen })
		}
		// dois textos visíveis um em cima do outro quase sempre é erro de leiaute (carimbos e etiquetas giradas são de propósito)
		const straight = (b) => { for (let u = b; u; u = u.parent) if (Math.abs(prop(u.node, 'Rotation')) > 0.01) return false; return true }
		const lone = texts.filter((t) => straight(t.box))
		for (let i = 0; i < lone.length; i++) for (let j = i + 1; j < lone.length; j++) {
			const [a, b] = [lone[i], lone[j]]
			if (a.box.root !== b.box.root) continue
			const x = Math.min(a.seen.right, b.seen.right) - Math.max(a.seen.left, b.seen.left)
			const y = Math.min(a.seen.bottom, b.seen.bottom) - Math.max(a.seen.top, b.seen.top)
			const smaller = Math.min(a.seen.width * a.seen.height, b.seen.width * b.seen.height)
			if (x > 3 && y > 3 && x * y > smaller * 0.12) report.issue('textos-sobrepostos', b.box, { com: a.box.path, area: [x, y] })
		}
	}
	const annotate = (layer) => {
		for (const box of all.filter((b) => b.bad)) {
			const r = box.el.getBoundingClientRect()
			div(`left:${r.left - 2}px;top:${r.top - 2}px;width:${r.width + 4}px;height:${r.height + 4}px;outline:2px solid #f22;background:#f002;`, layer)
			if (box.textEl) {
				const t = box.textEl.getBoundingClientRect()
				div(`left:${t.left}px;top:${t.top}px;width:${t.width}px;height:${t.height}px;outline:1px dashed #fa0;`, layer)
			}
		}
	}

	window.renderGui = (tree, options) => {
		fonts = options.fonts
		touch = options.device === 'touch'
		const issues = []
		const notes = {}
		report = {
			issue: (tipo, box, extra) => {
				const clean = Object.fromEntries(Object.entries(extra ?? {}).map(([k, v]) => [k, Array.isArray(v) ? v.map((n) => Math.round(n * 10) / 10) : typeof v === 'number' ? Math.round(v * 10) / 10 : v]))
				issues.push({ tipo, caminho: box.path, texto: TEXT.has(box.node.class) ? visibleText(box.node).slice(0, 80) : undefined, ...clean, box })
			},
			note: (kind, value) => { (notes[kind] ??= new Set()).add(value) },
		}
		canvasLayer = document.getElementById('tela')
		ruler = document.getElementById('regua')
		const mark = (node) => { node.id = ++nextId; node.children ??= []; node.children.forEach(mark) }
		const guis = []
		const collect = (node) => {
			if (Array.isArray(node)) return node.forEach(collect)
			if (!node) return
			if (['ScreenGui', 'SurfaceGui', 'BillboardGui'].includes(node.class)) guis.push(node)
			else if (OBJECT.has(node.class)) guis.push({ class: 'ScreenGui', name: '(avulso)', props: { ZIndexBehavior: 'Sibling', ScreenInsets: 'None' }, children: [node] })
			else (node.children ?? node.roots ?? []).forEach(collect)
		}
		collect(tree)
		const shown = guis.filter((g) => {
			if (options.only && !options.only.includes(g.name)) return false
			if (!options.all && prop(g, 'Enabled', true) === false) return false
			if (g.class !== 'ScreenGui' && !options.only) { report.note('ignorado', `${g.class} ${g.name}`); return false }
			return true
		})
		shown.map((g, i) => [g, i]).sort((a, b) => prop(a[0], 'DisplayOrder', 0) - prop(b[0], 'DisplayOrder', 0) || a[1] - b[1]).forEach(([gui]) => {
			mark(gui)
			const insets = enumOf(gui, 'ScreenInsets', 'CoreUISafeInsets')
			const full = prop(gui, 'IgnoreGuiInset', false) || insets === 'None' || insets === 'DeviceSafeInsets' || gui.class !== 'ScreenGui'
			const top = full ? 0 : options.inset
			let [w, h] = [options.viewport[0], options.viewport[1] - top]
			if (gui.class === 'SurfaceGui' && gui.props?.CanvasSize) [w, h] = vec2(gui.props.CanvasSize)
			if (gui.class === 'BillboardGui') { const u = udim2(prop(gui, 'Size', [0, 200, 0, 50])); [w, h] = [u[0] * 50 + u[1], u[2] * 50 + u[3]] }
			const layer = div(`left:0;top:${top}px;width:${w}px;height:${h}px;`, canvasLayer)
			const placed = arrange(gui, w, h, ownScale(gui), false).items.map((i) => layoutTree(i, ownScale(gui), gui.name, false))
			const tag = (b) => { b.root = gui; b.kids.forEach(tag) }
			placed.forEach(tag)
			if (enumOf(gui, 'ZIndexBehavior', 'Global') === 'Global') paintGlobal(placed, layer)
			else zOrder(placed).forEach((b) => paintSibling(b, layer, 0, 0, 0))
		})
		inspect(options.viewport)
		if (options.annotate) annotate(document.getElementById('marcas'))
		return {
			telas: shown.map((g) => g.name),
			objetos: all.length,
			problemas: issues.map(({ box, ...rest }) => ({ ...rest, caixa: box.rect ?? null })),
			avisos: Object.fromEntries(Object.entries(notes).map(([k, v]) => [k, [...v]])),
			...(options.dump ? { caixas: all.map((b) => ({ caminho: b.path, classe: b.node.class, caixa: b.rect, texto: b.textSize })) } : {}),
		}
	}
})()
