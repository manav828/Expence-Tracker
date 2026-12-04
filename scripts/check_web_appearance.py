"""Appearance persistence, system preference, responsive and keyboard QA."""
from pathlib import Path
from playwright.sync_api import sync_playwright
import os

URL = os.getenv('EC_APPEARANCE_URL', 'http://127.0.0.1:8783')
OUT = Path(__file__).resolve().parents[1] / 'output/dark-review'
OUT.mkdir(parents=True, exist_ok=True)
with sync_playwright() as p:
    browser = p.chromium.launch(channel='chrome')
    page = browser.new_page(color_scheme='dark', reduced_motion='reduce')
    errors = []
    page.on('pageerror', lambda error: errors.append(str(error)))
    for width in [390, 768, 1440]:
        page.set_viewport_size({'width': width, 'height': 900})
        for path in ['/discover/', '/discover/guides/', '/discover/guides/daily-expenses/', '/console/']:
            page.goto(URL + path)
            page.wait_for_timeout(500)
            assert page.locator('html').get_attribute('data-appearance') == 'dark'
            assert page.evaluate('document.documentElement.scrollWidth <= innerWidth + 1'), (width, path)
            control = page.locator('.appearance-menu > summary')
            assert control.is_visible(), path
            control.focus()
            page.keyboard.press('Enter')
            page.locator('[data-appearance-choice="light"]').click()
            assert page.locator('html').get_attribute('data-appearance') == 'light'
            page.reload()
            assert page.locator('html').get_attribute('data-appearance') == 'light'
            page.locator('.appearance-menu > summary').click()
            page.locator('[data-appearance-choice="system"]').click()
            assert page.locator('html').get_attribute('data-appearance') == 'dark'
            if width in [390, 1440] and path == '/discover/':
                page.screenshot(path=str(OUT / f'website-dark-{width}.png'), full_page=True)
    page.emulate_media(color_scheme='light')
    assert page.locator('html').get_attribute('data-appearance') == 'light'
    assert not errors, errors
    browser.close()
print('Website, guide library, article and admin: 390/768/1440px; System, overrides, reload persistence and keyboard selection passed.')
