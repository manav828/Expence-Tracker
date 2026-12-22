"""Build crawlable feature articles from reviewed editorial content and captures.

Use --refresh-media after recording new screens and rendering in output/refresh.
No application data or production credentials are used by this builder.
"""
from pathlib import Path
from html import escape as e
import json, re, sys
from PIL import Image
from feature_guide_content import ARTICLES
from guide_annotations import ANNOTATIONS

ROOT = Path(__file__).resolve().parents[1]
WEB = ROOT/'web/discover'
OUT = ROOT/'output/refresh'
refresh = '--refresh-media' in sys.argv
editorial = ROOT/'scripts/guide_media'
BASE = 'https://www.expencircle.com'
DATE = '2026-12-13'
notes = json.loads((editorial/'practical_notes.json').read_text('utf8'))
media = WEB/'media'
shots = WEB/'guide-images'; shots.mkdir(exist_ok=True)
demos = json.loads((editorial/'demos.json').read_text('utf8'))

def timecode(t): return f'{int(t)//60}:{int(t)%60:02}'
def iso_duration(t): return f'PT{int(t)//60}M{int(t)%60}S'
def schema(obj): return '<script type="application/ld+json">'+json.dumps(obj,ensure_ascii=False).replace('<','\\u003c')+'</script>'
def nav():
    page=(WEB/'index.html').read_text('utf8')
    return page[page.index('<header class="site-header">'):page.index('</header>')+9].replace('src="brand.png"', 'src="/discover/brand.png"')

def footer():
    return '<footer class="guide-footer guide-shell"><div><a class="guide-brand" href="/"><img src="/discover/brand.png" width="28" height="28" alt="">ExpenCircle</a><p>Understand your money.<br>Enjoy what it makes possible.</p></div><nav aria-label="Footer"><a href="/discover/guides">All feature guides</a><a href="/#plans">Compare plans</a><a href="/#film">Watch the app tour</a><a href="/app/">Open ExpenCircle</a></nav><small>© 2026 ExpenCircle · Actual app screens, sample data.</small></footer>'
def head(title,desc,url,og,structured):
    return f'''<!doctype html><html lang="en-IN"><head><script src="/discover/appearance.js"></script><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="theme-color" content="#00583e"><title>{e(title)}</title><meta name="description" content="{e(desc,quote=True)}"><link rel="canonical" href="{url}"><meta name="robots" content="index,follow,max-image-preview:large,max-video-preview:-1"><meta property="og:site_name" content="ExpenCircle"><meta property="og:type" content="{'website' if structured.get('@type') == 'CollectionPage' else 'article'}"><meta property="og:title" content="{e(title,quote=True)}"><meta property="og:description" content="{e(desc,quote=True)}"><meta property="og:url" content="{url}"><meta property="og:image" content="{BASE}{og}"><meta name="twitter:card" content="summary_large_image"><link rel="alternate" type="text/plain" href="/llms.txt" title="ExpenCircle product and guide index"><link rel="icon" href="/discover/brand.png"><link rel="stylesheet" href="/discover/guides/guides.css"><link rel="stylesheet" href="/discover/page.css"><link rel="stylesheet" href="/discover/premium.css"><script defer src="/discover/navigation.js"></script><link rel="stylesheet" href="/discover/appearance.css">{schema(structured)}<script src="/discover/guides/guides.js" defer></script></head>'''


