module image

import os
import stbi

fn copy_pixels(img &stbi.Image) []u8 {
	n := img.width * img.height * img.nr_channels
	mut buf := []u8{len: n}
	if n > 0 {
		unsafe {
			C.memcpy(buf.data, img.data, n)
		}
	}
	return buf
}

fn half_block_rows(w int, h int, cols int, term_rows int) int {
	if w <= 0 || h <= 0 || cols <= 0 {
		return 0
	}
	mut px_rows := int(f64(cols) * f64(h) / f64(w) + 0.5)
	if px_rows < 2 {
		px_rows = 2
	}
	max_px := (term_rows - 6) * 2
	if max_px >= 2 && px_rows > max_px {
		px_rows = max_px
	}
	return (px_rows + 1) / 2
}

// half_blocks_from_pixels renders RGBA pixels as half-block cells.
// One character cell shows two vertical pixels: foreground is the top
// pixel and background is the bottom pixel, drawn with the upper block.
fn half_blocks_from_pixels(pixels []u8, w int, h int, cols int, term_rows int) string {
	if w <= 0 || h <= 0 || cols <= 0 || pixels.len < w * h * 4 {
		return ''
	}
	rows := half_block_rows(w, h, cols, term_rows)
	if rows <= 0 {
		return ''
	}
	mut out := ''
	for row in 0 .. rows {
		mut prev_fg := -1
		mut prev_bg := -1
		for x in 0 .. cols {
			sx := x * w / cols
			top_y := (row * 2 * h) / (rows * 2)
			mut bot_y := ((row * 2 + 1) * h) / (rows * 2)
			if bot_y >= h {
				bot_y = h - 1
			}
			top_idx := (top_y * w + sx) * 4
			bot_idx := (bot_y * w + sx) * 4
			fg := int(pixels[top_idx]) << 16 | int(pixels[top_idx + 1]) << 8 |
				int(pixels[top_idx + 2])
			bg := int(pixels[bot_idx]) << 16 | int(pixels[bot_idx + 1]) << 8 |
				int(pixels[bot_idx + 2])
			if fg != prev_fg {
				out += '\x1b[38;2;${pixels[top_idx]};${pixels[top_idx + 1]};${pixels[top_idx + 2]}m'
				prev_fg = fg
			}
			if bg != prev_bg {
				out += '\x1b[48;2;${pixels[bot_idx]};${pixels[bot_idx + 1]};${pixels[bot_idx + 2]}m'
				prev_bg = bg
			}
			out += '▀'
		}
		out += '\x1b[0m\n'
	}
	return out
}

fn half_block_render(data []u8, cols int, term_rows int) !string {
	img := stbi.load_from_memory(data.data, data.len, stbi.LoadParams{})!
	mut pixels := copy_pixels(img)
	mut w := img.width
	mut h := img.height
	rows := half_block_rows(w, h, cols, term_rows)
	target_h := rows * 2
	if w != cols || h != target_h {
		resized := stbi.resize_uint8(img, cols, target_h)!
		pixels = copy_pixels(resized)
		w = cols
		h = target_h
		resized.free()
	}
	img.free()
	return half_blocks_from_pixels(pixels, w, h, cols, term_rows)
}

fn stdout_is_tty() bool {
	return os.is_atty(1) != 0
}
