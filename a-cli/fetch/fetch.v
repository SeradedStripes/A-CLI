module fetch

struct FetchOptions {
mut:
	help     bool
	logo     string = 'auto'
	no_color bool
}

// cmd_fetch runs the fetch command.
pub fn cmd_fetch(args []string) ! {
	opts := parse_fetch_options(args)!
	if opts.help {
		print_fetch_help()
		return
	}
	info := gather_info()
	print(render_fetch(info, opts))
}

fn parse_fetch_options(args []string) !FetchOptions {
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
	mut opts := FetchOptions{}
	mut i := 0
	for i < expanded.len {
		arg := expanded[i]
		match arg {
			'-h', '--help', '-help', 'help' {
				opts.help = true
				return opts
			}
			'--logo', '-l' {
				i++
				if i >= expanded.len {
					return error('missing value for --logo.')
				}
				opts.logo = expanded[i].to_lower()
			}
			'--no-color' {
				opts.no_color = true
			}
			else {
				if arg.starts_with('-') {
					return error('unknown option `${arg}`.')
				}
				return error('unexpected argument `${arg}`.')
			}
		}
		i++
	}
	return opts
}

// print_fetch_help prints the fetch manual from a help fetch and a fetch --help.
pub fn print_fetch_help() {
	println('a fetch - fastfetch/neofetch alternative.')
	println('')
	println('Usage: a fetch [options]')
	println('')
	println('Shows OS, host, kernel, uptime, packages, shell, resolution,')
	println('desktop, window manager, terminal, CPU, GPU, memory, swap,')
	println('disks, battery, and local IP beside a distro logo.')
	println('')
	println('Options:')
	println('  --logo <name>   Logo to show: auto, none, or a distro id like arch.')
	println('  --no-color      Disable ANSI colors.')
	println('  -h, --help      Show this help.')
	println('')
	println('Notes:')
	println('  Values come from /proc, /sys, and /etc/os-release.')
	println('  Package counts are read from pacman, dpkg, apk, rpm,')
	println('  flatpak, snap, and brew databases when present.')
	println('  Colors turn off automatically when output is not a terminal.')
	println('')
	println('Examples:')
	println('  a fetch')
	println('  a fetch --logo none')
	println('  a fetch --no-color')
}
