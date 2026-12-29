"""Update all 26 hand-authored guides, the guides index hub, and sitemap.xml cleanly."""
import json
import re
import xml.etree.ElementTree as ET
from html import escape as e, unescape
from pathlib import Path
from blog_metadata import (
    AUTHORS,
    EXTRA_FAQS,
    GUIDE_META,
    MODIFIED_DATE,
    MODIFIED_LABEL,
    SSR_TOOL_OUTPUTS,
    build_faq_schema_node,
    get_author_jsonld,
    render_author_card,
    render_callout,
    render_illustration,
    render_key_takeaways,
    render_meta_byline,
    render_sources,
    resolve_seo_meta,
    validate_registry,
)
from feature_guide_content import ARTICLES

ROOT = Path(__file__).resolve().parents[1]
WEB = ROOT / 'web/discover'
GUIDES_DIR = WEB / 'guides'


def enhance_plain_sections(src: str, slug: str) -> str:
    """Turn dense inline lists into scannable guide-steps/tables without stretching words."""
    if slug == 'how-to-save-money-from-salary-every-month':
        src = re.sub(
            r'(<section class="prose-block" id="five-steps">.*?<h2>[^<]*</h2>)\s*<p>1\. Confirm the actual salary credit\..*?</p>\s*(</section>)',
            r'\1<ol class="guide-steps">'
            r'<li><span class="step-number">01</span><div><h3>Confirm actual credit</h3><p>Check the exact post-tax salary deposited rather than gross CTC.</p></div></li>'
            r'<li><span class="step-number">02</span><div><h3>Ring-fence monthly bills</h3><p>Mark fixed commitments due before next payday so they never drift into daily spend.</p></div></li>'
            r'<li><span class="step-number">03</span><div><h3>Fund annual renewals early</h3><p>Move your monthly share via the <a href="/discover/guides/how-to-build-emergency-fund-and-sinking-funds">sinking fund calculation</a>.</p></div></li>'
            r'<li><span class="step-number">04</span><div><h3>Set one flexible cap</h3><p>Assign a realistic allowance for dining, delivery, and discretionary UPI scans.</p></div></li>'
            r'<li><span class="step-number">05</span><div><h3>Verify after the biggest debit</h3><p>Record savings first and recheck balance safety right after rent or EMI clears.</p></div></li>'
            r'</ol>\2',
            src,
            count=1,
            flags=re.S,
        )
    elif slug == 'best-expense-tracker-app-india':
        src = re.sub(
            r'(<section class="prose-block" id="criteria">.*?<h2>[^<]*</h2>)\s*<p>1\. Enter income.*?</p>\s*<p>5\. Set a reminder.*?</p>\s*(</section>)',
            r'\1<div class="guide-table-wrap"><table class="guide-table">'
            r'<thead><tr><th>#</th><th>Shortlist Test</th><th>Pass Criteria</th></tr></thead><tbody>'
            r'<tr><td><strong>01</strong></td><td>Income separation</td><td>Salary entries never inflate expense totals or charts</td></tr>'
            r'<tr><td><strong>02</strong></td><td>No-SMS UPI logging</td><td>Log small purchases cleanly when banks send no SMS</td></tr>'
            r'<tr><td><strong>03</strong></td><td>Date correction</td><td>Adjust cash fare dates accurately without breaking reports</td></tr>'
            r'<tr><td><strong>04</strong></td><td>No card double-counting</td><td>Statement repayments clear dues without duplicating purchases</td></tr>'
            r'<tr><td><strong>05</strong></td><td>Variable bill alerts</td><td>Set due reminders even before exact statement totals arrive</td></tr>'
            r'<tr><td><strong>06</strong></td><td>Selective trip splits</td><td>Exclude friends who skipped an activity from sharing that bill</td></tr>'
            r'<tr><td><strong>07</strong></td><td>Clean CSV/JSON export</td><td>Dates, categories, and amounts reconcile reliably outside the app</td></tr>'
            r'</tbody></table></div>\2',
            src,
            count=1,
            flags=re.S,
        )
    elif slug == 'how-to-track-daily-expenses-india':
        src = re.sub(
            r'(<section class="prose-block" id="routine">.*?<h2>[^<]*</h2>)\s*<p>1\. Gather receipts.*?</p>\s*<p>2\. In ExpenCircle.*?</p>\s*<p>3\. Compare the day.*?</p>\s*(</section>)',
            r'\1<ol class="guide-steps">'
            r'<li><span class="step-number">01</span><div><h3>Match completed purchases</h3><p>Gather paper receipts, open UPI history, and review any <a href="/discover/guides/auto-track-expenses-gmail-sms-india">optional bank alerts</a>.</p></div></li>'
            r'<li><span class="step-number">02</span><div><h3>Batch missing rows together</h3><p>Use Add Another Entry cleanly—e.g. ₹30 cash tea + ₹90 UPI ride = ₹120 new batch if ₹260 lunch was already logged.</p></div></li>'
            r'<li><span class="step-number">03</span><div><h3>Reconcile &amp; tag doubts</h3><p>Check the day total against actual cash/UPI outflows and note unresolved amounts with exact dates for follow-up.</p></div></li>'
            r'</ol>\2',
            src,
            count=1,
            flags=re.S,
        )
    elif slug == 'local-first-vs-cloud-expense-tracker-privacy':
        src = re.sub(
            r'(<section class="prose-block" id="matrix">.*?<h2>[^<]*</h2>)\s*<p>One device\..*?</p>\s*<p>Several devices\..*?</p>\s*<p>Shared records\..*?</p>\s*(</section>)',
            r'\1<div class="guide-table-wrap"><table class="guide-table">'
            r'<thead><tr><th>Setup</th><th>Where Data Lives</th><th>What To Verify First</th></tr></thead><tbody>'
            r'<tr><td><strong>Single Phone (Local)</strong></td><td>Device / browser storage</td><td>Keep periodic CSV/JSON exports before clearing browser data or uninstalling</td></tr>'
            r'<tr><td><strong>Phone + Web App</strong></td><td>Account cloud backup</td><td>Confirm cloud storage opt-in and check one recent synced entry across devices</td></tr>'
            r'<tr><td><strong>Family &amp; Split Groups</strong></td><td>Automatic cloud sync</td><td>Review <a href="/family">household view limits</a> and <a href="/privacy-policy#local-storage-and-cloud-sync">storage policy</a></td></tr>'
            r'</tbody></table></div>\2',
            src,
            count=1,
            flags=re.S,
        )
    return src


