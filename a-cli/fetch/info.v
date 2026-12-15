module fetch

#include <sys/statvfs.h>

import os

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

struct PkgCount {
	count   int
	manager string
}

struct DiskUse {
	mount  string
	fstype string
	total  u64
	used   u64
	avail  u64
}

struct FetchInfo {
mut:
	user           string
	hostname       string
	os_name        string
	os_id          string
	arch           string
	host           string
	kernel         string
	uptime_sec     f64
	packages       []PkgCount
	shell          string
	resolutions    []string
	de             string
	wm             string
	terminal       string
	cpu_model      string
	cpu_cores      int
	gpus           []string
	mem_total      u64
	mem_used       u64
	swap_total     u64
	swap_used      u64
	disks          []DiskUse
	has_battery    bool
	battery_pct    int
	battery_status string
	local_ips      []string
}

fn read_trim(path string) string {
	return (os.read_file(path) or { '' }).trim_space()
}

fn parse_os_release(content string) (string, string) {
	mut pretty := ''
	mut id := ''
	for line in content.split('\n') {
		if line.starts_with('PRETTY_NAME=') {
			pretty = line['PRETTY_NAME='.len..].replace('"', '')
		} else if line.starts_with('ID=') {
			id = line['ID='.len..].replace('"', '')
		}
	}
	return pretty, id.to_lower()
}

fn ancestor_comms() []string {
	mut comms := []string{}
	mut pid := os.getpid()
	for _ in 0 .. 16 {
		content := os.read_file('/proc/${pid}/stat') or { break }
		_, ppid := parse_comm_ppid(content)
		if ppid <= 0 {
			break
		}
		parent := os.read_file('/proc/${ppid}/stat') or { break }
		comm, _ := parse_comm_ppid(parent)
		if comm != '' {
			comms << comm
		}
		pid = ppid
	}
	return comms
}

fn parse_comm_ppid(content string) (string, int) {
	open := content.index('(') or { return '', 0 }
	close := content.last_index(')') or { return '', 0 }
	comm := content[open + 1..close]
	rest := content[close + 1..].fields()
	ppid := if rest.len > 1 { rest[1].int() } else { 0 }
	return comm, ppid
}

fn base_of(path string) string {
	idx := path.last_index('/') or { return path }
	return path[idx + 1..]
}

fn pretty_comm(comm string, table map[string]string) string {
	if comm in table {
		return table[comm]
	}
	return ''
}

fn first_comm_match(comms []string, table map[string]string) string {
	for comm in comms {
		if comm in table {
			return table[comm]
		}
	}
	return ''
}

fn detect_terminal(comms []string) string {
	table := map[string]string{
		'kitty':           'kitty'
		'alacritty':       'Alacritty'
		'wezterm':         'WezTerm'
		'konsole':         'Konsole'
		'gnome-terminal':  'GNOME Terminal'
		'gnome-terminal-': 'GNOME Terminal'
		'foot':            'foot'
		'ghostty':         'Ghostty'
		'st':              'st'
		'st-256color':     'st'
		'xterm':           'xterm'
		'ptyxis':          'ptyxis'
		'kgx':             'Console'
		'tilix':           'Tilix'
		'terminator':      'Terminator'
		'contour':         'Contour'
		'wezterm-gui':     'WezTerm'
		'Code':            'VS Code'
		'code':            'VS Code'
	}
	found := first_comm_match(comms, table)
	if found != '' {
		return found
	}
	term_program := os.getenv('TERM_PROGRAM')
	program_table := map[string]string{
		'iTerm.app':      'iTerm2'
		'WezTerm':        'WezTerm'
		'ghostty':        'Ghostty'
		'vscode':         'VS Code'
		'Apple_Terminal': 'Apple Terminal'
	}
	if term_program in program_table {
		return program_table[term_program]
	}
	return ''
}

fn detect_wm(comms []string, de string) string {
	mut env_wm := ''
	if os.getenv('HYPRLAND_INSTANCE_SIGNATURE') != '' {
		env_wm = 'Hyprland'
	} else if os.getenv('SWAYSOCK') != '' {
		env_wm = 'Sway'
	}
	if env_wm != '' {
		return env_wm
	}
	table := map[string]string{
		'kwin_wayland':  'KWin'
		'kwin_x11':      'KWin'
		'mutter':        'Mutter'
		'hyprland':      'Hyprland'
		'sway':          'Sway'
		'i3':            'i3'
		'openbox':       'Openbox'
		'bspwm':         'bspwm'
		'awesome':       'awesome'
		'qtile':         'Qtile'
		'river':         'river'
		'labwc':         'labwc'
		'wayfire':       'Wayfire'
		'marco':         'Marco'
		'metacity':      'Metacity'
		'xfwm4':         'Xfwm4'
		'muffin':        'Muffin'
		'weston':        'Weston'
		'enlightenment': 'Enlightenment'
	}
	found := first_comm_match(comms, table)
	if found != '' {
		return found
	}
	match de {
		'KDE' { return 'KWin' }
		'GNOME' { return 'Mutter' }
		else { return '' }
	}
}

