module top

import os
import runtime
import time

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