def update_hand_authored_guide(path: Path, slug: str) -> None:
    src = path.read_text('utf8')
    title_match = re.search(r'<title>(.*?)</title>', src, re.S)
    desc_match = re.search(r'<meta name="description" content="(.*?)"', src, re.S)
    assert title_match and desc_match, slug

    cur_title = unescape(title_match.group(1))
    cur_desc = unescape(desc_match.group(1))
    seo_title, seo_desc = resolve_seo_meta(slug, cur_title, cur_desc)
    info = GUIDE_META[slug]
    published = info.get('published', MODIFIED_DATE)

    # 1. Replace <title>, og:title, description, og:description
    src = re.sub(r'<title>.*?</title>', f'<title>{e(seo_title)}</title>', src, count=1, flags=re.S)
    src = re.sub(
        r'<meta name="description" content="[^"]*">',
        f'<meta name="description" content="{e(seo_desc, quote=True)}">',
        src,
        count=1,
    )
    src = re.sub(
        r'<meta property="og:title" content="[^"]*">',
        f'<meta property="og:title" content="{e(seo_title, quote=True)}">',
        src,
        count=1,
    )
    src = re.sub(
        r'<meta property="og:description" content="[^"]*">',
        f'<meta property="og:description" content="{e(seo_desc, quote=True)}">',
        src,
        count=1,
    )

    # 2. Strip any previously injected blocks for clean idempotent rebuilds
    src = re.sub(r'<section class="key-takeaways"[^>]*>.*?</section>\s*', '', src, flags=re.S)
    src = re.sub(r'<figure class="reading-figure reading-illustration"[^>]*>.*?</figure>\s*', '', src, flags=re.S)
    src = re.sub(r'<div class="callout-formula"[^>]*>.*?</div>\s*', '', src, flags=re.S)
    src = re.sub(r'<section class="guide-sources"[^>]*>.*?</section>\s*', '', src, flags=re.S)
    src = re.sub(r'<aside class="author-trust"[^>]*>.*?</aside>\s*', '', src, flags=re.S)
    if slug in EXTRA_FAQS:
        src = re.sub(r'<section id="questions"><h2>Common questions</h2>.*?</section>\s*', '', src, flags=re.S)
        src = re.sub(r'\s*<a href="#questions">Common questions</a>', '', src)

    # 3. Unhide & pre-populate SSR initial result for interactive calculators
    src = re.sub(
        r'<div hidden class="money-tool" data-money-tool="([a-z]+)">',
        r'<div class="money-tool" data-money-tool="\1">',
        src,
    )
    tool_m = re.search(r'data-money-tool="([a-z]+)"', src)
    if tool_m:
        tool_key = tool_m.group(1)
        ssr_text = SSR_TOOL_OUTPUTS[tool_key]
        src = re.sub(
            r'(<div class="money-tool" data-money-tool="' + tool_key + r'".*?<output aria-live="polite">).*?(</output>)',
            r'\g<1>' + e(ssr_text) + r'\2',
            src,
            count=1,
            flags=re.S,
        )

    # 4. Upgrade dense text sections into scannable steps / tables where mapped
    src = enhance_plain_sections(src, slug)

    # 5. Insert Key takeaways + Editorial illustration right after Quick Answer
    qa_pattern = re.compile(r'(<section class="quick-answer"[^>]*>.*?</section>)', re.S)
    assert qa_pattern.search(src), f'Missing quick-answer in {slug}'
    top_blocks = '\n' + render_key_takeaways(slug)
    illus_html = render_illustration(slug)
    if illus_html:
        top_blocks += '\n' + illus_html
    src = qa_pattern.sub(lambda m: m.group(1) + top_blocks, src, count=1)

    # 6. Insert Formula / Rule Callout cleanly at the end of the first prose-block
    callout_html = render_callout(slug)
    if callout_html:
        prose_pat = re.compile(r'(<section class="prose-block"[^>]*>.*?)(</section>)', re.S)
        assert prose_pat.search(src), f'Missing prose-block in {slug}'
        src = prose_pat.sub(lambda m: m.group(1) + '\n' + callout_html + '\n' + m.group(2), src, count=1)

    # 7. Ensure FAQ section exists (add EXTRA_FAQS for the 14 worked examples + TOC anchor)
    if slug in EXTRA_FAQS and 'id="questions"' not in src:
        faq_items = ''.join(
            f'<details><summary>{e(q)}</summary><p>{e(ans)}</p></details>'
            for q, ans in EXTRA_FAQS[slug]
        )
        faq_block = f'<section id="questions"><h2>Common questions</h2><div class="faq-list">{faq_items}</div></section>\n'
        src = src.replace('<div class="article-end">', faq_block + '<div class="article-end">', 1)
        src = re.sub(
            r'(<aside class="article-toc">.*?<nav aria-label="On this page">.*?)(</nav>)',
            r'\1\n<a href="#questions">Common questions</a>\2',
            src,
            count=1,
            flags=re.S,
        )

    # 8. Insert Sources + Author bio right before <div class="article-end">
    end_marker = '<div class="article-end">'
    assert end_marker in src, f'Missing article-end in {slug}'
    src = src.replace(
        end_marker,
        render_sources(slug) + '\n' + render_author_card(slug) + '\n' + end_marker,
        1,
    )

    # 9. Extract all FAQs from the article & rebuild JSON-LD with Person + Dates + FAQPage
    faq_pairs = [
        (
            html_to_plain(q),
            html_to_plain(ans),
        )
        for q, ans in re.findall(r'<details><summary>(.*?)</summary><p>(.*?)</p></details>', src, re.S)
    ]
    assert len(faq_pairs) >= 2, f'Expected >=2 FAQs in {slug}'

    ld_match = re.search(r'<script type="application/ld\+json">(.*?)</script>', src, re.S)
    assert ld_match, slug
    ld_obj = json.loads(ld_match.group(1))
    new_graph = []
    for node in ld_obj.get('@graph', []):
        if node.get('@type') == 'FAQPage':
            continue
        if node.get('@type') == 'Article':
            node['description'] = seo_desc
            node['datePublished'] = published
            node['dateModified'] = MODIFIED_DATE
            node['author'] = get_author_jsonld(slug)
        new_graph.append(node)
    faq_node = build_faq_schema_node(faq_pairs)
    if faq_node:
        new_graph.append(faq_node)
    ld_obj['@graph'] = new_graph
    new_ld = json.dumps(ld_obj, ensure_ascii=False).replace('<', '\\u003c')
    src = src[: ld_match.start(1)] + new_ld + src[ld_match.end(1) :]

    # 10. Compute concise read-time label & update .article-meta
    art_m = re.search(r'<article class="article-body">(.*?)</article>', src, re.S)
    assert art_m, slug
    word_count = len(re.sub(r'<[^>]+>', ' ', art_m.group(1)).split())
    minutes = max(2, round(word_count / 190) + 1)
    byline_html = render_meta_byline(slug, MODIFIED_DATE, MODIFIED_LABEL, f'{minutes} min read')
    src = re.sub(
        r'<div class="article-meta">.*?</div>',
        f'<div class="article-meta">{byline_html}</div>',
        src,
        count=1,
        flags=re.S,
    )

    path.write_text(src, 'utf8')


