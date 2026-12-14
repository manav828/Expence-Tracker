"""Validate publication assets and exercise the local guide UI in Chromium."""
from pathlib import Path
from urllib.parse import urlsplit, unquote
from html.parser import HTMLParser
import json, os, re
from playwright.sync_api import sync_playwright
from feature_guide_content import ARTICLES
from guide_annotations import ANNOTATIONS

ROOT=Path(__file__).resolve().parents[1]
WEB=ROOT/'web'
URL=os.environ.get('EC_GUIDE_URL','http://127.0.0.1:8782')
REPORT=ROOT/'output/guide-review';REPORT.mkdir(exist_ok=True,parents=True)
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
for a in ARTICLES:
    file=WEB/'discover/guides'/a['slug']/'index.html';source=file.read_text('utf8');parser=Parser();parser.feed(source)
    assert source.count('<h1>')==1,a['slug']
    title=re.search(r'<title>(.*?)</title>',source)[1];assert title not in titles; titles.add(title)
    description=parser.meta['description'];assert description not in descriptions;descriptions.add(description)
    assert f'rel="canonical" href="https://www.expencircle.com/discover/guides/{a["slug"]}"' in source
    assert {s['@type'] for s in parser.schema[0]['@graph']}=={'Article','BreadcrumbList','VideoObject'}
    for link in parser.links:
        path=unquote(urlsplit(link).path)
        if not path.startswith('/discover/'):continue
        target=WEB/path.lstrip('/')
        assert target.is_file() or (target/'index.html').is_file(),(a['slug'],link)
    assert len(re.findall('class="screen-marker region-',source))==len(ANNOTATIONS.get(a['slug'], ANNOTATIONS[a.get('screen',a['slug'])]))
    assert f"/discover/media/demos/{a['slug']}.mp4" in source and '#t=' not in source and 'data-full-video' not in source
    assert '<track ' in source and '<video ' in source
print(f'Static checks passed for all {len(ARTICLES)} guides, structured data and local links.',flush=True)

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
        page.goto(URL+'/discover/guides/')
        assert page.locator('.feature-card:visible').count()==len(ARTICLES)
        page.locator('[data-filter="Everyday problems"]').click()
        assert page.locator('.feature-card:visible').count()==sum('discussion' in a for a in ARTICLES)
        page.get_by_role('button',name='Shared trips',exact=True).click()
        assert page.locator('.feature-card:visible').count()==7
        page.get_by_role('searchbox').fill('photo')
        assert page.locator('.feature-card:visible').count()==2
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