ARTICLES = sorted(ARTICLES, key=lambda a: (0 if a['slug'] in {'remember-multiple-credit-card-due-dates','split-one-receipt-across-budget-categories','split-hotel-bill-different-nights','restart-expense-tracking-after-missing-days'} else 1 if 'discussion' in a else 2))
by_slug={a['slug']:a for a in ARTICLES}
for a in ARTICLES:
    slug=a['slug'];film='demos/'+slug
    note = notes[slug]
    further = ''
    if slug in {'sms-logging', 'track-small-upi-payments-without-sms'}:
        further = '<p><a href="/discover/guides/auto-track-expenses-gmail-sms-india">Compare SMS and Gmail alerts and their permissions</a></p>'
    screen=a.get('screen',slug)
    image_source=OUT/'captures'/a['screenshot']/a['frame']
    if refresh and (screen == slug or screen in {'reminder-form','warranty-receipt'}):
        image=Image.open(image_source).convert('RGB');image.thumbnail((824,1684))
        image.save(shots/(screen+'.webp'),'WEBP',quality=88,method=6)
    with Image.open(shots/(screen+'.webp')) as published:
        w,h=published.size
    url=f'{BASE}/discover/guides/{slug}'
    info=demos[slug];transcript=info['transcript']
    for extension in ('.mp4', '.vtt', '.jpg'):
        asset = media/(film+extension)
        if not asset.is_file() or not asset.stat().st_size:
            raise FileNotFoundError(asset)
    annotations=ANNOTATIONS.get(slug, ANNOTATIONS[screen])
    controls=''.join(f'<li><button class="control-note" data-marker="{i}" type="button" aria-pressed="false"><span class="note-number">{i}</span><span><strong>{e(r["label"])}</strong><span>{e(r["text"])}</span></span></button></li>' for i,r in enumerate(annotations,1))
    markers=''.join(f'<button type="button" class="screen-marker region-{r["shape"]} badge-{r["badge"]}" data-marker="{i}" style="--left:{r["x"]/412*100:.4f}%;--top:{r["y"]/842*100:.4f}%;--width:{r["width"]/412*100:.4f}%;--height:{r["height"]/842*100:.4f}%" aria-label="{i}. {e(r["label"],quote=True)}" aria-pressed="false"><span>{i}</span></button>' for i,r in enumerate(annotations,1))
    steps=''.join(f'<li><span class="step-number">0{i}</span><div><h3>{e(title)}</h3><p>{e(body)}</p></div></li>' for i,(title,body) in enumerate(a['steps'],1))
    faqs=''.join(f'<details><summary>{e(q)}</summary><p>{e(answer)}</p></details>' for q,answer in a['faqs'])
    related=''.join(f'<a href="/discover/guides/{r}"><small>{e(by_slug[r]["category"])}</small><h3>{e(by_slug[r]["title"])}</h3><span>Read the guide <span aria-hidden="true">↗</span></span></a>' for r in a['related'])
    minutes=max(3,round(len(' '.join([note['body'],a['answer'],a['limits'],str(a['steps']),str(a['faqs']),a['example'][1]]).split())/180)+2)
    structured={'@context':'https://schema.org','@graph':[
        {'@type':'Article','@id':url+'#article','headline':a['title'],'description':a['description'],'mainEntityOfPage':url,'inLanguage':'en-IN','datePublished':DATE,'dateModified':'2026-12-17','author':{'@type':'Organization','name':'ExpenCircle','url':BASE+'/'},'publisher':{'@type':'Organization','name':'ExpenCircle','logo':{'@type':'ImageObject','url':BASE+'/discover/brand.png'}},'image':BASE+f'/discover/guide-images/{screen}.webp','video':{'@id':BASE+'/discover/media/'+film+'.mp4#video'},'about':a['category']},
        {'@type':'BreadcrumbList','itemListElement':[{'@type':'ListItem','position':1,'name':'ExpenCircle','item':BASE+'/'},{'@type':'ListItem','position':2,'name':'Guides','item':BASE+'/discover/guides'},{'@type':'ListItem','position':3,'name':a['title'],'item':url}]},
        {'@type':'VideoObject','@id':BASE+'/discover/media/'+film+'.mp4#video','name':a['title'],'description':a['description'],'thumbnailUrl':BASE+'/discover/media/'+film+'.jpg','uploadDate':DATE+'T00:00:00+05:30','contentUrl':BASE+'/discover/media/'+film+'.mp4','duration':iso_duration(info['seconds']),'inLanguage':'en-IN','transcript':transcript}]}
    html=head(note['title']+' | ExpenCircle',a['description'],url,'/discover/media/'+film+'.jpg',structured)+f'''<body>{nav()}<main id="main"><section class="article-hero guide-shell"><nav class="breadcrumbs" aria-label="Breadcrumb"><a href="/discover/guides">Blog</a><span aria-hidden="true">/</span><span>{e(a['category'])}</span></nav><p class="eyebrow"><span></span>{e(a['category'])} · A practical guide</p><h1>{e(a['title'])}</h1><p class="article-deck">{e(a['description'])}</p><div class="article-meta"><span>By ExpenCircle</span><span>Updated <time datetime="2026-12-17">17 December 2026</time></span><span>{minutes} min read + video</span></div></section>
<div class="article-layout guide-shell"><aside class="article-toc"><p>IN THIS GUIDE</p><nav aria-label="On this page"><a href="#overview">The short answer</a><a href="#screen">Know the controls</a><a href="#steps">Use it step by step</a><a href="#watch">Watch the walkthrough</a><a href="#example">Illustrative example</a><a href="#questions">Common questions</a></nav><a class="toc-back" href="/discover/guides">← All feature guides</a></aside><article class="article-body"><section class="quick-answer" id="overview"><p class="eyebrow">Overview</p><h2>The short answer</h2><p>{e(a['answer'])}</p><h2>{e(note['heading'])}</h2><p>{e(note['body'])}</p>{further}</section>
<section id="screen" class="screen-section"><div class="section-heading"><span class="section-index">01 / GET FAMILIAR</span><h2>Know where to tap.</h2><p>Each numbered outline fits the button, field or section it explains. Select a number to match it with the explanation.</p></div><div class="screen-explainer"><figure><div class="annotated-screen"><img src="/discover/guide-images/{screen}.webp" alt="ExpenCircle {e(screen.replace('-', ' '),quote=True)} screen highlighting {e(', '.join(r['label'] for r in annotations),quote=True)}" width="{w}" height="{h}" loading="lazy">{markers}</div><figcaption>Actual app UI · Sample data{(' · Family preview' if a['film'].startswith('05') else '')}. Outlines are guide annotations, not app controls.</figcaption></figure><ol class="control-notes">{controls}</ol></div></section>
<section id="steps"><span class="section-index">02 / TRY IT YOURSELF</span><h2>How to use it in ExpenCircle</h2><ol class="guide-steps">{steps}</ol></section>
<section id="watch"><span class="section-index">03 / SEE IT IN ACTION</span><h2>Watch the steps.</h2><div class="guide-player"><video controls playsinline preload="none" poster="/discover/media/{film}.jpg" width="3840" height="2160" aria-label="{e(a['title'],quote=True)} walkthrough"><source src="/discover/media/{film}.mp4" type="video/mp4"><track kind="captions" srclang="en" label="English" src="/discover/media/{film}.vtt"><a href="/discover/media/{film}.mp4">Open the video</a></video></div><div class="player-actions"><span>{timecode(round(info['seconds']))} · Sample app screens · AI narration</span></div><details class="transcript"><summary>Read the transcript</summary><p>{e(transcript)}</p></details></section>
<section class="worked-example" id="example"><span class="section-index">04 / ILLUSTRATIVE EXAMPLE</span><h2>{e(a['example'][0])}</h2><p>{e(a['example'][1])}</p></section><section class="guide-note"><h2>Before you rely on it</h2><p>{e(a['limits'])}</p></section><section id="questions"><h2>Common questions</h2><div class="faq-list">{faqs}</div></section><div class="article-end"><span class="eyebrow">Make it your own</span><h2>Try it in ExpenCircle</h2><p>Open ExpenCircle and follow the steps at your own pace.</p><a class="guide-cta" href="/app/">Open ExpenCircle ↗</a></div></article></div><section class="related-guides guide-shell"><p class="eyebrow">Keep exploring</p><h2>Related guides</h2><div>{related}</div></section></main>{footer()}</body></html>'''
    path=WEB/'guides'/slug;path.mkdir(exist_ok=True,parents=True);(path/'index.html').write_text(html,'utf8')

