module du

import os

struct DuOptions {
mut:
	help bool
	path string
}

// cmd_du runs the du command.
pub fn cmd_du(args []string) ! {
	opts := parse_du_options(args)!
	if opts.help {
		print_du_help()
		return
	}
	mut path := opts.path
	if path == '' {
		path = os.getwd()
	}
	if !os.exists(path) {
		return error('path `${path}` does not exist.')
	}
	if !os.is_dir(path) {
		return error('path `${path}` is not a directory.')
	}
	run_du_app(path)!
}

fn parse_du_options(args []string) !DuOptions {
	mut opts := DuOptions{}
	for arg in args {
		match arg {
			'-h', '--help', '-help', 'help' {
				opts.help = true
				return opts
			}
			else {
				if arg.starts_with('-') {
					return error('unknown option `${arg}`.')
				}
				if opts.path != '' {
					return error('only one path is supported.')
				}
				opts.path = arg
			}
		}
	}
	return opts
}

// print_du_help prints the du manual.
pub fn print_du_help() {
	println('a du - Interactive disk usage explorer.')
	println('')
	println('Usage: a du [path]')
	println('')
	println('Launches a TUI showing disk usage by file and directory.')
	println('Navigate with arrow keys or j/k, Enter to open, Backspace/h to go up.')
	println('Press q or Escape to quit.')
	println('')
	println('Examples:')
	println('  a du')
	println('  a du /var/log')
}
