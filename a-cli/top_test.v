module main

fn test_parse_proc_stat() {
	content := '1234 (my (weird) prog) S 999 1234 1234 0 -1 4194560 100 0 0 0 150 50 0 0 20 0 3 0 5000 20000000 500 18446744073709551615 1 1 0 0 0 0'
	raw := parse_proc_stat(content) or { panic(err) }
	assert raw.pid == 1234
	assert raw.comm == 'my (weird) prog'
	assert raw.state == 'S'
	assert raw.ppid == 999
	assert raw.utime == 150
	assert raw.stime == 50
	assert raw.threads == 3
	assert raw.starttime == 5000
	assert raw.rss_pages == 500
}

fn test_parse_proc_stat_malformed() {
	_ := parse_proc_stat('garbage without parens') or { return }
	assert false, 'expected parse_proc_stat to fail'
}

fn test_parse_cpu_stat() {
	content := 'cpu  100 0 100 700 100 0 0 0 0 0\ncpu0 50 0 50 350 50 0 0 0 0 0\n'
	total, idle, cores := parse_cpu_stat(content) or { panic(err) }
	assert total == 1000
	assert idle == 800
	assert cores.len == 1
	assert cores[0].total == 500
	assert cores[0].idle == 400
}

fn test_parse_meminfo() {
	content := 'MemTotal:       16384000 kB\nMemAvailable:    8192000 kB\nCached:          2048000 kB\nBuffers:          512000 kB\nSwapTotal:       4194300 kB\nSwapFree:        4194300 kB\n'
	info := parse_meminfo(content)
	assert info.total_kb == 16384000
	assert info.available_kb == 8192000
	assert info.cached_kb == 2048000
	assert info.buffers_kb == 512000
	assert info.swap_total_kb == 4194300
	assert info.swap_free_kb == 4194300
}

fn test_parse_passwd() {
	users := parse_passwd('root:x:0:0:root:/root:/bin/bash\nada:x:1000:1000:ada:/home/ada:/bin/bash\n')
	assert users[0] == 'root'
	assert users[1000] == 'ada'
	assert 1001 !in users
}

fn test_command_from_cmdline() {
	assert command_from_cmdline('sleep\x0031337\x00', 'sleep') == 'sleep 31337'
	assert command_from_cmdline('', 'kthreadd') == '[kthreadd]'
	assert command_from_cmdline('\x00\x00', 'idle') == '[idle]'
}

fn test_format_cpu_time() {
	assert format_cpu_time(0, 100) == '0:00.00'
	assert format_cpu_time(150, 100) == '0:01.50'
	assert format_cpu_time(366100, 100) == '1:01:01'
	assert format_cpu_time(150, 0) == '0:01.50'
}

fn test_format_bytes() {
	assert format_bytes(0) == '0B'
	assert format_bytes(512) == '512B'
	assert format_bytes(1024) == '1.0K'
	assert format_bytes(1536) == '1.5K'
	assert format_bytes(1024 * 1024) == '1.0M'
	assert format_bytes(100 * 1024 * 1024) == '100M'
}

fn test_format_uptime() {
	assert format_uptime(0) == '0:00'
	assert format_uptime(65) == '1:05'
	assert format_uptime(3665) == '1:01:05'
	assert format_uptime(90061) == '1d 1:01'
}

fn test_bar() {
	assert bar(0, 10) == '░░░░░░░░░░'
	assert bar(50, 10) == '█████░░░░░'
	assert bar(100, 4) == '████'
	assert bar(150, 4) == '████'
	assert bar(-5, 4) == '░░░░'
}

fn test_braille_graph_empty() {
	assert braille_graph([], 0, 1, 100.0).len == 0
	assert braille_graph([1.0], 4, 0, 100.0).len == 0
	assert braille_graph([], 4, 2, 100.0).len == 2
	assert braille_graph([], 4, 2, 100.0)[0] == '⠀⠀⠀⠀'
}

fn test_braille_graph_top_point() {
	// A single max value lands in the top right pixel of the last cell.
	g := braille_graph([100.0], 1, 1, 100.0)
	assert g.len == 1
	assert g[0] == '⠈'
}

fn test_braille_graph_bottom_point() {
	g := braille_graph([0.0], 1, 1, 100.0)
	assert g[0] == '⢀'
}

fn test_braille_graph_auto_scale() {
	g := braille_graph([50.0], 1, 1, 0.0)
	assert g[0] == '⠈'
}

fn test_braille_graph_rising() {
	g := braille_graph([0.0, 100.0], 2, 1, 100.0)
	assert g[0].runes().len == 2
	assert g[0] == '⣠⠞'
}

fn test_braille_graph_two_rows() {
	g := braille_graph([100.0], 1, 2, 100.0)
	assert g.len == 2
	assert g[0] == '⠈'
	assert g[1] == '⠀'
}

fn test_ipv4_from_hex() {
	assert ipv4_from_hex('0101A8C0') == '192.168.1.1'
	assert ipv4_from_hex('00000000') == '0.0.0.0'
	assert ipv4_from_hex('ZZZ') == '0.0.0.0'
}

fn test_section_index_roundtrip() {
	assert section_index(.cpu) == 0
	assert section_index(.proc) == 2
	assert section_index(.sys) == 5
	assert section_from_index(0) == .cpu
	assert section_from_index(5) == .sys
	assert section_from_index(6) == .cpu
	assert section_from_index(-1) == .sys
	assert section_from_index(7) == .mem
}

fn test_format_tenths() {
	assert format_tenths(0) == '0.0'
	assert format_tenths(12.34) == '12.3'
	assert format_tenths(12.35) == '12.4'
	assert format_tenths(99.96) == '100.0'
}

