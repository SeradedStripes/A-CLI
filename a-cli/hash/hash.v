module hash

import crypto.md5
import crypto.sha1
import crypto.sha256
import crypto.sha512
import io
import os

struct HashOptions {
mut:
	help     bool
	algo     string = 'sha256'
	text     string
	has_text bool
	files    []string
}

// cmd_hash runs the hash command.
pub fn cmd_hash(args []string) ! {
	opts := parse_hash_options(args)!
	if opts.help {
		print_hash_help()
		return
	}
	if opts.has_text {
		println(hex_digest(opts.text.bytes(), opts.algo))
		return
	}
	mut inputs := opts.files.clone()
	if inputs.len == 0 {
		if os.is_atty(0) != 0 {
			return error('no input. Pass files, --text, or pipe stdin.')
		}
		inputs = ['-']
	}
	for path in inputs {
		data := if path == '-' {
			read_stdin_bytes()!
		} else {
			os.read_bytes(path) or { return error('cannot read `${path}`: ${err}') }
		}
		println('${hex_digest(data, opts.algo)}  ${path}')
	}
}

fn read_stdin_bytes() ![]u8 {
	mut f := os.open('/dev/stdin')!
	data := io.read_all(io.ReadAllConfig{
		reader:                f
		read_to_end_of_stream: true
	})!
	f.close()
	return data
}

fn hex_digest(data []u8, algo string) string {
	digest := match algo {
		'md5' { md5.sum(data) }
		'sha1' { sha1.sum(data) }
		'sha512' { sha512.sum512(data) }
		else { sha256.sum(data) }
	}
	return digest.hex()
}

fn parse_hash_options(args []string) !HashOptions {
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
	mut opts := HashOptions{}
	mut i := 0
	for i < expanded.len {
		arg := expanded[i]
		match arg {
			'-h', '--help', '-help', 'help' {
				opts.help = true
				return opts
			}
			'--algo' {
				i++
				if i >= expanded.len {
					return error('missing value for --algo.')
				}
				value := expanded[i].to_lower()
				if value !in ['md5', 'sha1', 'sha256', 'sha512'] {
					return error('invalid value for --algo: `${expanded[i]}`.')
				}
				opts.algo = value
			}
			'--text' {
				i++
				if i >= expanded.len {
					return error('missing value for --text.')
				}
				opts.text = expanded[i]
				opts.has_text = true
			}
			else {
				if arg.starts_with('-') && arg != '-' {
					return error('unknown option `${arg}`.')
				}
				opts.files << arg
			}
		}
		i++
	}
	return opts
}

// print_hash_help prints the hash manual from a help hash and a hash --help.
pub fn print_hash_help() {
	println('a hash - Print file or text hashes.')
	println('')
	println('Usage: a hash [options] [files...]')
	println('')
	println('With no files, a hash reads stdin.')
	println('Output lines are in sha256sum format and pipe into other tools.')
	println('')
	println('Options:')
	println('  --algo <name>   Digest: md5, sha1, sha256 (default), or sha512.')
	println('  --text <string> Hash a literal string instead of files.')
	println('  -h, --help      Show this help.')
	println('')
	println('Notes:')
	println('  Use - as a file name to hash stdin among other files.')
	println('  Files are read fully into memory.')
	println('')
	println('Examples:')
	println('  a hash file.tar.gz')
	println('  a hash --algo md5 file.iso')
	println('  a hash --text hello')
	println('  cat file | a hash -')
}
