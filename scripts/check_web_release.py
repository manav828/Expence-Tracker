"""Smoke-test the packaged landing/app deployment before publishing."""
from pathlib import Path
from urllib.parse import urlsplit, parse_qs
import json, urllib.request
from playwright.sync_api import sync_playwright

ROOT=Path(__file__).resolve().parents[1]
URL='http://127.0.0.1:8784'
OUT=ROOT/'output/guide-review';OUT.mkdir(exist_ok=True,parents=True)
with sync_playwright() as p:
    browser=p.chromium.launch(channel='chrome',args=['--enable-unsafe-swiftshader'])
    errors=[]
    for width in [390,1440]:
        page=browser.new_page(viewport={'width':width,'height':900},service_workers='block')
        page.on('pageerror',lambda error:errors.append(str(error)))
        page.goto(URL+'/')
        assert page.locator('#opening-title').is_visible()
        assert all(a.get_attribute('href').startswith('/#') for a in page.locator('#primary-links a').all() if a.get_attribute('href').startswith(('#','/#')))
        login=page.get_by_role('link',name='Login',exact=False)
        assert login.get_attribute('href')=='/app/?login=1'
        assert page.locator('link[rel=canonical]').get_attribute('href')=='https://expencircle.doneone.in/'
        page.evaluate('window.scrollTo(0,1500)');page.wait_for_timeout(300)
        assert page.evaluate('document.documentElement.scrollWidth<=innerWidth')
        page.evaluate('window.scrollTo(0,0)');page.screenshot(path=str(OUT/f'public-home-{width}.png'))
        page.close()
    assert not errors,errors
    page=browser.new_page(viewport={'width':1440,'height':900},service_workers='block')
    # Use the identical local CanvasKit files so local CDN availability cannot
    # make an otherwise valid build fail. App assets still load under /app/.
    def canvas(route):
        suffix=route.request.url.split('/canvaskit/')[-1]
        if 'chromium/' in suffix:suffix='chromium/'+suffix.split('/')[-1]
        else:suffix=suffix.split('/')[-1]
        file=ROOT/'build/site/app/canvaskit'/suffix
        route.fulfill(path=str(file)) if file.is_file() else route.continue_()
    page.route('**/canvaskit/**',canvas)
    page.goto(URL+'/');page.get_by_role('link',name='Login',exact=False).click()
    page.wait_for_url('**/app/?login=1');page.wait_for_timeout(8000)
    placeholder=page.locator('flt-semantics-placeholder')
    if placeholder.count():placeholder.evaluate('(el)=>el.click()')
    page.wait_for_timeout(1000)
    assert page.get_by_text('Sign in to your account',exact=True).is_visible()
    page.screenshot(path=str(OUT/'public-login-desktop.png'))
    page.reload();page.wait_for_timeout(6000)
    placeholder=page.locator('flt-semantics-placeholder')
    if placeholder.count():placeholder.evaluate('(el)=>el.click()')
    page.wait_for_timeout(500)
    assert page.get_by_text('Sign in to your account',exact=True).is_visible()
    print('Root landing, navbar Login and app refresh passed.',flush=True)
    # Stop at the redirect destination rather than sending sample auth codes to
    # Supabase. Verify that old links preserve their complete callback payload.
    page.route('**/app/**',lambda route:route.fulfill(content_type='text/html',body='<p>App destination</p>'))
    for suffix in ['?code=SAMPLE24','?code=sample-oauth-code','#access_token=sample&refresh_token=sample&type=recovery','#/split?code=SAMPLE24']:
        page.goto(URL+'/'+suffix);page.wait_for_url('**/app/**')
        assert page.url==URL+'/app/'+suffix,page.url
    page.goto(URL+'/?utm_source=test')
    assert urlsplit(page.url).path=='/'
    page.goto(URL+'/discover/guides/family-finance/')
    assert page.get_by_role('heading',level=1).is_visible()
    for a in page.locator('.guide-cta, .guide-footer nav a').all():
        if a.inner_text().startswith('Open '):assert a.get_attribute('href')=='/app/'
    page.close();browser.close()
for path in ['/app/flutter_bootstrap.js','/app/main.dart.js','/app/assets/AssetManifest.bin.json','/admin','/assets/screen/logos/logo.png','/discover/guides/','/discover/sitemap.xml','/robots.txt']:
    with urllib.request.urlopen(URL+path) as response:assert response.status==200,path
manifest=json.loads((ROOT/'build/site/app/manifest.json').read_text('utf8'))
assert manifest['start_url']=='/app/' and manifest['scope']=='/app/'
print('Legacy callbacks, invite links, guides, admin assets and manifest passed.',flush=True)
