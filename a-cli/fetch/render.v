module fetch

import os
import strings

struct FetchField {
	label string
	value string
}

fn pad_right_fetch(s string, width int) string {
	gap := width - s.runes().len
	if gap <= 0 {
		return s
	}
	return s + strings.repeat(` `, gap)
}

fn pad2_fetch(value u64) string {
	if value < 10 {
		return '0${value}'
	}
	return '${value}'
}

fn paint(text string, code string, enabled bool) string {
	if !enabled || code == '' {
		return text
	}
	return code + text + '\x1b[0m'
}

fn format_uptime_fetch(seconds f64) string {
	mut total := int(seconds)
	if total < 0 {
		total = 0
	}
	days := total / 86400
	hours := (total % 86400) / 3600
	mins := (total % 3600) / 60
	if days > 0 {
		return '${days}d ${hours}h ${mins}m'
	}
	if hours > 0 {
		return '${hours}h ${mins}m'
	}
	return '${mins}m'
}

fn format_gib(bytes u64) string {
	hundredths := (bytes * 100 + 536870912) / 1073741824
	return '${hundredths / 100}.${pad2_fetch(hundredths % 100)} GiB'
}

fn format_pct_tenths(part u64, total u64) string {
	if total == 0 {
		return '0.0%'
	}
	tenths := part * 1000 / total
	return '${tenths / 10}.${tenths % 10}%'
}

fn distro_color(id string) string {
	return match id {
		'arch', 'artix', 'manjaro', 'endeavouros', 'garuda', 'cachyos' { '\x1b[1;36m' }
		'ubuntu' { '\x1b[1;33m' }
		'debian', 'raspbian' { '\x1b[1;31m' }
		'fedora' { '\x1b[1;34m' }
		'nixos' { '\x1b[1;34m' }
		'alpine' { '\x1b[1;36m' }
		'void' { '\x1b[1;32m' }
		'linuxmint' { '\x1b[1;32m' }
		'pop' { '\x1b[1;34m' }
		'opensuse', 'opensuse-leap', 'opensuse-tumbleweed' { '\x1b[1;32m' }
		else { '\x1b[1;35m' }
	}
}

fn generic_logo() []string {
	return [
		' █████╗ ',
		'██╔══██╗',
		'███████║',
		'██╔══██║',
		'██║  ██║',
		'╚═╝  ╚═╝',
	]
}

fn logo_for(requested string, os_id string) ([]string, string) {
	mut id := os_id.to_lower()
	if requested != 'auto' && requested != '' {
		id = requested.to_lower()
	}
	color := distro_color(id)
	if requested == 'none' {
		return []string{}, color
	}
	if id.contains('arch') || id == 'cachyos' || id == 'endeavouros' || id == 'garuda'
		|| id == 'artix' {
		return [
			'      /\\      ',
			'     /  \\     ',
			'    / /\\ \\    ',
			'   / ____ \\   ',
			'  /_/\\___/_\\  ',
		], color
	}
	match id {
		'ubuntu' {
			return [
				'     .-~~~-.     ',
				'  .-~       ~-.  ',
				' /    .-~~~-.   \\ ',
				'|    /       \\   |',
				"\\    '--..--'   / ",
				" '-.__  __.-'  ",
				'     ~~~~        ',
			], color
		}
		'alpine' {
			return [
				'    /\\    ',
				'   /  \\   ',
				'  / /\\ \\  ',
				' / /  \\ \\ ',
				'/_/    \\_\\',
			], color
		}
		'nixos' {
			return [
				'\\  |  /',
				' \\ | / ',
				'--  *  --',
				' / | \\ ',
				'/  |  \\',
			], color
		}
		'void' {
			return [
				'\\   /',
				' \\ / ',
				'  |  ',
				'  |  ',
				' \\_/ ',
			], color
		}
		'manjaro' {
			return [
				'██   ██',
				'███████',
				'██ █ ██',
				'██   ██',
			], color
		}
		'linuxmint' {
			return [
				'   ___   ',
				'  /   \\  ',
				' /  ___  \\',
				' \\  \\_/  /',
				'  \\_____/',
			], color
		}
		'debian', 'raspbian' {
			return [
				'   _____  ',
				'  /  _  \\ ',
				' /  / \\  \\',
				'|  |  |  |',
				' \\  \\_/  /',
				'  \\_____/',
			], color
		}
		'fedora' {
			return [
				'   ______',
				'  / ____/',
				' / /____ ',
				'/_______/',
				'\\_______\\',
			], color
		}
		'pop' {
			return [
				'    .-~~~-.    ',
				'   /       \\   ',
				'  |   .-~   |  ',
				'  \\  /     \\ / ',
				'   \\/  .-~     ',
				'      ~~~      ',
			], color
		}
		'opensuse', 'opensuse-leap', 'opensuse-tumbleweed' {
			return [
				'   ____   ',
				'  /    \\  ',
				' |  /\\/| |',
				'  \\____/  ',
			], color
		}
		'gentoo' {
			return [
				' ██████╗ ',
				'██╔════╝ ',
				'██║  ███╗',
				'╚═██████╔╝',
				' ╚═════╝ ',
			], color
		}
		else {
			return generic_logo(), '\x1b[1;35m'
		}
	}
}

