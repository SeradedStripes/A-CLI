module du

import arrays
import os
import term
import term.ui as tui
import time

struct DuApp {
mut:
	tui           &tui.Context = unsafe { nil }
	root_path     string
	current_path  string
	entries       []DuEntry
	selected      int
	scroll        int
	message       string
	message_until i64
	dirty         bool = true
	total_size    u64
}

fn (mut app DuApp) set_message(msg string) {
	app.message = msg
	app.message_until = time.now().unix_milli() + 2500
}

fn (mut app DuApp) load_dir(path string) {
	app.current_path = path
	app.entries = list_entries(path)
	// Sort by size desc
	arrays.stable_sort(mut app.entries, fn (a DuEntry, b DuEntry) bool {
		return a.size > b.size
	})
	app.total_size = u64(0)
	for e in app.entries {
		app.total_size += e.size
	}
	app.selected = 0
	app.scroll = 0
	app.dirty = true
}

fn (mut app DuApp) move_selection(delta int) {
	if app.entries.len == 0 {
		return
	}
	mut next := app.selected + delta
	if next < 0 {
		next = 0
	}
	if next > app.entries.len - 1 {
		next = app.entries.len - 1
	}
	app.selected = next
	app.adjust_scroll()
	app.dirty = true
}

fn (mut app DuApp) adjust_scroll() {
	mut height := app.tui.window_height
	if height <= 0 {
		_, h := term.get_terminal_size()
		height = h
	}
	mut visible := height - 6 // rough reserve for header/footer/border
	if visible < 3 {
		visible = 3
	}
	if app.selected < app.scroll {
		app.scroll = app.selected
	}
	if app.selected >= app.scroll + visible {
		app.scroll = app.selected - visible + 1
	}
	if app.scroll < 0 {
		app.scroll = 0
	}
}

fn (mut app DuApp) enter_selected() {
	if app.entries.len == 0 {
		return
	}
	if app.selected < 0 || app.selected >= app.entries.len {
		return
	}
	entry := app.entries[app.selected]
	if !entry.is_dir {
		app.set_message('Not a directory.')
		app.dirty = true
		return
	}
	app.load_dir(entry.path)
}

fn (mut app DuApp) go_up() {
	if app.current_path == app.root_path {
		app.set_message('Already at root.')
		app.dirty = true
		return
	}
	parent := os.dir(app.current_path)
	if parent == '' || parent == app.current_path {
		app.set_message('Cannot go up.')
		app.dirty = true
		return
	}
	// Remember previous dir name to try to select it
	prev_name := os.base(app.current_path)
	app.load_dir(parent)
	// Try to select the directory we came from
	for i, e in app.entries {
		if e.name == prev_name {
			app.selected = i
			app.adjust_scroll()
			break
		}
	}
	app.dirty = true
}

fn run_du_app(root string) ! {
	mut app := &DuApp{
		root_path:    root
		current_path: root
	}
	app.load_dir(root)

	mut ctx := tui.init(
		user_data:   app
		event_fn:    du_event
		frame_fn:    du_frame
		init_fn:     du_init
		frame_rate:  30
		hide_cursor: true
	)
	app.tui = ctx
	ctx.run()!
}

fn du_init(x voidptr) {
	mut app := unsafe { &DuApp(x) }
	app.dirty = true
}

fn du_frame(x voidptr) {
	mut app := unsafe { &DuApp(x) }
	if app.dirty {
		app.render()
		app.dirty = false
	}
}

fn du_event(e &tui.Event, x voidptr) {
	mut app := unsafe { &DuApp(x) }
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
		return
	}
	if e.typ != .key_down {
		return
	}
	if e.modifiers.has(.ctrl) && e.code == .c {
		exit(0)
	}
	match e.code {
		.q, .escape {
			exit(0)
		}
		.down, .j {
			app.move_selection(1)
		}
		.up, .k {
			app.move_selection(-1)
		}
		.enter, .right, .l {
			app.enter_selected()
		}
		.backspace {
			app.go_up()
		}
		.left, .h {
			app.go_up()
		}
		else {}
	}
}