def html_to_plain(snippet: str) -> str:
    return re.sub(r'\s+', ' ', unescape(re.sub(r'<[^>]+>', ' ', snippet))).strip()


def update_guides_index() -> None:
    index_path = GUIDES_DIR / 'index.html'
    src = index_path.read_text('utf8')

    src = re.sub(r'<section class="tools-strip" id="story-tools"[^>]*>.*?</section>', '', src, flags=re.S)
    src = re.sub(r'<section class="authors-directory" id="authors"[^>]*>.*?</section>', '', src, flags=re.S)

    tools = [
        ('Bank Statement CSV Classifier', '/tools/bank-statement-classifier'),
        ('Group Trip & Flatmate Bill Splitter', '/tools/trip-bill-splitter'),
        ('₹30k Daily Budget Tool', '/discover/guides/manage-30000-salary-india'),
        ('₹1 Lakh Goal Tool', '/discover/guides/save-one-lakh-in-one-year'),
        ('PG vs Flat Cost Tool', '/discover/guides/pg-vs-flat-bangalore'),
        ('Rent Affordability Tool', '/discover/guides/how-much-rent-can-i-afford'),
        ('GPay AutoPay Reserve', '/discover/guides/check-autopay-google-pay-india'),
        ('Zomato Spend Calculator', '/discover/guides/total-spent-on-zomato'),
        ('Petrol Cost per Km', '/discover/guides/petrol-cost-per-km-calculator'),
        ('Indian Wedding Cost Tool', '/discover/guides/indian-wedding-budget-calculator'),
        ('Bank Statement Balance', '/discover/guides/track-expenses-from-bank-statement'),
        ('Personal Net Worth Tool', '/discover/guides/calculate-personal-net-worth-india'),
    ]
    tool_links = ''.join(
        f'<a class="tool-chip" href="{href}">{e(label)} ↗</a>'
        for label, href in tools
    )
    tools_strip = (
        '<section class="tools-strip" id="story-tools" aria-label="Free money calculators">'
        '<div><p class="eyebrow"><span></span>12 Free utilities &amp; calculators</p>'
        '<h2>Run your numbers before opening the app.</h2></div>'
        f'<div class="tool-chips">{tool_links}</div>'
        '</section>'
    )

    author_cards = ''.join(
        '<article class="author-dir-card">'
        f'<span class="author-avatar" aria-hidden="true">{e(a["initials"])}</span>'
        f'<div><h3>{e(a["name"])}</h3><small>{e(a["role"])}</small><p>{e(a["bio"])}</p></div>'
        '</article>'
        for a in AUTHORS.values()
    )
    authors_section = (
        '<section class="authors-directory" id="authors" aria-label="ExpenCircle contributors">'
        '<p class="eyebrow"><span></span>Contributors</p>'
        '<h2>Who writes these guides</h2>'
        f'<div class="authors-grid">{author_cards}</div>'
        '</section>'
    )

    src = src.replace('<section aria-label="Feature guide library">', tools_strip + '<section aria-label="Feature guide library">', 1)
    src = src.replace('<div class="library-note">', authors_section + '<div class="library-note">', 1)
    index_path.write_text(src, 'utf8')


