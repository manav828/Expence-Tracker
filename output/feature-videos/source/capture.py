exec(open('output/feature-videos/source/capture_base.py',encoding='utf8').read())
import json
media=Path('output/feature-videos/source/captures');media.mkdir(exist_ok=True)
client=pg.context.new_cdp_session(pg)
current=None;frames=[]
def received(ev):
 if current:
  path=current/f'{len(frames):04}.jpg';path.write_bytes(base64.b64decode(ev['data']));frames.append((path.name,ev['metadata']['timestamp']))
 client.send('Page.screencastFrameAck',{'sessionId':ev['sessionId']})
client.on('Page.screencastFrame',received)
def wait(ms=700):pg.wait_for_timeout(ms)
def tap(x,y):pg.mouse.click(x,y);wait(450)
def text(name):
 loc=pg.get_by_text(name,exact=True).last
 loc.click(force=True,timeout=2500);wait(500)
def write(x,y,s):tap(x,y);pg.keyboard.type(s,delay=130);wait(500)
def scroll(amount):pg.mouse.move(210,590);pg.mouse.wheel(0,amount);wait(1400)
def nav(view=''):
 pg.goto('http://localhost:7654/?view='+view);wait(1800)
def scene(slug,n,action=lambda:None):
 global current,frames
 current=media/f'{slug}-{n:02}';current.mkdir(exist_ok=True);frames=[]
 client.send('Page.startScreencast',{'format':'jpeg','quality':95,'maxWidth':1236,'maxHeight':2526,'everyNthFrame':2})
 # A starting image guarantees a frame even when the UI is still.
 pg.screenshot(path=str(current/'start.png'))
 wait(550)
 action()
 wait(1400)
 pg.screenshot(path=str(current/'end.png'))
 client.send('Page.stopScreencast')
 if frames:
  first=frames[0][1];sequence=[(f,t-first) for f,t in frames]
 else:sequence=[]
 (current/'frames.json').write_text(json.dumps(sequence))
 (current/'screen.txt').write_text(pg.locator('body').inner_text(),'utf8')
 print(current.name,'captured',len(frames),flush=True)
 current=None
def addfirst():tap(206,770);write(70,519,'40');write(260,575,'Morning chai')
scene('01-daily-money',1)
scene('01-daily-money',2,addfirst)
scene('01-daily-money',3,lambda:(tap(205,749),write(70,519,'180'),write(260,575,'Lunch')))
scene('01-daily-money',4,lambda:scroll(240))
nav('sms')
scene('01-daily-money',5)

nav();tap(131,795)
scene('02-understand-spending',1)
scene('02-understand-spending',2,lambda:scroll(260))
scene('02-understand-spending',3,lambda:(scroll(-1000),text('Calendar')))
scene('02-understand-spending',4,lambda:text('Breakdown'))
scene('02-understand-spending',5,lambda:scroll(300))

nav();tap(358,795)
scene('03-budgets-and-bills',1)
scene('03-budgets-and-bills',2,lambda:(tap(206,770)))
# Close the expense sheet opened by the central +, then show the budget list.
tap(384,365);nav();tap(358,795);tap(306,96)
scene('03-budgets-and-bills',3)
scene('03-budgets-and-bills',4,lambda:tap(246,308))
nav()
scene('03-budgets-and-bills',5)

nav('split')
scene('04-shared-trips',1)
scene('04-shared-trips',2,lambda:tap(107,197))
nav('split');tap(275,792)
scene('04-shared-trips',3)
nav('split');tap(132,792)
scene('04-shared-trips',4)
nav('split')
scene('04-shared-trips',5,lambda:scroll(200))
tap(356,792)
scene('04-shared-trips',6)

nav('family')
scene('05-family-finance',1,lambda:tap(259,78))
scene('05-family-finance',2)
scene('05-family-finance',3,lambda:scroll(170))
scene('05-family-finance',4,lambda:scroll(-1000))
scene('05-family-finance',5,lambda:scroll(450))
scene('05-family-finance',6,lambda:(scroll(550),text('Sharing preferences')))
b.close();pw.stop()
