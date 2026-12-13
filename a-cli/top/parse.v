module top

import os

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
