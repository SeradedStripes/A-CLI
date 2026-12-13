module scc

import os

struct IgnoreRule {
	base     string
	pattern  string
	negated  bool
	dir_only bool
	anchored bool
}

struct WalkOptions {
	langs          []LangDef
	exclude_dirs   []string
	exclude_exts   []string
	include_exts   []string
	respect_ignore bool
	include_hidden bool
}

fn walk_join(dir string, name string) string {
	if dir == '.' || dir == '' {
		return './${name}'
	}
	if dir.ends_with('/') {
		return '${dir}${name}'
	}
	return '${dir}/${name}'
}

fn path_relative_to(base string, path string) string {
	// Returns path relative to base, or an impossible prefix when outside.
	b := if base == '.' { '.' } else { base.trim_right('/') }
	if path == b {
		return ''
	}
	prefix := '${b}/'
	if path.starts_with(prefix) {
		return path[prefix.len..]
	}
	if b == '.' && !path.starts_with('/') && !path.starts_with('../') {
		return if path.starts_with('./') { path[2..] } else { path }
	}
	return '\x00outside'
}

fn parse_gitignore(content string, base string) []IgnoreRule {
	mut rules := []IgnoreRule{}
	for raw_line in content.split('\n') {
		mut line := raw_line.trim_space()
		if line == '' || line.starts_with('#') {
			continue
		}
		mut negated := false
		if line.starts_with('!') {
			negated = true
			line = line[1..]
		}
		mut dir_only := false
		if line.ends_with('/') {
			dir_only = true
			line = line.trim_right('/')
		}
		if line == '' {
			continue
		}
		anchored := line.contains('/')
		line = line.trim_left('/')
		rules << IgnoreRule{
			base:     base
			pattern:  line
			negated:  negated
			dir_only: dir_only
			anchored: anchored
		}
	}
	return rules
}

fn load_ignore_rules(dir string, existing []IgnoreRule) []IgnoreRule {
	mut rules := existing.clone()
	content := os.read_file(walk_join(dir, '.gitignore')) or { return rules }
	rules << parse_gitignore(content, dir)
	return rules
}

fn is_ignored(rules []IgnoreRule, path string, is_dir bool) bool {
	mut ignored := false
	for rule in rules {
		rel := path_relative_to(rule.base, path)
		if rel == '\x00outside' || rel == '' {
			continue
		}
		if rule.dir_only && !is_dir {
			continue
		}
		matched := if rule.anchored {
			glob_match(rule.pattern, rel)
		} else {
			glob_match(rule.pattern, base_name(rel))
		}
		if matched {
			ignored = !rule.negated
		}
	}
	return ignored
}

fn glob_match(pattern string, s string) bool {
	pats := pattern.split('/')
	segs := s.split('/')
	return match_segments(pats, segs)
}

fn match_segments(pats []string, segs []string) bool {
	if pats.len == 0 {
		return segs.len == 0
	}
	if pats[0] == '**' {
		for skip in 0 .. segs.len + 1 {
			if match_segments(pats[1..], segs[skip..]) {
				return true
			}
		}
		return false
	}
	if segs.len == 0 {
		return false
	}
	if !wild_match(pats[0], segs[0]) {
		return false
	}
	return match_segments(pats[1..], segs[1..])
}

fn wild_match(pattern string, s string) bool {
	mut p := 0
	mut t := 0
	mut star_p := -1
	mut star_t := 0
	for t < s.len {
		if p < pattern.len && (pattern[p] == 63 || pattern[p] == s[t]) {
			p++
			t++
		} else if p < pattern.len && pattern[p] == 42 {
			star_p = p
			star_t = t
			p++
		} else if star_p >= 0 {
			p = star_p + 1
			star_t++
			t = star_t
		} else {
			return false
		}
	}
	for p < pattern.len && pattern[p] == 42 {
		p++
	}
	return p == pattern.len
}

fn ext_excluded(path string, opts WalkOptions) bool {
	ext := extension_of(base_name(path)).to_lower()
	if ext != '' && ext in opts.exclude_exts {
		return true
	}
	if opts.include_exts.len > 0 && ext != '' && ext !in opts.include_exts {
		return true
	}
	return false
}

fn walk_dir(dir string, opts WalkOptions, rules []IgnoreRule, mut out []string) {
	mut entries := os.ls(dir) or { return }
	entries.sort()
	mut dir_rules := rules.clone()
	if opts.respect_ignore {
		dir_rules = load_ignore_rules(dir, rules)
	}
	for name in entries {
		if name == '.git' || name == '.hg' || name == '.svn' {
			continue
		}
		path := walk_join(dir, name)
		is_dir := os.is_dir(path) && !os.is_link(path)
		hidden := name.starts_with('.')
		if is_dir {
			if name in opts.exclude_dirs {
				continue
			}
			if hidden && !opts.include_hidden {
				continue
			}
			if opts.respect_ignore && is_ignored(dir_rules, path, true) {
				continue
			}
			walk_dir(path, opts, dir_rules, mut out)
		} else if os.is_file(path) {
			if hidden && !opts.include_hidden {
				continue
			}
			if opts.respect_ignore && is_ignored(dir_rules, path, false) {
				continue
			}
			if ext_excluded(path, opts) {
				continue
			}
			out << path
		}
	}
}

fn collect_files(roots []string, opts WalkOptions) ![]string {
	mut out := []string{}
	mut seen := map[string]bool{}
	for root in roots {
		if !os.exists(root) {
			return error('path not found: `${root}`.')
		}
		if os.is_file(root) {
			if root !in seen {
				seen[root] = true
				out << root
			}
		} else if os.is_dir(root) {
			mut found := []string{}
			walk_dir(root, opts, []IgnoreRule{}, mut found)
			for path in found {
				if path !in seen {
					seen[path] = true
					out << path
				}
			}
		} else {
			return error('not a file or directory: `${root}`.')
		}
	}
	return out
}

fn count_paths(paths []string, langs []LangDef) ([]FileCount, int) {
	mut results := []FileCount{}
	mut binaries := 0
	for path in paths {
		content := os.read_file(path) or { continue }
		data := content.bytes()
		if is_binary(data) {
			binaries++
			continue
		}
		lang := find_language(langs, path, first_line_of(content)) or { continue }
		lines, code, comments, blanks, complexity := count_content(content, lang)
		results << FileCount{
			path:       path
			language:   lang.name
			lines:      lines
			code:       code
			comments:   comments
			blanks:     blanks
			complexity: complexity
		}
	}
	return results, binaries
}
