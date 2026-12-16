module scc

struct LangDef {
	name          string
	extensions    []string
	filenames     []string
	shebangs      []string
	line_comments []string
	blocks        [][2]string
	delims        string
	raw_delims    string
	keywords      []string
}

fn all_languages() []LangDef {
	return [
		LangDef{
			name:          'A'
			extensions:    ['a', 'a+']
			line_comments: ['⍝']
			delims:        '"\''
			keywords:      ['if', 'else', 'while', 'do', 'case']
		},
		LangDef{
			name:          'Assembly'
			extensions:    ['asm', 's', 'S']
			line_comments: [';', '//', '#']
			delims:        '"\''
		},
		LangDef{
			name:       'B'
			extensions: ['b']
			blocks:     [['/*', '*/']]
			delims:     '"\''
			keywords:   ['auto', 'extrn', 'if', 'else', 'while', 'switch', 'case', 'default', 'goto',
				'return']
		},
		LangDef{
			name:          'C'
			extensions:    ['c', 'h']
			line_comments: ['//']
			blocks:        [['/*', '*/']]
			delims:        '"\''
			keywords:      ['if', 'for', 'while', 'switch', 'case']
		},
		LangDef{
			name:          'Ć'
			extensions:    ['ci']
			line_comments: ['//']
			blocks:        [['/*', '*/']]
			delims:        '"\''
			keywords:      ['if', 'else', 'for', 'foreach', 'while', 'do', 'switch', 'case', 'default',
				'break', 'continue', 'return', 'throw', 'class', 'enum']
		},
		LangDef{
			name:       'CSS'
			extensions: ['css']
			blocks:     [['/*', '*/']]
			delims:     '"\''
		},
		LangDef{
			name:          'C#'
			extensions:    ['cs']
			line_comments: ['//']
			blocks:        [['/*', '*/']]
			delims:        '"\''
			keywords:      ['if', 'for', 'foreach', 'while', 'switch', 'case', 'when', 'catch']
		},
		LangDef{
			name:          'C++'
			extensions:    ['cpp', 'cc', 'cxx', 'c++', 'C', 'hpp', 'hh', 'hxx']
			line_comments: ['//']
			blocks:        [['/*', '*/']]
			delims:        '"\''
			keywords:      ['if', 'else', 'for', 'while', 'do', 'switch', 'case', 'default', 'break',
				'continue', 'return', 'goto', 'struct', 'union', 'enum', 'typedef']
		},
		LangDef{
			name:          'D'
			extensions:    ['d', 'di']
			shebangs:      ['rdmd', 'dmd']
			line_comments: ['//']
			blocks:        [['/*', '*/'], ['/+', '+/']]
			delims:        '"\'`'
			keywords:      ['if', 'else', 'for', 'foreach', 'foreach_reverse', 'while', 'do', 'switch',
				'case', 'default', 'try', 'catch', 'finally', 'throw', 'return', 'break', 'continue',
				'struct', 'class', 'interface', 'enum']
		},
		LangDef{
			name:          'Dockerfile'
			extensions:    ['dockerfile']
			filenames:     ['Dockerfile', 'Containerfile']
			line_comments: ['#']
			delims:        '"\''
		},
		LangDef{
			name:          'E'
			extensions:    ['e', 'emaker', 'caplet']
			shebangs:      ['rune']
			line_comments: ['#', '//']
			blocks:        [['/**', '*/'], ['/*', '*/']]
			delims:        '"\''
			keywords:      ['def', 'to', 'method', 'if', 'else', 'for', 'while', 'switch', 'match',
				'try', 'catch', 'finally', 'escape', 'return', 'bind', 'var']
		},
		LangDef{
			name:          'Elixir'
			extensions:    ['ex', 'exs']
			line_comments: ['#']
			delims:        '"\''
			keywords:      ['if', 'case', 'for', 'cond', 'rescue']
		},
		LangDef{
			name:          'Erlang'
			extensions:    ['erl', 'hrl']
			line_comments: ['%']
			delims:        '"\''
			keywords:      ['if', 'case', 'receive']
		},
		LangDef{
			name:          'F'
			extensions:    ['f90', 'f95', 'f']
			line_comments: ['!']
			delims:        '"\''
			keywords:      ['program', 'module', 'subroutine', 'function', 'if', 'then', 'else',
				'select', 'case', 'do', 'cycle', 'exit', 'return', 'stop']
		},
		LangDef{
			name:          'Fortran'
			extensions:    ['f', 'f90', 'f95', 'f03', 'f08', 'for']
			line_comments: ['!']
			delims:        '"\''
			keywords:      ['if', 'for', 'while', 'select']
		},
		LangDef{
			name:          'G' // LabVIEW G (Graphical) & G-code
			extensions:    ['vi', 'g', 'gcode', 'nc']
			line_comments: [';']
			blocks:        [['(', ')']]
			delims:        '"'
		},
		LangDef{
			name:          'Git'
			filenames:     ['.gitignore', '.gitattributes', '.gitmodules']
			line_comments: ['#']
		},
		LangDef{
			name:          'Go'
			extensions:    ['go']
			shebangs:      ['go']
			line_comments: ['//']
			blocks:        [['/*', '*/']]
			delims:        '"\'`'
			raw_delims:    '`'
			keywords:      ['if', 'for', 'switch', 'case']
		},
		LangDef{
			name:          'H' // Experimental / Art Languages (H & h)
			extensions:    ['h']
			line_comments: ['//', '#']
			delims:        '"\''
		},
		LangDef{
			name:          'Haskell'
			extensions:    ['hs', 'lhs']
			line_comments: ['--']
			blocks:        [['{-', '-}']]
			delims:        '"\''
			keywords:      ['if', 'case']
		},
		LangDef{
			name:       'HTML'
			extensions: ['html', 'htm']
			blocks:     [['<!--', '-->']]
			delims:     '"\''
		},
		LangDef{
			name:          'I' // J-inspired Array Language
			extensions:    ['i']
			line_comments: ['NB.']
			delims:        "'"
		},
		LangDef{
			name:          'J'
			extensions:    ['ijs', 'ijt', 'j']
			shebangs:      ['jconsole', 'ijconsole']
			line_comments: ['NB.']
			delims:        "'"
			keywords:      ['if.', 'do.', 'else.', 'elseif.', 'end.', 'while.', 'whilst.', 'for.',
				'select.', 'case.', 'fcase.', 'try.', 'catch.', 'return.', 'throw.']
		},
		LangDef{
			name:          'Java'
			extensions:    ['java']
			line_comments: ['//']
			blocks:        [['/*', '*/']]
			delims:        '"\''
			keywords:      ['if', 'for', 'while', 'switch', 'case', 'catch']
		},
		LangDef{
			name:          'JavaScript'
			extensions:    ['js', 'mjs', 'cjs', 'jsx']
			shebangs:      ['node', 'deno', 'bun']
			line_comments: ['//']
			blocks:        [['/*', '*/']]
			delims:        '"\'`'
			raw_delims:    '`'
			keywords:      ['if', 'for', 'while', 'switch', 'case', 'catch']
		},
		LangDef{
			name:       'JSON'
			extensions: ['json']
			delims:     '"'
		},
		LangDef{
			name:          'JSON5'
			extensions:    ['json5']
			line_comments: ['//']
			blocks:        [['/*', '*/']]
			delims:        '"\''
		},
		LangDef{
			name:          'Just'
			filenames:     ['justfile', 'Justfile', '.justfile']
			line_comments: ['#']
			delims:        '"\''
			raw_delims:    "'"
			keywords:      ['if']
		},
		LangDef{
			name:          'K'
			extensions:    ['k']
			shebangs:      ['k']
			line_comments: ['/']
			blocks:        [['/', '\\']]
			delims:        '"'
			keywords:      ['if', 'do', 'while']
		},
		LangDef{
			name:          'Kotlin'
			extensions:    ['kt', 'kts']
			line_comments: ['//']
			blocks:        [['/*', '*/']]
			delims:        '"\''
			keywords:      ['if', 'for', 'while', 'when', 'catch']
		},
		LangDef{
			name:          'Scala'
			extensions:    ['scala', 'sc']
			line_comments: ['//']
			blocks:        [['/*', '*/']]
			delims:        '"\''
			keywords:      ['if', 'for', 'while', 'match', 'case']
		},
		LangDef{
			name:          'L' // L (Little/TCL-C hybird) & Lisp subset variants
			extensions:    ['l']
			line_comments: ['//', '#']
			blocks:        [['/*', '*/']]
			delims:        '"\''
			keywords:      ['if', 'else', 'for', 'foreach', 'while', 'do', 'switch', 'case', 'default',
				'break', 'continue', 'return', 'struct', 'typedef']
		},
		LangDef{
			name:          'Lua'
			extensions:    ['lua']
			shebangs:      ['lua']
			line_comments: ['--']
			blocks:        [['--[[', ']]']]
			delims:        '"\''
			keywords:      ['if', 'for', 'while', 'repeat']
		},
		LangDef{
			name:          'M' // MUMPS
			extensions:    ['m', 'mps', 'mumps']
			shebangs:      ['mumps', 'gtm']
			line_comments: [';']
			delims:        '"'
			keywords:      ['if', 'else', 'for', 'do', 'goto', 'quit', 'halt', 'hang', 'new', 'set',
				'kill', 'write', 'read', 'open', 'close', 'use', 'xecute']
		},
		LangDef{
			name:          'M (Power Query)'
			extensions:    ['pq', 'm']
			line_comments: ['//']
			blocks:        [['/*', '*/']]
			delims:        '"'
			keywords:      ['let', 'in', 'if', 'then', 'else', 'try', 'otherwise', 'each', 'error',
				'section', 'shared', 'type']
		},
		LangDef{
			name:          'Make'
			extensions:    ['mk']
			filenames:     ['Makefile', 'makefile', 'GNUmakefile']
			shebangs:      ['make']
			line_comments: ['#']
			delims:        '"\''
			keywords:      ['ifeq', 'ifneq', 'for']
		},
		LangDef{
			name:       'Markdown'
			extensions: ['md', 'markdown', 'mkd']
			blocks:     [['<!--', '-->']]
		},
		LangDef{
			name:          'N' // Neural Network specification DSL
			extensions:    ['n']
			line_comments: ['//']
			blocks:        [['/*', '*/']]
			delims:        '"\''
		},
		LangDef{
			name:       'O' // Stack-based esoteric gold language
			extensions: ['o']
			delims:     '"\''
		},
		LangDef{
			name:       'OCaml'
			extensions: ['ml', 'mli']
			blocks:     [['(*', '*)']]
			delims:     '"\''
			keywords:   ['if', 'for', 'while', 'match']
		},
		LangDef{
			name:          'P' // Microsoft state-machine modeling language
			extensions:    ['p']
			line_comments: ['//']
			blocks:        [['/*', '*/']]
			keywords:      ['machine', 'start', 'state', 'hot', 'cold', 'on', 'do', 'goto', 'push',
				'pop', 'entry', 'exit', 'if', 'else', 'while', 'return', 'send', 'raise', 'announce',
				'receive', 'case', 'new', 'fun', 'event', 'type', 'enum', 'spec']
		},
		LangDef{
			name:          'Pascal'
			extensions:    ['pas', 'pp', 'inc']
			line_comments: ['//']
			blocks:        [['{', '}'], ['(*', '*)']]
			delims:        "'"
			keywords:      ['if', 'for', 'while', 'case']
		},
		LangDef{
			name:          'Perl'
			extensions:    ['pl', 'pm', 't']
			shebangs:      ['perl']
			line_comments: ['#']
			blocks:        [['=pod', '=cut'], ['=begin', '=cut'], ['=head1', '=cut']]
			delims:        '"\''
			keywords:      ['if', 'elsif', 'for', 'while', 'until', 'given', 'when']
		},
		LangDef{
			name:          'PHP'
			extensions:    ['php']
			shebangs:      ['php']
			line_comments: ['//', '#']
			blocks:        [['/*', '*/']]
			delims:        '"\''
			keywords:      ['if', 'elseif', 'for', 'foreach', 'while', 'switch', 'case', 'catch']
		},
		LangDef{
			name:          'Python'
			extensions:    ['py', 'pyw', 'pyi']
			shebangs:      ['python']
			line_comments: ['#']
			blocks:        [['"""', '"""'], ["'''", "'''"]]
			delims:        '"\''
			keywords:      ['if', 'elif', 'for', 'while', 'except']
		},
		LangDef{
			name:       'P′′' // Böhm's minimal Turing-complete language
			extensions: ['p']
		},
		LangDef{
			name:          'Q' // kdb+ query language
			extensions:    ['q']
			shebangs:      ['q']
			line_comments: ['/']
			blocks:        [['/', '\\']]
			delims:        '"'
			keywords:      ['if', 'do', 'while', 'select', 'exec', 'update', 'delete', 'from',
				'where', 'by']
		},
		LangDef{
			name:          'R'
			extensions:    ['r', 'R', 'rdata', 'rds', 'rda']
			shebangs:      ['Rscript']
			line_comments: ['#']
			delims:        '"\'`'
			keywords:      ['if', 'else', 'repeat', 'while', 'function', 'for', 'in', 'next', 'break',
				'switch']
		},
		LangDef{
			name:          'Ruby'
			extensions:    ['rb', 'rake', 'gemspec', 'ru']
			filenames:     ['Rakefile', 'Gemfile']
			shebangs:      ['ruby']
			line_comments: ['#']
			blocks:        [['=begin', '=cut']]
			delims:        '"\''
			keywords:      ['if', 'unless', 'elsif', 'for', 'while', 'until', 'case', 'when', 'rescue']
		},
		LangDef{
			name:          'Rust'
			extensions:    ['rs']
			line_comments: ['//']
			blocks:        [['/*', '*/']]
			delims:        '"\''
			keywords:      ['if', 'for', 'while', 'match']
		},
		LangDef{
			name:          'Zig'
			extensions:    ['zig']
			line_comments: ['//']
			delims:        '"\''
			keywords:      ['if', 'else', 'for', 'while', 'switch']
		},
		LangDef{
			name:          'S'
			extensions:    ['s', 'S', 'q']
			line_comments: ['#']
			delims:        '"\''
			keywords:      ['if', 'else', 'for', 'while', 'repeat', 'function', 'return', 'next',
				'break']
		},
		LangDef{
			name:          'SCSS'
			extensions:    ['scss', 'sass']
			line_comments: ['//']
			blocks:        [['/*', '*/']]
			delims:        '"\''
			keywords:      ['if', 'for', 'each', 'while']
		},
		LangDef{
			name:          'Scala'
			extensions:    ['scala', 'sc']
			line_comments: ['//']
			blocks:        [['/*', '*/']]
			delims:        '"\''
			keywords:      ['if', 'for', 'while', 'match', 'catch']
		},
		LangDef{
			name:          'Shell'
			extensions:    ['sh', 'bash', 'zsh', 'fish']
			shebangs:      ['sh', 'bash', 'zsh', 'fish', 'dash', 'ksh']
			line_comments: ['#']
			delims:        '"\''
			raw_delims:    "'"
			keywords:      ['if', 'elif', 'for', 'while', 'until', 'case']
		},
		LangDef{
			name:          'SQL'
			extensions:    ['sql']
			line_comments: ['--']
			blocks:        [['/*', '*/']]
			delims:        '"\''
			keywords:      ['if', 'while', 'case', 'when']
		},
		LangDef{
			name:          'Swift'
			extensions:    ['swift']
			line_comments: ['//']
			blocks:        [['/*', '*/']]
			delims:        '"\''
			keywords:      ['if', 'for', 'while', 'switch', 'case', 'catch', 'guard']
		},
		LangDef{
			name:          'T' // Yale Scheme/Lisp dialect
			extensions:    ['t']
			line_comments: [';']
			blocks:        [['#|', '|#']]
			delims:        '"'
			keywords:      ['define', 'lambda', 'let', 'let*', 'letrec', 'if', 'cond', 'case',
				'do', 'begin', 'set!', 'object', 'operation']
		},
		LangDef{
			name:          'TOML'
			extensions:    ['toml']
			line_comments: ['#']
			delims:        '"\''
		},
		LangDef{
			name:          'TypeScript'
			extensions:    ['ts', 'tsx', 'mts', 'cts']
			line_comments: ['//']
			blocks:        [['/*', '*/']]
			delims:        '"\'`'
			raw_delims:    '`'
			keywords:      ['if', 'for', 'while', 'switch', 'case', 'catch']
		},
		LangDef{
			name:          'U' // C-like language
			extensions:    ['u']
			line_comments: ['//']
			blocks:        [['/*', '*/']]
			delims:        '"\''
			keywords:      ['if', 'else', 'for', 'while', 'return']
		},
		LangDef{
			name:          'V'
			extensions:    ['v', 'vv', 'vsh']
			line_comments: ['//']
			blocks:        [['/*', '*/']]
			delims:        '"`'
			raw_delims:    '`'
			keywords:      ['if', 'for', 'match']
		},
		LangDef{
			name:          'W' // Viktor Toth's keywordless C-like language
			extensions:    ['w']
			line_comments: ['//']
			blocks:        [['/*', '*/']]
			delims:        '"\''
		},
		LangDef{
			name:          'X' // Experimental / DSL languages
			extensions:    ['x']
			line_comments: ['//']
			blocks:        [['/*', '*/']]
			delims:        '"\''
		},
		LangDef{
			name:       'XML'
			extensions: ['xml', 'xsl', 'svg', 'plist']
			blocks:     [['<!--', '-->']]
			delims:     '"\''
		},
		LangDef{
			name:       'Y' // Chained / esoteric language
			extensions: ['y']
			delims:     '"'
		},
		LangDef{
			name:          'YAML'
			extensions:    ['yml', 'yaml']
			line_comments: ['#']
			delims:        '"\''
		},
		LangDef{
			name:          'Zig'
			extensions:    ['zig']
			line_comments: ['//']
			delims:        '"\''
			keywords:      ['if', 'for', 'while', 'switch', 'catch']
		},
	]
}

