"""Package the public landing page at / and Flutter at /app/ for Vercel."""
from pathlib import Path
import shutil

ROOT = Path(__file__).resolve().parents[1]
SOURCE = (ROOT/'build/web').resolve()
OUTPUT = (ROOT/'build/site').resolve()

def package():
    assert OUTPUT == (ROOT/'build/site').resolve() and OUTPUT.is_relative_to((ROOT/'build').resolve())
    app_html = (SOURCE/'index.html').read_text('utf8')
    if '<base href="/app/">' not in app_html:
        raise ValueError('Build Flutter with --base-href /app/ before packaging.')
    if not (SOURCE/'discover/guides/index.html').is_file():
        raise ValueError('Missing public landing page and feature guides.')
    # Only the generated build/site target is replaced. Source files stay intact.
    if OUTPUT.exists():
        shutil.rmtree(OUTPUT)
    OUTPUT.mkdir(parents=True)
    shutil.copytree(SOURCE, OUTPUT/'app', ignore=shutil.ignore_patterns('discover','console','robots.txt','vercel.json','.well-known'))
    shutil.copytree(ROOT/'web/.well-known', OUTPUT/'.well-known')
    for folder in ['discover','console']:
        shutil.copytree(SOURCE/folder, OUTPUT/folder)
    for filename in ['robots.txt','favicon.png']:
        shutil.copy2(SOURCE/filename, OUTPUT/filename)
    shutil.copy2(SOURCE/'discover/index.html', OUTPUT/'index.html')
    shutil.copy2(ROOT/'vercel.json', OUTPUT/'vercel.json')
    assert (OUTPUT/'app/main.dart.js').is_file()
    assert 'site-entry.js' in (OUTPUT/'index.html').read_text('utf8')
    print('Packaged landing page at / and Flutter application at /app/.')

if __name__ == '__main__':
    package()
