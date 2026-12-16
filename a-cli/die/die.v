module die

import rand

struct DieOptions {
mut:
	help  bool
	sides int = 6
	count int = 1
}

// cmd_die rolls dice.
pub fn cmd_die(args []string) ! {
	opts := parse_die_options(args)!
	if opts.help {
		print_die_help()
		return
	}
	if opts.sides < 2 {
		return error('sides must be at least 2.')
	}
	if opts.count < 1 {
		return error('count must be at least 1.')
	}
	if opts.count == 1 {
		roll := rand.intn(opts.sides)! + 1
		println('${roll}')
		return
	}
	mut rolls := []int{}
	mut sum := 0
	for _ in 0 .. opts.count {
		r := rand.intn(opts.sides)! + 1
		rolls << r
		sum += r
	}
	for i, r in rolls {
		if i > 0 {
			print(' ')
		}
		print('${r}')
	}
	println('')
	println('sum: ${sum}')
}

fn parse_die_options(args []string) !DieOptions {
	mut opts := DieOptions{}
	mut positional := []string{}
	for arg in args {
		match arg {
			'-h', '--help', '-help', 'help' {
				opts.help = true
				return opts
			}
			else {
				if arg.starts_with('-') {
					return error('unknown option `${arg}`.')
				}
				positional << arg
			}
		}
	}
	if positional.len == 0 {
		return opts
	}
	if positional.len == 1 {
		arg := positional[0]
		// Support NdM or dM
		lower := arg.to_lower()
		if lower.contains('d') {
			parts := lower.split('d')
			if parts.len != 2 {
				return error('invalid dice notation `${arg}`.')
			}
			count_str := parts[0]
			sides_str := parts[1]
			mut count := 1
			if count_str != '' {
				count = count_str.int()
			}
			sides := sides_str.int()
			if count <= 0 {
				return error('invalid count in `${arg}`.')
			}
			if sides <= 0 {
				return error('invalid sides in `${arg}`.')
			}
			opts.count = count
			opts.sides = sides
			return opts
		}
		opts.sides = arg.int()
		if opts.sides <= 0 {
			return error('invalid sides `${arg}`.')
		}
		return opts
	}
	if positional.len == 2 {
		opts.count = positional[0].int()
		opts.sides = positional[1].int()
		if opts.count <= 0 {
			return error('invalid count `${positional[0]}`.')
		}
		if opts.sides <= 0 {
			return error('invalid sides `${positional[1]}`.')
		}
		return opts
	}
	return error('too many arguments.')
}

// print_die_help prints the die manual.
pub fn print_die_help() {
	println('a die - Roll dice.')
	println('')
	println('Usage: a die [sides]')
	println('       a die [count] [sides]')
	println('       a die <NdM>        e.g. 2d6, d20')
	println('')
	println('Examples:')
	println('  a die        Roll a 6-sided die.')
	println('  a die 20     Roll a 20-sided die.')
	println('  a die 2 6    Roll 2 six-sided dice.')
	println('  a die 2d6    Roll 2 six-sided dice.')
	println('  a die d20    Roll a 20-sided die.')
}
