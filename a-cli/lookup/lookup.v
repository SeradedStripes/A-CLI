module lookup

import net.http
import time

// cmd_lookup runs the lookup command.
pub fn cmd_lookup(args []string) ! {
	if args.len == 0 {
		print_lookup_help()
		return
	}
	mut mode := args[0].to_lower()
	rest := args[1..]
	match mode {
		'dict', 'dictionary' {
			if rest.len == 0 {
				return error('missing word. usage: a lookup dict <word>')
			}
			word := rest.join(' ')
			lookup_dict(word)!
		}
		'weather' {
			if rest.len == 0 {
				return error('missing place. usage: a lookup weather <place>')
			}
			place := rest.join(' ')
			lookup_weather(place)!
		}
		'-h', '--help', '-help', 'help' {
			print_lookup_help()
		}
		else {
			return error('unknown lookup mode `${mode}`.')
		}
	}
}

fn http_get(url string) !http.Response {
	return http.fetch(http.FetchConfig{
		url:           url
		user_agent:    'a-cli/0.0.1 (lookup command)'
		read_timeout:  15 * time.second
		write_timeout: 15 * time.second
	})
}

fn json_string_field(body string, field string) string {
	key := '"${field}"'
	key_idx := body.index(key) or { return '' }
	rest := body[key_idx + key.len..]
	colon := rest.index(':') or { return '' }
	rest2 := rest[colon + 1..]
	start := rest2.index('"') or { return '' }
	mut out := ''
	mut i := start + 1
	for i < rest2.len {
		c := rest2[i]
		if c == 92 && i + 1 < rest2.len {
			next := rest2[i + 1]
			if next == 110 {
				out += '\n'
			} else if next == 116 {
				out += '\t'
			} else if next == 114 {
				out += '\r'
			} else {
				out += next.ascii_str()
			}
			i += 2
			continue
		}
		if c == 34 {
			break
		}
		out += c.ascii_str()
		i++
	}
	return out
}

fn lookup_dict(word string) ! {
	url := 'https://api.dictionaryapi.dev/api/v2/entries/en/${word.replace(' ', '%20')}'
	resp := http_get(url) or { return error('failed to fetch definition: ${err}') }
	if resp.status_code == 404 {
		return error('no definition found for `${word}`.')
	}
	if resp.status_code != 200 {
		return error('dictionary API returned HTTP ${resp.status_code}.')
	}
	body := resp.body
	w := json_string_field(body, 'word')
	phonetic := json_string_field(body, 'phonetic')
	if w != '' {
		print('Word: ${w}')
		if phonetic != '' {
			print('  (${phonetic})')
		}
		println('')
	}
	mut count := 0
	mut search_from := 0
	for count < 5 {
		key := '"definition":"'
		idx := body[search_from..].index(key) or { break }
		def_start := search_from + idx + key.len
		mut def_out := ''
		mut i := def_start
		for i < body.len {
			c := body[i]
			if c == 92 && i + 1 < body.len {
				next := body[i + 1]
				if next == 110 {
					def_out += ' '
				} else if next == 116 {
					def_out += ' '
				} else if next == 114 {
					def_out += ' '
				} else if next == 34 {
					def_out += '"'
					i += 2
					continue
				} else {
					def_out += next.ascii_str()
				}
				i += 2
				continue
			}
			if c == 34 {
				break
			}
			def_out += c.ascii_str()
			i++
		}
		if def_out != '' {
			count++
			println('${count}. ${def_out}')
		}
		search_from = i + 1
		if search_from >= body.len {
			break
		}
	}
	if count == 0 {
		println('No definitions found in response.')
	}
}

fn lookup_weather(place string) ! {
	// wttr.in JSON format
	encoded := place.replace(' ', '+')
	url := 'https://wttr.in/${encoded}?format=j1'
	resp := http_get(url) or { return error('failed to fetch weather: ${err}') }
	if resp.status_code != 200 {
		return error('weather service returned HTTP ${resp.status_code}.')
	}
	body := resp.body
	temp := json_string_field(body, 'temp_C')
	feels := json_string_field(body, 'FeelsLikeC')
	humidity := json_string_field(body, 'humidity')
	wind := json_string_field(body, 'windspeedKmph')
	// weatherDesc is nested: "weatherDesc":[{"value":"..."}]
	mut desc := ''
	if idx := body.index('"weatherDesc"') {
		rest := body[idx..]
		if vidx := rest.index('"value"') {
			desc = json_string_field(rest[vidx..], 'value')
		}
	}
	if temp == '' && desc == '' {
		return error('could not parse weather data for `${place}`.')
	}
	println('Weather for: ${place}')
	if desc != '' {
		println('Condition: ${desc}')
	}
	if temp != '' {
		println('Temperature: ${temp}°C')
	}
	if feels != '' {
		println('Feels like: ${feels}°C')
	}
	if humidity != '' {
		println('Humidity: ${humidity}%')
	}
	if wind != '' {
		println('Wind: ${wind} km/h')
	}
}

// print_lookup_help prints the lookup manual.
pub fn print_lookup_help() {
	println('a lookup - Look up things by mode.')
	println('')
	println('Usage: a lookup <mode> <thing>')
	println('')
	println('Modes:')
	println('  dict, dictionary <word>   Look up a word definition.')
	println('  weather <place>           Show current weather for a place.')
	println('')
	println('Examples:')
	println('  a lookup dict hello')
	println('  a lookup weather "New York"')
}
