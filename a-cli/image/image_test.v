module image

fn test_json_string_field() {
	assert json_string_field('{"url":"https://x/y.jpg","w":1}', 'url') == 'https://x/y.jpg'
	assert json_string_field('{"message":"https://x/d.jpg"}', 'message') == 'https://x/d.jpg'
	assert json_string_field('{"a":1}', 'url') == ''
	assert json_string_field('{"url":"https:\\/\\/x\\/y.jpg"}', 'url') == 'https://x/y.jpg'
	assert json_string_field('{"url":"a\\"b.jpg"}', 'url') == 'a"b.jpg'
}

fn test_parse_image_response_catapi() {
	source := ImageSource{
		name:  'TheCatAPI'
		kind:  .url_field
		field: 'url'
	}
	url, credit := parse_image_response('[{"id":"x","url":"https://cdn/cat.jpg"}]', source) or {
		panic(err)
	}
	assert url == 'https://cdn/cat.jpg'
	assert credit == ''
}

fn test_parse_image_response_dogceo() {
	source := ImageSource{
		name:  'Dog CEO'
		kind:  .message_field
		field: 'message'
	}
	url, _ := parse_image_response('{"message":"https://x/dog.jpg","status":"success"}',
		source) or { panic(err) }
	assert url == 'https://x/dog.jpg'
}

fn test_parse_image_response_nekosbest_credit() {
	source := ImageSource{
		name:  'nekos.best'
		kind:  .nekosbest
		field: 'url'
	}
	body := '{"results":[{"artist_name":"Ada","artist_href":"https://x/a","source_url":"https://x/src","url":"https://x/i.png"}]}'
	url, credit := parse_image_response(body, source) or { panic(err) }
	assert url == 'https://x/i.png'
	assert credit == 'Artist Ada - https://x/src'
}

fn test_parse_image_response_missing_url() {
	source := ImageSource{
		name:  'Test'
		kind:  .url_field
		field: 'url'
	}
	_, _ := parse_image_response('{"nope":1}', source) or { return }
	assert false, 'expected parse_image_response to fail'
}

fn test_normalize_subject() {
	assert normalize_subject('cat') or { panic(err) } == 'cat'
	assert normalize_subject('CATGIRL') or { panic(err) } == 'catgirl'
	assert normalize_subject('anything') or { panic(err) } == 'anything'
	assert normalize_subject('random') or { panic(err) } == 'anything'
	assert normalize_subject('any') or { panic(err) } == 'anything'
}

fn test_normalize_subject_unknown() {
	_ := normalize_subject('dragons') or { return }
	assert false, 'expected normalize_subject to fail'
}

fn test_sources_for() {
	assert sources_for('cat').len == 1
	assert sources_for('cat')[0].name == 'TheCatAPI'
	assert sources_for('dog')[0].field == 'message'
	assert sources_for('catgirl').len == 2
	assert sources_for('femboy').len == 2
	assert sources_for('femboy')[0].name == 'nekos.life'
	assert sources_for('bogus').len == 0
}

fn test_detect_protocol_from() {
	assert detect_protocol_from(map[string]string{
		'TERM': 'xterm-kitty'
	}) == .kitty
	assert detect_protocol_from(map[string]string{
		'TERM_PROGRAM': 'iTerm.app'
	}) == .iterm2
	assert detect_protocol_from(map[string]string{
		'TERM_PROGRAM': 'vscode'
	}) == .iterm2
	assert detect_protocol_from(map[string]string{
		'TERM_PROGRAM': 'ghostty'
	}) == .kitty
	assert detect_protocol_from(map[string]string{
		'WEZTERM_PANE': '1'
	}) == .kitty
	assert detect_protocol_from(map[string]string{
		'KONSOLE_VERSION': '241200'
	}) == .kitty
	assert detect_protocol_from(map[string]string{
		'TERM': 'xterm-256color'
	}) == .none
	assert detect_protocol_from(map[string]string{}) == .none
}

