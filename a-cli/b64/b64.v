module b64

import encoding.base64
import io
import os

struct B64Options {
mut:
	help     bool
	decode   bool
	url      bool
	text     string
	has_text bool
	file     string
	input    string
}

// cmd_b64 runs the b64 command.
pub fn cmd_b64(args []string) ! {
	opts := parse_b64_options(args)!
	if opts.help {
		print_b64_help()
		return
	}
	data := b64_input_bytes(opts)!
	if opts.decode {
		print(decode_b64(data, opts.url)!)
		return
	}
	println(encode_b64(data, opts.url))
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

fn b64_input_bytes(opts B64Options) ![]u8 {
	if opts.has_text {
		return opts.text.bytes()
	}
	if opts.file != '' {
		return os.read_bytes(opts.file) or {
			return error('cannot read `${opts.file}`: ${err}')
		}
	}
	if opts.input != '' && opts.input != '-' {
		return opts.input.bytes()
	}
	if os.is_atty(0) != 0 {
		return error('no input. Pass text, --file, or pipe stdin.')
	}
	return read_stdin_bytes()!
}

fn encode_b64(data []u8, url bool) string {
	encoded := base64.encode(data)
	if url {
		return encoded.replace('+', '-').replace('/', '_')
	}
	return encoded
}

fn validate_b64(s string, url bool) ! {
	if s.len % 4 != 0 {
		return error('invalid base64 input.')
	}
	mut padding := 0
	for c in s.bytes() {
		if c == 61 {
			padding++
			continue
		}
		if padding > 0 {
			return error('invalid base64 input.')
		}
		ok := (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || (c >= 48 && c <= 57)
			|| (url && (c == 45 || c == 95)) || (!url && (c == 43 || c == 47))
		if !ok {
			return error('invalid base64 input.')
		}
	}
	if padding > 2 {
		return error('invalid base64 input.')
	}
}

fn decode_b64(data []u8, url bool) !string {
	mut cleaned := ''
	for b in data {
		if b != 32 && b != 10 && b != 13 && b != 9 {
			cleaned += b.ascii_str()
		}
	}
	validate_b64(cleaned, url)!
	normalized := if url {
		cleaned.replace('-', '+').replace('_', '/')
	} else {
		cleaned
	}
	return base64.decode(normalized).bytestr()
}

fn parse_b64_options(args []string) !B64Options {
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
	mut opts := B64Options{}
	mut i := 0
	for i < expanded.len {
		arg := expanded[i]
		match arg {
			'-h', '--help', '-help', 'help' {
				opts.help = true
				return opts
			}
			'--decode', '-d' {
				opts.decode = true
			}
			'--url', '-u' {
				opts.url = true
			}
			'--text' {
				i++
				if i >= expanded.len {
					return error('missing value for --text.')
				}
				opts.text = expanded[i]
				opts.has_text = true
			}
			'--file' {
				i++
				if i >= expanded.len {
					return error('missing value for --file.')
				}
				opts.file = expanded[i]
			}
			'enc', 'encode' {
				if opts.input == '' {
					opts.decode = false
				} else {
					return error('unexpected argument `${arg}`.')
				}
			}
			'dec', 'decode' {
				if opts.input == '' {
					opts.decode = true
				} else {
					return error('unexpected argument `${arg}`.')
				}
			}
			else {
				if arg.starts_with('-') && arg != '-' {
					return error('unknown option `${arg}`.')
				}
				if opts.input != '' {
					return error('unexpected argument `${arg}`.')
				}
				opts.input = arg
			}
		}
		i++
	}
	return opts
}

// print_b64_help prints the b64 manual from a help b64 and a b64 --help.
pub fn print_b64_help() {
	println('a b64 - Base64 encode and decode.')
	println('')
	println('Usage: a b64 [options] [input]')
	println('       a b64 enc|dec [input]')
	println('')
	println('With no input, a b64 reads stdin.')
	println('A positional input is treated as literal text, not a file name.')
	println('')
	println('Options:')
	println('  -d, --decode   Decode instead of encode.')
	println('  -u, --url      Use the URL-safe alphabet.')
	println('  --text <text>  Use a literal string as input.')
	println('  --file <path>  Read input bytes from a file.')
	println('  -h, --help     Show this help.')
	println('')
	println('Examples:')
	println('  a b64 hello')
	println('  a b64 --decode aGVsbG8=')
	println('  echo -n hi | a b64')
	println('  a b64 --file image.png')
	println('  a b64 dec --url SGVsbG8td29ybGQ=')
}
