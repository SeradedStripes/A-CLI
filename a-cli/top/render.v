module top

import strings
import term
import term.ui as tui

fn braille_bit(col int, sub int) int {
	if col == 0 {
		match sub {
			0 { return 0x01 }
			1 { return 0x02 }
			2 { return 0x04 }
			else { return 0x40 }
		}
	}
	match sub {
		0 { return 0x08 }
		1 { return 0x10 }
		2 { return 0x20 }
		else { return 0x80 }
	}
}

fn braille_py(value f64, maxv f64, pix_rows int) int {
	mut frac := value / maxv
	if frac < 0 {
		frac = 0.0
	}
	if frac > 1 {
		frac = 1.0
	}
	mut py := int(frac * f64(pix_rows - 1) + 0.5)
	if py > pix_rows - 1 {
		py = pix_rows - 1
	}
	if py < 0 {
		py = 0
	}
	return py
}

fn braille_graph(values []f64, width int, height int, max_value f64) []string {
	if width <= 0 || height <= 0 {
		return []string{}
	}
	px_cols := width * 2
	pix_rows := height * 4
	mut maxv := max_value
	if maxv <= 0 {
		maxv = 0.0
		for v in values {
			if v > maxv {
				maxv = v
			}
		}
		if maxv <= 0 {
			maxv = 1.0
		}
	}
	mut pts := []int{len: px_cols}
	for i in 0 .. px_cols {
		pts[i] = -1
	}
	mut start := values.len - px_cols
	if start < 0 {
		start = 0
	}
	window := values[start..]
	if window.len >= 2 && px_cols >= 2 {
		// Stretch sparse samples across the width with linear interpolation.
		for col in 0 .. px_cols {
			fpos := f64(col) * f64(window.len - 1) / f64(px_cols - 1)
			i0 := int(fpos)
			mut i1 := i0 + 1
			if i1 > window.len - 1 {
				i1 = window.len - 1
			}
			frac_between := fpos - f64(i0)
			v := window[i0] * (1.0 - frac_between) + window[i1] * frac_between
			pts[col] = braille_py(v, maxv, pix_rows)
		}
	} else {
		offset := px_cols - window.len
		for i, v in window {
			pts[offset + i] = braille_py(v, maxv, pix_rows)
		}
	}
	mut grid := [][]bool{}
	for _ in 0 .. pix_rows {
		grid << []bool{len: px_cols}
	}
	for col in 0 .. px_cols {
		if pts[col] >= 0 {
			grid[pts[col]][col] = true
		}
	}
	for col in 1 .. px_cols {
		if pts[col] >= 0 && pts[col - 1] >= 0 {
			lo := if pts[col] < pts[col - 1] { pts[col] } else { pts[col - 1] }
			hi := if pts[col] > pts[col - 1] { pts[col] } else { pts[col - 1] }
			for py in lo .. hi + 1 {
				grid[py][col] = true
			}
		}
	}
	mut lines := []string{}
	for r in 0 .. height {
		top_pix := pix_rows - 1 - r * 4
		mut line := ''
		for cx in 0 .. width {
			mut mask := 0
			for sub in 0 .. 4 {
				pix := top_pix - sub
				if grid[pix][cx * 2] {
					mask |= braille_bit(0, sub)
				}
				if grid[pix][cx * 2 + 1] {
					mask |= braille_bit(1, sub)
				}
			}
			line += rune(0x2800 + mask).str()
		}
		lines << line
	}
	return lines
}

