module top

import os
import term.ui as tui
import time

fn top_init(x voidptr) {
	mut app := unsafe { &TopApp(x) }
	app.refresh_or_message()
	mut interval_ms := i64(app.opts.interval * 1000.0)
	if interval_ms < 100 {
		interval_ms = 100
	}
	app.next_refresh_ms = time.now().unix_milli() + interval_ms
	app.dirty = true
}

fn top_frame(x voidptr) {
	mut app := unsafe { &TopApp(x) }
	now := time.now().unix_milli()
	if !app.paused && now >= app.next_refresh_ms {
		app.refresh_or_message()
		mut interval_ms := i64(app.opts.interval * 1000.0)
		if interval_ms < 100 {
			interval_ms = 100
		}
		app.next_refresh_ms = now + interval_ms
	}
	if app.dirty {
		app.render()
		app.dirty = false
	}
}

fn top_event(e &tui.Event, x voidptr) {
	mut app := unsafe { &TopApp(x) }
	if e.typ == .resized {
		app.dirty = true
		return
	}
	if e.typ == .mouse_scroll {
		if e.direction == .down {
			app.move_selection(3)
		} else if e.direction == .up {
			app.move_selection(-3)
		}
		app.dirty = true
		return
	}
	if e.typ != .key_down {
		return
	}
	// term.ui groups all pending bytes into one event, so batched input is replayed char by char.
	mut batch_ascii := e.utf8.runes().len > 1
	if batch_ascii {
		for b in e.utf8.bytes() {
			if b != 10 && b != 13 && (b < 32 || b > 126) {
				batch_ascii = false
				break
			}
		}
	}
	if batch_ascii && !e.modifiers.has(.ctrl) && !e.modifiers.has(.alt) {
		for b in e.utf8.bytes() {
			if b == 10 || b == 13 {
				dispatch_top_key(mut app, &tui.Event{
					typ:   .key_down
					code:  .enter
					ascii: 10
					utf8:  '\n'
				})
				continue
			}
			if b < 32 || b == 127 {
				continue
			}
			if b >= 65 && b <= 90 {
				dispatch_top_key(mut app, &tui.Event{
					typ:       .key_down
					code:      unsafe { tui.KeyCode(b | 32) }
					ascii:     b
					utf8:      b.ascii_str()
					modifiers: .shift
				})
			} else {
				dispatch_top_key(mut app, &tui.Event{
					typ:   .key_down
					code:  unsafe { tui.KeyCode(b) }
					ascii: b
					utf8:  b.ascii_str()
				})
			}
		}
		return
	}
	if e.ascii == 13 {
		dispatch_top_key(mut app, &tui.Event{
			typ:   .key_down
			code:  .enter
			ascii: 10
			utf8:  '\n'
		})
		return
	}
	dispatch_top_key(mut app, e)
}

fn dispatch_top_key(mut app &TopApp, e &tui.Event) {
	if e.modifiers.has(.ctrl) && e.code == .c {
		exit(0)
	}
	if app.mode != .normal {
		app.on_prompt_key(e)
		return
	}
	if e.code == .tab {
		app.focus = if app.focus == .sidebar { TopFocus.content } else { TopFocus.sidebar }
		app.dirty = true
		return
	}
	if app.focus == .sidebar {
		match e.code {
			.q {
				if !e.modifiers.has(.shift) {
					exit(0)
				}
			}
			.escape {
				app.focus = .content
			}
			.down, .j {
				app.cycle_section(1)
			}
			.up, .k {
				app.cycle_section(-1)
			}
			.enter, .right, .l {
				app.focus = .content
			}
			else {}
		}
		if int(e.code) >= 49 && int(e.code) <= 54 {
			app.set_section(section_from_index(int(e.code) - 49))
		}
		app.dirty = true
		return
	}
	if int(e.code) >= 49 && int(e.code) <= 54 {
		app.set_section(section_from_index(int(e.code) - 49))
		app.dirty = true
		return
	}
	match e.code {
		.escape {
			if app.filter != '' {
				app.filter = ''
				app.selected = 0
				app.selected_pid = -1
				app.scroll = 0
				app.rebuild_view()
				app.set_message('Filter cleared.')
			} else {
				exit(0)
			}
		}
		.q {
			if !e.modifiers.has(.shift) {
				exit(0)
			}
		}
		.up, .k {
			if e.code == .k && e.utf8 == 'K' {
				app.start_kill()
			} else {
				app.move_selection(-1)
			}
		}
		.down, .j {
			app.move_selection(1)
		}
		.page_up {
			app.move_selection(-app.page_rows)
		}
		.page_down {
			app.move_selection(app.page_rows)
		}
		.home, .g {
			if e.code == .g && e.utf8 == 'G' {
				app.move_to_end()
			} else {
				app.move_to_start()
			}
		}
		.end {
			app.move_to_end()
		}
		.c {
			app.set_sort(.cpu)
		}
		.m {
			app.set_sort(.mem)
		}
		.p {
			app.set_sort(.pid)
		}
		.t {
			if e.utf8 == 'T' {
				app.toggle_tree()
			} else {
				app.set_sort(.time)
			}
		}
		.n {
			app.set_sort(.name)
		}
		.r {
			app.opts.descending = !app.opts.descending
			app.rebuild_view()
			app.set_message('Sort: ${sort_label(app.opts.sort)} ${direction_label(app.opts.descending)}')
		}
		.slash {
			app.mode = .filter
			app.prompt_buffer = app.filter
		}
		.left, .h {
			app.on_left_key()
		}
		.right, .l {
			app.on_right_key()
		}
		.space {
			app.paused = !app.paused
			if app.paused {
				app.set_message('Paused. Space resumes.')
			} else {
				app.next_refresh_ms = 0
				app.set_message('Resumed.')
			}
		}
		.f5 {
			app.toggle_tree()
		}
		.f9 {
			app.start_kill()
		}
		else {}
	}
	app.dirty = true
}

