module speed

import net.http
import time

// cmd_speed runs the speed command.
pub fn cmd_speed(args []string) ! {
	for arg in args {
		if arg == '-h' || arg == '--help' || arg == '-help' || arg == 'help' {
			print_speed_help()
			return
		}
		return error('unknown option `${arg}`.')
	}
	// Download test
	println('Testing download speed (1 MB)...')
	download_url := 'https://proof.ovh.net/files/1Mb.dat'
	sw := time.new_stopwatch()
	resp := http.get(download_url) or { return error('download failed: ${err}') }
	elapsed := sw.elapsed()
	if resp.status_code != 200 {
		return error('download failed with HTTP ${resp.status_code}.')
	}
	bytes := resp.body.len
	if bytes == 0 {
		return error('download returned no data.')
	}
	mut secs := f64(elapsed.milliseconds()) / 1000.0
	if secs <= 0 {
		secs = 0.001
	}
	mbits := (f64(bytes) * 8.0) / (secs * 1000000.0)
	println('Downloaded ${bytes} bytes in ${secs:.2f}s')
	println('Download: ${mbits:.2f} Mbit/s')

	// Upload test
	println('')
	println('Testing upload speed (1 MB)...')
	upload_data := []u8{len: 1024 * 1024, init: u8(index % 256)}
	upload_url := 'https://httpbin.org/post'
	sw2 := time.new_stopwatch()
	up_resp := http.fetch(http.FetchConfig{
		method:        .post
		url:           upload_url
		data:          upload_data.bytestr()
		read_timeout:  30 * time.second
		write_timeout: 30 * time.second
	}) or {
		println('Upload test failed: ${err}')
		return
	}
	up_elapsed := sw2.elapsed()
	if up_resp.status_code != 200 && up_resp.status_code != 204 && up_resp.status_code != 201 {
		println('Upload test returned HTTP ${up_resp.status_code} (endpoint may be slow/unreliable).')
		return
	}
	mut up_secs := f64(up_elapsed.milliseconds()) / 1000.0
	if up_secs <= 0 {
		up_secs = 0.001
	}
	up_mbits := (f64(upload_data.len) * 8.0) / (up_secs * 1000000.0)
	println('Uploaded ${upload_data.len} bytes in ${up_secs:.2f}s')
	println('Upload: ${up_mbits:.2f} Mbit/s')
}

pub fn print_speed_help() {
	println('a speed - Run a simple speed test.')
	println('')
	println('Usage: a speed')
	println('')
	println('Tests download and upload throughput using public test servers.')
}
