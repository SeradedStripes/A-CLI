module ports

import arrays
import strings

struct PortsOptions {
mut:
	help       bool
	all        bool
	tcp_only   bool
	udp_only   bool
	port       int
	sort_key   string = 'port'
	sort_set   bool
	asc        bool
	no_process bool
}

// cmd_ports runs the ports command.
pub fn cmd_ports(args []string) ! {
	opts := parse_ports_options(args)!
	if opts.help {
		print_ports_help()
		return
	}
	want_tcp := !opts.udp_only
	want_udp := !opts.tcp_only
	entries := collect_sockets(opts.all, want_tcp, want_udp)
	mut inode_pids := map[u64][]int{}
	mut comms := map[int]string{}
	if !opts.no_process {
		inode_pids, comms = scan_socket_owners()
	}
	rows := expand_rows(entries, inode_pids, comms, opts.port)
	sorted := sort_rows(rows, opts)
	print(render_table(sorted))
}

fn sort_rows(rows []PortRow, opts PortsOptions) []PortRow {
	mut out := []PortRow{}
	for r in rows {
		out << r
	}
	arrays.stable_sort(mut out, fn (a PortRow, b PortRow) bool {
		if a.local_port != b.local_port {
			return a.local_port < b.local_port
		}
		return a.proto < b.proto
	})
	if !opts.sort_set {
		return out
	}
	asc := opts.asc
	match opts.sort_key {
		'port' {
			if asc {
				arrays.stable_sort(mut out, fn (a PortRow, b PortRow) bool {
					return a.local_port < b.local_port
				})
			} else {
				arrays.stable_sort(mut out, fn (a PortRow, b PortRow) bool {
					return a.local_port > b.local_port
				})
			}
		}
		'pid' {
			if asc {
				arrays.stable_sort(mut out, fn (a PortRow, b PortRow) bool {
					return a.pid < b.pid
				})
			} else {
				arrays.stable_sort(mut out, fn (a PortRow, b PortRow) bool {
					return a.pid > b.pid
				})
			}
		}
		'process' {
			if asc {
				arrays.stable_sort(mut out, fn (a PortRow, b PortRow) bool {
					return a.process < b.process
				})
			} else {
				arrays.stable_sort(mut out, fn (a PortRow, b PortRow) bool {
					return a.process > b.process
				})
			}
		}
		'proto' {
			if asc {
				arrays.stable_sort(mut out, fn (a PortRow, b PortRow) bool {
					return a.proto < b.proto
				})
			} else {
				arrays.stable_sort(mut out, fn (a PortRow, b PortRow) bool {
					return a.proto > b.proto
				})
			}
		}
		'address' {
			if asc {
				arrays.stable_sort(mut out, fn (a PortRow, b PortRow) bool {
					return a.local < b.local
				})
			} else {
				arrays.stable_sort(mut out, fn (a PortRow, b PortRow) bool {
					return a.local > b.local
				})
			}
		}
		'state' {
			if asc {
				arrays.stable_sort(mut out, fn (a PortRow, b PortRow) bool {
					return a.state < b.state
				})
			} else {
				arrays.stable_sort(mut out, fn (a PortRow, b PortRow) bool {
					return a.state > b.state
				})
			}
		}
		else {}
	}
	return out
}

fn pad_left_p(s string, width int) string {
	if s.runes().len >= width {
		return s
	}
	return strings.repeat(` `, width - s.runes().len) + s
}

fn pad_right_p(s string, width int) string {
	if s.runes().len >= width {
		return s
	}
	return s + strings.repeat(` `, width - s.runes().len)
}

fn render_table(rows []PortRow) string {
	if rows.len == 0 {
		return 'No sockets found.\n'
	}
	headers := ['PROTO', 'LOCAL', 'REMOTE', 'STATE', 'PID', 'PROCESS']
	mut cells_list := [][]string{}
	for r in rows {
		pid_text := if r.pid > 0 { '${r.pid}' } else { '-' }
		cells_list << [r.proto, r.local, r.remote, r.state, pid_text, r.process]
	}
	mut widths := []int{len: headers.len}
	for i, h in headers {
		widths[i] = h.runes().len
	}
	for row in cells_list {
		for i, cell in row {
			if cell.runes().len > widths[i] {
				widths[i] = cell.runes().len
			}
		}
	}
	render_row := fn (cells []string, w []int) string {
		mut parts := []string{}
		for i, cell in cells {
			if i == 4 {
				parts << pad_left_p(cell, w[i])
			} else {
				parts << pad_right_p(cell, w[i])
			}
		}
		return parts.join(' ').trim_right(' ')
	}
	mut out := render_row(headers, widths) + '\n'
	out += widths.map(fn (w int) string { return strings.repeat(`-`, w) }).join(' ') + '\n'
	for row in cells_list {
		out += render_row(row, widths) + '\n'
	}
	return out
}

fn parse_ports_options(args []string) !PortsOptions {
	mut expanded := []string{}
	for arg in args {
		if arg.starts_with('--') && arg.contains('=') {
			eq := arg.index('=') or { 0 }
			expanded << arg[..eq]
			expanded << arg[eq + 1..]
		} else {
			expanded << arg
		}
	}
	mut opts := PortsOptions{}
	mut i := 0
	for i < expanded.len {
		arg := expanded[i]
		match arg {
			'-h', '--help', '-help', 'help' {
				opts.help = true
				return opts
			}
			'--all', '-a' {
				opts.all = true
			}
			'--tcp' {
				opts.tcp_only = true
			}
			'--udp' {
				opts.udp_only = true
			}
			'--port' {
				i++
				if i >= expanded.len {
					return error('missing value for --port.')
				}
				port := expanded[i].int()
				if port <= 0 || port > 65535 {
					return error('invalid value for --port: `${expanded[i]}`.')
				}
				opts.port = port
			}
			'--sort' {
				i++
				if i >= expanded.len {
					return error('missing value for --sort.')
				}
				value := expanded[i].to_lower()
				if value !in ['port', 'pid', 'process', 'proto', 'address', 'state'] {
					return error('invalid value for --sort: `${expanded[i]}`.')
				}
				opts.sort_key = value
				opts.sort_set = true
			}
			'--asc' {
				opts.asc = true
			}
			'--no-process' {
				opts.no_process = true
			}
			else {
				if arg.starts_with('-') {
					return error('unknown option `${arg}`.')
				}
				return error('unexpected argument `${arg}`.')
			}
		}
		i++
	}
	return opts
}

// print_ports_help prints the ports manual from a help ports and a ports --help.
pub fn print_ports_help() {
	println('a ports - List listening ports with their processes.')
	println('')
	println('Usage: a ports [options]')
	println('')
	println('Reads /proc/net sockets and maps inodes to processes via /proc/*/fd.')
	println('Sockets owned by other users show - without root.')
	println('')
	println('Options:')
	println('  -a, --all       Show all TCP states and connected UDP sockets.')
	println('  --tcp           Show only TCP sockets.')
	println('  --udp           Show only UDP sockets.')
	println('  --port <n>      Show only one local port.')
	println('  --sort <key>    Sort by port, pid, process, proto, address, or state.')
	println('  --asc           Sort ascending instead of descending.')
	println('  --no-process    Skip the process scan (faster, no owners).')
	println('  -h, --help      Show this help.')
	println('')
	println('Notes:')
	println('  Default output is listening TCP and bound UDP, by port ascending.')
	println('  A socket shared by several processes gets one row per process.')
	println('')
	println('Examples:')
	println('  a ports')
	println('  a ports --port 8080')
	println('  a ports --all --sort pid')
	println('  a ports --udp')
}
