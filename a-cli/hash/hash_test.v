module hash

fn test_hex_digest_vectors() {
	assert hex_digest('abc'.bytes(), 'sha256') == 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'
	assert hex_digest('abc'.bytes(), 'md5') == '900150983cd24fb0d6963f7d28e17f72'
	assert hex_digest('abc'.bytes(), 'sha1') == 'a9993e364706816aba3e25717850c26c9cd0d89d'
	assert hex_digest('abc'.bytes(), 'sha512') == 'ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f'
	assert hex_digest(''.bytes(), 'sha256') == 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855'
}

fn test_parse_hash_options_defaults() {
	opts := parse_hash_options([]) or { panic(err) }
	assert !opts.help
	assert opts.algo == 'sha256'
	assert !opts.has_text
	assert opts.files.len == 0
}

fn test_parse_hash_options_values() {
	opts := parse_hash_options(['--algo=md5', '--text', 'hello', 'file.txt']) or { panic(err) }
	assert opts.algo == 'md5'
	assert opts.has_text && opts.text == 'hello'
	assert opts.files.len == 1 && opts.files[0] == 'file.txt'
}

fn test_parse_hash_options_dash_file() {
	opts := parse_hash_options(['-']) or { panic(err) }
	assert opts.files.len == 1 && opts.files[0] == '-'
}

fn test_parse_hash_options_invalid_algo() {
	_ := parse_hash_options(['--algo', 'crc32']) or { return }
	assert false, 'expected parse_hash_options to fail'
}

fn test_parse_hash_options_missing_value() {
	_ := parse_hash_options(['--algo']) or { return }
	assert false, 'expected parse_hash_options to fail'
}

fn test_parse_hash_options_unknown() {
	_ := parse_hash_options(['--bogus']) or { return }
	assert false, 'expected parse_hash_options to fail'
}
