module image

import encoding.base64
import os
import stbi

enum DisplayProtocol {
	none
	kitty
	iterm2
}

fn detect_protocol_from(env map[string]string) DisplayProtocol {
	term_name := env['TERM'] or { '' }
	if term_name.contains('kitty') {
		return .kitty
	}
	if (env['WEZTERM_PANE'] or { '' }) != '' {
		return .kitty
	}
	if (env['KONSOLE_VERSION'] or { '' }) != '' {
		return .kitty
	}
	if (env['ITERM_SESSION_ID'] or { '' }) != '' {
		return .iterm2
	}
	program := env['TERM_PROGRAM'] or { '' }
	match program {
		'ghostty' { return .kitty }
		'WezTerm' { return .kitty }
		'iTerm.app' { return .iterm2 }
		'vscode' { return .iterm2 }
		else { return .none }
	}
}

fn current_env(keys []string) map[string]string {
	mut env := map[string]string{}
	for key in keys {
		env[key] = os.getenv(key)
	}
	return env
}

fn detect_protocol() DisplayProtocol {
	keys := ['TERM', 'WEZTERM_PANE', 'KONSOLE_VERSION', 'ITERM_SESSION_ID', 'TERM_PROGRAM']
	return detect_protocol_from(current_env(keys))
}

fn image_rows(display_cols int, img_w int, img_h int, term_rows int) int {
	if img_w <= 0 || img_h <= 0 || display_cols <= 0 {
		return 1
	}
	// Terminal cells are about twice as tall as wide, hence the halving.
	mut rows := int(f64(display_cols) * f64(img_h) / f64(img_w) / 2.0 + 0.5)
	if rows < 1 {
		rows = 1
	}
	max_rows := term_rows - 6
	if max_rows >= 1 && rows > max_rows {
		rows = max_rows
	}
	return rows
}

fn kitty_escape(png []u8, cols int, rows int) string {
	if png.len == 0 || cols <= 0 || rows <= 0 {
		return ''
	}
	payload := base64.encode(png)
	chunk_size := 4096
	mut out := ''
	mut offset := 0
	mut first := true
	for {
		remaining := payload.len - offset
		end := if remaining <= chunk_size { payload.len } else { offset + chunk_size }
		chunk := payload[offset..end]
		is_last := end >= payload.len
		if first {
			params := 'f=100,t=d,a=T,c=${cols},r=${rows}'
			if is_last {
				out += '\x1b_G${params},m=0;${chunk}\x1b\\'
			} else {
				out += '\x1b_G${params},m=1;${chunk}\x1b\\'
			}
		} else if is_last {
			out += '\x1b_Gm=0;${chunk}\x1b\\'
		} else {
			out += '\x1b_Gm=1;${chunk}\x1b\\'
		}
		if is_last {
			break
		}
		offset = end
		first = false
	}
	return out
}

fn iterm2_escape(data []u8, cols int) string {
	if data.len == 0 || cols <= 0 {
		return ''
	}
	return '\x1b]1337;File=name=image;size=${data.len};width=${cols}:${base64.encode(data)}\x07'
}

fn is_png(data []u8) bool {
	return data.len >= 4 && data[0] == 0x89 && data[1] == 0x50 && data[2] == 0x4e
		&& data[3] == 0x47
}

fn ensure_png(data []u8) ![]u8 {
	if is_png(data) {
		return data
	}
	img := stbi.load_from_memory(data.data, data.len, stbi.LoadParams{})!
	tmp_path := '${os.temp_dir()}/a_image_convert_${os.getpid()}.png'
	stbi.stbi_write_png(tmp_path, img.width, img.height, 4, img.data, img.width * 4)!
	png := os.read_bytes(tmp_path)!
	os.rm(tmp_path) or {}
	img.free()
	return png
}

fn image_dimensions(data []u8) !(int, int) {
	info := stbi.info_from_memory(data.data, data.len)!
	return info.width, info.height
}

fn display_cols_for(term_cols int, requested int) int {
	cols := if requested > 0 { requested } else { term_cols - 2 }
	if cols > 72 {
		return 72
	}
	if cols < 10 {
		return 10
	}
	return cols
}
