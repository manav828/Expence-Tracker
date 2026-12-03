"""Review actual Flutter widgets with the isolated app_demo.dart fixtures."""
from pathlib import Path
from urllib.parse import urlparse,unquote
from playwright.sync_api import sync_playwright
from PIL import Image
import os

ROOT=Path(__file__).resolve().parents[1]
BUILD=Path(os.environ['TEMP'])/'ec-premium-preview'
OUT=ROOT/'output/premium-review';OUT.mkdir(exist_ok=True,parents=True)
with sync_playwright() as p:
    browser=p.chromium.launch(channel='chrome',args=['--enable-unsafe-swiftshader'])
    page=browser.new_page(viewport={'width':412,'height':842},device_scale_factor=3,service_workers='block')
    def local(route):
        path=unquote(urlparse(route.request.url).path).lstrip('/') or 'index.html'
        if 'canvaskit/' in path:path='canvaskit/'+path.split('canvaskit/')[-1]
        file=BUILD/path
        route.fulfill(path=str(file)) if file.is_file() else route.abort()
    page.route('http://localhost:7655/**',local)
    page.route('**/canvaskit/**',local)
    page.route('https://video-demo.invalid/**',lambda r:r.fulfill(json=[]))
    page.add_init_script("""for(const k of ['has_completed_onboarding_v1','is_guest_mode_v1','storage_mode_has_chosen_v1']) localStorage.setItem('flutter.'+k,'true')""")
    def nav(view=''):
        page.goto('http://localhost:7655/?view='+view)
        page.wait_for_timeout(5500)
    def capture(name,product=False):
        page.screenshot(path=str(OUT/(name+'.png')))
        if product:
            Image.open(OUT/(name+'.png')).resize((824,1684)).save(ROOT/'web/discover'/('product-'+name+'.webp'),'WEBP',quality=88)
    nav();capture('home',True)
    page.mouse.click(130,795);page.wait_for_timeout(600);capture('analytics',True)
    page.mouse.click(357,795);page.wait_for_timeout(600);capture('plan',True)
    nav('split');assert 'Jaipur weekend' in page.locator('body').inner_text();capture('split-final')
    nav('family');page.mouse.click(268,92)
    page.wait_for_timeout(1800)
    capture('family-final')
    # Review the Canvas-rendered amount in the capture; its text can be exposed
    # as a merged accessibility label rather than body.inner_text().
    page.set_viewport_size({'width':1440,'height':1000});nav();capture('app-desktop')
    browser.close()
print('Captured Home, Analytics, Plan, Split and Family using actual widgets and sample data.')
