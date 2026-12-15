module main

import os
import top
import help
import scc
import fetch
import image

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