fn test_parse_signal() {
	assert parse_signal('') or { panic(err) } == 15
	assert parse_signal('TERM') or { panic(err) } == 15
	assert parse_signal('sigkill') or { panic(err) } == 9
	assert parse_signal('9') or { panic(err) } == 9
	assert parse_signal('CONT') or { panic(err) } == 18
}

fn test_parse_signal_invalid() {
	_ := parse_signal('NOPE') or { return }
	assert false, 'expected parse_signal to fail'
}

fn test_parse_top_options_defaults() {
	opts := parse_top_options([]) or { panic(err) }
	assert !opts.help
	assert !opts.once
	assert opts.interval == 1.0
	assert opts.sort == .cpu
	assert opts.descending
	assert opts.filter == ''
	assert opts.user_filter == ''
}

fn test_parse_top_options_values() {
	opts := parse_top_options(['--once', '--sort=mem', '--filter', 'brave', '--user', 'root',
		'--interval', '0.5']) or { panic(err) }
	assert opts.once
	assert opts.sort == .mem
	assert opts.filter == 'brave'
	assert opts.user_filter == 'root'
	assert opts.interval == 0.5
	assert opts.interval_set
}

fn test_parse_top_options_sort_pid_and_reverse() {
	opts := parse_top_options(['--sort', 'pid']) or { panic(err) }
	assert opts.sort == .pid
	assert !opts.descending
	reversed := parse_top_options(['--sort', 'pid', '--reverse']) or { panic(err) }
	assert reversed.descending
}

fn test_parse_top_options_help() {
	opts := parse_top_options(['--help']) or { panic(err) }
	assert opts.help
}

fn test_parse_top_options_unknown() {
	_ := parse_top_options(['--bogus']) or { return }
	assert false, 'expected parse_top_options to fail'
}

fn test_build_tree_rows() {
	procs := [
		ProcInfo{
			pid:     1
			ppid:    0
			user:    'root'
			state:   'S'
			command: 'init'
		},
		ProcInfo{
			pid:     10
			ppid:    1
			user:    'root'
			state:   'S'
			command: 'child-a'
		},
		ProcInfo{
			pid:     20
			ppid:    10
			user:    'root'
			state:   'S'
			command: 'grandchild'
		},
		ProcInfo{
			pid:     11
			ppid:    1
			user:    'root'
			state:   'S'
			command: 'child-b'
		},
		ProcInfo{
			pid:     99
			ppid:    999
			user:    'root'
			state:   'S'
			command: 'orphan'
		},
	]
	rows := build_tree_rows(procs, .pid, false, map[int]bool{})
	assert rows.len == 5
	assert rows[0].proc.pid == 1
	assert rows[0].depth == 0
	assert rows[0].prefix == ''
	assert rows[0].has_children
	assert rows[1].proc.pid == 10
	assert rows[1].depth == 1
	assert rows[1].prefix == '├─ '
	assert rows[2].proc.pid == 20
	assert rows[2].depth == 2
	assert rows[2].prefix == '│   └─ '
	assert rows[2].full_command == '│   └─ grandchild'
	assert rows[3].proc.pid == 11
	assert rows[3].prefix == '└─ '
	assert rows[4].proc.pid == 99
	assert rows[4].depth == 0
}

fn test_build_tree_rows_collapsed() {
	procs := [
		ProcInfo{
			pid:     1
			ppid:    0
			command: 'init'
		},
		ProcInfo{
			pid:     10
			ppid:    1
			command: 'child-a'
		},
		ProcInfo{
			pid:     20
			ppid:    10
			command: 'grandchild'
		},
		ProcInfo{
			pid:     11
			ppid:    1
			command: 'child-b'
		},
	]
	collapsed := map[int]bool{
		10: true
	}
	rows := build_tree_rows(procs, .pid, false, collapsed)
	// The grandchild is hidden under the collapsed child.
	assert rows.len == 3
	assert rows[1].proc.pid == 10
	assert rows[1].collapsed
	assert rows[1].full_command == '├─ child-a [+]'
	assert rows[2].proc.pid == 11
}

fn test_build_view_rows_flat() {
	procs := [
		ProcInfo{
			pid:     9
			ppid:    1
			cpu_pct: 1.0
			command: 'second'
		},
		ProcInfo{
			pid:     3
			ppid:    1
			cpu_pct: 5.0
			command: 'first'
		},
	]
	rows := build_view_rows(procs, '', '', .cpu, true, false, map[int]bool{})
	assert rows.len == 2
	assert rows[0].proc.pid == 3
	assert rows[0].full_command == 'first'
	assert rows[0].prefix == ''
}

fn test_visible_and_sort_procs() {
	procs := [
		ProcInfo{
			pid:     5
			user:    'ada'
			state:   'S'
			cpu_pct: 10.0
			mem_pct: 1.0
			command: 'brave --one'
		},
		ProcInfo{
			pid:     2
			user:    'ada'
			state:   'S'
			cpu_pct: 10.0
			mem_pct: 9.0
			command: 'brave --two'
		},
		ProcInfo{
			pid:     9
			user:    'root'
			state:   'S'
			cpu_pct: 99.0
			mem_pct: 5.0
			command: 'systemd'
		},
	]
	mut view := visible_procs(procs, 'brave', '')
	assert view.len == 2
	sort_procs(mut view, .cpu, true)
	// Equal CPU keeps PID order, so PID 2 comes before PID 5.
	assert view[0].pid == 2
	assert view[1].pid == 5
	sort_procs(mut view, .mem, false)
	assert view[0].pid == 5
	assert view[1].pid == 2
	by_user := visible_procs(procs, '', 'root')
	assert by_user.len == 1
	assert by_user[0].pid == 9
}
