"""Check responsive product imagery, navigation and reduced-motion behaviour."""
from pathlib import Path
from playwright.sync_api import sync_playwright

URL='http://127.0.0.1:8783/discover/'
OUT=Path(__file__).resolve().parents[1]/'output/premium-review'
OUT.mkdir(exist_ok=True,parents=True)
with sync_playwright() as p:
    browser=p.chromium.launch(channel='chrome')
    for reduced in [False, True]:
        for width in [390,768,1440]:
            page=browser.new_page(viewport={'width':width,'height':1000},
                reduced_motion='reduce' if reduced else 'no-preference', service_workers='block')
            errors=[];page.on('pageerror',lambda error:errors.append(str(error)))
            page.goto(URL);page.wait_for_timeout(1100)
            assert page.locator('#opening-title').is_visible()
            stage=page.locator('.product-stage').bounding_box()
            assert stage['width']>min(600,width*.75),(width,stage)
            assert page.locator('.product-device img').evaluate_all('(images)=>images.every(i=>i.naturalWidth>0)')
            assert page.evaluate('document.documentElement.scrollWidth<=innerWidth'),width
            assert page.get_by_role('link',name='Login',exact=False).get_attribute('href')=='/app/?login=1'
            page.locator('.plans').scroll_into_view_if_needed();page.wait_for_timeout(1200)
            assert page.evaluate('document.getAnimations().every(a=>a.effect.getTiming().iterations!==Infinity)')
            if reduced:
                assert page.evaluate('document.getAnimations().every(a=>a.playState!=="running")')
            else:
                page.emulate_media(reduced_motion='reduce');page.wait_for_timeout(100)
                assert page.evaluate('document.getAnimations().every(a=>a.playState!=="running")')
            page.locator('#family-count').select_option('2')
            assert page.locator('#family-price').inner_text()=='₹1,097'
            more=page.get_by_role('link',name='See more blogs',exact=False)
            assert more.get_attribute('href')=='/discover/guides'
            page.evaluate('window.scrollTo(0,0)');page.wait_for_timeout(100)
            page.screenshot(path=str(OUT/f'premium-site-{width}-reduced-{reduced}.png'))
            assert not errors,errors
            page.close()
    browser.close()
print('Premium web checks passed at 390, 768 and 1440px, normal and reduced motion.')
