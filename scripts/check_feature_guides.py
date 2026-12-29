"""Validate publication assets and exercise the local guide UI in Chromium."""
from pathlib import Path
from urllib.parse import urlsplit, unquote
from html.parser import HTMLParser
from html import unescape
import json, os, re
from playwright.sync_api import sync_playwright
from feature_guide_content import ARTICLES
from guide_annotations import ANNOTATIONS

ROOT=Path(__file__).resolve().parents[1]
WEB=ROOT/'web'
URL=os.environ.get('EC_GUIDE_URL','http://127.0.0.1:8783')
REPORT=Path(os.environ.get('EC_GUIDE_REPORT',ROOT/'output/guide-review'));REPORT.mkdir(exist_ok=True,parents=True)
class Parser(HTMLParser):
    def __init__(self): super().__init__();self.links=[];self.meta={};self.schema=[];self._json=False;self.buffer=''
    def handle_starttag(self,tag,attrs):
        a=dict(attrs)
        if tag in ['a','link'] and a.get('href'):self.links.append(a['href'])
        if a.get('src'):self.links.append(a['src'])
        if a.get('poster'):self.links.append(a['poster'])
        if tag=='meta':self.meta[a.get('name',a.get('property',''))]=a.get('content')
        if tag=='script' and a.get('type')=='application/ld+json':self._json=True;self.buffer=''
    def handle_data(self,s):
        if self._json:self.buffer+=s
    def handle_endtag(self,tag):
        if tag=='script' and self._json:self.schema.append(json.loads(self.buffer));self._json=False

titles=set();descriptions=set()
features = {a['slug']: a for a in ARTICLES}
library = WEB/'discover/guides'
pages = {file.parent.name:file for file in library.glob('*/index.html')}
collection = Parser()
collection.feed((library/'index.html').read_text('utf8'))
items = collection.schema[0]['mainEntity']['itemListElement']
catalogue = {item['url']:item['name'] for item in items}
assert len(items)==len(catalogue)==len(pages) and features.keys() <= pages.keys()
for slug,file in pages.items():
    source=file.read_text('utf8');parser=Parser();parser.feed(source)
    canonical = 'https://www.expencircle.com/discover/guides/'+slug
    assert canonical in catalogue and parser.meta['og:url']==canonical,slug
    assert source.count('rel="canonical" href="'+canonical+'"')==1,slug
    graph = parser.schema[0]['@graph']
    nodes = {node['@type']:node for node in graph}
    expected_types = {'Article','BreadcrumbList','FAQPage'}
    if slug in features:expected_types.add('VideoObject')
    assert set(nodes)==expected_types and len(nodes)==len(graph),slug
    assert len(nodes['FAQPage'].get('mainEntity', [])) >= 2, slug
    article = nodes['Article']
    heading = unescape(re.search(r'<h1>(.*?)</h1>',source)[1])
    assert article['headline']==heading==catalogue[canonical],slug
    assert article['mainEntityOfPage']==canonical,slug
    assert nodes['BreadcrumbList']['itemListElement'][-1]['item']==canonical,slug
    assert article['description']==parser.meta['description']==parser.meta['og:description'],slug
    assert 'real-life example' not in source.lower() and '](' not in source,slug
    assert source.count('<h1>')==1,slug
    title=re.search(r'<title>(.*?)</title>',source)[1];assert title not in titles; titles.add(title)
    description=parser.meta['description'];assert description not in descriptions;descriptions.add(description)
    assert unescape(title)==parser.meta["og:title"],slug
    for link in parser.links+[article['image'],parser.meta['og:image']]:
        path=unquote(urlsplit(link).path)
        if not path.startswith('/discover/'):continue
        target=WEB/path.lstrip('/')
        assert target.is_file() or (target/'index.html').is_file(),(slug,link)
    body = source.split('<article class="article-body">',1)[1].split('</article>',1)[0]
    assert re.search(r'<img [^>]*alt="[^"]+"', body), (slug, 'missing article image or alt text')
    if slug not in features:continue
    a=features[slug]
    assert 'ILLUSTRATIVE EXAMPLE' in source and 'id="example"' in source,slug
    assert article['video']['@id']==nodes['VideoObject']['@id'],slug
    assert len(re.findall('class="screen-marker region-',source))==len(ANNOTATIONS.get(a['slug'], ANNOTATIONS[a.get('screen',a['slug'])]))
    assert f"/discover/media/demos/{a['slug']}.mp4" in source and '#t=' not in source and 'data-full-video' not in source
    assert '<track ' in source and '<video ' in source
