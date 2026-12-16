module repl

import os
import top
import help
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
import speed

// cmd_repl runs the repl command.
pub fn cmd_repl(args []string) ! {
	if args.len > 0 {
		// allow --help
		for arg in args {
			if arg == '-h' || arg == '--help' || arg == '-help' || arg == 'help' {
				print_repl_help()
				return
			}
		}
		return error('repl takes no arguments.')
	}
	println('a repl - type "exit" or "quit" to leave.')
	for {
		line := os.input('a> ')
		trimmed := line.trim_space()
		if trimmed == '' {
			continue
		}
		if trimmed == 'exit' || trimmed == 'quit' || trimmed == 'q' {
			break
		}
		parts := trimmed.split(' ')
		if parts.len == 0 {
			continue
		}
		cmd := parts[0]
		rest := if parts.len > 1 { parts[1..] } else { []string{} }
		run_cmd(cmd, rest)
	}
}

fn run_cmd(cmd string, rest []string) {
	match cmd {
		'top' {
			top.cmd_top(rest) or { eprintln('a top: ${err}') }
		}
		'scc' {
			scc.cmd_scc(rest) or { eprintln('a scc: ${err}') }
		}
		'fetch' {
			fetch.cmd_fetch(rest) or { eprintln('a fetch: ${err}') }
		}
		'image' {
			image.cmd_image(rest) or { eprintln('a image: ${err}') }
		}
		'hash' {
			hash.cmd_hash(rest) or { eprintln('a hash: ${err}') }
		}
		'b64' {
			b64.cmd_b64(rest) or { eprintln('a b64: ${err}') }
		}
		'ports' {
			ports.cmd_ports(rest) or { eprintln('a ports: ${err}') }
		}
		'du' {
			du.cmd_du(rest) or { eprintln('a du: ${err}') }
		}
		'die', 'dice' {
			die.cmd_die(rest) or { eprintln('a die: ${err}') }
		}
		'lookup' {
			lookup.cmd_lookup(rest) or { eprintln('a lookup: ${err}') }
		}
		'output' {
			output.cmd_output(rest) or { eprintln('a output: ${err}') }
		}
		'plug' {
			plug.cmd_plug(rest) or { eprintln('a plug: ${err}') }
		}
		'speed' {
			speed.cmd_speed(rest) or { eprintln('a speed: ${err}') }
		}
		'help' {
			help.cmd_help(rest) or { eprintln('a help: ${err}') }
		}
		'-h', '--help' {
			help.cmd_help([]) or {}
		}
		else {
			eprintln('a: unknown command `${cmd}`. Try `help`.')
		}
	}
}

// print_repl_help prints the repl manual.
pub fn print_repl_help() {
	println('a repl - Start an interactive prompt.')
	println('')
	println('Usage: a repl')
	println('')
	println('Type commands without the leading "a", e.g. "lookup dict hello",')
	println('"top", "fetch", "help". Type "exit" or "quit" to leave.')
}
