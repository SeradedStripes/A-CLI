module scc

fn must_lang(langs []LangDef, path string, first_line string) LangDef {
	return find_language(langs, path, first_line) or { panic('language not found: ${path}') }
}

fn lang_named(name string) LangDef {
	for lang in all_languages() {
		if lang.name == name {
			return lang
		}
	}
	panic('language not found: ${name}')
}

fn test_count_c() {
	content := '#include <stdio.h>\n// a comment\n\n/* block one */\nint main() { // trailing\n  /* multi\n     line\n     block */\n  const char *s = "// not a comment";\n  if (1 && 2) { return 0; }\n  return 1;\n}\n'
	lines, code, comments, blanks, complexity := count_content(content, lang_named('C'))
	assert lines == 12
	assert code == 6
	assert comments == 5
	assert blanks == 1
	assert complexity == 2
}

fn test_count_python() {
	content := '#!/usr/bin/env python3\n# comment\n"""Docstring.\n\nMore doc.\n"""\nx = "# not comment"  # trailing\nif x:\n    print(x)\n'
	lines, code, comments, blanks, complexity := count_content(content, lang_named('Python'))
	assert lines == 9
	assert code == 3
	assert comments == 5
	assert blanks == 1
	assert complexity == 1
}

fn test_count_edge_cases() {
	lang := lang_named('C')
	lines, code, comments, blanks, _ := count_content('', lang)
	assert lines == 0 && code == 0 && comments == 0 && blanks == 0
	lines2, code2, _, blanks2, _ := count_content('int x;', lang)
	assert lines2 == 1 && code2 == 1 && blanks2 == 0
	lines3, _, _, blanks3, _ := count_content('\n', lang)
	assert lines3 == 1 && blanks3 == 1
	lines4, _, comments4, _, _ := count_content('// only a comment', lang)
	assert lines4 == 1 && comments4 == 1
}

fn test_count_string_escape() {
	// The escaped quote must not end the string, so // stays inside it.
	content := 's := "a \\" // still string"\n// real comment\n'
	_, code, comments, _, _ := count_content(content, lang_named('Go'))
	assert code == 1
	assert comments == 1
}

fn test_find_language_by_extension() {
	langs := all_languages()
	assert must_lang(langs, 'src/main.c', '').name == 'C'
	assert must_lang(langs, 'src/lib.rs', '').name == 'Rust'
	assert must_lang(langs, 'x.TS', '').name == 'TypeScript'
	assert must_lang(langs, 'a/b/File.C', '').name == 'C++'
}

fn test_find_language_by_filename() {
	langs := all_languages()
	assert must_lang(langs, 'Makefile', '').name == 'Make'
	assert must_lang(langs, 'sub/Dockerfile', '').name == 'Dockerfile'
	assert must_lang(langs, '.gitignore', '').name == 'Git'
	assert must_lang(langs, 'justfile', '').name == 'Just'
}

fn test_find_language_by_shebang() {
	langs := all_languages()
	assert must_lang(langs, 'script', '#!/usr/bin/env python3').name == 'Python'
	assert must_lang(langs, 'script', '#!/bin/sh').name == 'Shell'
	assert must_lang(langs, 'tool', '#!/usr/bin/env node').name == 'JavaScript'
}

fn test_find_language_unknown() {
	langs := all_languages()
	_ := find_language(langs, 'data.xyz', '') or { return }
	assert false, 'expected no language'
}

fn test_shebang_interpreter() {
	assert shebang_interpreter('#!/usr/bin/env python3') == 'python'
	assert shebang_interpreter('#!/bin/bash') == 'bash'
	assert shebang_interpreter('#!/usr/bin/python3.11') == 'python'
	assert shebang_interpreter('#!/usr/bin/env -S node --trace') == 'node'
	assert shebang_interpreter('#!/usr/bin/env') == ''
	assert shebang_interpreter('not a shebang') == ''
}

