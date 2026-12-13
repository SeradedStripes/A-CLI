module top

#include <unistd.h>
#include <sys/statvfs.h>

import os
import term.ui as tui
import time

fn C.sysconf(name i32) i64
fn C.kill(pid int, sig int) int

struct C.statvfs {
	f_bsize   u64
	f_frsize  u64
	f_blocks  u64
	f_bfree   u64
	f_bavail  u64
	f_files   u64
	f_ffree   u64
	f_fsid    u64
	f_flag    u64
	f_namemax u64
}

fn C.statvfs(path &char, buf &C.statvfs) int

enum TopSort {
	cpu
	mem
	pid
	time
	name
}

enum TopMode {
	normal
	filter
	kill
}

enum TopSection {
	cpu
	mem
	proc
	net
	disk
	sys
}

enum TopFocus {
	sidebar
	content
}

struct TopOptions {
mut:
	help         bool
	once         bool
	tree         bool
	interval     f64 = 1.0
	interval_set bool
	sort         TopSort = .cpu
	descending   bool    = true
	filter       string
	user_filter  string
}

fn top_supported() bool {
	$if linux {
		return true
	}
	return false
}

// cmd_top runs the top command.
pub fn cmd_top(args []string) ! {
	opts := parse_top_options(args)!
	if opts.help {
		print_top_help()
		return
	}
	if !top_supported() {
		return error('only supported on Linux for now.')
	}
	if opts.once || !is_interactive_terminal() {
		print_top_once(opts)!
		return
	}
	run_top_tui(opts)!
}

fn is_interactive_terminal() bool {
	return os.is_atty(C.STDIN_FILENO) != 0 && os.is_atty(C.STDOUT_FILENO) != 0
}

// print_top_help prints the top manual from a help and a top --help.
pub fn print_top_help() {
	println('a top - htop/btop alternative for Linux.')
	println('')
	println('Usage: a top [options]')
	println('')
	println('Options:')
	println('  --once                Print one snapshot and exit.')
	println('  --interval <seconds>  Refresh interval in interactive mode.')
	println('                        With --once it takes a second sample after the interval.')
	println('  --sort <key>          Sort by cpu, mem, pid, time, or name.')
	println('  --reverse             Reverse the default sort direction.')
	println('  --tree                Show processes as a tree.')
	println('  --filter <text>       Show only processes whose command contains text.')
	println('  --user <name>         Show only processes owned by user.')
	println('  -h, --help            Show this help.')
	println('')
	println('Notes:')
	println('  CPU percent uses 100 percent for one fully busy core.')
	println('  A single --once snapshot without --interval uses average CPU since process start.')
	println('  Without a terminal, a top prints one snapshot like --once.')
	println('  Interactive mode needs a terminal at least 72x10.')
	println('')
	println('Keys:')
	println('  q or Esc              Quit.')
	println('  Up, Down, j, k        Move selection.')
	println('  PgUp, PgDn, Home, End Move by page or to first or last row.')
	println('  c, m, p, t, n         Sort by CPU, MEM, PID, TIME, or name.')
	println('  r                     Reverse sort direction.')
	println('  /                     Filter by command text.')
	println('  K or F9               Send a signal to the selected process.')
	println('  Tab                   Switch between sidebar and section.')
	println('  1-6                   Jump to CPU, MEM, PROC, NET, DISK, SYS.')
	println('  Up, Down in sidebar   Change section.')
	println('  Space                 Pause or resume refreshing.')
	println('  F5 or Shift+T         Toggle tree view.')
	println('  Left, Right in tree   Collapse or expand the selected process.')
}

