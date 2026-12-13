module scc

import arrays
import math
import strings

struct LangTotal {
mut:
	name       string
	files      u64
	lines      u64
	code       u64
	comments   u64
	blanks     u64
	complexity u64
}

struct SccOptions {
mut:
	help         bool
	by_file      bool
	format       string = 'tabular'
	sort_key     string = 'code'
	sort_set     bool
	asc          bool
	paths        []string
	exclude_dirs []string
	exclude_exts []string
	include_exts []string
	no_ignore    bool
	hidden       bool
	no_cocomo    bool
}

fn add_commas(value u64) string {
	s := '${value}'
	if s.len <= 3 {
		return s
	}
	mut out := ''
	for i := 0; i < s.len; i++ {
		if i > 0 && (s.len - i) % 3 == 0 {
			out += ','
		}
		out += s[i].ascii_str()
	}
	return out
}

fn one_decimal(value f64) string {
	v := if value < 0 { 0.0 } else { value }
	tenths := int(v * 10.0 + 0.5)
	return '${tenths / 10}.${tenths % 10}'
}

fn pad_left_s(s string, width int) string {
	if s.runes().len >= width {
		return s
	}
	return strings.repeat(` `, width - s.runes().len) + s
}

fn pad_right_s(s string, width int) string {
	if s.runes().len >= width {
		return s
	}
	return s + strings.repeat(` `, width - s.runes().len)
}

fn aggregate(results []FileCount, sort_key string, asc bool) []LangTotal {
	mut totals := []LangTotal{}
	mut index_of := map[string]int{}
	for r in results {
		if r.language in index_of {
			i := index_of[r.language]
			totals[i].files++
			totals[i].lines += r.lines
			totals[i].code += r.code
			totals[i].comments += r.comments
			totals[i].blanks += r.blanks
			totals[i].complexity += r.complexity
		} else {
			index_of[r.language] = totals.len
			totals << LangTotal{
				name:       r.language
				files:      1
				lines:      r.lines
				code:       r.code
				comments:   r.comments
				blanks:     r.blanks
				complexity: r.complexity
			}
		}
	}
	// Pre-sort by name so equal keys keep name order through the stable sort.
	totals.sort(a.name < b.name)
	match sort_key {
		'name' {
			if asc {
				totals.sort(a.name < b.name)
			} else {
				totals.sort(a.name > b.name)
			}
		}
		'files' {
			if asc {
				arrays.stable_sort(mut totals, fn (a LangTotal, b LangTotal) bool {
					return a.files < b.files
				})
			} else {
				arrays.stable_sort(mut totals, fn (a LangTotal, b LangTotal) bool {
					return a.files > b.files
				})
			}
		}
		'lines' {
			if asc {
				arrays.stable_sort(mut totals, fn (a LangTotal, b LangTotal) bool {
					return a.lines < b.lines
				})
			} else {
				arrays.stable_sort(mut totals, fn (a LangTotal, b LangTotal) bool {
					return a.lines > b.lines
				})
			}
		}
		'comments' {
			if asc {
				arrays.stable_sort(mut totals, fn (a LangTotal, b LangTotal) bool {
					return a.comments < b.comments
				})
			} else {
				arrays.stable_sort(mut totals, fn (a LangTotal, b LangTotal) bool {
					return a.comments > b.comments
				})
			}
		}
		'blanks' {
			if asc {
				arrays.stable_sort(mut totals, fn (a LangTotal, b LangTotal) bool {
					return a.blanks < b.blanks
				})
			} else {
				arrays.stable_sort(mut totals, fn (a LangTotal, b LangTotal) bool {
					return a.blanks > b.blanks
				})
			}
		}
		'complexity' {
			if asc {
				arrays.stable_sort(mut totals, fn (a LangTotal, b LangTotal) bool {
					return a.complexity < b.complexity
				})
			} else {
				arrays.stable_sort(mut totals, fn (a LangTotal, b LangTotal) bool {
					return a.complexity > b.complexity
				})
			}
		}
		else {
			if asc {
				arrays.stable_sort(mut totals, fn (a LangTotal, b LangTotal) bool {
					return a.code < b.code
				})
			} else {
				arrays.stable_sort(mut totals, fn (a LangTotal, b LangTotal) bool {
					return a.code > b.code
				})
			}
		}
	}
	return totals
}

fn grand_total(totals []LangTotal) LangTotal {
	mut t := LangTotal{
		name: 'Total'
	}
	for x in totals {
		t.files += x.files
		t.lines += x.lines
		t.code += x.code
		t.comments += x.comments
		t.blanks += x.blanks
		t.complexity += x.complexity
	}
	return t
}

