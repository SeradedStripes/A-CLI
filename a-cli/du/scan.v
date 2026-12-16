module du

import os

pub struct DuEntry {
pub mut:
	name     string
	path     string
	size     u64
	is_dir   bool
	children int
}

struct SizeAcc {
mut:
	total u64
}

fn is_symlink_mode(mode u32) bool {
	return mode & 0xF000 == 0xA000
}

fn is_dir_mode(mode u32) bool {
	return mode & 0xF000 == 0x4000
}

// dir_total_size returns the recursive size of a directory in bytes.
pub fn dir_total_size(path string) u64 {
	mut acc := SizeAcc{}
	dir_total_size_into(path, mut acc)
	return acc.total
}

fn dir_total_size_into(path string, mut acc SizeAcc) {
	entries := os.ls(path) or { return }
	for name in entries {
		full := '${path}/${name}'
		st := os.lstat(full) or { continue }
		if is_symlink_mode(st.mode) {
			continue
		}
		if is_dir_mode(st.mode) {
			dir_total_size_into(full, mut acc)
		} else {
			acc.total += u64(st.size)
		}
	}
}

// list_entries lists direct children of a directory with computed sizes.
pub fn list_entries(dir_path string) []DuEntry {
	mut out := []DuEntry{}
	entries := os.ls(dir_path) or { return out }
	for name in entries {
		full := '${dir_path}/${name}'
		st := os.lstat(full) or { continue }
		if is_symlink_mode(st.mode) {
			continue
		}
		if is_dir_mode(st.mode) {
			sz := dir_total_size(full)
			child_count := count_children(full)
			out << DuEntry{
				name:     name
				path:     full
				size:     sz
				is_dir:   true
				children: child_count
			}
		} else {
			out << DuEntry{
				name:     name
				path:     full
				size:     u64(st.size)
				is_dir:   false
				children: 0
			}
		}
	}
	return out
}

fn count_children(path string) int {
	entries := os.ls(path) or { return 0 }
	return entries.len
}
