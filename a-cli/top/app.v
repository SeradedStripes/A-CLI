module top

import term
import term.ui as tui
import time

struct TopApp {
mut:
	tui             &tui.Context = unsafe { nil }
	sampler         &TopSampler
	opts            TopOptions
	sys             SystemSnapshot
	processes       []ProcInfo
	view            []TreeRow
	tree            bool
	collapsed       map[int]bool = {}
	selected        int
	selected_pid    int = -1
	scroll          int
	mode            TopMode = .normal
	prompt_buffer   string
	filter          string
	message         string
	message_until   i64
	cpu_history     []f64
	mem_history     []f64
	cache_history   []f64
	swap_history    []f64
	net_rx_history  []f64
	net_tx_history  []f64
	core_history    [][]f64
	section         TopSection = .proc
	focus           TopFocus   = .content
	paused          bool
	dirty           bool = true
	next_refresh_ms i64
	page_rows       int = 10
}

fn direction_label(descending bool) string {
	return if descending { 'desc' } else { 'asc' }
}

fn section_index(section TopSection) int {
	return match section {
		.cpu { 0 }
		.mem { 1 }
		.proc { 2 }
		.net { 3 }
		.disk { 4 }
		.sys { 5 }
	}
}

fn section_from_index(index int) TopSection {
	idx := ((index % 6) + 6) % 6
	return match idx {
		0 { TopSection.cpu }
		1 { TopSection.mem }
		2 { TopSection.proc }
		3 { TopSection.net }
		4 { TopSection.disk }
		else { TopSection.sys }
	}
}

fn section_title(section TopSection) string {
	return match section {
		.cpu { 'CPU' }
		.mem { 'MEM' }
		.proc { 'PROC' }
		.net { 'NET' }
		.disk { 'DISK' }
		.sys { 'SYS' }
	}
}

fn section_color(section TopSection) tui.Color {
	return match section {
		.cpu { tui.Color{ r: 255, g: 122, b: 60 } }
		.mem { tui.Color{ r: 77, g: 163, b: 255 } }
		.proc { tui.Color{ r: 178, g: 107, b: 255 } }
		.net { tui.Color{ r: 90, g: 220, b: 140 } }
		.disk { tui.Color{ r: 255, g: 205, b: 90 } }
		.sys { tui.Color{ r: 90, g: 220, b: 200 } }
	}
}

fn (mut app TopApp) set_section(section TopSection) {
	if app.section == section {
		return
	}
	app.section = section
	app.selected = 0
	app.selected_pid = -1
	app.scroll = 0
	app.rebuild_view()
}

fn (mut app TopApp) cycle_section(delta int) {
	app.set_section(section_from_index(section_index(app.section) + delta))
}

fn (mut app TopApp) toggle_tree() {
	app.tree = !app.tree
	app.rebuild_view()
	if app.tree {
		app.set_message('Tree view on.')
	} else {
		app.set_message('Tree view off.')
	}
}

fn (mut app TopApp) selected_tree_row() TreeRow {
	if app.view.len == 0 || app.selected < 0 || app.selected >= app.view.len {
		return TreeRow{}
	}
	return app.view[app.selected]
}

fn (mut app TopApp) move_to_parent() {
	row := app.selected_tree_row()
	parent_pid := row.proc.ppid
	if parent_pid <= 0 {
		return
	}
	for i, r in app.view {
		if r.proc.pid == parent_pid {
			app.selected = i
			app.selected_pid = parent_pid
			app.adjust_scroll()
			return
		}
	}
}

fn (mut app TopApp) on_left_key() {
	if app.tree && app.section == .proc {
		row := app.selected_tree_row()
		if row.proc.pid > 0 && row.has_children && !row.collapsed {
			app.collapsed[row.proc.pid] = true
			app.rebuild_view()
			return
		}
		if row.proc.pid > 0 && row.has_children && row.collapsed {
			app.move_to_parent()
			return
		}
	}
	app.focus = .sidebar
}

fn (mut app TopApp) on_right_key() {
	if app.tree && app.section == .proc {
		row := app.selected_tree_row()
		if row.proc.pid > 0 && row.has_children && row.collapsed {
			app.collapsed[row.proc.pid] = false
			app.rebuild_view()
		}
	}
}

fn (mut app TopApp) set_sort(sort TopSort) {
	if app.opts.sort == sort {
		app.opts.descending = !app.opts.descending
	} else {
		app.opts.sort = sort
		app.opts.descending = sort == .cpu || sort == .mem || sort == .time
	}
	app.selected_pid = app.current_pid()
	app.rebuild_view()
	app.set_message('Sort: ${sort_label(app.opts.sort)} ${direction_label(app.opts.descending)}')
}