fn detect_de(comms []string) string {
	mut de := ''
	current := os.getenv('XDG_CURRENT_DESKTOP')
	if current != '' {
		parts := current.split(':')
		de = parts[parts.len - 1].trim_space()
	} else {
		session := os.getenv('DESKTOP_SESSION').to_lower()
		session_map := map[string]string{
			'plasma':   'KDE'
			'gnome':    'GNOME'
			'xfce':     'Xfce'
			'mate':     'MATE'
			'lxqt':     'LXQt'
			'cinnamon': 'Cinnamon'
			'pantheon': 'Pantheon'
		}
		for key, value in session_map {
			if session.contains(key) {
				de = value
				break
			}
		}
	}
	if de == '' {
		comm_table := map[string]string{
			'plasmashell':   'KDE'
			'gnome-shell':   'GNOME'
			'cinnamon':      'Cinnamon'
			'xfce4-session': 'Xfce'
			'mate-session':  'MATE'
		}
		de = first_comm_match(comms, comm_table)
	}
	if de != '' {
		if os.getenv('WAYLAND_DISPLAY') != '' {
			de += ' (Wayland)'
		} else if os.getenv('DISPLAY') != '' {
			de += ' (X11)'
		}
	}
	return de
}

fn detect_shell(comms []string) string {
	shell_env := os.getenv('SHELL')
	if shell_env != '' {
		return base_of(shell_env)
	}
	table := map[string]string{
		'bash': 'bash'
		'zsh':  'zsh'
		'fish': 'fish'
		'dash': 'dash'
		'ksh':  'ksh'
		'tcsh': 'tcsh'
		'csh':  'csh'
		'pwsh': 'pwsh'
	}
	return first_comm_match(comms, table)
}

fn count_lines_prefix(content string, prefix string) int {
	mut count := 0
	for line in content.split('\n') {
		if line.starts_with(prefix) {
			count++
		}
	}
	return count
}

fn count_dir_entries(path string) int {
	entries := os.ls(path) or { return 0 }
	mut count := 0
	for entry in entries {
		if entry != 'ALPM_DB_VERSION' {
			count++
		}
	}
	return count
}

fn count_packages() []PkgCount {
	mut out := []PkgCount{}
	pac_n := count_dir_entries('/var/lib/pacman/local')
	if pac_n > 0 {
		out << PkgCount{
			count:   pac_n
			manager: 'pacman'
		}
	}
	dpkg_content := os.read_file('/var/lib/dpkg/status') or { '' }
	if dpkg_content != '' {
		dpkg_n := count_lines_prefix(dpkg_content, 'Package:')
		if dpkg_n > 0 {
			out << PkgCount{
				count:   dpkg_n
				manager: 'dpkg'
			}
		}
	}
	apk_content := os.read_file('/lib/apk/db/installed') or { '' }
	if apk_content != '' {
		apk_n := count_lines_prefix(apk_content, 'P:')
		if apk_n > 0 {
			out << PkgCount{
				count:   apk_n
				manager: 'apk'
			}
		}
	}
	rpm_result := os.exec(['rpm', '-qa'])
	if rpm_result.exit_code == 0 && rpm_result.output.trim_space() != '' {
		rpm_n := rpm_result.output.count('\n')
		if rpm_n > 0 {
			out << PkgCount{
				count:   rpm_n
				manager: 'rpm'
			}
		}
	}
	mut flatpak := count_dir_entries('/var/lib/flatpak/app')
	home := os.getenv('HOME')
	if home != '' {
		flatpak += count_dir_entries('${home}/.local/share/flatpak/app')
	}
	if flatpak > 0 {
		out << PkgCount{
			count:   flatpak
			manager: 'flatpak'
		}
	}
	snaps := os.ls('/var/lib/snapd/snaps') or { []string{} }
	mut snap_count := 0
	for s in snaps {
		if s.ends_with('.snap') {
			snap_count++
		}
	}
	if snap_count > 0 {
		out << PkgCount{
			count:   snap_count
			manager: 'snap'
		}
	}
	brew_n := count_dir_entries('/home/linuxbrew/.linuxbrew/Cellar')
	if brew_n > 0 {
		out << PkgCount{
			count:   brew_n
			manager: 'brew'
		}
	}
	return out
}

