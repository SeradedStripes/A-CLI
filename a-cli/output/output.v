module output

// cmd_output runs the output command.
pub fn cmd_output(args []string) ! {
	for arg in args {
		if arg == '-h' || arg == '--help' || arg == '-help' || arg == 'help' {
			print_output_help()
			return
		}
	}
	println('https://hackclub.enterprise.slack.com/archives/C07TCQ45NTS/p1790691255153049')
}

// print_output_help prints the output manual.
pub fn print_output_help() {
	println('a output - Print a link.')
	println('')
	println('Usage: a output')
}
