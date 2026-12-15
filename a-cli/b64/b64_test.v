module b64

fn test_encode_b64() {
	assert encode_b64('hello'.bytes(), false) == 'aGVsbG8='
	assert encode_b64(''.bytes(), false) == ''
	assert encode_b64('f'.bytes(), false) == 'Zg=='
	assert encode_b64('fo'.bytes(), false) == 'Zm8='
	assert encode_b64('foo'.bytes(), false) == 'Zm9v'
}

fn test_encode_b64_url() {
	// 0xfb 0xff is '+/8=' in standard base64 and '-_8=' in URL-safe.
	assert encode_b64([0xfb, 0xff], false) == '+/8='
	assert encode_b64([0xfb, 0xff], true) == '-_8='
}

fn test_decode_b64() {
	assert decode_b64('aGVsbG8='.bytes(), false) or { panic(err) } == 'hello'
	assert decode_b64('aGVs\nbG8=\n'.bytes(), false) or { panic(err) } == 'hello'
	assert decode_b64('-_8='.bytes(), true) or { panic(err) }.bytes() == [u8(251), u8(255)]
	assert decode_b64(''.bytes(), false) or { panic(err) } == ''
}

fn test_decode_b64_invalid() {
	_ := decode_b64('abc'.bytes(), false) or { return }
	assert false, 'expected decode_b64 to fail on bad length'
}

fn test_decode_b64_invalid_char() {
	_ := decode_b64('ab$='.bytes(), false) or { return }
	assert false, 'expected decode_b64 to fail on bad char'
}

fn test_decode_b64_padding_in_middle() {
	_ := decode_b64('ab=c'.bytes(), false) or { return }
	assert false, 'expected decode_b64 to fail on mid padding'
}

fn test_decode_b64_wrong_alphabet() {
	// '+' and '/' are invalid in URL-safe mode.
	_ := decode_b64('+/8='.bytes(), true) or { return }
	assert false, 'expected decode_b64 to fail on wrong alphabet'
}

fn test_parse_b64_options_defaults() {
	opts := parse_b64_options([]) or { panic(err) }
	assert !opts.help
	assert !opts.decode
	assert !opts.url
	assert opts.input == ''
}

fn test_parse_b64_options_values() {
	opts := parse_b64_options(['dec', '--url', 'SGVsbG8=']) or { panic(err) }
	assert opts.decode
	assert opts.url
	assert opts.input == 'SGVsbG8='
	opts2 := parse_b64_options(['enc', 'hello']) or { panic(err) }
	assert !opts2.decode
	assert opts2.input == 'hello'
	opts3 := parse_b64_options(['--text', 'hi', '--file', 'x.bin']) or { panic(err) }
	assert opts3.has_text && opts3.text == 'hi'
	assert opts3.file == 'x.bin'
}

fn test_parse_b64_options_two_inputs() {
	_ := parse_b64_options(['one', 'two']) or { return }
	assert false, 'expected parse_b64_options to fail'
}

fn test_parse_b64_options_unknown() {
	_ := parse_b64_options(['--bogus']) or { return }
	assert false, 'expected parse_b64_options to fail'
}