def update_sitemap() -> None:
    sm_path = WEB / 'sitemap.xml'
    tree = ET.parse(sm_path)
    root = tree.getroot()
    ns = 'http://www.sitemaps.org/schemas/sitemap/0.9'
    ET.register_namespace('', ns)
    for url_el in root.findall(f'{{{ns}}}url'):
        lm = url_el.find(f'{{{ns}}}lastmod')
        if lm is None:
            lm = ET.SubElement(url_el, f'{{{ns}}}lastmod')
        lm.text = MODIFIED_DATE
    tree.write(sm_path, encoding='utf-8', xml_declaration=True)


def main() -> None:
    all_guide_paths = sorted(GUIDES_DIR.glob('*/index.html'))
    all_slugs = [p.parent.name for p in all_guide_paths]
    validate_registry(all_slugs)

    generated_slugs = {a['slug'] for a in ARTICLES}
    updated = 0
    for p in all_guide_paths:
        slug = p.parent.name
        if slug not in generated_slugs:
            update_hand_authored_guide(p, slug)
            updated += 1

    update_guides_index()
    update_sitemap()
    print(f'Updated {updated} hand-authored guides (illustrations, callouts, FAQs, FAQPage JSON-LD), guides/index.html, and sitemap.xml.')


if __name__ == '__main__':
    main()
