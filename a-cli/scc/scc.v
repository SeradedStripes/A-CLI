module scc

// cmd_scc runs the scc command.
pub fn cmd_scc(args []string) ! {
	opts := parse_scc_options(args)!
	if opts.help {
		print_scc_help()
		return
	}
	langs := all_languages()
	roots := if opts.paths.len > 0 { opts.paths } else { ['.'] }
	walk_opts := WalkOptions{
		langs:          langs
		exclude_dirs:   opts.exclude_dirs
		exclude_exts:   opts.exclude_exts
		include_exts:   opts.include_exts
		respect_ignore: !opts.no_ignore
		include_hidden: opts.hidden
	}
	paths := collect_files(roots, walk_opts)!
	results, binaries := count_paths(paths, langs)
	print(format_report(results, binaries, opts))
}

fn add_exts(mut target []string, value string) {
	for part in value.split(',') {
		ext := part.trim_space().trim_left('.').to_lower()
		if ext != '' {
			target << ext
		}
	}
}

fn parse_scc_options(args []string) !SccOptions {
	mut expanded := []string{}
	mut positional_only := false
	for arg in args {
		if positional_only {
			expanded << arg
		} else if arg == '--' {
			positional_only = true
			expanded << arg
		} else if arg.starts_with('--') && arg.contains('=') {
			eq := arg.index('=') or { 0 }
			expanded << arg[..eq]
			expanded << arg[eq + 1..]
		} else {
			expanded << arg
		}
	}
	mut opts := SccOptions{}
	mut i := 0
	mut only_paths := false
	for i < expanded.len {
		arg := expanded[i]
		if only_paths {
			opts.paths << arg
			i++
			continue
		}
		match arg {
			'-h', '--help', '-help', 'help' {
				opts.help = true
				return opts
			}
			'--' {
				only_paths = true
			}
			'--by-file' {
				opts.by_file = true
			}
			'--format' {
				i++
				if i >= expanded.len {
					return error('missing value for --format.')
				}
				value := expanded[i].to_lower()
				if value !in ['tabular', 'csv', 'json'] {
					return error('invalid value for --format: `${expanded[i]}`.')
				}
				opts.format = value
			}
			'--sort' {
				i++
				if i >= expanded.len {
					return error('missing value for --sort.')
				}
				value := expanded[i].to_lower()
				if value !in ['lines', 'code', 'comments', 'blanks', 'files', 'complexity', 'name'] {
					return error('invalid value for --sort: `${expanded[i]}`.')
				}
				opts.sort_key = value
				opts.sort_set = true
			}
			'--asc' {
				opts.asc = true
			}
			'--exclude-dir' {
				i++
				if i >= expanded.len {
					return error('missing value for --exclude-dir.')
				}
				opts.exclude_dirs << expanded[i]
			}
			'--exclude-ext' {
				i++
				if i >= expanded.len {
					return error('missing value for --exclude-ext.')
				}
				add_exts(mut opts.exclude_exts, expanded[i])
			}
			'--include-ext' {
				i++
				if i >= expanded.len {
					return error('missing value for --include-ext.')
				}
				add_exts(mut opts.include_exts, expanded[i])
			}
			'--no-ignore' {
				opts.no_ignore = true
			}
			'--hidden' {
				opts.hidden = true
			}
			'--no-cocomo' {
				opts.no_cocomo = true
			}
			else {
				if arg.starts_with('-') {
					return error('unknown option `${arg}`.')
				}
				opts.paths << arg
			}
		}
		i++
	}
	return opts
}

// print_scc_help prints the scc manual from a help scc and a scc --help.
pub fn print_scc_help() {
	println('a scc - source code counter.')
	println('')
	println('Usage: a scc [options] [paths...]')
	println('')
	println('With no path, a scc counts the current directory.')
	println('Directories are walked recursively and .gitignore rules are respected.')
	println('')
	println('Options:')
	println('  --by-file             Show one row per file instead of per language.')
	println('  --format <fmt>        Output format: tabular, csv, or json.')
	println('  --sort <key>          Sort by lines, code, comments, blanks, files,')
	println('                        complexity, or name.')
	println('  --asc                 Sort ascending instead of descending.')
	println('  --exclude-dir <name>  Skip a directory name. May be repeated.')
	println('  --exclude-ext <exts>  Skip extensions. Comma separated, may be repeated.')
	println('  --include-ext <exts>  Count only these extensions. Comma separated.')
	println('  --no-ignore           Do not respect .gitignore files.')
	println('  --hidden              Include hidden files and directories.')
	println('  --no-cocomo           Hide the COCOMO estimate lines.')
	println('  -h, --help            Show this help.')
	println('')
	println('Notes:')
	println('  A line with any code counts as code, even with a trailing comment.')
	println('  Comment markers inside string literals are not comments.')
	println('  Complexity counts branch keywords and && or || operators.')
	println('  Extensionless files are identified by shebang.')
	println('  Binary files are detected by NUL bytes and skipped.')
	println('')
	println('Examples:')
	println('  a scc')
	println('  a scc a-cli/top')
	println('  a scc --by-file --sort lines')
	println('  a scc --format json')
	println('  a scc --exclude-dir node_modules .')
}