fn (mut app TopApp) render() {
	mut ctx := app.tui
	mut width := ctx.window_width
	mut height := ctx.window_height
	if width <= 0 || height <= 0 {
		w, h := term.get_terminal_size()
		if width <= 0 {
			width = w
		}
		if height <= 0 {
			height = h
		}
	}
	ctx.clear()
	if width < 72 || height < 10 {
		ctx.set_color(r: 255, g: 200, b: 80)
		ctx.draw_text(1, 1, 'Terminal too small for a top.')
		ctx.draw_text(1, 2, 'Resize to at least 72x10.')
		ctx.reset()
		ctx.flush()
		return
	}

	clk := app.sampler.clk_tck
	sidebar_w := if width >= 110 { 16 } else { 8 }
	app.draw_box(1, 1, sidebar_w, height - 1, 'a top', tui.Color{ r: 255, g: 190, b: 90 })
	app.draw_sidebar(2, 2, sidebar_w - 2, height - 3, sidebar_w)
	main_x := sidebar_w + 1
	main_w := width - sidebar_w
	app.draw_box(main_x, 1, main_w, height - 1, section_title(app.section),
		section_color(app.section))
	ix := main_x + 1
	iy := 2
	iw := main_w - 2
	ih := height - 3
	match app.section {
		.cpu {
			app.draw_cpu_section(ix, iy, iw, ih)
		}
		.mem {
			app.draw_mem_section(ix, iy, iw, ih)
		}
		.proc {
			app.draw_proc_section(ix, iy, iw, ih, clk)
		}
		.net {
			app.draw_net_section(ix, iy, iw, ih)
		}
		.disk {
			app.draw_disk_section(ix, iy, iw, ih)
		}
		.sys {
			app.draw_sys_section(ix, iy, iw, ih)
		}
	}
	app.draw_footer(width, height)
	ctx.reset()

	if app.mode != .normal {
		ctx.show_cursor()
		mut prompt_x := 1
		if app.mode == .filter {
			prompt_x = 2 + rune_width(app.prompt_buffer)
		} else {
			prompt_x = 2 + rune_width('Send signal to PID ${app.current_pid()} [TERM]: ') + rune_width(app.prompt_buffer) + 1
		}
		if prompt_x > width {
			prompt_x = width
		}
		ctx.set_cursor_position(prompt_x, height)
	} else {
		ctx.hide_cursor()
		ctx.set_cursor_position(1, 1)
	}
	ctx.flush()
}

fn (mut app TopApp) draw_sidebar(x int, y int, w int, h int, box_w int) {
	mut ctx := app.tui
	secs := [TopSection.cpu, TopSection.mem, TopSection.proc, TopSection.net, TopSection.disk,
		TopSection.sys]
	labels := ['CPU', 'MEM', 'PROC', 'NET', 'DISK', 'SYS']
	for i in 0 .. secs.len {
		if i >= h {
			break
		}
		s := secs[i]
		mut text := ''
		if box_w >= 16 {
			marker := if s == app.section && app.focus == .sidebar { '▸' } else { ' ' }
			text = '${marker} ${i + 1} ${labels[i]}'
		} else {
			text = '${i + 1} ${labels[i]}'
		}
		if s == app.section {
			ctx.set_bg_color(r: 61, g: 89, b: 161)
			ctx.set_color(r: 255, g: 255, b: 255)
			ctx.draw_text(x, y + i, pad_right(text, w))
			ctx.reset_bg_color()
			ctx.reset_color()
		} else {
			ctx.set_color(r: 170, g: 170, b: 170)
			ctx.draw_text(x, y + i, truncate_runes(text, w))
			ctx.reset_color()
		}
	}
	if box_w >= 16 && h > 8 {
		sys := app.sys
		load_fields := sys.load_avg.fields()
		load1 := if load_fields.len > 0 { load_fields[0] } else { '' }
		ctx.set_color(r: 120, g: 120, b: 120)
		ctx.draw_text(x, y + h - 2, truncate_runes('up ${format_uptime(sys.uptime_sec)}', w))
		ctx.draw_text(x, y + h - 1, truncate_runes('load ${load1}', w))
		ctx.reset_color()
	}
}

fn (mut app TopApp) draw_text_line(x int, y int, w int, text string, color tui.Color) {
	mut ctx := app.tui
	ctx.set_color(color)
	ctx.draw_text(x, y, truncate_runes(text, w))
	ctx.reset_color()
}

