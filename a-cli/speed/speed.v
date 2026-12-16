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
	println('Testing download speed (1 MB)...')
	url := 'https://proof.ovh.net/files/1Mb.dat'
	sw := time.new_stopwatch()
	resp := http.get(url) or { return error('download failed: ${err}') }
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
	println('Note: upload test not implemented yet.')
}

// print_speed_help prints the speed manual.
pub fn print_speed_help() {
	println('a speed - Run a simple speed test (download).')
	println('')
	println('Usage: a speed')
	println('')
	println('Downloads a small test file and reports download throughput.')
}