print(f'Static checks passed for all {len(pages)} guides, structured data and local links.',flush=True)

with sync_playwright() as p:
    browser=p.chromium.launch(channel='chrome')
    errors=[]
    for width in [390,1440]:
        page=browser.new_page(viewport={'width':width,'height':900},reduced_motion='reduce')
        page.on('pageerror',lambda error:errors.append(str(error)))
        for a in ARTICLES:
            response=page.goto(URL+'/discover/guides/'+a['slug']+'/');assert response.status==200
            page.wait_for_function('Array.from(document.images).every(i=>i.complete)')
            assert page.evaluate('document.documentElement.scrollWidth<=innerWidth'),(a['slug'],width,'overflow')
            assert page.locator('h1').inner_text()==a['title']
            assert page.locator('img').evaluate_all('(images)=>images.every(i=>i.naturalWidth>0)'),a['slug']
            if width==1440:
                states = page.evaluate('''async () => {
                  const states=[];
                  const nav=document.querySelector('.article-toc nav');
                  for (const a of [...nav.children].concat([...nav.children].reverse())) {
                    document.querySelector(a.hash).scrollIntoView({behavior:'instant'});
                    await new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r)));
                    if(nav.querySelector('[aria-current=location]')!==a) states.push(a.hash);
                    const label=document.createRange();
                    label.selectNodeContents(a);
                    if(label.getClientRects().length>1 || a.scrollWidth>a.clientWidth) states.push('wrapped '+a.hash);
                  }
                  return states;
                }''')
                assert not states,(a['slug'],states)
            # Detect old centre-positioned CSS or aspect-ratio rules changing
            # a reviewed region when the screenshot scales on a phone.
            geometry=page.locator('.annotated-screen').evaluate('''el=>{
                const image=el.querySelector('img').getBoundingClientRect();
                return [...el.querySelectorAll('.screen-marker')].map(marker=>{
                  const box=marker.getBoundingClientRect();
                  return {x:(box.x-image.x)/image.width*412,y:(box.y-image.y)/image.height*842,
                    width:box.width/image.width*412,height:box.height/image.height*842};
                });
            }''')
            for actual,expected in zip(geometry,ANNOTATIONS.get(a['slug'], ANNOTATIONS[a.get('screen',a['slug'])])):
                assert all(abs(actual[key]-expected[key])<2 for key in ['x','y','width','height']),(a['slug'],actual,expected)
            if 'discussion' in a or a['slug'] in ['multiple-entries','family-finance','membership-plans']:
                page.locator('.control-note[data-marker="2"]').click()
                assert page.locator('.is-highlighted').count()==2
                page.locator('#screen').scroll_into_view_if_needed()
                page.screenshot(path=str(REPORT/f'{a["slug"]}-{width}.png'))
        examples = {
            'salary': '₹300 per day', 'goal': '₹8,400', 'housing': 'PG costs ₹6,000 less',
            'rent': '₹14,500', 'autopay': '₹798', 'orders': '₹3,100', 'petrol': '₹3,360',
            'wedding': '₹4,50,000', 'statement': '₹16,000', 'worth': '₹5,30,000',
        }
        for path in (WEB/'discover/guides').glob('*/index.html'):
            if path.parent.name in features:continue
            response=page.goto(URL+'/discover/guides/'+path.parent.name+'/')
            assert response.status==200 and page.locator('h1').count()==1,path
            assert page.evaluate('document.documentElement.scrollWidth<=innerWidth'),(path,width)
            assert page.locator('.article-toc nav a').evaluate_all(
                '(links)=>links.every(a=>document.querySelector(a.hash))'),path
            tool = page.locator('[data-money-tool]')
            if tool.count():
                key = tool.get_attribute('data-money-tool')
                assert tool.is_visible(),key
                result = tool.locator('output')
                initial = result.inner_text()
                assert examples.pop(key) in initial,(key,initial)
                field = tool.locator('input').first
                field.fill('')
                assert result.inner_text()!=initial and field.evaluate('e=>!e.validity.valid')
                field.fill('1')
                assert result.inner_text()!=initial,key
                tool.locator('button').click()
                assert result.inner_text()==initial,key
        assert not examples,examples
        page.goto(URL+'/discover/guides/')
        expected = {p.parent.name for p in (WEB/'discover/guides').glob('*/index.html')}
        links = page.locator('.feature-card:visible a').evaluate_all('(links)=>links.map(a=>a.pathname.split("/").pop())')
        assert len(links)==len(expected) and set(links)==expected
        def visible_slugs():
            return set(page.locator('.feature-card:visible a').evaluate_all(
                '(links)=>links.map(a=>a.pathname.split("/").pop())'))
        # Cards are searched by displayed text, within the selected category.
        # A source-only community discussion URL is neither a tag nor card copy.
        budget = {
            'manage-30000-salary-india','save-one-lakh-in-one-year','indian-wedding-budget-calculator',
            "budget-with-irregular-income",
            'best-expense-tracker-app-india', 'how-to-save-money-from-salary-every-month',
            '50-30-20-budget-rule-india', 'how-to-build-emergency-fund-and-sinking-funds',
            'split-one-receipt-across-budget-categories', 'hide-gift-in-shared-family-budget',
            'stretch-grocery-budget-until-month-end', 'monthly-budget', 'notifications', 'family-finance',
            'save-money-50k-to-1l-salary-india',
        }
        for query, matches in [('discussion', set()), (' Budget ', budget), ('', expected)]:
            page.get_by_role('searchbox').fill(query)
            assert visible_slugs()==matches,query
            assert page.locator('.no-results').is_visible()==(not matches)
            assert page.locator('.filter-status').inner_text()==f'Showing {len(matches)} of {len(expected)} feature guides'
        editorial = {
            'Everyday problems': {'how-to-stop-overspending-on-upi-and-food-delivery',
                                  'track-upi-cash-and-credit-card-spending-together'},
            'Shared trips': {'how-to-split-group-expenses-flatmates-and-trips'},
        }
        for category, extras in editorial.items():
            page.locator(f'[data-filter="{category}"]').click()
            assert visible_slugs()==extras | {a['slug'] for a in ARTICLES if a['category']==category}
        page.get_by_role('searchbox').fill('photo')
        assert visible_slugs()=={'group-photos','photo-boosts'}
        page.get_by_role('searchbox').fill('zz-no-feature-zz')
        assert page.locator('.no-results').is_visible()
        page.get_by_role('button',name=re.compile('All articles')).click()
        page.get_by_role('searchbox').fill('')
        page.screenshot(path=str(REPORT/f'guide-library-{width}.png'),full_page=False)
        page.close()
    page=browser.new_page(viewport={'width':1440,'height':900})
    for slug in [a['slug'] for a in ARTICLES]:
        page.goto(URL+'/discover/guides/'+slug+'/')
        video=page.locator('video');video.scroll_into_view_if_needed()
        video.evaluate('(v)=>{v.muted=true;return v.play()}')
        page.wait_for_function('document.querySelector("video").videoWidth===3840')
        page.wait_for_timeout(350)
        assert video.evaluate('(v)=>v.currentTime>0 && v.currentTime<4')
        assert video.evaluate('(v)=>v.error===null')
        assert video.evaluate('(v)=>v.duration>8 && v.textTracks.length===1')
        page.wait_for_function('document.querySelector("video").currentTime<5')
        assert video.evaluate('(v)=>v.videoHeight===2160')
        page.screenshot(path=str(REPORT/f'video-{slug}.png'))
    assert not errors,errors
    browser.close()
print('Browser checks passed at 390px and 1440px; filters, shaped highlights and 4K playback passed.',flush=True)