fn (mut app TopApp) current_pid() int {
	if app.view.len == 0 || app.selected < 0 || app.selected >= app.view.len {
		return -1
	}
	return app.view[app.selected].proc.pid
}

fn (mut app TopApp) move_selection(delta int) {
	if app.view.len == 0 {
		return
	}
	mut next := app.selected + delta
	if next < 0 {
		next = 0
	}
	if next > app.view.len - 1 {
		next = app.view.len - 1
	}
	app.selected = next
	app.selected_pid = app.view[next].proc.pid
	app.adjust_scroll()
}

fn (mut app TopApp) move_to_start() {
	if app.view.len == 0 {
		return
	}
	app.selected = 0
	app.selected_pid = app.view[0].proc.pid
	app.adjust_scroll()
}

fn (mut app TopApp) move_to_end() {
	if app.view.len == 0 {
		return
	}
	app.selected = app.view.len - 1
	app.selected_pid = app.view[app.selected].proc.pid
	app.adjust_scroll()
}

fn (mut app TopApp) term_height() int {
	mut height := app.tui.window_height
	if height <= 0 {
		_, h := term.get_terminal_size()
		height = h
	}
	return height
}

fn (mut app TopApp) proc_row_capacity() int {
	height := app.term_height()
	rows := height - 4
	if rows < 1 {
		return 1
	}
	return rows
}

fn (mut app TopApp) visible_row_count() int {
	return app.proc_row_capacity()
}

fn (mut app TopApp) adjust_scroll() {
	visible := app.visible_row_count()
	app.page_rows = visible
	if app.selected < app.scroll {
		app.scroll = app.selected
	}
	if app.selected >= app.scroll + visible {
		app.scroll = app.selected - visible + 1
	}
	mut max_scroll := app.view.len - visible
	if max_scroll < 0 {
		max_scroll = 0
	}
	if app.scroll > max_scroll {
		app.scroll = max_scroll
	}
	if app.scroll < 0 {
		app.scroll = 0
	}
}

fn (mut app TopApp) rebuild_view() {
	app.view = build_view_rows(app.processes, app.filter, app.opts.user_filter, app.opts.sort,
		app.opts.descending, app.tree, app.collapsed)
	if app.selected_pid >= 0 {
		for i, row in app.view {
			if row.proc.pid == app.selected_pid {
				app.selected = i
				break
			}
		}
	}
	if app.view.len == 0 {
		app.selected = 0
		app.selected_pid = -1
		app.scroll = 0
		return
	}
	if app.selected > app.view.len - 1 {
		app.selected = app.view.len - 1
	}
	if app.selected < 0 {
		app.selected = 0
	}
	app.selected_pid = app.view[app.selected].proc.pid
	app.adjust_scroll()
}

fn (mut app TopApp) refresh_or_message() {
	app.sampler.refresh() or {
		app.set_message('Refresh failed: ${err}')
		return
	}
	app.sys = app.sampler.sys
	app.processes = app.sampler.processes
	app.rebuild_view()
	app.push_history()
	app.dirty = true
}

fn (mut app TopApp) push_history() {
	app.cpu_history = push_history_values(app.cpu_history, app.sys.cpu_pct, 240)
	app.mem_history = push_history_values(app.mem_history,
		percent_of(app.sys.mem_used, app.sys.mem_total), 240)
	app.cache_history = push_history_values(app.cache_history,
		percent_of(app.sys.cache_bytes, app.sys.mem_total), 240)
	app.swap_history = push_history_values(app.swap_history,
		percent_of(app.sys.swap_used, app.sys.swap_total), 240)
	app.net_rx_history = push_history_values(app.net_rx_history, app.sys.net_rx_rate, 240)
	app.net_tx_history = push_history_values(app.net_tx_history, app.sys.net_tx_rate, 240)
	if app.core_history.len != app.sys.core_pcts.len {
		app.core_history = [][]f64{}
		for _ in app.sys.core_pcts {
			app.core_history << []f64{}
		}
	}
	for i, pct in app.sys.core_pcts {
		app.core_history[i] = push_history_values(app.core_history[i], pct, 240)
	}
}

fn push_history_values(values []f64, value f64, max int) []f64 {
	mut out := []f64{}
	for v in values {
		out << v
	}
	out << value
	if out.len > max {
		out = out[out.len - max..]
	}
	return out
}

fn (mut app TopApp) set_message(text string) {
	app.message = text
	app.message_until = time.now().unix_milli() + 4000
	app.dirty = true
}

fn (mut app TopApp) message_active() bool {
	return app.message != '' && time.now().unix_milli() < app.message_until
}