fn test_glob_match() {
	assert glob_match('*.v', 'main.v')
	assert !glob_match('*.v', 'sub/main.v')
	assert glob_match('**/*.v', 'sub/main.v')
	assert glob_match('doc/*.md', 'doc/a.md')
	assert !glob_match('doc/*.md', 'doc/sub/a.md')
	assert glob_match('a?c', 'abc')
	assert glob_match('**', 'a/b/c')
}

fn test_gitignore_rules() {
	rules := parse_gitignore('*.log\nbuild/\n!keep.log\n', '.')
	assert is_ignored(rules, './x.log', false)
	assert is_ignored(rules, './src/x.log', false)
	assert !is_ignored(rules, './keep.log', false)
	assert is_ignored(rules, './build', true)
	assert !is_ignored(rules, './build', false)
	assert !is_ignored(rules, './src/main.v', false)
}

fn test_is_binary() {
	assert is_binary('abc\x00def'.bytes())
	assert !is_binary('plain text'.bytes())
	assert !is_binary(''.bytes())
}

fn test_parse_scc_options_defaults() {
	opts := parse_scc_options([]) or { panic(err) }
	assert !opts.help
	assert !opts.by_file
	assert opts.format == 'tabular'
	assert opts.sort_key == 'code'
	assert !opts.sort_set
	assert opts.paths.len == 0
}

fn test_parse_scc_options_values() {
	opts := parse_scc_options(['--format=csv', '--sort', 'name', '--asc', '--by-file', '--exclude-dir',
		'node_modules', '--exclude-ext', '.py,rs', '--include-ext', 'v', '--no-ignore', '--hidden',
		'--no-cocomo', 'src']) or { panic(err) }
	assert opts.format == 'csv'
	assert opts.sort_key == 'name'
	assert opts.sort_set
	assert opts.asc
	assert opts.by_file
	assert opts.exclude_dirs.len == 1 && opts.exclude_dirs[0] == 'node_modules'
	assert opts.exclude_exts.len == 2 && opts.exclude_exts[0] == 'py'
	assert opts.include_exts.len == 1 && opts.include_exts[0] == 'v'
	assert opts.no_ignore
	assert opts.hidden
	assert opts.no_cocomo
	assert opts.paths.len == 1 && opts.paths[0] == 'src'
}

fn test_parse_scc_options_double_dash() {
	opts := parse_scc_options(['--', '-weird-path']) or { panic(err) }
	assert opts.paths.len == 1 && opts.paths[0] == '-weird-path'
}

fn test_parse_scc_options_invalid_format() {
	_ := parse_scc_options(['--format', 'yaml']) or { return }
	assert false, 'expected parse_scc_options to fail'
}

fn test_parse_scc_options_unknown() {
	_ := parse_scc_options(['--bogus']) or { return }
	assert false, 'expected parse_scc_options to fail'
}

fn test_add_commas() {
	assert add_commas(0) == '0'
	assert add_commas(999) == '999'
	assert add_commas(1000) == '1,000'
	assert add_commas(1234567) == '1,234,567'
}

fn test_aggregate_and_csv() {
	results := [
		FileCount{
			path:       'a.c'
			language:   'C'
			lines:      10
			code:       7
			comments:   2
			blanks:     1
			complexity: 3
		},
		FileCount{
			path:       'b.c'
			language:   'C'
			lines:      5
			code:       4
			comments:   0
			blanks:     1
			complexity: 1
		},
		FileCount{
			path:       'c.py'
			language:   'Python'
			lines:      20
			code:       15
			comments:   3
			blanks:     2
			complexity: 2
		},
	]
	totals := aggregate(results, 'code', false)
	assert totals.len == 2
	assert totals[0].name == 'Python'
	assert totals[1].name == 'C'
	assert totals[1].files == 2
	assert totals[1].lines == 15
	total := grand_total(totals)
	assert total.files == 3
	assert total.code == 26
	opts := SccOptions{
		no_cocomo: true
	}
	csv := format_csv(false, totals, results, total, opts)
	assert csv.contains('Language,Files,Lines,Code,Comments,Blanks,Complexity')
	assert csv.contains('Total,3,35,26,5,4,6')
	json := format_json(false, totals, results, total, opts)
	assert json.contains('"name":"Python"')
	assert json.contains('"name":"Total"')
}