fn build_fields(info FetchInfo) []FetchField {
	mut fields := []FetchField{}
	os_value := info.os_name
	if os_value == '' {
		fields << FetchField{
			label: 'OS'
			value: 'Linux'
		}
	} else {
		value := if info.arch != '' && !os_value.contains(info.arch) {
			'${os_value} ${info.arch}'
		} else {
			os_value
		}
		fields << FetchField{
			label: 'OS'
			value: value
		}
	}
	if info.host != '' {
		fields << FetchField{
			label: 'Host'
			value: info.host
		}
	}
	if info.kernel != '' {
		fields << FetchField{
			label: 'Kernel'
			value: info.kernel
		}
	}
	fields << FetchField{
		label: 'Uptime'
		value: format_uptime_fetch(info.uptime_sec)
	}
	if info.packages.len > 0 {
		mut parts := []string{}
		for pkg in info.packages {
			parts << '${pkg.count} (${pkg.manager})'
		}
		fields << FetchField{
			label: 'Packages'
			value: parts.join(', ')
		}
	}
	if info.shell != '' {
		fields << FetchField{
			label: 'Shell'
			value: info.shell
		}
	}
	if info.resolutions.len > 0 {
		fields << FetchField{
			label: 'Resolution'
			value: info.resolutions.join(', ')
		}
	}
	if info.de != '' {
		fields << FetchField{
			label: 'DE'
			value: info.de
		}
	}
	if info.wm != '' {
		fields << FetchField{
			label: 'WM'
			value: info.wm
		}
	}
	if info.terminal != '' {
		fields << FetchField{
			label: 'Terminal'
			value: info.terminal
		}
	}
	if info.cpu_model != '' || info.cpu_cores > 0 {
		value := if info.cpu_model != '' && info.cpu_cores > 0 {
			'${info.cpu_model} (${info.cpu_cores})'
		} else if info.cpu_model != '' {
			info.cpu_model
		} else {
			'${info.cpu_cores} cores'
		}
		fields << FetchField{
			label: 'CPU'
			value: value
		}
	}
	for i, gpu in info.gpus {
		fields << FetchField{
			label: if i == 0 { 'GPU' } else { '' }
			value: gpu
		}
	}
	if info.mem_total > 0 {
		fields << FetchField{
			label: 'Memory'
			value: '${format_gib(info.mem_used)} / ${format_gib(info.mem_total)}'
		}
	}
	if info.swap_total > 0 {
		fields << FetchField{
			label: 'Swap'
			value: '${format_gib(info.swap_used)} / ${format_gib(info.swap_total)}'
		}
	}
	for i, disk in info.disks {
		fields << FetchField{
			label: if i == 0 { 'Disk' } else { '' }
			value: '${disk.mount} (${disk.fstype}): ${format_gib(disk.used)} / ${format_gib(disk.total)} (${format_pct_tenths(disk.used, disk.total)})'
		}
	}
	if info.has_battery {
		value := if info.battery_status != '' {
			'${info.battery_pct}% [${info.battery_status}]'
		} else {
			'${info.battery_pct}%'
		}
		fields << FetchField{
			label: 'Battery'
			value: value
		}
	}
	if info.local_ips.len > 0 {
		fields << FetchField{
			label: 'Local IP'
			value: info.local_ips.join(', ')
		}
	}
	return fields
}

fn render_fetch(info FetchInfo, opts FetchOptions) string {
	logo_lines, color_code := logo_for(opts.logo, info.os_id)
	fields := build_fields(info)
	color_enabled := !opts.no_color && os.is_atty(1) != 0 && os.getenv('NO_COLOR') == ''
		&& os.getenv('TERM') != 'dumb'
	mut logo_w := 0
	for line in logo_lines {
		if line.runes().len > logo_w {
			logo_w = line.runes().len
		}
	}
	mut label_w := 0
	for f in fields {
		if f.label.runes().len > label_w {
			label_w = f.label.runes().len
		}
	}
	title := '${info.user}@${info.hostname}'
	mut out_lines := []string{}
	out_lines << paint(title, color_code, color_enabled)
	out_lines << strings.repeat(`-`, title.runes().len)
	row_count := if logo_lines.len > fields.len { logo_lines.len } else { fields.len }
	for i in 0 .. row_count {
		mut line := ''
		if logo_w > 0 {
			logo_text := if i < logo_lines.len {
				pad_right_fetch(logo_lines[i], logo_w)
			} else {
				strings.repeat(` `, logo_w)
			}
			line += paint(logo_text, color_code, color_enabled) + '   '
		}
		if i < fields.len {
			f := fields[i]
			if f.label != '' {
				line += paint(pad_right_fetch(f.label, label_w) + ': ', color_code,
					color_enabled)
			} else {
				line += strings.repeat(` `, label_w + 2)
			}
			line += f.value
		}
		out_lines << line.trim_right(' ')
	}
	return out_lines.join('\n') + '\n'
}