fn (mut app TopApp) draw_graph_block(x int, y int, w int, h int, label string, values []f64, color tui.Color, graph_h int, max_value f64) int {
	if h <= 0 {
		return 0
	}
	mut ctx := app.tui
	ctx.set_color(r: 170, g: 170, b: 170)
	ctx.draw_text(x, y, truncate_runes(label, w))
	ctx.reset_color()
	if h < 2 {
		return 1
	}
	mut gh := graph_h
	if gh > h - 1 {
		gh = h - 1
	}
	ctx.set_color(color)
	for i, line in braille_graph(values, w, gh, max_value) {
		ctx.draw_text(x, y + 1 + i, line)
	}
	ctx.reset_color()
	return 1 + gh
}

fn (mut app TopApp) draw_kv(x int, y int, w int, label string, value string) {
	if w <= 0 {
		return
	}
	mut ctx := app.tui
	ctx.set_color(r: 140, g: 140, b: 140)
	ctx.draw_text(x, y, pad_right(label, 12))
	ctx.reset_color()
	ctx.set_color(r: 215, g: 215, b: 215)
	ctx.draw_text(x + 12, y, truncate_runes(value, w - 12))
	ctx.reset_color()
}

fn (mut app TopApp) draw_cpu_section(x int, y int, w int, h int) {
	sys := app.sys
	mut row := 0
	label := 'Total ${format_tenths(sys.cpu_pct)}%  load ${sys.load_avg}'
	row += app.draw_graph_block(x, y + row, w, h - row, label, app.cpu_history,
		cpu_bar_color(sys.cpu_pct), 3, 100.0)
	row++
	if row < h {
		row += app.draw_cpu_cores(x, y + row, w, h - row)
	}
	if row < h {
		row++
	}
	if row < h {
		counts := '${sys.tasks_total} processes  ${sys.tasks_running} running  ${sys.tasks_sleeping} sleeping  ${sys.tasks_zombie} zombie  ${sys.tasks_stopped} stopped'
		app.draw_text_line(x, y + row, w, counts, tui.Color{ r: 170, g: 170, b: 170 })
	}
}

