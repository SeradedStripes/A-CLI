module ports

import os

struct PortEntry {
	proto       string
	is_ipv6     bool
	is_udp      bool
	local_addr  string
	local_port  int
	remote_addr string
	remote_port int
	state       string
	state_code  int
	inode       u64
}

struct PortRow {
	proto      string
	local      string
	remote     string
	state      string
	local_port int
	pid        int
	process    string
}

fn parse_hex(s string) int {
	mut value := 0
	for c in s.bytes() {
		mut digit := 0
		if c >= 48 && c <= 57 {
			digit = int(c - 48)
		} else if c >= 97 && c <= 102 {
			digit = int(c - 87)
		} else if c >= 65 && c <= 70 {
			digit = int(c - 55)
		} else {
			return -1
		}
		value = value * 16 + digit
	}
	return value
}

fn hex_of(value int) string {
	if value == 0 {
		return '0'
	}
	digits := '0123456789abcdef'
	mut n := value
	mut out := ''
	for n > 0 {
		out = digits[n % 16].ascii_str() + out
		n /= 16
	}
	return out
}

fn decode_ipv4(hex string) string {
	if hex.len != 8 {
		return hex
	}
	b0 := parse_hex(hex[6..8])
	b1 := parse_hex(hex[4..6])
	b2 := parse_hex(hex[2..4])
	b3 := parse_hex(hex[0..2])
	return '${b0}.${b1}.${b2}.${b3}'
}

fn decode_ipv6(hex string) string {
	if hex.len != 32 {
		return hex
	}
	mut bytes := []u8{len: 16}
	for chunk in 0 .. 4 {
		base := chunk * 8
		bytes[chunk * 4] = u8(parse_hex(hex[base + 6..base + 8]))
		bytes[chunk * 4 + 1] = u8(parse_hex(hex[base + 4..base + 6]))
		bytes[chunk * 4 + 2] = u8(parse_hex(hex[base + 2..base + 4]))
		bytes[chunk * 4 + 3] = u8(parse_hex(hex[base..base + 2]))
	}
	return format_ipv6(bytes)
}

fn format_ipv6(bytes []u8) string {
	mut groups := []int{len: 8}
	for i in 0 .. 8 {
		groups[i] = int(bytes[i * 2]) << 8 | int(bytes[i * 2 + 1])
	}
	// Find the longest run of zero groups, at least two long.
	mut best_start := -1
	mut best_len := 0
	mut cur_start := -1
	mut cur_len := 0
	for i in 0 .. 8 {
		if groups[i] == 0 {
			if cur_start < 0 {
				cur_start = i
				cur_len = 1
			} else {
				cur_len++
			}
			if cur_len > best_len {
				best_len = cur_len
				best_start = cur_start
			}
		} else {
			cur_start = -1
			cur_len = 0
		}
	}
	if best_len < 2 {
		best_start = -1
	}
	hex_group := fn (g int) string {
		return hex_of(g)
	}
	mut left := []string{}
	mut right := []string{}
	if best_start < 0 {
		for g in groups {
			left << hex_group(g)
		}
		return left.join(':')
	}
	for i in 0 .. best_start {
		left << hex_group(groups[i])
	}
	for i in best_start + best_len .. 8 {
		right << hex_group(groups[i])
	}
	if best_len == 8 {
		return '::'
	}
	if left.len == 0 {
		return '::' + right.join(':')
	}
	if right.len == 0 {
		return left.join(':') + '::'
	}
	return left.join(':') + '::' + right.join(':')
}

fn tcp_state_name(st int, is_udp bool) string {
	if is_udp {
		if st == 7 {
			return 'UNCONN'
		}
		if st == 1 {
			return 'ESTABLISHED'
		}
	}
	return match st {
		1 { 'ESTABLISHED' }
		2 { 'SYN-SENT' }
		3 { 'SYN-RECV' }
		4 { 'FIN-WAIT-1' }
		5 { 'FIN-WAIT-2' }
		6 { 'TIME-WAIT' }
		7 { 'CLOSE' }
		8 { 'CLOSE-WAIT' }
		9 { 'LAST-ACK' }
		10 { 'LISTEN' }
		11 { 'CLOSING' }
		12 { 'NEW-SYN-RECV' }
		else { 'UNKNOWN' }
	}
}