fn sort_files(results []FileCount, opts SccOptions) []FileCount {
	mut out := []FileCount{}
	for r in results {
		out << r
	}
	out.sort(a.path < b.path)
	if !opts.sort_set {
		return out
	}
	match opts.sort_key {
		'name' {
			if !opts.asc {
				out.sort(a.path > b.path)
			}
		}
		'lines' {
			if opts.asc {
				arrays.stable_sort(mut out, fn (a FileCount, b FileCount) bool {
					return a.lines < b.lines
				})
			} else {
				arrays.stable_sort(mut out, fn (a FileCount, b FileCount) bool {
					return a.lines > b.lines
				})
			}
		}
		'comments' {
			if opts.asc {
				arrays.stable_sort(mut out, fn (a FileCount, b FileCount) bool {
					return a.comments < b.comments
				})
			} else {
				arrays.stable_sort(mut out, fn (a FileCount, b FileCount) bool {
					return a.comments > b.comments
				})
			}
		}
		'blanks' {
			if opts.asc {
				arrays.stable_sort(mut out, fn (a FileCount, b FileCount) bool {
					return a.blanks < b.blanks
				})
			} else {
				arrays.stable_sort(mut out, fn (a FileCount, b FileCount) bool {
					return a.blanks > b.blanks
				})
			}
		}
		'complexity' {
			if opts.asc {
				arrays.stable_sort(mut out, fn (a FileCount, b FileCount) bool {
					return a.complexity < b.complexity
				})
			} else {
				arrays.stable_sort(mut out, fn (a FileCount, b FileCount) bool {
					return a.complexity > b.complexity
				})
			}
		}
		else {
			if opts.asc {
				arrays.stable_sort(mut out, fn (a FileCount, b FileCount) bool {
					return a.code < b.code
				})
			} else {
				arrays.stable_sort(mut out, fn (a FileCount, b FileCount) bool {
					return a.code > b.code
				})
			}
		}
	}
	return out
}

fn format_tabular(totals []LangTotal, total LangTotal, opts SccOptions) string {
	headers := ['Language', 'Files', 'Lines', 'Code', 'Comments', 'Blanks', 'Complexity']
	mut rows := [][]string{}
	for t in totals {
		rows << [
			t.name,
			add_commas(t.files),
			add_commas(t.lines),
			add_commas(t.code),
			add_commas(t.comments),
			add_commas(t.blanks),
			add_commas(t.complexity),
		]
	}
	total_row := [
		'Total',
		add_commas(total.files),
		add_commas(total.lines),
		add_commas(total.code),
		add_commas(total.comments),
		add_commas(total.blanks),
		add_commas(total.complexity),
	]
	mut widths := []int{len: headers.len}
	for i, h in headers {
		widths[i] = h.runes().len
	}
	for row in rows {
		for i, cell in row {
			if cell.runes().len > widths[i] {
				widths[i] = cell.runes().len
			}
		}
	}
	for i, cell in total_row {
		if cell.runes().len > widths[i] {
			widths[i] = cell.runes().len
		}
	}
	render_row := fn (cells []string, w []int) string {
		mut parts := []string{}
		for i, cell in cells {
			if i == 0 {
				parts << pad_right_s(cell, w[i])
			} else {
				parts << pad_left_s(cell, w[i])
			}
		}
		return parts.join(' ')
	}
	mut out := render_row(headers, widths) + '\n'
	out += widths.map(fn (w int) string { return strings.repeat(`-`, w) }).join(' ') + '\n'
	for row in rows {
		out += render_row(row, widths) + '\n'
	}
	out += widths.map(fn (w int) string { return strings.repeat(`-`, w) }).join(' ') + '\n'
	out += render_row(total_row, widths) + '\n'
	if !opts.no_cocomo && total.code > 0 {
		out += cocomo_lines(total.code)
	}
	return out
}

fn cocomo_lines(code u64) string {
	kloc := f64(code) / 1000.0
	effort := 2.4 * math.pow(kloc, 1.05)
	cost := effort * 56286.0 / 12.0
	schedule := 2.5 * math.pow(effort, 0.38)
	mut people := 0.0
	if schedule > 0 {
		people = effort / schedule
	}
	mut out := '\n'
	out += 'Estimated cost to develop (average salary = $56,286/year): $${add_commas(u64(cost + 0.5))}\n'
	out += 'Estimated schedule effort: ${one_decimal(schedule)} months\n'
	out += 'Estimated people required: ${one_decimal(people)}\n'
	return out
}

