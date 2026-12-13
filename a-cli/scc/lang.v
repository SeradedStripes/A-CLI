module scc

struct LangDef {
	name          string
	extensions    []string
	filenames     []string
	shebangs      []string
	line_comments []string
	blocks        [][2]string
	delims        string
	raw_delims    string
	keywords      []string
}

fn all_languages() []LangDef {
	return [
		LangDef{
			name:          'V'
			extensions:    ['v', 'vv', 'vsh']
			line_comments: ['//']
			blocks:        [['/*', '*/']]
			delims:        '"`'
			raw_delims:    '`'
			keywords:      ['if', 'for', 'match']
		},
	]
}

fn extension_of(base string) string {
	idx := base.last_index('.') or { return '' }
	if idx <= 0 {
		return ''
	}
	return base[idx + 1..]
}

fn base_name(path string) string {
	idx := path.last_index('/') or { return path }
	return path[idx + 1..]
}

fn shebang_interpreter(first_line string) string {
	if !first_line.starts_with('#!') {
		return ''
	}
	fields := first_line[2..].trim_space().fields()
	if fields.len == 0 {
		return ''
	}
	mut interp := fields[0]
	if interp.ends_with('/env') || interp == 'env' {
		mut idx := 1
		for idx < fields.len && (fields[idx].starts_with('-') || fields[idx].contains('=')) {
			idx++
		}
		if idx >= fields.len {
			return ''
		}
		interp = fields[idx]
	}
	base := base_name(interp)
	mut cleaned := base.to_lower()
	mut end := cleaned.len
	for end > 0 {
		c := cleaned[end - 1]
		if c.is_digit() || c == 46 {
			end--
		} else {
			break
		}
	}
	cleaned = cleaned[..end]
	return cleaned
}

fn find_language(langs []LangDef, path string, first_line string) ?LangDef {
	base := base_name(path)
	for lang in langs {
		if base in lang.filenames {
			return lang
		}
	}
	ext := extension_of(base)
	if ext != '' {
		for lang in langs {
			if ext in lang.extensions {
				return lang
			}
		}
		lower := ext.to_lower()
		for lang in langs {
			if lower in lang.extensions {
				return lang
			}
		}
	}
	interp := shebang_interpreter(first_line)
	if interp != '' {
		for lang in langs {
			if interp in lang.shebangs {
				return lang
			}
		}
	}
	return none
}