fn (mut app TopApp) draw_mem_section(x int, y int, w int, h int) {
	if w <= 0 || h <= 0 {
		return
	}
	mut ctx := app.tui
	sys := app.sys
	mem_pct := percent_of(sys.mem_used, sys.mem_total)
	mut used_w := int(clamp_pct(mem_pct) / 100.0 * f64(w) + 0.5)
	cache_pct := percent_of(sys.cache_bytes, sys.mem_total)
	mut cache_w := int(clamp_pct(cache_pct) / 100.0 * f64(w) + 0.5)
	if used_w > w {
		used_w = w
	}
	if used_w + cache_w > w {
		cache_w = w - used_w
	}
	if cache_w < 0 {
		cache_w = 0
	}
	mut bx := x
	if used_w > 0 {
		ctx.set_color(r: 255, g: 95, b: 130)
		ctx.draw_text(bx, y, strings.repeat_string('█', used_w))
		bx += used_w
	}
	if cache_w > 0 {
		ctx.set_color(r: 85, g: 165, b: 255)
		ctx.draw_text(bx, y, strings.repeat_string('█', cache_w))
		bx += cache_w
	}
	free_w := w - used_w - cache_w
	if free_w > 0 {
		ctx.set_color(r: 75, g: 75, b: 90)
		ctx.draw_text(bx, y, strings.repeat_string('░', free_w))
	}
	ctx.reset_color()

	mut avail := u64(0)
	if sys.mem_used <= sys.mem_total {
		avail = sys.mem_total - sys.mem_used
	}
	mem_line := 'Mem ${format_bytes(sys.mem_used)} / ${format_bytes(sys.mem_total)} (${format_tenths(mem_pct)}%)'
	avail_line := 'Available ${format_bytes(avail)}  Cache ${format_bytes(sys.cache_bytes)}'
	mut row := 2
	if row < h {
		app.draw_text_line(x, y + row, w, mem_line, tui.Color{ r: 200, g: 200, b: 200 })
		row++
	}
	if row < h {
		app.draw_text_line(x, y + row, w, avail_line, tui.Color{ r: 170, g: 170, b: 170 })
		row++
	}
	row++
	if row < h {
		row += app.draw_graph_block(x, y + row, w, h - row,
			'Used ${format_tenths(mem_pct)}%', app.mem_history,
			tui.Color{ r: 110, g: 190, b: 255 }, 3, 100.0)
	}
	if row < h {
		row += app.draw_graph_block(x, y + row, w, h - row,
			'Cache ${format_tenths(cache_pct)}%', app.cache_history,
			tui.Color{ r: 85, g: 165, b: 255 }, 2, 100.0)
	}
	if sys.swap_total > 0 && row < h {
		swap_pct := percent_of(sys.swap_used, sys.swap_total)
		row += app.draw_graph_block(x, y + row, w, h - row,
			'Swap ${format_tenths(swap_pct)}%', app.swap_history,
			tui.Color{ r: 255, g: 190, b: 90 }, 2, 100.0)
	}
	if row < h {
		row++
	}
	if row < h {
		swap_line := if sys.swap_total > 0 {
			'Swap ${format_bytes(sys.swap_used)} / ${format_bytes(sys.swap_total)}'
		} else {
			'Swap none'
		}
		app.draw_text_line(x, y + row, w, swap_line, tui.Color{ r: 170, g: 170, b: 170 })
		row++
	}
	if row < h {
		app.draw_text_line(x, y + row, w, 'Cached ${format_bytes(sys.cached_bytes)}  Buffers ${format_bytes(sys.buffers_bytes)}',
			tui.Color{ r: 170, g: 170, b: 170 })
	}
}

fn (mut app TopApp) draw_proc_section(x int, y int, w int, h int, clk int) {
	mut ctx := app.tui
	app.draw_proc_header(x, y, w)
	mut rows := h - 1
	if rows < 0 {
		rows = 0
	}
	if rows > 0 {
		app.page_rows = rows
	}
	app.adjust_scroll()
	for i in 0 .. rows {
		idx := app.scroll + i
		yy := y + 1 + i
		if idx >= app.view.len {
			break
		}
		row := app.view[idx]
		p := row.proc
		cells := proc_cells(p, clk, w, row.full_command)
		row_text := pad_right(join_cells(cells), w)
		if idx == app.selected {
			ctx.set_bg_color(r: 61, g: 89, b: 161)
			ctx.set_color(r: 255, g: 255, b: 255)
			ctx.draw_text(x, yy, row_text)
			ctx.reset_bg_color()
			ctx.reset_color()
		} else {
			ctx.set_color(r: 215, g: 215, b: 215)
			ctx.draw_text(x, yy, row_text)
			cpu_x := x + top_col_pid + top_col_gap + top_col_user + top_col_gap
			ctx.set_color(cpu_bar_color(p.cpu_pct))
			ctx.draw_text(cpu_x, yy, pad_left(format_tenths(p.cpu_pct), top_col_cpu))
			ctx.reset_color()
		}
	}
}

