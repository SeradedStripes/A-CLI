module coolvideo

import os

const rickroll_url = 'https://www.youtube.com/watch?v=dQw4w9WgXcQ'

// cmd_coolvideo runs the coolvideo command.
pub fn cmd_coolvideo(args []string) ! {
	mut open_only := false
	for arg in args {
		if arg == '-h' || arg == '--help' || arg == '-help' || arg == 'help' {
			print_coolvideo_help()
			return
		}
		if arg == '--open' {
			open_only = true
			continue
		}
		return error('unknown option `${arg}`.')
	}
	if open_only {
		os.execvp('xdg-open', [rickroll_url]) or {
			println(rickroll_url)
			return
		}
		return
	}
	if os.exists('/usr/bin/mpv') || os.exists('/usr/local/bin/mpv') || os.find_abs_path_of_executable('mpv') or { '' } != '' {
		mut vo := 'tct'
		if os.getenv('KITTY_WINDOW_ID') != '' {
			vo = 'kitty'
		}
		println('Playing in terminal (mpv, vo=${vo})... press q to quit (needs yt-dlp for YouTube).')
		code := os.system('mpv --vo=${vo} "${rickroll_url}"')
		if code != 0 {
			println('mpv exited with code ${code}. Try: a coolvideo --open')
		}
		return
	}
	println(rickroll_url)
	println('Install mpv (and yt-dlp for YouTube) for in-terminal playback, or use --open.')
}

// print_coolvideo_help prints the coolvideo manual.
pub fn print_coolvideo_help() {
	println('a coolvideo - Play a cool video.')
	println('')
	println('Usage: a coolvideo [--open]')
	println('')
	println('Tries in-terminal playback via mpv (needs yt-dlp for YouTube).')
	println('If it does nothing/fails, use --open to open in a browser.')
	println('')
	println('Examples:')
	println('  a coolvideo        Play in terminal (if mpv+yt-dlp installed).')
	println('  a coolvideo --open Open in your browser.')
}
