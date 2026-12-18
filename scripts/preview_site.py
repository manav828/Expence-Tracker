"""Preview the public site with the deployment routes, without replacing Flutter's index."""
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit
import json
import re
from io import BytesIO

ROOT = Path(__file__).resolve().parents[1]
WEB = ROOT / 'web'
routes = {r['source']: r['destination'] + ('' if Path(r['destination']).suffix else '.html')
          for r in json.loads((ROOT / 'vercel.json').read_text())['rewrites']
          if r['destination'].startswith('/discover/') and ':' not in r['source']}


class Preview(SimpleHTTPRequestHandler):
    def send_head(self):
        # Browsers request byte ranges when scrubbing the walkthroughs.
        path = Path(self.translate_path(self.path))
        if path.suffix != '.mp4' or not path.is_file():
            return super().send_head()
        size = path.stat().st_size
        start, end = 0, size - 1
        match = re.fullmatch(r'bytes=(\d+)-(\d*)', self.headers.get('Range', ''))
        if match:
            start = int(match[1])
            end = min(end, int(match[2] or end))
            if start > end:
                self.send_error(416)
                return None
        self.send_response(206 if match else 200)
        self.send_header('Accept-Ranges', 'bytes')
        self.send_header('Content-Type', 'video/mp4')
        self.send_header('Content-Length', str(end - start + 1))
        if match:
            self.send_header('Content-Range', f'bytes {start}-{end}/{size}')
        self.end_headers()
        stream = path.open('rb')
        stream.seek(start)
        if end == size - 1:
            return stream
        with stream:
            return BytesIO(stream.read(end - start + 1))

    def translate_path(self, path):
        url = urlsplit(path).path.rstrip('/') or '/'
        if url in routes:
            return str(WEB / routes[url].lstrip('/'))
        if url in ('/login', '/app') or url.startswith('/app/'):
            relative = super().translate_path(url[4:] if url.startswith('/app/') else '/index.html')
            return str(ROOT / 'build/web' / Path(relative).relative_to(WEB))
        return super().translate_path(path)


if __name__ == '__main__':
    ThreadingHTTPServer(('127.0.0.1', 8799),
                        lambda *args: Preview(*args, directory=str(WEB))).serve_forever()