fn (mut app TopApp) draw_net_section(x int, y int, w int, h int) {
	sys := app.sys
	if sys.net_ifaces.len == 0 {
		app.draw_text_line(x, y, w, 'No network interfaces found.',
			tui.Color{ r: 170, g: 170, b: 170 })
		return
	}
	mut row := 0
	route_text := if sys.net_default != '' {
		'  default ${sys.net_default} via ${sys.net_gateway}'
	} else {
		''
	}
	app.draw_text_line(x, y + row, w,
		'RX ${format_rate(sys.net_rx_rate)}  TX ${format_rate(sys.net_tx_rate)}${route_text}',
		tui.Color{ r: 200, g: 200, b: 200 })
	row += 2
	if row < h {
		row += app.draw_graph_block(x, y + row, w, h - row, 'RX rate', app.net_rx_history,
			tui.Color{ r: 90, g: 220, b: 140 }, 2, 0.0)
	}
	if row < h {
		row += app.draw_graph_block(x, y + row, w, h - row, 'TX rate', app.net_tx_history,
			tui.Color{ r: 100, g: 180, b: 255 }, 2, 0.0)
	}
	if row < h {
		row++
	}
	if row < h {
		header := pad_right('INTERFACE', 14) + ' ' + pad_right('STATE', 10) + ' ' + pad_left('RX RATE', 12) + ' ' + pad_left('TX RATE', 12) + ' ' + pad_left('RX TOTAL', 12) + ' ' + pad_left('TX TOTAL', 12)
		app.draw_text_line(x, y + row, w, header, tui.Color{ r: 120, g: 200, b: 160 })
		row++
	}
	for iface in sys.net_ifaces {
		if row >= h {
			break
		}
		name := if iface.is_default { '*${iface.name}' } else { iface.name }
		row_text := pad_right(name, 14) + ' ' + pad_right(iface.state, 10) + ' ' + pad_left(format_rate(iface.rx_rate), 12) + ' ' + pad_left(format_rate(iface.tx_rate), 12) + ' ' + pad_left(format_bytes(iface.rx_bytes), 12) + ' ' + pad_left(format_bytes(iface.tx_bytes), 12)
		app.draw_text_line(x, y + row, w, row_text, tui.Color{ r: 215, g: 215, b: 215 })
		row++
	}
}

fn (mut app TopApp) draw_disk_section(x int, y int, w int, h int) {
	sys := app.sys
	if sys.disks.len == 0 {
		app.draw_text_line(x, y, w, 'No disks found.', tui.Color{ r: 170, g: 170, b: 170 })
		return
	}
	mut ctx := app.tui
	header := pad_right('MOUNT', 22) + ' ' + pad_right('SOURCE', 16) + ' ' + pad_right('TYPE', 8) + ' ' + pad_left('SIZE', 10) + ' ' + pad_left('USED', 10) + ' ' + pad_left('AVAIL', 10) + ' USE%'
	app.draw_text_line(x, y, w, header, tui.Color{ r: 200, g: 180, b: 120 })
	mut row := 1
	for d in sys.disks {
		if row >= h {
			break
		}
		pct := percent_of(d.used, d.total)
		row_text := pad_right(d.mount, 22) + ' ' + pad_right(d.source, 16) + ' ' + pad_right(d.fstype, 8) + ' ' + pad_left(format_bytes(d.total), 10) + ' ' + pad_left(format_bytes(d.used), 10) + ' ' + pad_left(format_bytes(d.avail), 10) + ' ' + bar(pct, 8) + ' ' + pad_left(format_tenths(pct) + '%', 6)
		app.draw_text_line(x, y + row, w, row_text, tui.Color{ r: 215, g: 215, b: 215 })
		bar_x := x + 22 + 1 + 16 + 1 + 8 + 1 + 10 + 1 + 10 + 1 + 10 + 1
		ctx.set_color(cpu_bar_color(pct))
		ctx.draw_text(bar_x, y + row, bar(pct, 8))
		ctx.reset_color()
		row++
	}
}

