module scc

struct FileCount {
	path       string
	language   string
	lines      u64
	code       u64
	comments   u64
	blanks     u64
	complexity u64
}

enum LexState {
	normal
	line_comment
	block_comment
	string
}

fn has_prefix_at(data []u8, i int, token string) bool {
	if token == '' || i + token.len > data.len {
		return false
	}
	for j in 0 .. token.len {
		if data[i + j] != token[j] {
			return false
		}
	}
	return true
}

fn is_ident_start(c u8) bool {
	return (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 95 || c >= 128
}

fn is_ident_char(c u8) bool {
	return is_ident_start(c) || (c >= 48 && c <= 57)
}

fn is_space_byte(c u8) bool {
	return c == 32 || c == 9 || c == 13
}

// count_content classifies every line as code, comment, or blank.
fn count_content(content string, lang LangDef) (u64, u64, u64, u64, u64) {
	data := content.bytes()
	mut lines := u64(0)
	mut code := u64(0)
	mut comments := u64(0)
	mut blanks := u64(0)
	mut complexity := u64(0)
	mut state := LexState.normal
	mut block_end := ''
	mut str_delim := u8(0)
	mut has_code := false
	mut has_comment := false
	mut i := 0
	for i < data.len {
		c := data[i]
		if state == .string && c == 92 && c_is_escape_delim(str_delim, lang) {
			has_code = true
			i += 2
			if i > data.len {
				i = data.len
			}
			continue
		}
		if c == 10 {
			lines++
			if has_code {
				code++
			} else if has_comment {
				comments++
			} else {
				blanks++
			}
			has_code = false
			has_comment = false
			if state == .line_comment {
				state = .normal
			}
			i++
			continue
		}
		match state {
			.normal {
				if c == 38 && i + 1 < data.len && data[i + 1] == 38 {
					complexity++
					has_code = true
					i += 2
					continue
				}
				if c == 124 && i + 1 < data.len && data[i + 1] == 124 {
					complexity++
					has_code = true
					i += 2
					continue
				}
				mut matched := false
				for pair in lang.blocks {
					if has_prefix_at(data, i, pair[0]) && block_start_ok(data, i, pair[0]) {
						block_end = pair[1]
						state = .block_comment
						has_comment = true
						i += pair[0].len
						matched = true
						break
					}
				}
				if matched {
					continue
				}
				for token in lang.line_comments {
					if has_prefix_at(data, i, token) {
						state = .line_comment
						has_comment = true
						i += token.len
						matched = true
						break
					}
				}
				if matched {
					continue
				}
				if byte_in(c, lang.delims) {
					state = .string
					str_delim = c
					has_code = true
					i++
					continue
				}
				if is_ident_start(c) {
					mut j := i
					for j < data.len && is_ident_char(data[j]) {
						j++
					}
					word := data[i..j].bytestr()
					if word in lang.keywords {
						complexity++
					}
					has_code = true
					i = j
					continue
				}
				if !is_space_byte(c) {
					has_code = true
				}
				i++
			}
			.line_comment {
				has_comment = true
				i++
			}
			.block_comment {
				has_comment = true
				if has_prefix_at(data, i, block_end) {
					state = .normal
					i += block_end.len
				} else {
					i++
				}
			}
			.string {
				has_code = true
				if c == str_delim {
					state = .normal
				}
				i++
			}
		}
	}
	if has_code || has_comment {
		lines++
		if has_code {
			code++
		} else {
			comments++
		}
	}
	return lines, code, comments, blanks, complexity
}

fn c_is_escape_delim(delim u8, lang LangDef) bool {
	return !byte_in(delim, lang.raw_delims)
}

fn byte_in(c u8, s string) bool {
	for b in s.bytes() {
		if b == c {
			return true
		}
	}
	return false
}

// Pod-style blocks such as =begin must start at the beginning of a line.
fn block_start_ok(data []u8, i int, token string) bool {
	if token == '' || token[0] != 61 {
		return true
	}
	return i == 0 || data[i - 1] == 10
}

fn is_binary(data []u8) bool {
	limit := if data.len < 8000 { data.len } else { 8000 }
	for i in 0 .. limit {
		if data[i] == 0 {
			return true
		}
	}
	return false
}

fn first_line_of(content string) string {
	idx := content.index('\n') or { return content }
	return content[..idx]
}
