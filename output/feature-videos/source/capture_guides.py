"""Capture guide-only scenes using actual widgets and isolated local fixtures."""
from pathlib import Path
from urllib.parse import urlparse, unquote
import base64, json, os, sys
from playwright.sync_api import sync_playwright

root = Path(os.environ['TEMP']) / 'ec-blog-review'
media = Path('output/feature-videos/source/captures')
pw = sync_playwright().start()
browser = pw.chromium.launch(channel='chrome', args=['--enable-unsafe-swiftshader'])
pg = browser.new_page(viewport={'width':412,'height':842}, device_scale_factor=3, service_workers='block')
def local(route):
    path = unquote(urlparse(route.request.url).path).lstrip('/') or 'index.html'
    if 'canvaskit/' in path:
        path = 'canvaskit/' + path.split('canvaskit/')[-1]
    file = root/path
    if file.is_file(): route.fulfill(path=str(file))
    else: route.abort()
pg.route('http://localhost:7654/**',local)
pg.route('**/canvaskit/**',local)
def fixture(route):
    path=urlparse(route.request.url).path
    response=[]
    if path.endswith('membership_launch'): response={'enabled':True,'plan':'Free','launchOffer':True}
    if path.endswith('plus_prices'): response=[{'term':'yearly','amount_paise':39900},{'term':'monthly','amount_paise':5900}]
    if path.endswith('membership_family'): response={'incoming':[],'owned':[]}
    if path.endswith('membership_photo_boost'): response={'capacityBytes':1073741824,'usedBytes':0,'remaining':5}
    route.fulfill(json=response)
pg.route('https://video-demo.invalid/**',fixture)
pg.add_init_script("""for(const k of ['has_completed_onboarding_v1','is_guest_mode_v1','storage_mode_has_chosen_v1']) localStorage.setItem('flutter.'+k,'true')""")
client=pg.context.new_cdp_session(pg); current=None; frames=[]
def received(ev):
    if current:
        name=f'{len(frames):04}.jpg';(current/name).write_bytes(base64.b64decode(ev['data']))
        frames.append((name,ev['metadata']['timestamp']))
    client.send('Page.screencastFrameAck',{'sessionId':ev['sessionId']})
client.on('Page.screencastFrame',received)
def wait(ms=700): pg.wait_for_timeout(ms)
def tap(x,y): pg.mouse.click(x,y);wait()
def text(label): pg.get_by_text(label,exact=True).last.click(force=True);wait()
def scroll(amount): pg.mouse.move(205,600);pg.mouse.wheel(0,amount);wait(1100)
def nav(view): pg.goto('http://localhost:7654/?view='+view);wait(3500)
def scene(slug,n,action=lambda:None):
    global current, frames
    current=media/f'{slug}-{n:02}';current.mkdir(exist_ok=True,parents=True);frames=[]
    client.send('Page.startScreencast',{'format':'jpeg','quality':95,'maxWidth':1236,'maxHeight':2526,'everyNthFrame':2})
    pg.screenshot(path=str(current/'start.png'));wait(600);action();wait(1800)
    pg.screenshot(path=str(current/'end.png'));client.send('Page.stopScreencast')
    sequence=[(f,t-frames[0][1]) for f,t in frames] if frames else []
    (current/'frames.json').write_text(json.dumps(sequence),'utf8')
    (current/'screen.txt').write_text(pg.locator('body').inner_text(),'utf8')
    print(current.name,'captured',len(frames),flush=True);current=None

only=set(sys.argv[1:])
if not only or 'data' in only:
    nav('backup');scene('06-your-data',1,lambda:tap(175,303))
    nav('export');scene('06-your-data',2)
    scene('06-your-data',3,lambda:tap(300,358))
if not only or 'membership' in only:
    nav('membership');scene('07-membership',1)
    scene('07-membership',2,lambda:(scroll(950),scroll(500)))
    scene('07-membership',3,lambda:(scroll(900),scroll(800)))
if not only or 'notifications' in only:
    nav('notifications');scene('08-notifications',1)
if not only or 'boosts' in only:
    # Restore the isolated synthetic session, then show the actual vault action.
    nav('membership');nav('split');tap(364,795)
    scene('09-photo-boosts',1)
    scene('09-photo-boosts',2,lambda:tap(111,157))
if not only or 'family' in only:
    nav('family');scene('05-family-finance',1,lambda:tap(268,90))
    scene('05-family-finance',2,lambda:tap(131,795))
    scene('05-family-finance',3,lambda:tap(338,407))
    scene('05-family-finance',4,lambda:tap(356,795))
    tap(51,795);scene('05-family-finance',5,lambda:tap(379,90))
    scene('05-family-finance',6,lambda:tap(180,725))
browser.close();pw.stop()