fn parse_top_options(args []string) !TopOptions {
	// Expand --key=value into --key and value so the main loop stays simple.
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
	mut opts := TopOptions{}
	mut i := 0
	for i < expanded.len {
		arg := expanded[i]
		match arg {
			'-h', '--help', '-help', 'help' {
				opts.help = true
				return opts
			}
			'--once' {
				opts.once = true
			}
			'--tree' {
				opts.tree = true
			}
			'--interval', '-d' {
				i++
				if i >= expanded.len {
					return error('missing value for --interval.')
				}
				value := expanded[i].f64()
				if value <= 0 {
					return error('invalid value for --interval: `${expanded[i]}`.')
				}
				opts.interval = value
				opts.interval_set = true
			}
			'--sort' {
				i++
				if i >= expanded.len {
					return error('missing value for --sort.')
				}
				value := expanded[i].to_lower()
				match value {
					'cpu' {
						opts.sort = .cpu
						opts.descending = true
					}
					'mem', 'memory' {
						opts.sort = .mem
						opts.descending = true
					}
					'pid' {
						opts.sort = .pid
						opts.descending = false
					}
					'time' {
						opts.sort = .time
						opts.descending = true
					}
					'name', 'command' {
						opts.sort = .name
						opts.descending = false
					}
					else {
						return error('invalid value for --sort: `${expanded[i]}`.')
					}
				}
			}
			'--reverse', '-r' {
				opts.descending = !opts.descending
			}
			'--filter', '-f' {
				i++
				if i >= expanded.len {
					return error('missing value for --filter.')
				}
				opts.filter = expanded[i]
			}
			'--user', '-u' {
				i++
				if i >= expanded.len {
					return error('missing value for --user.')
				}
				opts.user_filter = expanded[i]
			}
			else {
				return error('unknown option `${arg}`.')
			}
		}
		i++
	}
	if opts.interval < 0.1 {
		opts.interval = 0.1
	}
	return opts
}

fn print_top_once(opts TopOptions) ! {
	mut sampler := new_top_sampler()
	sampler.refresh()!
	if opts.interval_set {
		time.sleep(int(opts.interval * 1000) * time.millisecond)
		sampler.refresh()!
	}
	view := build_view_rows(sampler.processes, opts.filter, opts.user_filter, opts.sort,
		opts.descending, opts.tree, map[int]bool{})
	for line in plain_top_lines(sampler.sys, view, opts, sampler.clk_tck) {
		println(line)
	}
}

fn plain_top_lines(sys SystemSnapshot, view []TreeRow, opts TopOptions, clk_tck int) []string {
	mut lines := []string{}
	lines << 'a top - ${sys.hostname}  up ${format_uptime(sys.uptime_sec)}  load ${sys.load_avg}'
	mem_pct := percent_of(sys.mem_used, sys.mem_total)
	swap_pct := percent_of(sys.swap_used, sys.swap_total)
	lines << 'CPU    ${bar(sys.cpu_pct, 32)} ${format_tenths(sys.cpu_pct)}%'
	lines << 'MEM    ${bar(mem_pct, 32)} ${format_tenths(mem_pct)}% ${format_bytes(sys.mem_used)} / ${format_bytes(sys.mem_total)}'
	lines << 'SWAP   ${bar(swap_pct, 32)} ${format_tenths(swap_pct)}% ${format_bytes(sys.swap_used)} / ${format_bytes(sys.swap_total)}'
	lines << 'Tasks: ${sys.tasks_total} total, ${sys.tasks_running} running, ${sys.tasks_sleeping} sleeping, ${sys.tasks_zombie} zombie, ${sys.tasks_stopped} stopped  Sort: ${sort_label(opts.sort)} ${if opts.descending {
		'desc'
	} else {
		'asc'
	}}'
	if opts.filter != '' {
		lines[lines.len - 1] += '  Filter: ${opts.filter}'
	}
	lines << proc_row_string_from_cells(top_header_cells(), 0)
	for row in view {
		lines << proc_row_string(row.proc, clk_tck, 0, row.full_command)
	}
	return lines
}

fn sort_label(sort TopSort) string {
	return match sort {
		.cpu { 'CPU%' }
		.mem { 'MEM%' }
		.pid { 'PID' }
		.time { 'TIME+' }
		.name { 'COMMAND' }
	}
}

fn run_top_tui(opts TopOptions) ! {
	mut app := &TopApp{
		sampler: new_top_sampler()
		opts:    opts
		filter:  opts.filter
		tree:    opts.tree
	}
	app.tui = tui.init(
		user_data:            app
		event_fn:             top_event
		frame_fn:             top_frame
		init_fn:              top_init
		hide_cursor:          true
		capture_events:       true
		mouse_enabled:        true
		frame_rate:           10
		window_title:         'a top'
		use_alternate_buffer: true
	)
	app.tui.run()!
}