fn extension_of(base string) string {
	idx := base.last_index('.') or { return '' }
	if idx <= 0 {
		return ''
	}
	return base[idx + 1..]
}

fn base_name(path string) string {
	idx := path.last_index('/') or { return path }
	return path[idx + 1..]
}

fn shebang_interpreter(first_line string) string {
	if !first_line.starts_with('#!') {
		return ''
	}
	fields := first_line[2..].trim_space().fields()
	if fields.len == 0 {
		return ''
	}
	mut interp := fields[0]
	if interp.ends_with('/env') || interp == 'env' {
		mut idx := 1
		for idx < fields.len && (fields[idx].starts_with('-') || fields[idx].contains('=')) {
			idx++
		}
		if idx >= fields.len {
			return ''
		}
		interp = fields[idx]
	}
	base := base_name(interp)
	mut cleaned := base.to_lower()
	mut end := cleaned.len
	for end > 0 {
		c := cleaned[end - 1]
		if c.is_digit() || c == 46 {
			end--
		} else {
			break
		}
	}
	cleaned = cleaned[..end]
	return cleaned
}

fn find_language(langs []LangDef, path string, first_line string) ?LangDef {
	base := base_name(path)
	for lang in langs {
		if base in lang.filenames {
			return lang
		}
	}
	ext := extension_of(base)
	if ext != '' {
		for lang in langs {
			if ext in lang.extensions {
				return lang
			}
		}
		lower := ext.to_lower()
		for lang in langs {
			if lower in lang.extensions {
				return lang
			}
		}
	}
	interp := shebang_interpreter(first_line)
	if interp != '' {
		for lang in langs {
			if interp in lang.shebangs {
				return lang
			}
		}
	}
	return none
}