fn (mut app TopApp) draw_sys_section(x int, y int, w int, h int) {
	sys := app.sys
	route := if sys.net_default != '' {
		'${sys.net_default} via ${sys.net_gateway}'
	} else {
		'none'
	}
	swap_line := if sys.swap_total > 0 {
		'${format_bytes(sys.swap_used)} / ${format_bytes(sys.swap_total)}'
	} else {
		'none'
	}
	labels := ['Hostname', 'OS', 'Kernel', 'CPU', 'Cores', 'Uptime', 'Load', 'Processes', 'Memory',
		'Swap', 'Route']
	values := [
		sys.hostname,
		sys.os_name,
		sys.kernel,
		sys.cpu_model,
		'${sys.ncpu}',
		format_uptime(sys.uptime_sec),
		sys.load_avg,
		'${sys.tasks_total} (${sys.tasks_running}R/${sys.tasks_sleeping}S/${sys.tasks_zombie}Z)',
		'${format_bytes(sys.mem_used)} / ${format_bytes(sys.mem_total)}',
		swap_line,
		route,
	]
	if w >= 70 {
		col_w := w / 2
		for i in 0 .. labels.len {
			if i % 2 == 1 {
				continue
			}
			row := i / 2
			if row >= h {
				break
			}
			app.draw_kv(x, y + row, col_w, labels[i], values[i])
			if i + 1 < labels.len {
				app.draw_kv(x + col_w, y + row, col_w, labels[i + 1], values[i + 1])
			}
		}
	} else {
		for i in 0 .. labels.len {
			if i >= h {
				break
			}
			app.draw_kv(x, y + i, w, labels[i], values[i])
		}
	}
}

fn (mut app TopApp) draw_box(x int, y int, w int, h int, title string, color tui.Color) {
	if w < 4 || h < 3 {
		return
	}
	mut ctx := app.tui
	ctx.set_color(color)
	ctx.draw_text(x, y, '╭─ ')
	mut max_title := w - 5
	if max_title < 0 {
		max_title = 0
	}
	t := truncate_runes(title, max_title)
	ctx.bold()
	ctx.draw_text(x + 3, y, t + ' ')
	ctx.reset()
	ctx.set_color(color)
	used := 3 + rune_width(t) + 1
	mut dashes := w - used - 1
	if dashes < 0 {
		dashes = 0
	}
	ctx.draw_text(x + used, y, strings.repeat_string('─', dashes) + '╮')
	for row in 1 .. h - 1 {
		ctx.draw_text(x, y + row, '│')
		ctx.draw_text(x + w - 1, y + row, '│')
	}
	ctx.draw_text(x, y + h - 1, '╰' + strings.repeat_string('─', w - 2) + '╯')
	ctx.reset()
}

fn (mut app TopApp) draw_core_row(x int, y int, label string, pct f64, values []f64, graph_w int) {
	mut ctx := app.tui
	ctx.set_color(r: 170, g: 170, b: 170)
	ctx.draw_text(x, y, pad_right(label, 5))
	ctx.set_color(cpu_bar_color(pct))
	graph := braille_graph(values, graph_w, 1, 100.0)
	if graph.len > 0 {
		ctx.draw_text(x + 5, y, graph[0])
	}
	ctx.set_color(r: 215, g: 215, b: 215)
	ctx.draw_text(x + 5 + graph_w + 1, y, format_tenths(pct) + '%')
	ctx.reset_color()
}

fn (mut app TopApp) draw_cpu_cores(x int, y int, w int, h int) int {
	if w <= 0 || h <= 0 {
		return 0
	}
	sys := app.sys
	n := sys.core_pcts.len
	if n == 0 {
		graph_w := w - 12
		app.draw_core_row(x, y, 'all', sys.cpu_pct, app.cpu_history, graph_w)
		return 1
	}
	mut cols := (n + h - 1) / h
	mut max_cols := w / 22
	if max_cols < 1 {
		max_cols = 1
	}
	if cols > max_cols {
		cols = max_cols
	}
	mut cell_w := w / cols
	mut graph_w := cell_w - 12
	mut rows_needed := (n + cols - 1) / cols
	if rows_needed > h {
		cols = w / 15
		if cols < 1 {
			cols = 1
		}
		cell_w = w / cols
		graph_w = 3
		rows_needed = (n + cols - 1) / cols
	}
	if graph_w < 3 {
		graph_w = 3
	}
	mut shown := n
	if shown > cols * h {
		shown = cols * h
	}
	for idx in 0 .. shown {
		col := idx % cols
		row := idx / cols
		mut values := []f64{}
		if idx < app.core_history.len {
			values = app.core_history[idx]
		}
		app.draw_core_row(x + col * cell_w, y + row, 'cpu${idx}', sys.core_pcts[idx],
			values, graph_w)
	}
	mut used_rows := rows_needed
	if rows_needed < h {
		app.draw_core_row(x, y + rows_needed, 'all', sys.cpu_pct, app.cpu_history, graph_w)
		used_rows++
	}
	if used_rows > h {
		used_rows = h
	}
	return used_rows
}