fn read_resolutions() []string {
	mut out := []string{}
	entries := os.ls('/sys/class/drm') or { return out }
	mut sorted := entries.clone()
	sorted.sort()
	for name in sorted {
		if !name.contains('-') {
			continue
		}
		base := '/sys/class/drm/${name}'
		if read_trim('${base}/status') != 'connected' {
			continue
		}
		modes := os.read_file('${base}/modes') or { continue }
		for line in modes.split('\n') {
			mode := line.trim_space()
			if mode != '' {
				if mode !in out {
					out << mode
				}
				break
			}
		}
	}
	return out
}

fn vendor_name(vendor_id string) string {
	match vendor_id {
		'10de' { return 'NVIDIA' }
		'8086' { return 'Intel' }
		'1002' { return 'AMD' }
		'1b36' { return 'Red Hat QEMU' }
		'15ad' { return 'VMware' }
		'1234' { return 'Bochs' }
		'1022' { return 'AMD' }
		else { return 'GPU ${vendor_id}' }
	}
}

fn strip_hex_prefix(s string) string {
	v := s.trim_space().to_lower()
	if v.starts_with('0x') {
		return v[2..]
	}
	return v
}

fn pci_lookup(content string, vendor_id string, device_id string) string {
	mut current_vendor := ''
	for line in content.split('\n') {
		if line == '' || line.starts_with('#') {
			continue
		}
		if line.starts_with('\t') {
			if current_vendor == vendor_id && line.len > 5 && line[1..5] == device_id {
				return line[5..].trim_space()
			}
		} else if line.len >= 4 {
			current_vendor = line[..4].to_lower()
		}
	}
	return ''
}

fn read_gpus() []string {
	mut out := []string{}
	entries := os.ls('/sys/class/drm') or { return out }
	mut sorted := entries.clone()
	sorted.sort()
	pci_content := os.read_file('/usr/share/hwdata/pci.ids') or {
		os.read_file('/usr/share/misc/pci.ids') or { '' }
	}
	for name in sorted {
		if !name.starts_with('card') || name.contains('-') || name.starts_with('render') {
			continue
		}
		dev := '/sys/class/drm/${name}/device'
		vendor_hex := strip_hex_prefix(read_trim('${dev}/vendor'))
		if vendor_hex == '' {
			continue
		}
		device_hex := strip_hex_prefix(read_trim('${dev}/device'))
		mut label := ''
		if pci_content != '' && device_hex != '' {
			label = pci_lookup(pci_content, vendor_hex, device_hex)
		}
		if label == '' {
			label = vendor_name(vendor_hex)
		}
		driver_target := os.readlink('${dev}/driver') or { '' }
		driver := if driver_target != '' { base_of(driver_target) } else { '' }
		if driver != '' {
			label += ' (${driver})'
		}
		if label !in out {
			out << label
		}
	}
	return out
}

fn parse_cpuinfo(content string) (string, int) {
	mut model := ''
	mut cores := 0
	for line in content.split('\n') {
		if line.starts_with('model name') {
			if model == '' {
				parts := line.split(':')
				if parts.len > 1 {
					model = parts[1].trim_space()
				}
			}
		} else if line.starts_with('processor') {
			cores++
		}
	}
	return model, cores
}

fn parse_meminfo_kb(content string, key string) u64 {
	for line in content.split('\n') {
		if line.starts_with('${key}:') {
			fields := line.fields()
			if fields.len > 1 {
				return fields[1].u64() * 1024
			}
		}
	}
	return 0
}

fn unescape_mount(s string) string {
	return s.replace('\\040', ' ').replace('\\011', '\t').replace('\\012', '\n').replace('\\134',
		'\\')
}

fn read_disks() []DiskUse {
	content := os.read_file('/proc/mounts') or { return []DiskUse{} }
	allowed := ['ext4', 'xfs', 'btrfs', 'vfat', 'exfat', 'ntfs', 'f2fs', 'tmpfs', 'iso9660', 'squashfs']
	mut seen := map[string]bool{}
	mut disks := []DiskUse{}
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
		mut st := C.statvfs{}
		if C.statvfs(mount.str, &st) != 0 {
			continue
		}
		frsize := if st.f_frsize > 0 { st.f_frsize } else { st.f_bsize }
		if frsize == 0 {
			continue
		}
		total := st.f_blocks * frsize
		mut used := u64(0)
		if st.f_bfree <= st.f_blocks {
			used = (st.f_blocks - st.f_bfree) * frsize
		}
		avail := st.f_bavail * frsize
		if total < 16 * 1024 * 1024 {
			continue
		}
		disks << DiskUse{
			mount:  mount
			fstype: fstype
			total:  total
			used:   used
			avail:  avail
		}
	}
	return disks
}

