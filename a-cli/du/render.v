module du

import strings
import term
import time

fn human_size(bytes u64) string {
	if bytes < 1024 {
		return '${bytes} B'
	}
	mut size := f64(bytes)
	units := ['KB', 'MB', 'GB', 'TB', 'PB']
	mut unit_idx := -1
	for i in 0 .. units.len {
		size /= 1024.0
		unit_idx = i
		if size < 1024.0 {
			break
		}
	}
	if unit_idx < 0 {
		unit_idx = 0
	}
	return '${size:.1f} ${units[unit_idx]}'
}

fn pad_right_d(s string, width int) string {
	if s.runes().len >= width {
		return s
	}
	return s + strings.repeat(` `, width - s.runes().len)
}

fn pad_left_d(s string, width int) string {
	if s.runes().len >= width {
		return s
	}
	return strings.repeat(` `, width - s.runes().len) + s
}

fn (mut app DuApp) render() {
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
	if width < 40 || height < 8 {
		ctx.set_color(r: 255, g: 200, b: 80)
		ctx.draw_text(1, 1, 'Terminal too small for a du.')
		ctx.reset()
		ctx.flush()
		return
	}

	// Header
	ctx.set_color(r: 255, g: 190, b: 90)
	ctx.draw_text(1, 1, 'a du')
	ctx.reset()
	ctx.draw_text(1, 2, pad_right_d(app.current_path, width - 2))
	ctx.draw_text(1, 3, 'Total: ${human_size(app.total_size)}  Items: ${app.entries.len}')

	// List area
	list_start_y := 5
	mut list_h := height - 7
	if list_h < 1 {
		list_h = 1
	}
	mut y := list_start_y
	mut shown := 0
	for i in app.scroll .. app.entries.len {
		if shown >= list_h {
			break
		}
		entry := app.entries[i]
		is_sel := i == app.selected
		if is_sel {
			ctx.set_bg_color(r: 60, g: 60, b: 80)
			ctx.set_color(r: 255, g: 255, b: 255)
		} else {
			ctx.reset()
		}
		size_str := pad_left_d(human_size(entry.size), 10)
		name := entry.name
		suffix := if entry.is_dir { '/' } else { '' }
		line := '${size_str}  ${name}${suffix}'
		ctx.draw_text(1, y + shown, pad_right_d(line, width - 2))
		if is_sel {
			ctx.reset()
		}
		shown++
	}

	// Footer
	footer_y := height
	ctx.reset()
	ctx.set_color(r: 170, g: 170, b: 170)
	msg := if app.message != '' && time.now().unix_milli() < app.message_until {
		app.message
	} else {
		'q quit  Enter open  Backspace/h up  j/k move'
	}
	ctx.draw_text(1, footer_y, pad_right_d(msg, width - 2))
	ctx.reset()

	ctx.hide_cursor()
	ctx.set_cursor_position(1, 1)
	ctx.flush()
}
