module top

import strings

const top_col_pid = 7
const top_col_user = 16
const top_col_cpu = 6
const top_col_mem = 6
const top_col_res = 8
const top_col_time = 11
const top_col_state = 2
const top_col_gap = 1

fn format_rate(bytes_per_sec f64) string {
	if bytes_per_sec < 0 {
		return '0B/s'
	}
	return format_bytes(u64(bytes_per_sec)) + '/s'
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