categories=list(dict.fromkeys(a['category'] for a in ARTICLES))
cards=''.join(f'''<article class="feature-card" data-category="{e(a['category'],quote=True)}"><a href="/discover/guides/{a['slug']}"><div class="card-art"><img src="/discover/guide-images/{a.get('screen',a['slug'])}.webp" width="412" height="842" alt="" loading="lazy"><span class="card-play" aria-hidden="true">▶</span><span class="card-label">SCREEN GUIDE + VIDEO</span></div><div class="card-copy"><small>{e(a['category'])}</small><h2>{e(a['title'])}</h2><p>{e(a['description'])}</p><span class="read-link">Read the article <span aria-hidden="true">↗</span></span></div></a></article>''' for a in ARTICLES)
buttons=f'<button type="button" aria-pressed="true" data-filter="all">All articles <span>{len(ARTICLES)}</span></button>'+''.join(f'<button type="button" aria-pressed="false" data-filter="{e(c,quote=True)}">{e(c)}</button>' for c in categories)
url=BASE+'/discover/guides'
structured={'@context':'https://schema.org','@type':'CollectionPage','name':'ExpenCircle feature guides','url':url,'description':'Learn ExpenCircle with narrated videos, annotated app screenshots and practical examples.','mainEntity':{'@type':'ItemList','itemListElement':[{'@type':'ListItem','position':i,'name':a['title'],'url':url+'/'+a['slug']} for i,a in enumerate(ARTICLES,1)]}}
index=head('ExpenCircle feature guides · Videos & visual walkthroughs','Learn expense tracking, budgets, Split groups, photo sharing and Family Finance with ExpenCircle videos, annotated screenshots and practical examples.',url,'/discover/media/01-daily-money.jpg',structured)+f'''<body>{nav()}<main id="main" class="guide-shell"><section class="library-hero"><p class="eyebrow"><span></span>The ExpenCircle blog</p><h1>Less guessing.<br><em>More getting it.</em></h1><p>Find practical answers about UPI payments, household budgets and shared trips, with examples you can check in the app.</p><div class="library-facts"><span>{len(ARTICLES)} practical guides</span><span>Narrated feature videos</span><span>Numbered app screenshots</span></div></section><section aria-label="Feature guide library"><div class="library-tools"><div class="guide-filters" role="group" aria-label="Filter guides by topic">{buttons}</div><label class="guide-search"><span class="sr-only">Search feature guides</span><input type="search" placeholder="Search questions and features…" aria-label="Search feature guides"></label></div><p class="filter-status" role="status">Showing all {len(ARTICLES)} feature guides</p><div class="feature-grid">{cards}</div><p class="no-results" hidden>No matching guide. Try “budget”, “photos” or “family”.</p></section><div class="library-note"><strong>See the real app.</strong><p>These guides use actual ExpenCircle widgets with sample data. Phone-only behaviour, membership conditions and the Family preview are labelled in the relevant articles.</p></div></main>{footer()}</body></html>'''
# The published library also contains hand-authored guides without demo metadata.
# A partial catalogue cannot reproduce their cards, structured data or sitemap.
additional = {p.parent.name for p in (WEB/'guides').glob('*/index.html')} - by_slug.keys()
if additional:
    print(f'Built {len(ARTICLES)} feature guides. Preserved the library and sitemap '
          f'with {len(additional)} additional guides. Update both manually for new URLs.')
else:
    (WEB/'guides/index.html').write_text(index,'utf8')
    paths = ['/', '/gmail', '/family', '/split', '/discover/guides',
             '/privacy-policy', '/terms-of-service', '/delete-account']
    paths.extend('/discover/guides/' + slug for slug in by_slug)
    # A common publication date would misrepresent updates to independent pages.
    entries = ''.join(f'<url><loc>{BASE}{path}</loc></url>' for path in paths)
    (WEB/'sitemap.xml').write_text(
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        f'<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">{entries}</urlset>', 'utf8')
    print(f'Built {len(ARTICLES)} feature guides, library and sitemap.')
