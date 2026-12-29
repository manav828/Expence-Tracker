"""Run python scripts/check_search_pages.py [--live] to audit public HTML without JS."""
import sys
import xml.etree.ElementTree as ET
from concurrent.futures import ThreadPoolExecutor
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urljoin, urldefrag, urlsplit
from urllib.request import urlopen
from urllib.robotparser import RobotFileParser

ROOT = Path(__file__).resolve().parents[1] / 'web'
BASE = 'https://www.expencircle.com'
LIVE = '--live' in sys.argv


def read(path):
    if LIVE:
        with urlopen(BASE + path, timeout=20) as response:
            assert response.url == BASE + path, (path, response.url)
            assert 'noindex' not in response.headers.get('X-Robots-Tag', '').lower(), path
            return response.read().decode('utf8')
    file = ROOT / path.lstrip('/')
    if path == '/':
        file = ROOT / 'discover/index.html'
    elif path.startswith('/discover/guides'):
        file /= 'index.html'
    elif path.startswith('/tools/'):
        file = ROOT / 'discover' / path[1:] / 'index.html'
    elif not file.suffix:
        file = ROOT / 'discover' / (path[1:] + '.html')
    return file.read_text('utf8')


class Page(HTMLParser):
    def __init__(self, path):
        super().__init__()
        self.path = path
        self.base = BASE + path
        self.ids, self.links, self.canonical = set(), [], []
        self.feed(read(path))
        assert self.canonical == [BASE + path], (path, self.canonical)

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if 'id' in a:
            self.ids.add(a['id'])
        if tag == 'base' and 'href' in a:
            self.base = urljoin(self.base, a['href'])
        if tag == 'link' and a.get('rel') == 'canonical':
            self.canonical.append(a['href'])
        if tag == 'meta' and a.get('name') in ('robots', 'googlebot'):
            assert 'noindex' not in a['content'].lower(), self.path
        if tag == 'a' and 'href' in a and 'nofollow' not in a.get('rel', '').split():
            self.links.append(urldefrag(urljoin(self.base, a['href'])))


def main():
    robots = RobotFileParser()
    robots.parse(read('/robots.txt').splitlines())
    sitemap = '/discover/sitemap.xml'
    assert BASE + sitemap in robots.site_maps()
    urls = [e.text for e in ET.fromstring(read(sitemap)).findall('{*}url/{*}loc')]
    assert len(urls) == len(set(urls))
    for url in urls:
        assert url.startswith(BASE + '/') and robots.can_fetch('Googlebot', url), url
    paths = {url[len(BASE):] for url in urls}
    guides = '/discover/guides'
    guide_paths = {p for p in paths if p.startswith(guides + '/')}
    if not LIVE:
        assert {guides + '/' + p.parent.name for p in (ROOT / guides[1:]).glob('*/index.html')} == guide_paths
        assert {'/tools/' + p.parent.name for p in (ROOT / 'discover/tools').glob('*/index.html')}.issubset(paths)
    with ThreadPoolExecutor(5) as pool:
        pages = {p.path: p for p in pool.map(Page, sorted(paths))}
    graph = {p: set() for p in paths}
    errors = set()
    for path, page in pages.items():
        for url, fragment in page.links:
            if not url.startswith(BASE + '/'):
                continue
            target = urlsplit(url).path
            if target in pages:
                graph[path].add(target)
                if fragment and fragment not in pages[target].ids:
                    errors.add((path, target, fragment))
            elif target not in ('/login', '/app/', '/app') and not Path(target).suffix:
                errors.add((path, target, 'outside sitemap'))
    assert guide_paths <= graph[guides], guide_paths - graph[guides]
    reached = set()
    todo = ['/']
    while todo:
        path = todo.pop()
        if path not in reached:
            reached.add(path)
            todo.extend(graph[path] - reached)
    assert reached == paths, paths - reached
    assert not errors, sorted(errors)[:10]
    print(f'{len(paths)} canonical pages reachable from home, robots and internal links OK')


if __name__ == '__main__':
    main()
