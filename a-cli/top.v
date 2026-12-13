module main

#include <unistd.h>
#include <sys/statvfs.h>

import arrays
import os
import runtime
import strings
import term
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

const top_col_pid = 7
const top_col_user = 16
const top_col_cpu = 6
const top_col_mem = 6
const top_col_res = 8
const top_col_time = 11
const top_col_state = 2
const top_col_gap = 1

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

struct TreeRow {
	proc         ProcInfo
	prefix       string
	full_command string
	depth        int
	has_children bool
	collapsed    bool
}

struct TreeStackItem {
	proc            ProcInfo
	ancestor_prefix string
	depth           int
	is_last         bool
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

struct RawProc {
	pid       int
	comm      string
	state     string
	ppid      int
	utime     u64
	stime     u64
	threads   int
	starttime u64
	rss_pages i64
}

struct ProcInfo {
	pid          int
	ppid         int
	user         string
	state        string
	cpu_pct      f64
	mem_pct      f64
	rss_bytes    u64
	time_jiffies u64
	threads      int
	command      string
}

struct MemInfo {
mut:
	total_kb      u64
	available_kb  u64
	cached_kb     u64
	buffers_kb    u64
	swap_total_kb u64
	swap_free_kb  u64
}

struct CoreTimes {
	total u64
	idle  u64
}

struct NetCounters {
	rx u64
	tx u64
}

struct NetIface {
	name       string
	state      string
	rx_bytes   u64
	tx_bytes   u64
	rx_rate    f64
	tx_rate    f64
	is_default bool
}

struct DiskInfo {
	source string
	mount  string
	fstype string
	total  u64
	used   u64
	avail  u64
}

struct DiskUsage {
	total u64
	used  u64
	avail u64
}

struct SystemSnapshot {
mut:
	hostname       string
	cpu_pct        f64
	mem_total      u64
	mem_used       u64
	swap_total     u64
	swap_used      u64
	load_avg       string
	uptime_sec     f64
	ncpu           int
	core_pcts      []f64
	cache_bytes    u64
	cached_bytes   u64
	buffers_bytes  u64
	kernel         string
	cpu_model      string
	os_name        string
	net_ifaces     []NetIface
	net_rx_rate    f64
	net_tx_rate    f64
	net_default    string
	net_gateway    string
	disks          []DiskInfo
	tasks_total    int
	tasks_running  int
	tasks_sleeping int
	tasks_zombie   int
	tasks_stopped  int
}

struct TopSampler {
mut:
	sys            SystemSnapshot
	processes      []ProcInfo
	prev_jiffies   map[int]u64 = {}
	prev_total     u64
	prev_idle      u64
	prev_cores     []CoreTimes
	prev_net       map[string]NetCounters = {}
	prev_sample_ms i64
	kernel         string = 'unknown'
	cpu_model      string = 'unknown'
	os_name        string = 'unknown'
	has_prev       bool
	users          map[int]string = {}
	users_loaded   bool
	page_size      int    = 4096
	clk_tck        int    = 100
	ncpu           int    = 1
	hostname       string = 'unknown'
}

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

fn top_supported() bool {
	$if linux {
		return true
	}
	return false
}

fn cmd_top(args []string) ! {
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

fn print_top_help() {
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

fn new_top_sampler() &TopSampler {
	mut sampler := &TopSampler{}
	page := os.page_size()
	if page > 0 {
		sampler.page_size = page
	}
	cpus := runtime.nr_cpus()
	if cpus > 0 {
		sampler.ncpu = cpus
	}
	clk := i64(C.sysconf(C._SC_CLK_TCK))
	if clk > 0 {
		sampler.clk_tck = int(clk)
	}
	hostname := (os.read_file('/proc/sys/kernel/hostname') or { '' }).trim_space()
	if hostname != '' {
		sampler.hostname = hostname
	} else {
		env_host := os.getenv('HOSTNAME')
		if env_host != '' {
			sampler.hostname = env_host
		}
	}
	kernel := (os.read_file('/proc/sys/kernel/osrelease') or { '' }).trim_space()
	if kernel != '' {
		sampler.kernel = kernel
	}
	cpuinfo := os.read_file('/proc/cpuinfo') or { '' }
	for line in cpuinfo.split('\n') {
		if line.starts_with('model name') {
			parts := line.split(':')
			if parts.len > 1 && parts[1].trim_space() != '' {
				sampler.cpu_model = parts[1].trim_space()
			}
			break
		}
	}
	osrel := os.read_file('/etc/os-release') or { '' }
	for line in osrel.split('\n') {
		if line.starts_with('PRETTY_NAME=') {
			name := line['PRETTY_NAME='.len..].replace('"', '')
			if name != '' {
				sampler.os_name = name
			}
			break
		}
	}
	return sampler
}

fn (mut s TopSampler) user_name(uid int) string {
	if !s.users_loaded {
		s.users_loaded = true
		content := os.read_file('/etc/passwd') or { '' }
		s.users = parse_passwd(content)
	}
	if uid < 0 {
		return '?'
	}
	if uid in s.users {
		return s.users[uid]
	}
	return '${uid}'
}

fn (mut s TopSampler) refresh() ! {
	cpu_content := os.read_file('/proc/stat')!
	mem_content := os.read_file('/proc/meminfo')!
	load_content := os.read_file('/proc/loadavg')!
	uptime_content := os.read_file('/proc/uptime')!

	cpu_total, cpu_idle, cpu_cores := parse_cpu_stat(cpu_content)!
	mem := parse_meminfo(mem_content)
	load_fields := load_content.fields()
	mut load_avg := ''
	if load_fields.len >= 3 {
		load_avg = load_fields[..3].join(' ')
	}
	uptime_fields := uptime_content.fields()
	mut uptime_sec := 0.0
	if uptime_fields.len > 0 {
		uptime_sec = uptime_fields[0].f64()
	}

	mem_total := mem.total_kb * 1024
	mem_avail := mem.available_kb * 1024
	mut mem_used := u64(0)
	if mem_avail < mem_total {
		mem_used = mem_total - mem_avail
	}
	swap_total := mem.swap_total_kb * 1024
	swap_free := mem.swap_free_kb * 1024
	mut swap_used := u64(0)
	if swap_free < swap_total {
		swap_used = swap_total - swap_free
	}

	mut delta_total := u64(0)
	if s.has_prev && cpu_total >= s.prev_total {
		delta_total = cpu_total - s.prev_total
	}
	cpu_pct := s.overall_cpu_pct(cpu_total, cpu_idle, delta_total)

	mut core_pcts := []f64{}
	for idx, core in cpu_cores {
		mut pct := 0.0
		if core.total > 0 && core.idle <= core.total {
			pct = f64(core.total - core.idle) / f64(core.total) * 100.0
		}
		if s.has_prev && idx < s.prev_cores.len {
			prev := s.prev_cores[idx]
			if core.total >= prev.total && core.idle >= prev.idle {
				d_total := core.total - prev.total
				d_idle := core.idle - prev.idle
				if d_total > 0 && d_idle < d_total {
					pct = f64(d_total - d_idle) / f64(d_total) * 100.0
				} else if d_total > 0 {
					pct = 0.0
				}
			}
		}
		core_pcts << pct
	}
	cache_bytes := (mem.cached_kb + mem.buffers_kb) * 1024
	cached_bytes := mem.cached_kb * 1024
	buffers_bytes := mem.buffers_kb * 1024

	now_ms := time.now().unix_milli()
	mut dt_sec := 0.0
	if s.has_prev && s.prev_sample_ms > 0 && now_ms > s.prev_sample_ms {
		dt_sec = f64(now_ms - s.prev_sample_ms) / 1000.0
	}
	ifaces, net_default, net_gateway := s.read_net(dt_sec)
	mut net_rx_rate := 0.0
	mut net_tx_rate := 0.0
	for iface in ifaces {
		net_rx_rate += iface.rx_rate
		net_tx_rate += iface.tx_rate
	}
	disks := read_disks()
	s.prev_sample_ms = now_ms

	hostname := s.hostname
	mut sys := SystemSnapshot{
		hostname:      hostname
		cpu_pct:       cpu_pct
		mem_total:     mem_total
		mem_used:      mem_used
		swap_total:    swap_total
		swap_used:     swap_used
		load_avg:      load_avg
		uptime_sec:    uptime_sec
		ncpu:          s.ncpu
		core_pcts:     core_pcts
		cache_bytes:   cache_bytes
		cached_bytes:  cached_bytes
		buffers_bytes: buffers_bytes
		kernel:        s.kernel
		cpu_model:     s.cpu_model
		os_name:       s.os_name
		net_ifaces:    ifaces
		net_rx_rate:   net_rx_rate
		net_tx_rate:   net_tx_rate
		net_default:   net_default
		net_gateway:   net_gateway
		disks:         disks
	}
	prev_jiffies := s.prev_jiffies.clone()
	has_prev := s.has_prev
	mut new_prev := map[int]u64{}
	mut procs := []ProcInfo{}

	entries := os.ls('/proc')!
	for entry in entries {
		pid := entry.int()
		if pid <= 0 {
			continue
		}
		stat_content := os.read_file('/proc/${pid}/stat') or { continue }
		raw := parse_proc_stat(stat_content) or { continue }
		proc_jiffies := raw.utime + raw.stime
		new_prev[pid] = proc_jiffies

		mut proc_cpu := 0.0
		if has_prev && pid in prev_jiffies && delta_total > 0 {
			prev := prev_jiffies[pid]
			if proc_jiffies >= prev {
				// 100 percent means one fully busy core, hence the ncpu scale.
				proc_cpu = f64(proc_jiffies - prev) / f64(delta_total) * 100.0 * f64(s.ncpu)
			}
		} else {
			elapsed := uptime_sec * f64(s.clk_tck) - f64(raw.starttime)
			if elapsed > 0 {
				proc_cpu = f64(proc_jiffies) / elapsed * 100.0
			}
		}

		rss_bytes := if raw.rss_pages > 0 {
			u64(raw.rss_pages) * u64(s.page_size)
		} else {
			u64(0)
		}
		mem_pct := percent_of(rss_bytes, mem_total)

		cmdline := os.read_file('/proc/${pid}/cmdline') or { '' }
		command := command_from_cmdline(cmdline, raw.comm)

		uid := proc_uid(pid)
		user := s.user_name(uid)

		match raw.state {
			'R' { sys.tasks_running++ }
			'S', 'D', 'I' { sys.tasks_sleeping++ }
			'Z' { sys.tasks_zombie++ }
			'T', 't' { sys.tasks_stopped++ }
			else {}
		}
		sys.tasks_total++

		procs << ProcInfo{
			pid:          pid
			ppid:         raw.ppid
			user:         user
			state:        raw.state
			cpu_pct:      proc_cpu
			mem_pct:      mem_pct
			rss_bytes:    rss_bytes
			time_jiffies: proc_jiffies
			threads:      raw.threads
			command:      command
		}
	}

	s.sys = sys
	s.processes = procs
	s.prev_jiffies = new_prev
	s.prev_total = cpu_total
	s.prev_idle = cpu_idle
	s.prev_cores = cpu_cores
	s.has_prev = true
}

fn (s &TopSampler) overall_cpu_pct(total u64, idle u64, delta_total u64) f64 {
	if s.has_prev && delta_total > 0 && total >= s.prev_total && idle >= s.prev_idle {
		d_idle := idle - s.prev_idle
		if d_idle >= delta_total {
			return 0.0
		}
		return f64(delta_total - d_idle) / f64(delta_total) * 100.0
	}
	if total > 0 && idle <= total {
		return f64(total - idle) / f64(total) * 100.0
	}
	return 0.0
}

fn proc_uid(pid int) int {
	status := os.read_file('/proc/${pid}/status') or { return -1 }
	for line in status.split('\n') {
		if line.starts_with('Uid:') {
			fields := line.fields()
			if fields.len > 1 {
				return fields[1].int()
			}
			return -1
		}
	}
	return -1
}

fn command_from_cmdline(cmdline string, comm string) string {
	mut parts := []string{}
	for part in cmdline.split('\x00') {
		if part != '' {
			parts << part
		}
	}
	if parts.len == 0 {
		return '[${comm}]'
	}
	return parts.join(' ')
}

fn (mut s TopSampler) read_net(dt_sec f64) ([]NetIface, string, string) {
	mut default_iface := ''
	mut gateway := ''
	route_content := os.read_file('/proc/net/route') or { '' }
	for i, line in route_content.split('\n') {
		if i == 0 {
			continue
		}
		fields := line.fields()
		if fields.len >= 3 && fields[1] == '00000000' {
			default_iface = fields[0]
			gateway = ipv4_from_hex(fields[2])
			break
		}
	}
	entries := os.ls('/sys/class/net') or { return []NetIface{}, default_iface, gateway }
	mut ifaces := []NetIface{}
	mut new_prev := map[string]NetCounters{}
	for name in entries {
		rx_text := os.read_file('/sys/class/net/${name}/statistics/rx_bytes') or { continue }
		tx_text := os.read_file('/sys/class/net/${name}/statistics/tx_bytes') or { continue }
		rx := rx_text.trim_space().u64()
		tx := tx_text.trim_space().u64()
		new_prev[name] = NetCounters{
			rx: rx
			tx: tx
		}
		mut rx_rate := 0.0
		mut tx_rate := 0.0
		if dt_sec > 0 && name in s.prev_net {
			prev := s.prev_net[name]
			if rx >= prev.rx {
				rx_rate = f64(rx - prev.rx) / dt_sec
			}
			if tx >= prev.tx {
				tx_rate = f64(tx - prev.tx) / dt_sec
			}
		}
		state := (os.read_file('/sys/class/net/${name}/operstate') or { 'unknown' }).trim_space()
		ifaces << NetIface{
			name:       name
			state:      state
			rx_bytes:   rx
			tx_bytes:   tx
			rx_rate:    rx_rate
			tx_rate:    tx_rate
			is_default: name == default_iface
		}
	}
	s.prev_net = new_prev
	mut ordered := []NetIface{}
	for iface in ifaces {
		if iface.is_default {
			ordered << iface
		}
	}
	for iface in ifaces {
		if !iface.is_default {
			ordered << iface
		}
	}
	return ordered, default_iface, gateway
}

fn ipv4_from_hex(hex string) string {
	mut value := u64(0)
	for b in hex.bytes() {
		bi := int(b)
		mut digit := u64(0)
		if bi >= 48 && bi <= 57 {
			digit = u64(bi - 48)
		} else if bi >= 65 && bi <= 70 {
			digit = u64(bi - 55)
		} else if bi >= 97 && bi <= 102 {
			digit = u64(bi - 87)
		} else {
			return '0.0.0.0'
		}
		value = value * 16 + digit
	}
	return '${value & 0xff}.${(value >> 8) & 0xff}.${(value >> 16) & 0xff}.${(value >> 24) & 0xff}'
}

fn read_disks() []DiskInfo {
	content := os.read_file('/proc/mounts') or { return []DiskInfo{} }
	allowed := ['ext4', 'xfs', 'btrfs', 'vfat', 'exfat', 'ntfs', 'f2fs', 'tmpfs', 'iso9660', 'squashfs']
	mut seen := map[string]bool{}
	mut disks := []DiskInfo{}
	for line in content.split('\n') {
		fields := line.fields()
		if fields.len < 3 {
			continue
		}
		fstype := fields[2]
		if fstype !in allowed {
			continue
		}
		mount := unescape_mount(fields[1])
		if mount in seen {
			continue
		}
		seen[mount] = true
		usage := disk_usage(mount) or { continue }
		disks << DiskInfo{
			source: fields[0]
			mount:  mount
			fstype: fstype
			total:  usage.total
			used:   usage.used
			avail:  usage.avail
		}
	}
	return disks
}

fn unescape_mount(s string) string {
	return s.replace('\\040', ' ').replace('\\011', '\t').replace('\\012', '\n').replace('\\134',
		'\\')
}

fn disk_usage(path string) ?DiskUsage {
	mut st := C.statvfs{}
	if C.statvfs(path.str, &st) != 0 {
		return none
	}
	frsize := if st.f_frsize > 0 { st.f_frsize } else { st.f_bsize }
	if frsize == 0 {
		return none
	}
	total := st.f_blocks * frsize
	mut used := u64(0)
	if st.f_bfree <= st.f_blocks {
		used = (st.f_blocks - st.f_bfree) * frsize
	}
	avail := st.f_bavail * frsize
	return DiskUsage{
		total: total
		used:  used
		avail: avail
	}
}

fn format_rate(bytes_per_sec f64) string {
	if bytes_per_sec < 0 {
		return '0B/s'
	}
	return format_bytes(u64(bytes_per_sec)) + '/s'
}

fn parse_proc_stat(content string) !RawProc {
	open := content.index('(') or { return error('malformed stat content.') }
	close := content.last_index(')') or { return error('malformed stat content.') }
	if close < open {
		return error('malformed stat content.')
	}
	pid := content[..open].trim_space().int()
	if pid <= 0 {
		return error('malformed stat pid.')
	}
	comm := content[open + 1..close]
	rest := content[close + 1..].fields()
	// rest starts at field 3, so field N is at rest[N - 3].
	if rest.len < 22 {
		return error('malformed stat fields.')
	}
	return RawProc{
		pid:       pid
		comm:      comm
		state:     rest[0]
		ppid:      rest[1].int()
		utime:     rest[11].u64()
		stime:     rest[12].u64()
		threads:   rest[17].int()
		starttime: rest[19].u64()
		rss_pages: rest[21].i64()
	}
}

fn parse_cpu_stat(content string) !(u64, u64, []CoreTimes) {
	mut total := u64(0)
	mut idle := u64(0)
	mut found := false
	mut cores := []CoreTimes{}
	for line in content.split('\n') {
		fields := line.fields()
		if fields.len < 9 {
			continue
		}
		label := fields[0]
		is_aggregate := label == 'cpu'
		is_core := label.len > 3 && label.starts_with('cpu') && label[3].is_digit()
		if !is_aggregate && !is_core {
			continue
		}
		// fields are cpu user nice system idle iowait irq softirq steal.
		mut line_total := u64(0)
		for i in 1 .. 9 {
			line_total += fields[i].u64()
		}
		line_idle := fields[4].u64() + fields[5].u64()
		if is_aggregate {
			total = line_total
			idle = line_idle
			found = true
		} else {
			cores << CoreTimes{
				total: line_total
				idle:  line_idle
			}
		}
	}
	if !found {
		return error('cpu stat not found.')
	}
	return total, idle, cores
}

fn parse_meminfo(content string) MemInfo {
	mut info := MemInfo{}
	for line in content.split('\n') {
		parts := line.split(':')
		if parts.len != 2 {
			continue
		}
		key := parts[0].trim_space()
		fields := parts[1].fields()
		if fields.len == 0 {
			continue
		}
		value := fields[0].u64()
		match key {
			'MemTotal' { info.total_kb = value }
			'MemAvailable' { info.available_kb = value }
			'Cached' { info.cached_kb = value }
			'Buffers' { info.buffers_kb = value }
			'SwapTotal' { info.swap_total_kb = value }
			'SwapFree' { info.swap_free_kb = value }
			else {}
		}
	}
	return info
}

fn parse_passwd(content string) map[int]string {
	mut users := map[int]string{}
	for line in content.split('\n') {
		fields := line.split(':')
		if fields.len < 3 {
			continue
		}
		name := fields[0].trim_space()
		uid := fields[2].int()
		// A uid of 0 is valid, so only skip empty names here.
		if name != '' {
			users[uid] = name
		}
	}
	return users
}

fn visible_procs(procs []ProcInfo, filter string, user_filter string) []ProcInfo {
	mut out := []ProcInfo{}
	needle := filter.to_lower()
	for p in procs {
		if user_filter != '' && p.user != user_filter {
			continue
		}
		if needle != '' {
			haystack := '${p.pid} ${p.command.to_lower()}'
			if !haystack.contains(needle) {
				continue
			}
		}
		out << p
	}
	return out
}

fn sort_procs(mut procs []ProcInfo, sort TopSort, descending bool) {
	// Pre-sort by PID so equal keys keep PID order through the stable sort.
	procs.sort(a.pid < b.pid)
	match sort {
		.cpu {
			if descending {
				arrays.stable_sort(mut procs, fn (a ProcInfo, b ProcInfo) bool {
					return a.cpu_pct > b.cpu_pct
				})
			} else {
				arrays.stable_sort(mut procs, fn (a ProcInfo, b ProcInfo) bool {
					return a.cpu_pct < b.cpu_pct
				})
			}
		}
		.mem {
			if descending {
				arrays.stable_sort(mut procs, fn (a ProcInfo, b ProcInfo) bool {
					return a.mem_pct > b.mem_pct
				})
			} else {
				arrays.stable_sort(mut procs, fn (a ProcInfo, b ProcInfo) bool {
					return a.mem_pct < b.mem_pct
				})
			}
		}
		.pid {
			if descending {
				procs.sort(a.pid > b.pid)
			} else {
				procs.sort(a.pid < b.pid)
			}
		}
		.time {
			if descending {
				arrays.stable_sort(mut procs, fn (a ProcInfo, b ProcInfo) bool {
					return a.time_jiffies > b.time_jiffies
				})
			} else {
				arrays.stable_sort(mut procs, fn (a ProcInfo, b ProcInfo) bool {
					return a.time_jiffies < b.time_jiffies
				})
			}
		}
		.name {
			if descending {
				arrays.stable_sort(mut procs, fn (a ProcInfo, b ProcInfo) bool {
					return a.command.to_lower() > b.command.to_lower()
				})
			} else {
				arrays.stable_sort(mut procs, fn (a ProcInfo, b ProcInfo) bool {
					return a.command.to_lower() < b.command.to_lower()
				})
			}
		}
	}
}

fn build_view_rows(procs []ProcInfo, filter string, user_filter string, sort TopSort, descending bool, tree bool, collapsed map[int]bool) []TreeRow {
	mut filtered := visible_procs(procs, filter, user_filter)
	if tree {
		return build_tree_rows(filtered, sort, descending, collapsed)
	}
	sort_procs(mut filtered, sort, descending)
	mut rows := []TreeRow{}
	for p in filtered {
		rows << TreeRow{
			proc:         p
			prefix:       ''
			full_command: p.command
			depth:        0
			has_children: false
			collapsed:    false
		}
	}
	return rows
}

fn build_tree_rows(procs []ProcInfo, sort TopSort, descending bool, collapsed map[int]bool) []TreeRow {
	mut by_pid := map[int]ProcInfo{}
	for p in procs {
		by_pid[p.pid] = p
	}
	mut children := map[int][]ProcInfo{}
	mut roots := []ProcInfo{}
	for p in procs {
		if p.ppid != 0 && p.ppid != p.pid && p.ppid in by_pid {
			children[p.ppid] << p
		} else {
			roots << p
		}
	}
	sort_procs(mut roots, sort, descending)
	for key in children.keys() {
		mut kids := children[key]
		sort_procs(mut kids, sort, descending)
		children[key] = kids
	}
	mut rows := []TreeRow{}
	mut seen := map[int]bool{}
	mut stack := []TreeStackItem{}
	for i := roots.len - 1; i >= 0; i-- {
		stack << TreeStackItem{
			proc:            roots[i]
			ancestor_prefix: ''
			depth:           0
			is_last:         i == roots.len - 1
		}
	}
	for stack.len > 0 {
		item := stack[stack.len - 1]
		stack = stack[..stack.len - 1]
		p := item.proc
		if p.pid in seen {
			continue
		}
		seen[p.pid] = true
		kids := children[p.pid] or { []ProcInfo{} }
		has_children := kids.len > 0
		is_collapsed := has_children && collapsed[p.pid]
		mut connector := ''
		if item.depth > 0 {
			connector = if item.is_last { '└─ ' } else { '├─ ' }
		}
		prefix := item.ancestor_prefix + connector
		mut full := prefix + p.command
		if is_collapsed {
			full += ' [+]'
		}
		rows << TreeRow{
			proc:         p
			prefix:       prefix
			full_command: full
			depth:        item.depth
			has_children: has_children
			collapsed:    is_collapsed
		}
		if has_children && !is_collapsed {
			mut child_prefix := item.ancestor_prefix
			if item.depth > 0 {
				child_prefix += if item.is_last { '    ' } else { '│   ' }
			}
			for i := kids.len - 1; i >= 0; i-- {
				stack << TreeStackItem{
					proc:            kids[i]
					ancestor_prefix: child_prefix
					depth:           item.depth + 1
					is_last:         i == kids.len - 1
				}
			}
		}
	}
	return rows
}

fn percent_of(part u64, total u64) f64 {
	if total == 0 {
		return 0.0
	}
	return f64(part) / f64(total) * 100.0
}

fn bar(pct f64, width int) string {
	if width <= 0 {
		return ''
	}
	clamped := clamp_pct(pct)
	filled := int(clamped / 100.0 * f64(width) + 0.5)
	if filled > width {
		return strings.repeat_string('█', width)
	}
	return strings.repeat_string('█', filled) + strings.repeat_string('░', width - filled)
}

fn clamp_pct(pct f64) f64 {
	if pct < 0 {
		return 0.0
	}
	if pct > 100 {
		return 100.0
	}
	return pct
}

fn format_tenths(value f64) string {
	v := if value < 0 { 0.0 } else { value }
	tenths := int(v * 10.0 + 0.5)
	return '${tenths / 10}.${tenths % 10}'
}

fn format_bytes(bytes u64) string {
	if bytes < 1024 {
		return '${bytes}B'
	}
	units := ['K', 'M', 'G', 'T', 'P']
	mut value := f64(bytes)
	mut unit := ''
	for u in units {
		unit = u
		value /= 1024.0
		if value < 1024.0 {
			break
		}
	}
	if value >= 100.0 {
		return '${int(value + 0.5)}${unit}'
	}
	return '${format_tenths(value)}${unit}'
}

fn format_cpu_time(jiffies u64, clk_tck int) string {
	hz := if clk_tck > 0 { u64(clk_tck) } else { u64(100) }
	total_cs := jiffies * 100 / hz
	cs := int(total_cs % 100)
	total_s := total_cs / 100
	s := int(total_s % 60)
	minutes_total := total_s / 60
	m := int(minutes_total % 60)
	h := minutes_total / 60
	if h > 0 {
		return '${h}:${pad2(m)}:${pad2(s)}'
	}
	return '${minutes_total}:${pad2(s)}.${pad2(cs)}'
}

fn format_uptime(seconds f64) string {
	mut total := int(seconds)
	if total < 0 {
		total = 0
	}
	days := total / 86400
	hours := (total % 86400) / 3600
	mins := (total % 3600) / 60
	secs := total % 60
	if days > 0 {
		return '${days}d ${hours}:${pad2(mins)}'
	}
	if hours > 0 {
		return '${hours}:${pad2(mins)}:${pad2(secs)}'
	}
	return '${mins}:${pad2(secs)}'
}

fn pad2(value int) string {
	if value < 10 {
		return '0${value}'
	}
	return '${value}'
}

fn rune_width(s string) int {
	return s.runes().len
}

fn truncate_runes(s string, width int) string {
	if width <= 0 {
		return ''
	}
	runes := s.runes()
	if runes.len <= width {
		return s
	}
	return runes[..width].string()
}

fn pad_right(s string, width int) string {
	text := truncate_runes(s, width)
	gap := width - rune_width(text)
	if gap <= 0 {
		return text
	}
	return text + strings.repeat(` `, gap)
}

fn pad_left(s string, width int) string {
	text := truncate_runes(s, width)
	gap := width - rune_width(text)
	if gap <= 0 {
		return text
	}
	return strings.repeat(` `, gap) + text
}

fn top_header_cells() []string {
	return [
		pad_left('PID', top_col_pid),
		pad_right('USER', top_col_user),
		pad_left('CPU%', top_col_cpu),
		pad_left('MEM%', top_col_mem),
		pad_left('RES', top_col_res),
		pad_left('TIME+', top_col_time),
		pad_right('ST', top_col_state),
		'COMMAND',
	]
}

fn proc_cells(p ProcInfo, clk_tck int, width int, command_override string) []string {
	mut command := if command_override != '' { command_override } else { p.command }
	if width > 0 {
		used := top_col_pid + top_col_user + top_col_cpu + top_col_mem + top_col_res + top_col_time + top_col_state + top_col_gap * 7
		mut avail := width - used
		if avail < 1 {
			avail = 1
		}
		command = truncate_runes(command, avail)
	}
	return [
		pad_left('${p.pid}', top_col_pid),
		pad_right(p.user, top_col_user),
		pad_left(format_tenths(p.cpu_pct), top_col_cpu),
		pad_left(format_tenths(p.mem_pct), top_col_mem),
		pad_left(format_bytes(p.rss_bytes), top_col_res),
		pad_left(format_cpu_time(p.time_jiffies, clk_tck), top_col_time),
		pad_right(p.state, top_col_state),
		command,
	]
}

fn join_cells(cells []string) string {
	return cells.join(' ')
}

fn proc_row_string(p ProcInfo, clk_tck int, width int, command_override string) string {
	return join_cells(proc_cells(p, clk_tck, width, command_override))
}

fn proc_row_string_from_cells(cells []string, width int) string {
	row := join_cells(cells)
	if width > 0 {
		return pad_right(row, width)
	}
	return row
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

fn direction_label(descending bool) string {
	return if descending { 'desc' } else { 'asc' }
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

fn (mut app TopApp) set_message(text string) {
	app.message = text
	app.message_until = time.now().unix_milli() + 4000
	app.dirty = true
}

fn (mut app TopApp) message_active() bool {
	return app.message != '' && time.now().unix_milli() < app.message_until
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
