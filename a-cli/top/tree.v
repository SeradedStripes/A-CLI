module top

import arrays

struct TreeRow {
	proc         ProcInfo
	prefix       string
	full_command string
	depth        int
	has_children bool
	collapsed    bool
}

struct TreeStackItem {
	proc            ProcInfo
	ancestor_prefix string
	depth           int
	is_last         bool
}

fn visible_procs(procs []ProcInfo, filter string, user_filter string) []ProcInfo {
	mut out := []ProcInfo{}
	needle := filter.to_lower()
	for p in procs {
		if user_filter != '' && p.user != user_filter {
			continue
		}
		if needle != '' {
			haystack := '${p.pid} ${p.command.to_lower()}'
			if !haystack.contains(needle) {
				continue
			}
		}
		out << p
	}
	return out
}

fn sort_procs(mut procs []ProcInfo, sort TopSort, descending bool) {
	// Pre-sort by PID so equal keys keep PID order through the stable sort.
	procs.sort(a.pid < b.pid)
	match sort {
		.cpu {
			if descending {
				arrays.stable_sort(mut procs, fn (a ProcInfo, b ProcInfo) bool {
					return a.cpu_pct > b.cpu_pct
				})
			} else {
				arrays.stable_sort(mut procs, fn (a ProcInfo, b ProcInfo) bool {
					return a.cpu_pct < b.cpu_pct
				})
			}
		}
		.mem {
			if descending {
				arrays.stable_sort(mut procs, fn (a ProcInfo, b ProcInfo) bool {
					return a.mem_pct > b.mem_pct
				})
			} else {
				arrays.stable_sort(mut procs, fn (a ProcInfo, b ProcInfo) bool {
					return a.mem_pct < b.mem_pct
				})
			}
		}
		.pid {
			if descending {
				procs.sort(a.pid > b.pid)
			} else {
				procs.sort(a.pid < b.pid)
			}
		}
		.time {
			if descending {
				arrays.stable_sort(mut procs, fn (a ProcInfo, b ProcInfo) bool {
					return a.time_jiffies > b.time_jiffies
				})
			} else {
				arrays.stable_sort(mut procs, fn (a ProcInfo, b ProcInfo) bool {
					return a.time_jiffies < b.time_jiffies
				})
			}
		}
		.name {
			if descending {
				arrays.stable_sort(mut procs, fn (a ProcInfo, b ProcInfo) bool {
					return a.command.to_lower() > b.command.to_lower()
				})
			} else {
				arrays.stable_sort(mut procs, fn (a ProcInfo, b ProcInfo) bool {
					return a.command.to_lower() < b.command.to_lower()
				})
			}
		}
	}
}

fn build_view_rows(procs []ProcInfo, filter string, user_filter string, sort TopSort, descending bool, tree bool, collapsed map[int]bool) []TreeRow {
	mut filtered := visible_procs(procs, filter, user_filter)
	if tree {
		return build_tree_rows(filtered, sort, descending, collapsed)
	}
	sort_procs(mut filtered, sort, descending)
	mut rows := []TreeRow{}
	for p in filtered {
		rows << TreeRow{
			proc:         p
			prefix:       ''
			full_command: p.command
			depth:        0
			has_children: false
			collapsed:    false
		}
	}
	return rows
}

fn build_tree_rows(procs []ProcInfo, sort TopSort, descending bool, collapsed map[int]bool) []TreeRow {
	mut by_pid := map[int]ProcInfo{}
	for p in procs {
		by_pid[p.pid] = p
	}
	mut children := map[int][]ProcInfo{}
	mut roots := []ProcInfo{}
	for p in procs {
		if p.ppid != 0 && p.ppid != p.pid && p.ppid in by_pid {
			children[p.ppid] << p
		} else {
			roots << p
		}
	}
	sort_procs(mut roots, sort, descending)
	for key in children.keys() {
		mut kids := children[key]
		sort_procs(mut kids, sort, descending)
		children[key] = kids
	}
	mut rows := []TreeRow{}
	mut seen := map[int]bool{}
	mut stack := []TreeStackItem{}
	for i := roots.len - 1; i >= 0; i-- {
		stack << TreeStackItem{
			proc:            roots[i]
			ancestor_prefix: ''
			depth:           0
			is_last:         i == roots.len - 1
		}
	}
	for stack.len > 0 {
		item := stack[stack.len - 1]
		stack = stack[..stack.len - 1]
		p := item.proc
		if p.pid in seen {
			continue
		}
		seen[p.pid] = true
		kids := children[p.pid] or { []ProcInfo{} }
		has_children := kids.len > 0
		is_collapsed := has_children && collapsed[p.pid]
		mut connector := ''
		if item.depth > 0 {
			connector = if item.is_last { '└─ ' } else { '├─ ' }
		}
		prefix := item.ancestor_prefix + connector
		mut full := prefix + p.command
		if is_collapsed {
			full += ' [+]'
		}
		rows << TreeRow{
			proc:         p
			prefix:       prefix
			full_command: full
			depth:        item.depth
			has_children: has_children
			collapsed:    is_collapsed
		}
		if has_children && !is_collapsed {
			mut child_prefix := item.ancestor_prefix
			if item.depth > 0 {
				child_prefix += if item.is_last { '    ' } else { '│   ' }
			}
			for i := kids.len - 1; i >= 0; i-- {
				stack << TreeStackItem{
					proc:            kids[i]
					ancestor_prefix: child_prefix
					depth:           item.depth + 1
					is_last:         i == kids.len - 1
				}
			}
		}
	}
	return rows
}
