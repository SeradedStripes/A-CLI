module main

import os

fn main() {
	args := os.args[1..]
	if args.len == 0 {
		print_usage()
		return
	}
	cmd := args[0]
	rest := args[1..]
	match cmd {
		'top' {
			cmd_top(rest) or {
				eprintln('a top: ${err}')
				exit(1)
			}
		}
		'help', '-h', '--help', '-help' {
			print_usage()
		}
		else {
			eprintln('a: unknown command `${cmd}`.')
			eprintln('Try `a help`.')
			exit(1)
		}
	}
}

fn print_usage() {
	println('a - a CLI with built-in commands.')
	println('')
	println('Usage: a <command> [options]')
	println('')
	println('Commands:')
	println('  top       Show processes (htop/btop alternative).')
	println('  help      Show this help.')
	println('')
	println('Run `a top --help` for top options.')
}