fn split_addr_port(raw string) (string, int) {
	idx := raw.last_index(':') or { return raw, 0 }
	return raw[..idx], parse_hex(raw[idx + 1..])
}

fn parse_socket_line(line string, proto string, is_ipv6 bool, is_udp bool) ?PortEntry {
	fields := line.fields()
	if fields.len < 10 {
		return none
	}
	local_hex, local_port := split_addr_port(fields[1])
	remote_hex, remote_port := split_addr_port(fields[2])
	st := parse_hex(fields[3])
	decode := if is_ipv6 { decode_ipv6 } else { decode_ipv4 }
	return PortEntry{
		proto:       proto
		is_ipv6:     is_ipv6
		is_udp:      is_udp
		local_addr:  decode(local_hex)
		local_port:  local_port
		remote_addr: decode(remote_hex)
		remote_port: remote_port
		state:       tcp_state_name(st, is_udp)
		state_code:  st
		inode:       fields[9].u64()
	}
}

fn collect_sockets(show_all bool, want_tcp bool, want_udp bool) []PortEntry {
	mut files := []string{}
	if want_tcp {
		files << '/proc/net/tcp'
		files << '/proc/net/tcp6'
	}
	if want_udp {
		files << '/proc/net/udp'
		files << '/proc/net/udp6'
	}
	mut entries := []PortEntry{}
	for file in files {
		is_ipv6 := file.ends_with('6')
		is_udp := file.contains('udp')
		proto := if is_udp {
			if is_ipv6 { 'udp6' } else { 'udp' }
		} else if is_ipv6 {
			'tcp6'
		} else {
			'tcp'
		}
		content := os.read_file(file) or { continue }
		for i, line in content.split('\n') {
			if i == 0 {
				continue
			}
			entry := parse_socket_line(line, proto, is_ipv6, is_udp) or { continue }
			if is_udp {
				if !show_all && entry.state_code != 7 {
					continue
				}
			} else if !show_all && entry.state_code != 10 {
				continue
			}
			entries << entry
		}
	}
	return entries
}

fn parse_socket_inode(target string) u64 {
	if !target.starts_with('socket:[') || !target.ends_with(']') {
		return 0
	}
	return target['socket:['.len..target.len - 1].u64()
}

fn scan_socket_owners() (map[u64][]int, map[int]string) {
	mut inode_pids := map[u64][]int{}
	mut comms := map[int]string{}
	entries := os.ls('/proc') or { return inode_pids, comms }
	for name in entries {
		pid := name.int()
		if pid <= 0 {
			continue
		}
		comm := (os.read_file('/proc/${pid}/comm') or { '' }).trim_space()
		if comm != '' {
			comms[pid] = comm
		}
		fds := os.ls('/proc/${pid}/fd') or { continue }
		mut seen := map[u64]bool{}
		for fd in fds {
			target := os.readlink('/proc/${pid}/fd/${fd}') or { continue }
			inode := parse_socket_inode(target)
			if inode == 0 || inode in seen {
				continue
			}
			seen[inode] = true
			inode_pids[inode] << pid
		}
	}
	return inode_pids, comms
}

fn format_addr(addr string, port int, is_ipv6 bool) string {
	if is_ipv6 {
		return '[${addr}]:${port}'
	}
	return '${addr}:${port}'
}

fn expand_rows(entries []PortEntry, inode_pids map[u64][]int, comms map[int]string, only_port int) []PortRow {
	mut rows := []PortRow{}
	for e in entries {
		if only_port > 0 && e.local_port != only_port {
			continue
		}
		local := format_addr(e.local_addr, e.local_port, e.is_ipv6)
		remote := format_addr(e.remote_addr, e.remote_port, e.is_ipv6)
		pids := inode_pids[e.inode] or { []int{} }
		if pids.len == 0 {
			rows << PortRow{
				proto:      e.proto
				local:      local
				remote:     remote
				state:      e.state
				local_port: e.local_port
				pid:        0
				process:    '-'
			}
		} else {
			for pid in pids {
				mut process := comms[pid] or { '-' }
				if process == '' {
					process = '-'
				}
				rows << PortRow{
					proto:      e.proto
					local:      local
					remote:     remote
					state:      e.state
					local_port: e.local_port
					pid:        pid
					process:    process
				}
			}
		}
	}
	return rows
}