fn (mut app TopApp) on_prompt_key(e &tui.Event) {
	match e.code {
		.escape {
			app.mode = .normal
			app.prompt_buffer = ''
		}
		.enter {
			if app.mode == .filter {
				app.mode = .normal
				app.filter = app.prompt_buffer
				app.prompt_buffer = ''
				app.selected = 0
				app.selected_pid = -1
				app.scroll = 0
				app.rebuild_view()
				if app.filter == '' {
					app.set_message('Filter cleared.')
				} else {
					app.set_message('Filter: ${app.filter}')
				}
			} else if app.mode == .kill {
				sig := parse_signal(app.prompt_buffer) or {
					app.set_message('Unknown signal `${app.prompt_buffer}`.')
					app.mode = .normal
					app.prompt_buffer = ''
					app.dirty = true
					return
				}
				app.mode = .normal
				app.prompt_buffer = ''
				app.kill_selected(sig)
				app.next_refresh_ms = 0
			} else {
				app.mode = .normal
				app.prompt_buffer = ''
			}
		}
		.backspace {
			runes := app.prompt_buffer.runes()
			if runes.len > 0 {
				app.prompt_buffer = runes[..runes.len - 1].string()
			}
		}
		else {
			if e.utf8 != '' && e.ascii >= 32 && e.ascii != 127 {
				app.prompt_buffer += e.utf8
			} else if e.code == .space {
				app.prompt_buffer += ' '
			} else if e.code == .minus {
				app.prompt_buffer += '-'
			} else if e.code == .underscore {
				app.prompt_buffer += '_'
			} else if e.code == .period {
				app.prompt_buffer += '.'
			} else if e.code == .slash {
				app.prompt_buffer += '/'
			}
		}
	}
	app.dirty = true
}

fn (mut app TopApp) start_kill() {
	if app.view.len == 0 {
		app.set_message('No process selected.')
		return
	}
	app.mode = .kill
	app.prompt_buffer = ''
}

fn parse_signal(text string) !int {
	trimmed := text.trim_space().to_upper()
	if trimmed == '' {
		return 15
	}
	name := if trimmed.starts_with('SIG') { trimmed[3..] } else { trimmed }
	match name {
		'HUP' { return 1 }
		'INT' { return 2 }
		'QUIT' { return 3 }
		'KILL' { return 9 }
		'TERM' { return 15 }
		'USR1' { return 10 }
		'USR2' { return 12 }
		'STOP' { return 19 }
		'CONT' { return 18 }
		else {}
	}
	num := name.int()
	// int() returns 0 for text, so only accept an exact numeric spelling.
	if num >= 1 && num <= 31 && '${num}' == name {
		return num
	}
	return error('unknown signal.')
}

fn (mut app TopApp) kill_selected(sig int) {
	if app.view.len == 0 || app.selected < 0 || app.selected >= app.view.len {
		app.set_message('No process selected.')
		return
	}
	pid := app.view[app.selected].proc.pid
	own_pid := os.getpid()
	if pid <= 1 || pid == own_pid {
		app.set_message('Refusing to signal PID ${pid}.')
		return
	}
	ret := C.kill(pid, sig)
	if ret == 0 {
		app.set_message('Sent signal ${sig} to PID ${pid}.')
	} else {
		app.set_message('Failed to signal PID ${pid} (errno ${C.errno}).')
	}
}
