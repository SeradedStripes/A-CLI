module fetch

fn test_parse_os_release() {
	content := 'NAME="Arch Linux"\nPRETTY_NAME="Arch Linux"\nID=arch\n'
	pretty, id := parse_os_release(content)
	assert pretty == 'Arch Linux'
	assert id == 'arch'
}

fn test_format_uptime_fetch() {
	assert format_uptime_fetch(0) == '0m'
	assert format_uptime_fetch(61) == '1m'
	assert format_uptime_fetch(3661) == '1h 1m'
	assert format_uptime_fetch(90061) == '1d 1h 1m'
	assert format_uptime_fetch(-5) == '0m'
}

fn test_format_gib() {
	assert format_gib(0) == '0.00 GiB'
	assert format_gib(1073741824) == '1.00 GiB'
	assert format_gib(1610612736) == '1.50 GiB'
}

fn test_format_pct_tenths() {
	assert format_pct_tenths(0, 0) == '0.0%'
	assert format_pct_tenths(1, 2) == '50.0%'
	assert format_pct_tenths(1, 3) == '33.3%'
}

fn test_parse_local_ips() {
	fib := 'Main:\n  +-- 10.1.1.0/24 2 0 2\n     +-- 10.1.1.0/29 2 0 2\n        |-- 10.1.1.0\n           /24 link UNICAST\n        |-- 10.1.1.5\n           /32 host LOCAL\n     |-- 10.1.1.255\n        /32 link BROADCAST\n  +-- 127.0.0.0/8 2 0 2\n     +-- 127.0.0.0/31 1 0 0\n        |-- 127.0.0.0\n           /8 host LOCAL\n        |-- 127.0.0.1\n           /32 host LOCAL\n'
	ips := parse_local_ips(fib)
	assert ips.len == 1
	assert ips[0] == '10.1.1.5'
}

fn test_count_lines_prefix() {
	assert count_lines_prefix('Package: a\nStatus: x\nPackage: b\n', 'Package:') == 2
	assert count_lines_prefix('P:foo\nV:1\nP:bar\n', 'P:') == 2
	assert count_lines_prefix('', 'Package:') == 0
}

fn test_pci_lookup() {
	content := '8086  Intel Corporation\n\t04be  UHD Graphics 630\n\t1234  Other Device\n10de  NVIDIA Corporation\n\t1f08  GeForce RTX 2070\n'
	assert pci_lookup(content, '8086', '04be') == 'UHD Graphics 630'
	assert pci_lookup(content, '10de', '1f08') == 'GeForce RTX 2070'
	assert pci_lookup(content, '8086', '1f08') == ''
	assert pci_lookup(content, '9999', '0000') == ''
}

fn test_parse_comm_ppid() {
	comm, ppid := parse_comm_ppid('1234 (my prog) S 999 1234 0 -1 0')
	assert comm == 'my prog'
	assert ppid == 999
	comm2, ppid2 := parse_comm_ppid('garbage')
	assert comm2 == '' && ppid2 == 0
}

fn test_parse_cpuinfo() {
	content := 'processor\t: 0\nmodel name\t: Fake CPU @ 2.00GHz\nprocessor\t: 1\nmodel name\t: Fake CPU @ 2.00GHz\n'
	model, cores := parse_cpuinfo(content)
	assert model == 'Fake CPU @ 2.00GHz'
	assert cores == 2
}

fn test_is_all_zeros() {
	assert is_all_zeros('00')
	assert is_all_zeros('0')
	assert !is_all_zeros('')
	assert !is_all_zeros('01')
	assert !is_all_zeros('3020')
}

fn test_logo_for() {
	arch_lines, _ := logo_for('auto', 'arch')
	assert arch_lines.len == 5
	none_lines, color := logo_for('none', 'arch')
	assert none_lines.len == 0
	assert color != ''
	generic_lines, _ := logo_for('auto', 'bogusos')
	assert generic_lines.len == 6
	assert generic_lines[0].contains('█')
	derived, _ := logo_for('auto', 'cachyos')
	assert derived.len == 5
}

fn test_parse_fetch_options_defaults() {
	opts := parse_fetch_options([]) or { panic(err) }
	assert !opts.help
	assert opts.logo == 'auto'
	assert !opts.no_color
}

fn test_parse_fetch_options_values() {
	opts := parse_fetch_options(['--logo=none', '--no-color']) or { panic(err) }
	assert opts.logo == 'none'
	assert opts.no_color
	opts2 := parse_fetch_options(['-l', 'arch']) or { panic(err) }
	assert opts2.logo == 'arch'
}

fn test_parse_fetch_options_unknown() {
	_ := parse_fetch_options(['--bogus']) or { return }
	assert false, 'expected parse_fetch_options to fail'
}

fn test_parse_fetch_options_missing_logo_value() {
	_ := parse_fetch_options(['--logo']) or { return }
	assert false, 'expected parse_fetch_options to fail'
}

fn test_detect_terminal_from_comms() {
	assert detect_terminal(['bash', 'zsh', 'konsole']) == 'Konsole'
	assert detect_terminal(['fish', 'kitty']) == 'kitty'
	assert detect_terminal(['bash']) == ''
}

fn test_detect_wm_from_comms() {
	assert detect_wm(['bash', 'kwin_wayland'], 'KDE') == 'KWin'
	assert detect_wm(['bash', 'mutter'], 'GNOME') == 'Mutter'
	assert detect_wm(['bash'], 'KDE') == 'KWin'
	assert detect_wm(['bash'], 'UnknownDE') == ''
}

fn test_render_fetch_smoke() {
	info := FetchInfo{
		user:       'ada'
		hostname:   'testbox'
		os_name:    'Arch Linux'
		os_id:      'arch'
		arch:       'x86_64'
		kernel:     '6.9.3-arch1-1'
		uptime_sec: 3661.0
		shell:      'zsh'
		cpu_model:  'Fake CPU @ 2.00GHz'
		cpu_cores:  4
		mem_total:  17179869184
		mem_used:   8589934592
		local_ips:  ['10.0.0.2']
	}
	out := render_fetch(info, FetchOptions{
		logo:     'none'
		no_color: true
	})
	assert out.contains('ada@testbox')
	assert out.contains('Arch Linux x86_64')
	assert out.contains('Uptime')
	assert out.contains('1h 1m')
	assert out.contains('Local IP')
	assert out.contains('10.0.0.2')
}