fn (mut app TopApp) draw_proc_header(x int, y int, w int) {
	mut ctx := app.tui
	cells := top_header_cells()
	colors := [
		tui.Color{ r: 200, g: 140, b: 255 },
		tui.Color{ r: 90, g: 220, b: 200 },
		tui.Color{ r: 255, g: 130, b: 80 },
		tui.Color{ r: 100, g: 180, b: 255 },
		tui.Color{ r: 255, g: 215, b: 120 },
		tui.Color{ r: 170, g: 170, b: 170 },
		tui.Color{ r: 170, g: 170, b: 170 },
		tui.Color{ r: 215, g: 215, b: 215 },
	]
	ctx.bold()
	mut cx := x
	for i, cell in cells {
		if cx >= x + w {
			break
		}
		ctx.set_color(colors[i])
		ctx.draw_text(cx, y, truncate_runes(cell, x + w - cx))
		cx += rune_width(cell) + top_col_gap
	}
	ctx.reset()
}

fn (mut app TopApp) draw_footer(width int, height int) {
	mut ctx := app.tui
	if app.mode == .filter {
		ctx.set_color(r: 255, g: 255, b: 255)
		ctx.draw_text(1, height, truncate_runes('/${app.prompt_buffer}', width))
		ctx.reset()
		return
	}
	if app.mode == .kill {
		ctx.set_color(r: 255, g: 255, b: 255)
		pid := app.current_pid()
		ctx.draw_text(1, height, truncate_runes('Send signal to PID ${pid} [TERM]: ${app.prompt_buffer}',
			width))
		ctx.reset()
		return
	}
	if app.message_active() {
		ctx.set_color(r: 150, g: 150, b: 150)
		ctx.draw_text(1, height, truncate_runes(app.message, width))
		ctx.reset()
		return
	}
	mut keys := ['q', '↑↓', 'c/m/p/t/n', 'r', '/', 'K', 'F5', 'space', 'tab']
	mut labels := ['quit', 'move', 'sort', 'reverse', 'filter', 'kill', 'tree', 'pause', 'sections']
	if app.focus == .sidebar {
		keys = ['↑↓', '1-6', 'tab', 'q']
		labels = ['section', 'jump', 'content', 'quit']
	}
	mut fx := 1
	for i in 0 .. keys.len {
		if fx >= width {
			break
		}
		key_text := '[${keys[i]}]'
		ctx.bold()
		ctx.set_color(r: 255, g: 190, b: 90)
		ctx.draw_text(fx, height, truncate_runes(key_text, width - fx + 1))
		ctx.reset()
		fx += rune_width(key_text)
		if fx >= width {
			break
		}
		ctx.set_color(r: 140, g: 140, b: 140)
		label_text := ' ${labels[i]}  '
		ctx.draw_text(fx, height, truncate_runes(label_text, width - fx + 1))
		fx += rune_width(label_text)
	}
	ctx.reset()
}

fn cpu_bar_color(pct f64) tui.Color {
	if pct >= 90 {
		return tui.Color{ r: 255, g: 80, b: 80 }
	}
	if pct >= 70 {
		return tui.Color{ r: 255, g: 190, b: 80 }
	}
	if pct >= 40 {
		return tui.Color{ r: 255, g: 230, b: 120 }
	}
	return tui.Color{ r: 90, g: 220, b: 120 }
}
