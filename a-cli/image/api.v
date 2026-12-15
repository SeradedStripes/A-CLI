module image

import net.http
import time

enum SourceKind {
	url_field
	message_field
	nekosbest
}

struct ImageSource {
	name  string
	url   string
	kind  SourceKind
	field string
}

struct ImageResult {
	url    string
	source string
	credit string
}

fn image_subjects() []string {
	return ['cat', 'dog', 'kitty', 'catgirl', 'catboy', 'femboy', 'tomboy']
}

fn normalize_subject(raw string) !string {
	subject := raw.trim_space().to_lower()
	if subject == 'any' || subject == 'random' {
		return 'anything'
	}
	if subject == 'anything' || subject in image_subjects() {
		return subject
	}
	return error('unknown subject `${raw}`. Run `a image --help` for subjects.')
}

fn resolve_subject(subject string) string {
	if subject != 'anything' {
		return subject
	}
	subjects := image_subjects()
	idx := int(time.now().unix_nano() % i64(subjects.len))
	return subjects[idx]
}

fn sources_for(subject string) []ImageSource {
	match subject {
		'cat' {
			return [
				ImageSource{
					name:  'TheCatAPI'
					url:   'https://api.thecatapi.com/v1/images/search?limit=1'
					kind:  .url_field
					field: 'url'
				},
			]
		}
		'dog' {
			return [
				ImageSource{
					name:  'Dog CEO'
					url:   'https://dog.ceo/api/breeds/image/random'
					kind:  .message_field
					field: 'message'
				},
			]
		}
		'kitty' {
			return [
				ImageSource{
					name:  'nekos.best'
					url:   'https://nekos.best/api/v2/neko?amount=1'
					kind:  .nekosbest
					field: 'url'
				},
				ImageSource{
					name:  'Nekosia'
					url:   'https://api.nekosia.cat/api/v1/images/catgirl'
					kind:  .url_field
					field: 'url'
				},
			]
		}
		'catgirl' {
			return [
				ImageSource{
					name:  'Nekosia'
					url:   'https://api.nekosia.cat/api/v1/images/catgirl'
					kind:  .url_field
					field: 'url'
				},
				ImageSource{
					name:  'nekos.best'
					url:   'https://nekos.best/api/v2/neko?amount=1'
					kind:  .nekosbest
					field: 'url'
				},
			]
		}
		'catboy' {
			return [
				ImageSource{
					name:  'Nekosia'
					url:   'https://api.nekosia.cat/api/v1/images/catboy'
					kind:  .url_field
					field: 'url'
				},
				ImageSource{
					name:  'nekos.best'
					url:   'https://nekos.best/api/v2/husbando?amount=1'
					kind:  .nekosbest
					field: 'url'
				},
			]
		}
		'femboy' {
			return [
				ImageSource{
					name:  'nekos.life'
					url:   'https://nekos.life/api/v2/img/femboy'
					kind:  .url_field
					field: 'url'
				},
				ImageSource{
					name:  'nekos.best'
					url:   'https://nekos.best/api/v2/husbando?amount=1'
					kind:  .nekosbest
					field: 'url'
				},
			]
		}
		'tomboy' {
			return [
				ImageSource{
					name:  'nekos.life'
					url:   'https://nekos.life/api/v2/img/tomboy'
					kind:  .url_field
					field: 'url'
				},
				ImageSource{
					name:  'nekos.best'
					url:   'https://nekos.best/api/v2/waifu?amount=1'
					kind:  .nekosbest
					field: 'url'
				},
			]
		}
		else {
			return []
		}
	}
}

fn http_get(url string) !http.Response {
	return http.fetch(http.FetchConfig{
		url:           url
		user_agent:    'a-cli/0.0.1 (image command)'
		read_timeout:  15 * time.second
		write_timeout: 15 * time.second
	})
}

// json_string_field extracts the first string value for a key from a JSON body.
// It handles the simple shapes these APIs return and standard string escapes.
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

fn parse_image_response(body string, source ImageSource) !(string, string) {
	url := json_string_field(body, source.field)
	if url == '' || !url.starts_with('http') {
		return error('no image url in response from ${source.name}.')
	}
	mut credit := ''
	if source.kind == .nekosbest {
		artist := json_string_field(body, 'artist_name')
		artist_url := json_string_field(body, 'source_url')
		if artist != '' && artist_url != '' {
			credit = 'Artist ${artist} - ${artist_url}'
		} else if artist != '' {
			credit = 'Artist ${artist}'
		} else if artist_url != '' {
			credit = artist_url
		}
	}
	return url, credit
}

fn fetch_image_url(subject string) !ImageResult {
	sources := sources_for(subject)
	if sources.len == 0 {
		return error('no sources configured for `${subject}`.')
	}
	mut errors := []string{}
	for source in sources {
		resp := http_get(source.url) or {
			errors << '${source.name}: ${err}'
			continue
		}
		if resp.status_code != 200 {
			errors << '${source.name}: HTTP ${resp.status_code}'
			continue
		}
		url, credit := parse_image_response(resp.body, source) or {
			errors << '${source.name}: ${err}'
			continue
		}
		return ImageResult{
			url:    url
			source: source.name
			credit: credit
		}
	}
	return error('all sources failed for `${subject}`: ${errors.join('; ')}.')
}

fn download_image(url string) ![]u8 {
	resp := http_get(url)!
	if resp.status_code != 200 {
		return error('download failed with HTTP ${resp.status_code}.')
	}
	data := resp.body.bytes()
	if data.len == 0 {
		return error('download returned no data.')
	}
	return data
}

fn extension_for(url string, data []u8) string {
	clean := url.split('?')[0]
	dot := clean.last_index('.') or { return ext_from_magic(data) }
	ext := clean[dot + 1..].to_lower()
	if ext in ['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'avif'] {
		return ext
	}
	return ext_from_magic(data)
}

fn ext_from_magic(data []u8) string {
	if data.len >= 3 && data[0] == 0xff && data[1] == 0xd8 && data[2] == 0xff {
		return 'jpg'
	}
	if data.len >= 4 && data[0] == 0x89 && data[1] == 0x50 && data[2] == 0x4e && data[3] == 0x47 {
		return 'png'
	}
	if data.len >= 4 && data[0] == 71 && data[1] == 73 && data[2] == 70 {
		return 'gif'
	}
	if data.len >= 4 && data[0] == 82 && data[1] == 73 && data[2] == 70 && data[3] == 70 {
		return 'webp'
	}
	return 'bin'
}
