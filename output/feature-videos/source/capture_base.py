from pathlib import Path
import os,time,base64
from playwright.sync_api import sync_playwright
d=Path(os.environ['TEMP'])/'expen-actual-demo';root=Path(os.environ['TEMP'])/'ec-video-build'
pw=sync_playwright().start();b=pw.chromium.launch(channel='chrome',args=['--enable-webgl','--use-angle=swiftshader','--enable-unsafe-swiftshader'])
pg=b.new_page(viewport={'width':412,'height':842},device_scale_factor=3,service_workers='block')
def local(route):
 from urllib.parse import urlparse,unquote
 path=unquote(urlparse(route.request.url).path).lstrip('/') or 'index.html'
 if 'canvaskit/' in path:path='canvaskit/'+path.split('canvaskit/')[-1].split('/')[-1] if 'chromium/' not in path else 'canvaskit/chromium/'+path.split('/')[-1]
 f=root/path
 if f.is_file():route.fulfill(path=str(f))
 else:route.abort()
pg.route('http://localhost:7654/**',local)
pg.route('**/canvaskit/**',local)
pg.route('https://video-demo.invalid/**',lambda route: route.fulfill(json=[]))
pg.add_init_script("""for(const k of ['has_completed_onboarding_v1','is_guest_mode_v1','storage_mode_has_chosen_v1']) localStorage.setItem('flutter.'+k,'true')""")
pg.goto('http://localhost:7654/');pg.wait_for_timeout(4500)
def shot(name):pg.screenshot(path=str(d/(name+'.png')))
shot('home')
