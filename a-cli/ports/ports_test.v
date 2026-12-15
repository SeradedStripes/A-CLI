module ports

fn test_parse_hex() {
	assert parse_hex('0A') == 10
	assert parse_hex('1F90') == 8080
	assert parse_hex('ff') == 255
	assert parse_hex('') == 0
	assert parse_hex('zz') == -1
}

fn test_decode_ipv4() {
	assert decode_ipv4('0100007F') == '127.0.0.1'
	assert decode_ipv4('00000000') == '0.0.0.0'
	assert decode_ipv4('0501010A') == '10.1.1.5'
	assert decode_ipv4('bogus') == 'bogus'
}

fn test_decode_ipv6() {
	assert decode_ipv6('00000000000000000000000000000000') == '::'
	assert decode_ipv6('00000000000000000000000001000000') == '::1'
}

fn test_format_ipv6() {
	mut bytes := []u8{len: 16}
	// fe80::1
	bytes[0] = 0xfe
	bytes[1] = 0x80
	bytes[15] = 0x01
	assert format_ipv6(bytes) == 'fe80::1'
	// 2001:db8:0:1:1:1:1:1 keeps the single zero group uncompressed.
	mut b2 := []u8{len: 16}
	b2[0] = 0x20
	b2[1] = 0x01
	b2[2] = 0x0d
	b2[3] = 0xb8
	for i in 6 .. 16 {
		b2[i] = 0x01
	}
	assert format_ipv6(b2) == '2001:db8:0:101:101:101:101:101'
}

fn test_tcp_state_name() {
	assert tcp_state_name(10, false) == 'LISTEN'
	assert tcp_state_name(1, false) == 'ESTABLISHED'
	assert tcp_state_name(6, false) == 'TIME-WAIT'
	assert tcp_state_name(7, true) == 'UNCONN'
	assert tcp_state_name(1, true) == 'ESTABLISHED'
	assert tcp_state_name(99, false) == 'UNKNOWN'
}

fn test_parse_socket_line_tcp() {
	line := '   0: 0100007F:1F90 00000000:0000 0A 00000000:00000000 00:00000000 00000000  1000        0 381747 1'
	entry := parse_socket_line(line, 'tcp', false, false) or { panic('parse failed') }
	assert entry.local_addr == '127.0.0.1'
	assert entry.local_port == 8080
	assert entry.remote_addr == '0.0.0.0'
	assert entry.remote_port == 0
	assert entry.state == 'LISTEN'
	assert entry.state_code == 10
	assert entry.inode == 381747
}

fn test_parse_socket_line_tcp6() {
	line := '   0: 00000000000000000000000000000000:0050 00000000000000000000000000000000:0000 0A 00000000:00000000 00:00000000 00000000  1000        0 7513 1'
	entry := parse_socket_line(line, 'tcp6', true, false) or { panic('parse failed') }
	assert entry.proto == 'tcp6'
	assert entry.local_addr == '::'
	assert entry.local_port == 80
	assert format_addr(entry.local_addr, entry.local_port, entry.is_ipv6) == '[::]:80'
}

fn test_parse_socket_line_short() {
	_ := parse_socket_line('too short', 'tcp', false, false) or { return }
	assert false, 'expected parse_socket_line to fail'
}

fn test_parse_socket_inode() {
	assert parse_socket_inode('socket:[12345]') == 12345
	assert parse_socket_inode('/dev/null') == 0
	assert parse_socket_inode('socket:[]') == 0
}

fn test_expand_rows() {
	entries := [
		PortEntry{
			proto:       'tcp'
			local_addr:  '127.0.0.1'
			local_port:  8080
			remote_addr: '0.0.0.0'
			remote_port: 0
			state:       'LISTEN'
			state_code:  10
			inode:       42
		},
		PortEntry{
			proto:       'tcp'
			local_addr:  '0.0.0.0'
			local_port:  22
			remote_addr: '0.0.0.0'
			remote_port: 0
			state:       'LISTEN'
			state_code:  10
			inode:       43
		},
	]
	inode_pids := map[u64][]int{
		42: [4242]
	}
	comms := map[int]string{
		4242: 'myserver'
	}
	rows := expand_rows(entries, inode_pids, comms, 0)
	assert rows.len == 2
	assert rows[0].pid == 4242
	assert rows[0].process == 'myserver'
	assert rows[0].local == '127.0.0.1:8080'
	assert rows[1].pid == 0
	assert rows[1].process == '-'
	filtered := expand_rows(entries, inode_pids, comms, 22)
	assert filtered.len == 1
	assert filtered[0].local_port == 22
}

fn test_parse_ports_options_defaults() {
	opts := parse_ports_options([]) or { panic(err) }
	assert !opts.help
	assert !opts.all
	assert opts.port == 0
	assert opts.sort_key == 'port'
	assert !opts.sort_set
}

fn test_parse_ports_options_values() {
	opts := parse_ports_options(['--all', '--udp', '--port=8080', '--sort', 'pid', '--asc',
		'--no-process']) or { panic(err) }
	assert opts.all
	assert opts.udp_only
	assert opts.port == 8080
	assert opts.sort_key == 'pid'
	assert opts.sort_set
	assert opts.asc
	assert opts.no_process
}

fn test_parse_ports_options_invalid_port() {
	_ := parse_ports_options(['--port', '99999']) or { return }
	assert false, 'expected parse_ports_options to fail'
}

fn test_parse_ports_options_invalid_sort() {
	_ := parse_ports_options(['--sort', 'bogus']) or { return }
	assert false, 'expected parse_ports_options to fail'
}

fn test_sort_rows_default_port_asc() {
	rows := [
		PortRow{
			proto:      'tcp'
			local_port: 8080
			pid:        5
			process:    'b'
		},
		PortRow{
			proto:      'udp'
			local_port: 53
			pid:        9
			process:    'dns'
		},
		PortRow{
			proto:      'tcp'
			local_port: 22
			pid:        1
			process:    'sshd'
		},
	]
	opts := PortsOptions{}
	sorted := sort_rows(rows, opts)
	assert sorted[0].local_port == 22
	assert sorted[1].local_port == 53
	assert sorted[2].local_port == 8080
	desc_opts := PortsOptions{
		sort_key: 'pid'
		sort_set: true
	}
	by_pid := sort_rows(rows, desc_opts)
	assert by_pid[0].pid == 9
	assert by_pid[2].pid == 1
}

fn test_render_table_empty() {
	assert render_table([]) == 'No sockets found.\n'
}