fn parse_local_ips(fib string) []string {
	mut out := []string{}
	mut prev_addr := ''
	for line in fib.split('\n') {
		trimmed := line.trim_space()
		if trimmed.ends_with('/32 host LOCAL') {
			if prev_addr != '' && !prev_addr.starts_with('127.') && prev_addr !in out {
				out << prev_addr
			}
			prev_addr = ''
			continue
		}
		candidate := trimmed.trim_left('+-| ')
		if candidate.contains('.') && !candidate.contains('/') && !candidate.contains(' ') {
			prev_addr = candidate
		}
	}
	return out
}

fn read_battery() (bool, int, string) {
	entries := os.ls('/sys/class/power_supply') or { return false, 0, '' }
	for name in entries {
		if !name.starts_with('BAT') {
			continue
		}
		pct := read_trim('/sys/class/power_supply/${name}/capacity').int()
		status := read_trim('/sys/class/power_supply/${name}/status')
		mut pretty := status
		if pretty.len > 0 {
			pretty = pretty[0].ascii_str().to_upper() + pretty[1..]
		}
		return true, pct, pretty
	}
	return false, 0, ''
}

fn read_host() string {
	placeholders := ['', 'None', 'To Be Filled By O.E.M.', 'Default string', 'System Product Name',
		'Not Applicable', 'Not Specified', 'Undefined']
	parts := [
		read_trim('/sys/devices/virtual/dmi/id/product_name'),
		read_trim('/sys/devices/virtual/dmi/id/product_version'),
	]
	mut kept := []string{}
	for part in parts {
		if part !in placeholders && !is_all_zeros(part) && part !in kept {
			kept << part
		}
	}
	return kept.join(' ')
}

fn is_all_zeros(s string) bool {
	if s == '' {
		return false
	}
	for c in s.bytes() {
		if c != 48 {
			return false
		}
	}
	return true
}

fn gather_info() FetchInfo {
	mut info := FetchInfo{}
	pretty, id := parse_os_release(os.read_file('/etc/os-release') or { '' })
	info.os_name = pretty
	info.os_id = id
	uname_result := os.exec(['uname', '-m'])
	if uname_result.exit_code == 0 {
		info.arch = uname_result.output.trim_space()
	}
	info.host = read_host()
	info.kernel = read_trim('/proc/sys/kernel/osrelease')
	info.hostname = read_trim('/proc/sys/kernel/hostname')
	user := os.getenv('USER')
	info.user = if user != '' { user } else { 'user' }
	uptime_fields := read_trim('/proc/uptime').fields()
	if uptime_fields.len > 0 {
		info.uptime_sec = uptime_fields[0].f64()
	}
	comms := ancestor_comms()
	info.shell = detect_shell(comms)
	info.de = detect_de(comms)
	info.wm = detect_wm(comms, info.de_without_suffix())
	info.terminal = detect_terminal(comms)
	info.packages = count_packages()
	info.resolutions = read_resolutions()
	cpu_model, cpu_cores := parse_cpuinfo(os.read_file('/proc/cpuinfo') or { '' })
	info.cpu_model = cpu_model
	info.cpu_cores = cpu_cores
	info.gpus = read_gpus()
	meminfo := os.read_file('/proc/meminfo') or { '' }
	info.mem_total = parse_meminfo_kb(meminfo, 'MemTotal')
	mem_avail := parse_meminfo_kb(meminfo, 'MemAvailable')
	if mem_avail <= info.mem_total {
		info.mem_used = info.mem_total - mem_avail
	}
	info.swap_total = parse_meminfo_kb(meminfo, 'SwapTotal')
	swap_free := parse_meminfo_kb(meminfo, 'SwapFree')
	if swap_free <= info.swap_total {
		info.swap_used = info.swap_total - swap_free
	}
	info.disks = read_disks()
	has_battery, battery_pct, battery_status := read_battery()
	info.has_battery = has_battery
	info.battery_pct = battery_pct
	info.battery_status = battery_status
	info.local_ips = parse_local_ips(os.read_file('/proc/net/fib_trie') or { '' })
	return info
}

fn (info &FetchInfo) de_without_suffix() string {
	idx := info.de.index(' (') or { -1 }
	if idx >= 0 {
		return info.de[..idx]
	}
	return info.de
}
