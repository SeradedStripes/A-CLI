module main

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
import repl
import speed

fn main() {
	args := os.args[1..]
	if args.len == 0 {
		help.cmd_help([]) or { exit(1) }
		return
	}
	cmd := args[0]
	rest := args[1..]
	match cmd {
		'top' {
			top.cmd_top(rest) or {
				eprintln('a top: ${err}')
				exit(1)
			}
		}
		'scc' {
			scc.cmd_scc(rest) or {
				eprintln('a scc: ${err}')
				exit(1)
			}
		}
		'fetch' {
			fetch.cmd_fetch(rest) or {
				eprintln('a fetch: ${err}')
				exit(1)
			}
		}
		'image' {
			image.cmd_image(rest) or {
				eprintln('a image: ${err}')
				exit(1)
			}
		}
		'hash' {
			hash.cmd_hash(rest) or {
				eprintln('a hash: ${err}')
				exit(1)
			}
		}
		'b64' {
			b64.cmd_b64(rest) or {
				eprintln('a b64: ${err}')
				exit(1)
			}
		}
		'ports' {
			ports.cmd_ports(rest) or {
				eprintln('a ports: ${err}')
				exit(1)
			}
		}
		'du' {
			du.cmd_du(rest) or {
				eprintln('a du: ${err}')
				exit(1)
			}
		}
		'die', 'dice' {
			die.cmd_die(rest) or {
				eprintln('a die: ${err}')
				exit(1)
			}
		}
		'lookup' {
			lookup.cmd_lookup(rest) or {
				eprintln('a lookup: ${err}')
				exit(1)
			}
		}
		'output' {
			output.cmd_output(rest) or {
				eprintln('a output: ${err}')
				exit(1)
			}
		}
		'plug' {
			plug.cmd_plug(rest) or {
				eprintln('a plug: ${err}')
				exit(1)
			}
		}
		'repl', 'interactive' {
			repl.cmd_repl(rest) or {
				eprintln('a repl: ${err}')
				exit(1)
			}
		}
		'speed' {
			speed.cmd_speed(rest) or {
				eprintln('a speed: ${err}')
				exit(1)
			}
		}
		'help' {
			help.cmd_help(rest) or {
				eprintln('a help: ${err}')
				exit(1)
			}
		}
		'-h', '--help', '-help' {
			help.cmd_help([]) or { exit(1) }
		}
		else {
			eprintln('a: unknown command `${cmd}`.')
			eprintln('Try `a help`.')
			exit(1)
		}
	}
}
