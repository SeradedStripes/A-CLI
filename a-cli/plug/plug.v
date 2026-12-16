module plug

// cmd_plug runs the plug command.
pub fn cmd_plug(args []string) ! {
	for arg in args {
		if arg == '-h' || arg == '--help' || arg == '-help' || arg == 'help' {
			print_plug_help()
			return
		}
	}
	println('https://voyage.hackclub.com/projects/866')
}

// print_plug_help prints the plug manual.
pub fn print_plug_help() {
	println('a plug - Print a link.')
	println('')
	println('Usage: a plug')
}
