"""Local preview with byte-range support for accurate video chapter seeking."""
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import os, re, sys

PROJECT=Path(__file__).resolve().parents[1]
ROOT=PROJECT/('build/site' if '--site' in sys.argv else 'web')
class Handler(SimpleHTTPRequestHandler):
    remaining=None
    def __init__(self,*args,**kwargs):super().__init__(*args,directory=str(ROOT),**kwargs)
    def translate_path(self,path):
        route=path.split('?',1)[0].rstrip('/') or '/'
        clean_map={
            '/gmail':'discover/gmail.html',
            '/family':'discover/family.html',
            '/split':'discover/split.html',
            '/tools':'discover/tools.html',
            '/delete-account':'discover/delete-account.html',
            '/privacy-policy':'discover/privacy-policy.html',
            '/terms-of-service':'discover/terms-of-service.html',
            '/discover':'discover/index.html',
            '/discover/guides':'discover/guides/index.html',
        }
        if route in clean_map and (ROOT/clean_map[route]).exists():return str(ROOT/clean_map[route])
        if route.startswith('/tools/'):
            p=ROOT/'discover'/route.lstrip('/')/'index.html'
            if p.exists():return str(p)
        if route.startswith('/discover/guides/'):
            p=ROOT/route.lstrip('/')/'index.html'
            if p.exists():return str(p)
        target=Path(super().translate_path(path))
        if target.exists() or '--site' not in sys.argv:return str(target)
        if route in ['/admin','/membership'] or route.startswith('/admin/'):return str(ROOT/'console/index.html')
        if route.startswith('/assets/'):return str(ROOT/'app'/route.lstrip('/'))
        if route=='/manifest.json':return str(ROOT/'app/manifest.json')
        if route in ['/login','/app'] or route.startswith('/app/'):return str(ROOT/'app/index.html')
        return str(target)
    def send_head(self):
        self.remaining=None
        path=self.translate_path(self.path)
        match=re.fullmatch(r'bytes=(\d+)-(\d*)',self.headers.get('Range',''))
        if not match or not os.path.isfile(path):return super().send_head()
        file=open(path,'rb');size=os.fstat(file.fileno()).st_size
        start=int(match[1]);end=min(int(match[2]) if match[2] else size-1,size-1)
        if start>=size or end<start:
            file.close();self.send_response(416);self.send_header('Content-Range',f'bytes */{size}');self.end_headers();return None
        self.remaining=end-start+1
        self.send_response(206);self.send_header('Content-Type',self.guess_type(path))
        self.send_header('Accept-Ranges','bytes');self.send_header('Content-Range',f'bytes {start}-{end}/{size}')
        self.send_header('Content-Length',str(self.remaining));self.end_headers();file.seek(start);return file
    def copyfile(self,source,output):
        if self.remaining is None:return super().copyfile(source,output)
        try:
            while self.remaining>0:
                data=source.read(min(self.remaining,256*1024))
                if not data:break
                output.write(data);self.remaining-=len(data)
        except (BrokenPipeError,ConnectionResetError):pass

if __name__=='__main__':
    port=8784 if '--site' in sys.argv else 8783
    print(f'ExpenCircle preview http://127.0.0.1:{port}/',flush=True)
    ThreadingHTTPServer(('127.0.0.1',port),Handler).serve_forever()