fn format_by_file(results []FileCount, total LangTotal, opts SccOptions) string {
	sorted := sort_files(results, opts)
	headers := ['Filename', 'Lines', 'Code', 'Comments', 'Blanks', 'Complexity', 'Language']
	mut rows := [][]string{}
	for f in sorted {
		rows << [
			f.path,
			add_commas(f.lines),
			add_commas(f.code),
			add_commas(f.comments),
			add_commas(f.blanks),
			add_commas(f.complexity),
			f.language,
		]
	}
	total_row := [
		'Total',
		add_commas(total.lines),
		add_commas(total.code),
		add_commas(total.comments),
		add_commas(total.blanks),
		add_commas(total.complexity),
		'',
	]
	mut widths := []int{len: headers.len}
	for i, h in headers {
		widths[i] = h.runes().len
	}
	for row in rows {
		for i, cell in row {
			// Cap the filename column so one deep path cannot blow up the table.
			w := if i == 0 && cell.runes().len > 60 { 60 } else { cell.runes().len }
			if w > widths[i] {
				widths[i] = w
			}
		}
	}
	for i, cell in total_row {
		if cell.runes().len > widths[i] {
			widths[i] = cell.runes().len
		}
	}
	render_row := fn (cells []string, w []int, last int) string {
		mut parts := []string{}
		for i, cell in cells {
			text := if i == 0 && cell.runes().len > w[i] {
				cell.runes()[..w[i]].string()
			} else {
				cell
			}
			if i == 0 || i == last {
				parts << pad_right_s(text, w[i])
			} else {
				parts << pad_left_s(text, w[i])
			}
		}
		return parts.join(' ').trim_right(' ')
	}
	last_col := headers.len - 1
	mut out := render_row(headers, widths, last_col) + '\n'
	out += widths.map(fn (w int) string { return strings.repeat(`-`, w) }).join(' ') + '\n'
	for row in rows {
		out += render_row(row, widths, last_col) + '\n'
	}
	out += widths.map(fn (w int) string { return strings.repeat(`-`, w) }).join(' ') + '\n'
	out += render_row(total_row, widths, last_col) + '\n'
	if !opts.no_cocomo && total.code > 0 {
		out += cocomo_lines(total.code)
	}
	return out
}

fn format_csv(by_file bool, totals []LangTotal, results []FileCount, total LangTotal, opts SccOptions) string {
	mut out := ''
	if by_file {
		out += 'Filename,Lines,Code,Comments,Blanks,Complexity,Language\n'
		for f in sort_files(results, opts) {
			out += '${csv_escape(f.path)},${f.lines},${f.code},${f.comments},${f.blanks},${f.complexity},${csv_escape(f.language)}\n'
		}
		out += 'Total,${total.lines},${total.code},${total.comments},${total.blanks},${total.complexity},\n'
	} else {
		out += 'Language,Files,Lines,Code,Comments,Blanks,Complexity\n'
		for t in totals {
			out += '${csv_escape(t.name)},${t.files},${t.lines},${t.code},${t.comments},${t.blanks},${t.complexity}\n'
		}
		out += 'Total,${total.files},${total.lines},${total.code},${total.comments},${total.blanks},${total.complexity}\n'
	}
	return out
}

fn csv_escape(s string) string {
	if s.contains(',') || s.contains('"') || s.contains('\n') {
		return '"' + s.replace('"', '""') + '"'
	}
	return s
}

fn json_escape(s string) string {
	mut out := ''
	for r in s.runes() {
		code := int(r)
		if code == 34 {
			out += '\\"'
		} else if code == 92 {
			out += '\\\\'
		} else if code == 10 {
			out += '\\n'
		} else if code == 13 {
			out += '\\r'
		} else if code == 9 {
			out += '\\t'
		} else {
			out += r.str()
		}
	}
	return out
}

fn format_json(by_file bool, totals []LangTotal, results []FileCount, total LangTotal, opts SccOptions) string {
	mut out := '['
	if by_file {
		sorted := sort_files(results, opts)
		for i, f in sorted {
			if i > 0 {
				out += ','
			}
			out += '{"filename":"${json_escape(f.path)}","language":"${json_escape(f.language)}","lines":${f.lines},"code":${f.code},"comments":${f.comments},"blanks":${f.blanks},"complexity":${f.complexity}}'
		}
		if sorted.len > 0 {
			out += ','
		}
		out += '{"filename":"Total","language":"","lines":${total.lines},"code":${total.code},"comments":${total.comments},"blanks":${total.blanks},"complexity":${total.complexity}}'
	} else {
		for i, t in totals {
			if i > 0 {
				out += ','
			}
			out += '{"name":"${json_escape(t.name)}","files":${t.files},"lines":${t.lines},"code":${t.code},"comments":${t.comments},"blanks":${t.blanks},"complexity":${t.complexity}}'
		}
		if totals.len > 0 {
			out += ','
		}
		out += '{"name":"Total","files":${total.files},"lines":${total.lines},"code":${total.code},"comments":${total.comments},"blanks":${total.blanks},"complexity":${total.complexity}}'
	}
	out += ']\n'
	return out
}

fn format_report(results []FileCount, binaries int, opts SccOptions) string {
	totals := aggregate(results, opts.sort_key, opts.asc)
	total := grand_total(totals)
	mut out := ''
	match opts.format {
		'csv' {
			out = format_csv(opts.by_file, totals, results, total, opts)
		}
		'json' {
			out = format_json(opts.by_file, totals, results, total, opts)
		}
		else {
			if opts.by_file {
				out = format_by_file(results, total, opts)
			} else {
				out = format_tabular(totals, total, opts)
			}
		}
	}
	if binaries > 0 {
		if opts.format == 'tabular' {
			out += 'Binary files skipped: ${binaries}\n'
		} else {
			eprintln('Binary files skipped: ${binaries}')
		}
	}
	return out
}
