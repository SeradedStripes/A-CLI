module help

fn test_parse_help_topic_none() {
	assert parse_help_topic([]) or { panic(err) } == ''
}

fn test_parse_help_topic_command() {
	assert parse_help_topic(['top']) or { panic(err) } == 'top'
	assert parse_help_topic(['TOP']) or { panic(err) } == 'top'
	assert parse_help_topic(['help']) or { panic(err) } == 'help'
	assert parse_help_topic(['scc']) or { panic(err) } == 'scc'
	assert parse_help_topic(['fetch']) or { panic(err) } == 'fetch'
	assert parse_help_topic(['image']) or { panic(err) } == 'image'
	assert parse_help_topic(['hash']) or { panic(err) } == 'hash'
	assert parse_help_topic(['b64']) or { panic(err) } == 'b64'
	assert parse_help_topic(['ports']) or { panic(err) } == 'ports'
	assert parse_help_topic(['du']) or { panic(err) } == 'du'
	assert parse_help_topic(['die']) or { panic(err) } == 'die'
	assert parse_help_topic(['lookup']) or { panic(err) } == 'lookup'
	assert parse_help_topic(['output']) or { panic(err) } == 'output'
	assert parse_help_topic(['plug']) or { panic(err) } == 'plug'
	assert parse_help_topic(['repl']) or { panic(err) } == 'repl'
	assert parse_help_topic(['speed']) or { panic(err) } == 'speed'
}

fn test_parse_help_topic_flags() {
	assert parse_help_topic(['-h']) or { panic(err) } == ''
	assert parse_help_topic(['--help']) or { panic(err) } == ''
}

fn test_parse_help_topic_unknown() {
	_ := parse_help_topic(['bogus']) or { return }
	assert false, 'expected parse_help_topic to fail'
}

fn test_parse_help_topic_too_many() {
	_ := parse_help_topic(['top', 'extra']) or { return }
	assert false, 'expected parse_help_topic to fail'
}
