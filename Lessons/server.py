"""Serve one original passage to the local simulator and browser prototype."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import argparse

class ReadingHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != '/reading.json':
            self.send_error(404)
            return
        data = Path(__file__).with_name('reading.json').read_bytes()
        self.send_response(200)
        self.send_header('Content-Type', 'application/json; charset=utf-8')
        self.send_header('Cache-Control', 'no-store')
        self.send_header('Access-Control-Allow-Origin', '*')
        self.send_header('Content-Length', str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_OPTIONS(self):
        self.send_response(204)
        self.send_header('Access-Control-Allow-Origin', '*')
        self.send_header('Access-Control-Allow-Methods', 'GET, OPTIONS')
        self.end_headers()

def start(port):
    return ThreadingHTTPServer(('127.0.0.1', port), ReadingHandler)

if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--port', type=int, default=8734)
    args = parser.parse_args()
    with start(args.port) as server:
        print(f'http://127.0.0.1:{server.server_port}/reading.json   (Ctrl+C to stop)', flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass
