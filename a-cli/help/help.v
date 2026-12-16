module help

import top
import scc
import fetch
import image
import hash
import b64
import ports
import du
import die
import lookup
import output
import plug
import repl
import speed

// cmd_help runs the help command.
pub fn cmd_help(args []string) ! {
	topic := parse_help_topic(args)!
	match topic {
		'' {
			print_help_index()
		}
		'top' {
			top.print_top_help()
		}
		'scc' {
			scc.print_scc_help()
		}
		'fetch' {
			fetch.print_fetch_help()
		}
		'image' {
			image.print_image_help()
		}
		'hash' {
			hash.print_hash_help()
		}
		'b64' {
			b64.print_b64_help()
		}
		'ports' {
			ports.print_ports_help()
		}
		'du' {
			du.print_du_help()
		}
		'die' {
			die.print_die_help()
		}
		'lookup' {
			lookup.print_lookup_help()
		}
		'output' {
			output.print_output_help()
		}
		'plug' {
			plug.print_plug_help()
		}
		'repl' {
			repl.print_repl_help()
		}
		'speed' {
			speed.print_speed_help()
		}
		'help' {
			print_help_help()
		}
		else {
			return error('unknown help topic `${topic}`.')
		}
	}
}

fn parse_help_topic(args []string) !string {
	if args.len == 0 {
		return ''
	}
	if args.len > 1 {
		return error('too many arguments.')
	}
	topic := args[0].to_lower()
	match topic {
		'top', 'scc', 'fetch', 'image', 'hash', 'b64', 'ports', 'du', 'die', 'lookup', 'output',
		'plug', 'repl', 'speed', 'help' {
			return topic
		}
		'-h', '--help', '-help' {
			return ''
		}
		else {
			return error('unknown help topic `${args[0]}`.')
		}
	}
}

fn print_help_index() {
	println('a - a CLI with built-in commands.')
	println('Built for Linux.')
	println('')
	println('Usage: a <command> [options]')
	println('       a help [command]')
	println('')
	println('Commands:')
	println('  top       Show processes.')
	println('  scc       Count source lines by language.')
	println('  fetch     Show system info.')
	println('  image     Show a random image of a subject.')
	println('  hash      Print md5/sha hashes of files or text.')
	println('  b64       Base64 encode and decode text or files.')
	println('  ports     List listening ports with their processes.')
	println('  du        Interactive disk usage explorer.')
	println('  die       Roll dice.')
	println('  lookup    Look up things')
	println('  output    Print a link.')
	println('  plug      Print a link.')
	println('  repl      Start an interactive prompt.')
	println('  speed     Run a simple download speed test.')
	println('  help      Show help for a or for a command.')
	println('')
	println('Examples:')
	println('  a top              Open the interactive process viewer.')
	println('  a top --once       Print one process snapshot.')
	println('  a top --tree       Open the viewer in tree mode.')
	println('  a top --sort mem   Sort processes by memory use.')
	println('  a help top         Show the full top manual.')
	println('  a scc a-cli/top    Count lines in the top package.')
	println('')
	println('Getting help:')
	println('  a help             Show this page.')
	println('  a help <command>   Show help for one command.')
	println('  a <command> --help Same thing, from the command side.')
	println('')
	println('Tips:')
	println('  Run `a top --help` for top keys and options.')
	println('  Exit code is 1 when a command fails.')
}

fn print_help_help() {
	println('a help - Show help.')
	println('')
	println('Usage: a help [command]')
	println('')
	println('With no argument, a help shows the command list.')
	println('With a command name, a help shows full help for that command.')
	println('')
	println('Examples:')
	println('  a help')
	println('  a help top')
}
