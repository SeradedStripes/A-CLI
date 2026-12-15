module image

import os
import term
import time

struct ImageOptions {
mut:
	help         bool
	subject      string
	width        int
	download_dir string
	open         bool
	no_display   bool
}

// cmd_image runs the image command.
pub fn cmd_image(args []string) ! {
	opts := parse_image_options(args)!
	if opts.help {
		print_image_help()
		return
	}
	subject := resolve_subject(opts.subject)
	result := fetch_image_url(subject)!
	data := download_image(result.url)!

	mut saved_path := ''
	protocol := if opts.no_display { DisplayProtocol.none } else { detect_protocol() }
	use_blocks := protocol == .none && !opts.no_display && stdout_is_tty()
	needs_save := opts.download_dir != '' || opts.open || opts.no_display
	if needs_save || (protocol == .none && !use_blocks) {
		dir := if opts.download_dir != '' { opts.download_dir } else { os.temp_dir() }
		os.mkdir_all(dir)!
		ext := extension_for(result.url, data)
		saved_path = '${dir}/${subject}_${time.now().unix()}.${ext}'
		os.write_bytes(saved_path, data)!
	}

	mut displayed := false
	if protocol == .kitty {
		term_cols, term_rows := term.get_terminal_size()
		cols := display_cols_for(term_cols, opts.width)
		img_w, img_h := image_dimensions(data)!
		rows := image_rows(cols, img_w, img_h, term_rows)
		png := ensure_png(data)!
		print(kitty_escape(png, cols, rows))
		for _ in 0 .. rows {
			println('')
		}
		displayed = true
	} else if protocol == .iterm2 {
		term_cols, term_rows := term.get_terminal_size()
		cols := display_cols_for(term_cols, opts.width)
		img_w, img_h := image_dimensions(data)!
		rows := image_rows(cols, img_w, img_h, term_rows)
		print(iterm2_escape(data, cols))
		for _ in 0 .. rows {
			println('')
		}
		displayed = true
	} else if use_blocks {
		term_cols, term_rows := term.get_terminal_size()
		cols := display_cols_for(term_cols, opts.width)
		print(half_block_render(data, cols, term_rows)!)
		displayed = true
	}

	if displayed {
		println('')
	}
	if saved_path != '' {
		println('Saved to ${saved_path}')
	}
	println('Source (${result.source}): ${result.url}')
	if result.credit != '' {
		println(result.credit)
	}
	if opts.open && saved_path != '' {
		os.exec(['xdg-open', saved_path])
	}
	return
}

fn parse_image_options(args []string) !ImageOptions {
	mut expanded := []string{}
	for arg in args {
		if arg.starts_with('--') && arg.contains('=') {
			eq := arg.index('=') or { 0 }
			expanded << arg[..eq]
			expanded << arg[eq + 1..]
		} else {
			expanded << arg
		}
	}
	mut opts := ImageOptions{}
	mut i := 0
	mut seen_of := false
	for i < expanded.len {
		arg := expanded[i]
		if arg == 'of' && opts.subject == '' && !seen_of {
			seen_of = true
			i++
			continue
		}
		match arg {
			'-h', '--help', '-help', 'help' {
				opts.help = true
				return opts
			}
			'--width' {
				i++
				if i >= expanded.len {
					return error('missing value for --width.')
				}
				width := expanded[i].int()
				if width <= 0 {
					return error('invalid value for --width: `${expanded[i]}`.')
				}
				opts.width = width
			}
			'--download' {
				i++
				if i < expanded.len && !expanded[i].starts_with('-') {
					opts.download_dir = expanded[i]
				} else {
					opts.download_dir = 'pictures'
				}
			}
			'--open' {
				opts.open = true
			}
			'--no-display' {
				opts.no_display = true
			}
			else {
				if arg.starts_with('-') {
					return error('unknown option `${arg}`.')
				}
				if opts.subject != '' {
					return error('unexpected argument `${arg}`.')
				}
				opts.subject = normalize_subject(arg)!
			}
		}
		i++
	}
	if opts.help {
		return opts
	}
	if opts.subject == '' {
		return error('missing subject. Usage: a image of <subject>.')
	}
	if opts.download_dir == 'pictures' {
		home := os.getenv('HOME')
		if home != '' {
			opts.download_dir = '${home}/Pictures/a-cli'
		} else {
			opts.download_dir = os.temp_dir()
		}
	}
	return opts
}

// print_image_help prints the image manual from a help image and a image --help.
pub fn print_image_help() {
	println('a image - Show a random image from a public API.')
	println('')
	println('Usage: a image of <subject> [options]')
	println('')
	println('Subjects:')
	println('  anything   A random subject from all supported subjects.')
	println('  cat        Real cat photos from TheCatAPI.')
	println('  dog        Real dog photos from Dog CEO.')
	println('  kitty      Anime cat images from nekos.best.')
	println('  catgirl    Anime catgirl images from Nekosia.')
	println('  catboy     Anime catboy images from Nekosia.')
	println('  femboy     Anime femboy images from nekos.life.')
	println('  tomboy     Anime tomboy images from nekos.life.')
	println('')
	println('Options:')
	println('  --width <cols>     Display width in terminal cells.')
	println('  --download [dir]   Also save the image to a directory.')
	println('  --open             Open the saved image in the default viewer.')
	println('  --no-display       Download only. Print the saved path and source.')
	println('  -h, --help         Show this help.')
	println('')
	println('Notes:')
	println('  Inline display uses the Kitty graphics protocol or the')
	println('  iTerm2 inline image protocol when the terminal supports it.')
	println('  Terminals without a graphics protocol get a half-block rendering.')
	println('  Piped output saves a temp file instead.')
	println('  Sources are tried in order until one returns an image.')
	println('  Ratings are forced to safe where the API supports it.')
	println('')
	println('Examples:')
	println('  a image of cat')
	println('  a image of anything')
	println('  a image of dog --download')
	println('  a image of catgirl --width 40')
}