fn test_kitty_escape_small() {
	esc := kitty_escape('hi'.bytes(), 40, 10)
	assert esc.starts_with('\x1b_Gf=100,t=d,a=T,c=40,r=10,m=0;')
	assert esc.ends_with('\x1b\\')
	assert esc.contains('aGk=')
	assert kitty_escape([], 40, 10) == ''
	assert kitty_escape('hi'.bytes(), 0, 10) == ''
}

fn test_kitty_escape_chunked() {
	mut data := []u8{}
	for _ in 0 .. 10000 {
		data << 97
	}
	esc := kitty_escape(data, 40, 10)
	assert esc.contains('\x1b_Gf=100,t=d,a=T,c=40,r=10,m=1;')
	assert esc.contains('\x1b_Gm=1;')
	assert esc.ends_with('\x1b\\')
	count := esc.count('\x1b_G')
	// Every chunk must be terminated with ESC backslash or kitty rejects it.
	assert esc.count('\x1b\\') == count
	assert count >= 3
}

fn test_iterm2_escape() {
	esc := iterm2_escape('hi'.bytes(), 40)
	assert esc.starts_with('\x1b]1337;File=name=image;size=2;width=40:')
	assert esc.ends_with('\x07')
	assert esc.contains('aGk=')
	assert iterm2_escape([], 40) == ''
}

fn test_image_rows() {
	assert image_rows(40, 400, 400, 30) == 20
	assert image_rows(40, 800, 400, 30) == 10
	assert image_rows(40, 100, 800, 30) == 24
	assert image_rows(40, 0, 400, 30) == 1
	assert image_rows(0, 100, 100, 30) == 1
}

fn test_extension_and_magic() {
	assert extension_for('https://x/cat.JPG?size=1', 'x'.bytes()) == 'jpg'
	assert extension_for('https://x/img', [0xff, 0xd8, 0xff]) == 'jpg'
	assert extension_for('https://x/img', [0x89, 0x50, 0x4e, 0x47]) == 'png'
	assert extension_for('https://x/img', 'plain'.bytes()) == 'bin'
	assert is_png([0x89, 0x50, 0x4e, 0x47])
	assert !is_png('nope'.bytes())
}

fn test_half_blocks_from_pixels() {
	// 2x2 RGBA: top row red and green, bottom row blue and white.
	pixels := [
		u8(255),
		0,
		0,
		255,
		0,
		255,
		0,
		255,
		0,
		0,
		255,
		255,
		255,
		255,
		255,
		255,
	]
	out := half_blocks_from_pixels(pixels, 2, 2, 2, 40)
	assert out.contains('▀')
	assert out.contains('38;2;255;0;0')
	assert out.contains('48;2;0;0;255')
	assert out.contains('38;2;0;255;0')
	assert out.ends_with('\x1b[0m\n')
	assert half_blocks_from_pixels([], 0, 2, 2, 40) == ''
	assert half_blocks_from_pixels(pixels, 2, 2, 0, 40) == ''
}

fn test_half_block_rows() {
	assert half_block_rows(400, 400, 40, 40) == 20
	assert half_block_rows(800, 400, 40, 40) == 10
	assert half_block_rows(100, 800, 40, 12) == 6
	assert half_block_rows(0, 400, 40, 40) == 0
}

fn test_parse_image_options() {
	opts := parse_image_options(['of', 'cat']) or { panic(err) }
	assert opts.subject == 'cat'
	assert !opts.help
	opts2 := parse_image_options(['dog']) or { panic(err) }
	assert opts2.subject == 'dog'
	opts3 := parse_image_options(['of', 'catgirl', '--width', '40', '--no-display',
		'--download=/tmp/imgs']) or { panic(err) }
	assert opts3.subject == 'catgirl'
	assert opts3.width == 40
	assert opts3.no_display
	assert opts3.download_dir == '/tmp/imgs'
}

fn test_parse_image_options_errors() {
	_ := parse_image_options([]) or { return }
	assert false, 'expected missing subject error'
}

fn test_parse_image_options_unknown_subject() {
	_ := parse_image_options(['of', 'dragons']) or { return }
	assert false, 'expected unknown subject error'
}
