"""Visual QA of actual Flutter screens using isolated sample-data providers."""
from pathlib import Path
from urllib.parse import urlparse, unquote
from playwright.sync_api import sync_playwright
from PIL import Image, ImageDraw
import os, re

ROOT = Path(__file__).resolve().parents[1]
BUILD = Path(os.environ['TEMP']) / 'ec-premium-preview'
OUT = ROOT / 'output/dark-review'
OUT.mkdir(exist_ok=True, parents=True)
with sync_playwright() as p:
    browser = p.chromium.launch(channel='chrome', args=['--enable-unsafe-swiftshader'])
    page = browser.new_page(viewport={'width': 412, 'height': 842}, device_scale_factor=2, service_workers='block')
    errors = []
    page.on('pageerror', lambda e: errors.append(str(e)))

    def local(route):
        path = unquote(urlparse(route.request.url).path).lstrip('/') or 'index.html'
        if 'canvaskit/' in path:
            path = 'canvaskit/' + path.split('canvaskit/')[-1]
        file = BUILD / path
        route.fulfill(path=str(file)) if file.is_file() else route.abort()

    page.route('http://localhost:7655/**', local)
    page.route('**/canvaskit/**', local)
    def backend(route):
        path = urlparse(route.request.url).path
        value = []
        if path.endswith('/rpc/membership_launch'):
            value = {'plan':'Free','enabled':True,'webCheckout':True,'launchOffer':True}
        elif path.endswith('/rpc/membership_family'):
            value = {'incoming':[],'owned':[]}
        elif path.endswith('/plus_prices'):
            value = [{'term':'yearly','amount_paise':39900},{'term':'monthly','amount_paise':5900}]
        route.fulfill(json=value)
    page.route('https://video-demo.invalid/**', backend)
    page.add_init_script("""for(const k of ['has_completed_onboarding_v1','is_guest_mode_v1','storage_mode_has_chosen_v1']) localStorage.setItem('flutter.'+k,'true')""")

    def nav(view='', mode='dark'):
        page.goto(f'http://localhost:7655/?view={view}&appearance={mode}')
        page.wait_for_timeout(5500)

    def capture(name):
        page.screenshot(path=str(OUT / (name + '.png')))

    for mode in ['light', 'dark']:
        nav(mode=mode)
        capture(mode + '-home')
        page.mouse.click(206, 795)
        page.wait_for_timeout(700)
        assert 'Save' in page.locator('body').inner_text(), 'Entry sheet failed to open'
        capture(mode + '-entry')
        nav(mode=mode)
        page.mouse.click(130, 795)
        page.wait_for_timeout(700)
        capture(mode + '-analytics')
        page.mouse.click(357, 795)
        page.wait_for_timeout(700)
        capture(mode + '-plan')
        for view in ['split', 'family', 'settings', 'notifications', 'membership']:
            nav(view, mode)
            if view == 'family':
                page.mouse.click(268, 92)
                page.wait_for_timeout(900)
            if view == 'membership':
                assert page.get_by_role('button', name='Choose Personal yearly', exact=True).is_enabled(), 'Membership CTA disabled after loading'
            capture(mode + '-' + view)
        nav('settings', mode)
        page.get_by_role('button', name=re.compile('Appearance')).click()
        page.wait_for_timeout(600)
        assert page.get_by_text('System', exact=True).is_visible()
        capture(mode + '-picker')
        next_mode = 'Dark' if mode == 'light' else 'Light'
        page.get_by_text(next_mode, exact=True).click()
        page.wait_for_timeout(500)
        assert page.evaluate("JSON.parse(localStorage.getItem('flutter.app_appearance_v1'))") == next_mode.lower()
        page.goto('http://localhost:7655/?view=settings')
        page.wait_for_timeout(5500)
        assert 'Appearance ' + next_mode in page.locator('body').inner_text()
    assert not errors, errors
    browser.close()

files = sorted(OUT.glob('dark-*.png')) + sorted(OUT.glob('light-*.png'))
tiles = Image.new('RGB', (5 * 260, ((len(files) + 4) // 5) * 560), '#e1e4e2')
draw = ImageDraw.Draw(tiles)
for i, file in enumerate(files):
    im = Image.open(file).convert('RGB')
    im.thumbnail((252, 520))
    x, y = (i % 5) * 260, (i // 5) * 560
    draw.text((x + 8, y + 8), file.stem, fill='#102719')
    tiles.paste(im, (x + 4, y + 30))
tiles.save(OUT / 'contact.jpg', quality=88)
print('Checked Light and Dark: Home, entry, Analytics, Plan, Split, Family, Settings, notifications, membership and appearance picker.')
