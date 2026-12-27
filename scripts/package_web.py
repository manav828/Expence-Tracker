"""Package the public landing page at / and Flutter at /app/ for Vercel."""
from pathlib import Path
import hashlib
import os
import json
import re
import shutil

ROOT = Path(__file__).resolve().parents[1]
SOURCE = (ROOT/'build/web').resolve()
OUTPUT = (ROOT/'build/site').resolve()

def version_media(root):
    """Refresh cached media while preserving chapter fragments and stable files."""
    version = {}
    for path in root.rglob('*'):
        if path.suffix in {'.mp4', '.webp', '.jpg', '.vtt', '.png'}:
            key = path.relative_to(root).as_posix()
            version[key] = hashlib.sha256(path.read_bytes()).hexdigest()[:12]

    def tag(match):
        url = match.group(1)
        key = url.split('/discover/')[-1]
        return url + '?v=' + version[key] if key in version else url

    pattern = re.compile(r'(?<=")((?:https://www\.expencircle\.com)?(?:/discover/)?[\w./-]+\.(?:mp4|webp|jpg|vtt|png))(?=["#])')
    for script in root.glob('*.js'):
        updated = pattern.sub(tag, script.read_text('utf8'))
        script.write_text(updated, 'utf8')
    for asset in [*root.rglob('*.css'), *root.rglob('*.js')]:
        version[asset.relative_to(root).as_posix()] = hashlib.sha256(asset.read_bytes()).hexdigest()[:12]
    pattern = re.compile(pattern.pattern.replace('vtt|png', 'vtt|png|js|css'))
    for page in root.rglob('*.html'):
        page.write_text(pattern.sub(tag, page.read_text('utf8')), 'utf8')


def write_apple_links(directory, prefix):
    if not prefix:
        return
    if not re.fullmatch('[A-Z0-9]{10}', prefix):
        raise ValueError('Invalid IOS_APP_ID_PREFIX')
    details = {'appID': f'{prefix}.com.manav.expense.expenseTracker', 'paths': ['/join/*']}
    (directory/'apple-app-site-association').write_text(
        json.dumps({'applinks': {'apps': [], 'details': [details]}}), 'utf8')


def package():
    assert OUTPUT == (ROOT/'build/site').resolve() and OUTPUT.is_relative_to((ROOT/'build').resolve())
    app_html = (SOURCE/'index.html').read_text('utf8')
    if '<base href="/app/">' not in app_html:
        raise ValueError('Build Flutter with --base-href /app/ before packaging.')
    if not (SOURCE/'discover/guides/index.html').is_file():
        raise ValueError('Missing public landing page and feature guides.')
    for name in ('index.html', 'appearance.css', 'page.js', 'plan-pricing.js'):
        text = (SOURCE/'discover'/name).read_text('utf8')
        if re.search(r'[\ufffd\u00c2\u00c3]|\u00e2[\u0080-\uffff]', text):
            raise ValueError(f'Check UTF-8 encoding in discover/{name}')
    # Only the generated build/site target is replaced. Source files stay intact.
    if OUTPUT.exists():
        shutil.rmtree(OUTPUT)
    OUTPUT.mkdir(parents=True)
    shutil.copytree(SOURCE, OUTPUT/'app', ignore=shutil.ignore_patterns('discover','console','robots.txt','llms.txt','vercel.json','.well-known'))
    shutil.copytree(ROOT/'web/.well-known', OUTPUT/'.well-known')
    write_apple_links(OUTPUT/'.well-known', os.environ.get('IOS_APP_ID_PREFIX'))
    for folder in ['discover','console']:
        shutil.copytree(SOURCE/folder, OUTPUT/folder)
    for filename in ['robots.txt','llms.txt','favicon.png']:
        shutil.copy2(SOURCE/filename, OUTPUT/filename)
    version_media(OUTPUT/'discover')
    shutil.copy2(OUTPUT/'discover/index.html', OUTPUT/'index.html')
    shutil.copy2(ROOT/'vercel.json', OUTPUT/'vercel.json')
    assert (OUTPUT/'app/main.dart.js').is_file()
    assert 'site-entry.js' in (OUTPUT/'index.html').read_text('utf8')
    print('Packaged landing page at / and Flutter application at /app/.')

if __name__ == '__main__':
    package()
