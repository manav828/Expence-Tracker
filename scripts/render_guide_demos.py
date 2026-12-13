"""Render topic-specific tutorials from sample app captures and recorded narration."""
from pathlib import Path
from playwright.sync_api import sync_playwright
import hashlib, json, os, subprocess, re, sys, tempfile, html

assets = Path("output/refresh").resolve()
media = Path("web/discover/media/demos").resolve()
media.mkdir(parents=True, exist_ok=True)
editor = Path("scripts/guide_media")
ff = os.environ.get("FFMPEG", "ffmpeg")
stories = {}
for line in (editor/"demos.txt").read_text("utf-8-sig").splitlines():
    if "|" not in line:
        slug = line
        stories[slug] = []
    else:
        key, title, voice, y = line.split("|")
        stories[slug].append((key, title, voice, int(y)))

def stamp(t):
    return f"00:{int(t)//60:02}:{t%60:06.3f}"

def screen(key):
    if key.isnumeric():
        return next((assets/"captures").glob(f"0{key[0]}-*-0{key[1]}/end.png"))
    if key == "warranty":
        return Path("web/discover/guide-images/warranty-receipt.webp").resolve()
    return assets/(key+".png")

def duration(path):
    data = subprocess.run([ff,"-i",str(path)],capture_output=True,text=True).stderr
    m = re.search(r"Duration: (\d+):(\d+):([\d.]+)",data)
    return int(m[1])*3600+int(m[2])*60+float(m[3])

def render(p, slug, scenes, folder):
    total = 0
    cues = ["WEBVTT\n"]
    frames, sounds = [], []
    for i,(key,title,voice,y) in enumerate(scenes):
        sound = Path("output/refresh/guide-voice")/(hashlib.md5(voice.encode()).hexdigest()+".mp3")
        length = round((duration(sound)+.65)*25)/25
        sounds.extend(["-i",str(sound)])
        words = voice.split()
        count = (len(words)+11)//12
        groups = [' '.join(words[round(k*len(words)/count):round((k+1)*len(words)/count)]) for k in range(count)]
        for j,sentence in enumerate(groups):
            cues.append(f"{stamp(total+length*j/len(groups))} --> {stamp(total+length*(j+1)/len(groups))}\n{sentence}\n")
        total += length
        if "--captions" in sys.argv:
            continue
        src=screen(key).as_uri()
        height = {'twocards':260,'amountpaid':246,'mark':246,'hotelset':312,'hotel':174,'cardform':214}.get(key,160)
        y=min(842-height, {'twocards':491,'amountpaid':298,'mark':298,'hotelset':403,'cardform':205 if y==218 else 351,'threehome':291}.get(key,y))
        width=round(384*412/height)
        p.set_content(f"""<style>
        *{{box-sizing:border-box}}body{{margin:0;background:#212918;color:#fffaed;font-family:Segoe UI}}
        main{{position:absolute;left:79px;top:70px;width:1000px}}
        header{{display:flex;justify-content:space-between;align-items:center;font-size:32px;font-weight:600}}
        span{{font:600 22px Consolas;color:#d6e9a2}}
        h1{{font-size:77px;letter-spacing:-3px;line-height:1.06;margin:60px 0 26px;text-wrap:balance}}
        p{{font-size:37px;line-height:1.32;margin:0;color:#edecdc}}
        aside{{position:absolute;right:0;top:0;width:745px;height:1080px;background:#e8ebd1}}
        figure{{position:absolute;left:133px;top:49px;border-radius:28px;margin:0;overflow:hidden;box-shadow:0 12px 40px #17251030}}
        img{{display:block;width:480px}}
        b{{position:absolute;left:2px;right:2px;top:{y*480/412}px;height:{height*480/412}px;border:5px solid #c35525;border-radius:18px;box-shadow:0 0 0 1000px #18201030}}
        section{{position:absolute;left:{575-width/2}px;top:550px;background:#fff9f1;width:{width}px;height:384px;overflow:hidden;border-radius:28px}}
        section img{{width:{width}px;position:absolute;top:{-y*width/412}px}}
        footer{{position:absolute;left:80px;top:990px;display:flex;gap:12px;width:990px}}
        i{{height:8px;border-radius:8px;flex:1;background:#515c41}}
        </style><main><header>ExpenCircle<span>STEP {i+1:02} / {len(scenes):02}</span></header>
        <h1>{html.escape(title)}</h1><p>{html.escape(voice)}</p></main>
        <aside><figure><img src="{src}"><b></b></figure></aside>
        <section><img src="{src}"></section><footer>{''.join('<i style="background:#cadd94"></i>' if k<=i else '<i></i>' for k in range(len(scenes)))}</footer>""")
        p.evaluate("""async()=>{await Promise.all([...document.images].map(x=>x.decode()));
        const m=document.querySelector('main'),h=document.querySelector('h1');
        while(m.getBoundingClientRect().bottom>525 && parseInt(getComputedStyle(h).fontSize)>52)
          h.style.fontSize=(parseInt(getComputedStyle(h).fontSize)-2)+'px';
        if(m.getBoundingClientRect().bottom>541)throw Error(h.innerText)}""")
        p.screenshot(path=str(folder/f"{i}.jpg"),type="jpeg",quality=96)
        frames.append(f"file '{i}.jpg'\nduration {length:.3f}")
        if i==0:
            p.screenshot(path=str(media/(slug+".jpg")),type="jpeg",quality=90,scale="css")
    if "--captions" in sys.argv:
        (media/(slug+".vtt")).write_text("\n".join(cues).strip()+"\n","utf8")
        return dict(seconds=round(total,2),transcript=" ".join(s[2] for s in scenes))
    (folder/"frames.txt").write_text("\n".join(frames)+f"\nfile '{i}.jpg'\n","utf8")
    filters=[]
    for n,row in enumerate(frames):
        filters.append(f"[{n+1}:a]apad,atrim=duration={row.split()[-1]},asetpts=PTS-STARTPTS[a{n}]")
    filters.append("".join(f"[a{n}]" for n in range(len(frames)))+f"concat=n={len(frames)}:v=0:a=1[out]")
    subprocess.run([ff,"-loglevel","error","-y","-f","concat","-safe","0","-i",str(folder/"frames.txt"),*sounds,
       "-filter_complex",";".join(filters),"-map","0:v","-map","[out]","-fps_mode","vfr","-c:v","libx264","-pix_fmt","yuv420p","-preset","veryfast","-crf","16","-bf","0","-g","1","-c:a","aac","-movflags","+faststart",str(media/(slug+".mp4"))],check=True)
    (media/(slug+".vtt")).write_text("\n".join(cues).strip()+"\n","utf8")
    return dict(seconds=round(total,2),transcript=" ".join(s[2] for s in scenes))

if __name__=="__main__":
    failures=[]
    metadata=editor/"demos.json"
    records=json.loads(metadata.read_text("utf8")) if metadata.exists() else {}
    with sync_playwright() as w, tempfile.TemporaryDirectory() as temp:
        browser=w.chromium.launch(channel="chrome")
        page=browser.new_page(viewport={"width":1920,"height":1080},device_scale_factor=2)
        page.goto(assets.as_uri()+"/")
        for slug,scenes in stories.items():
            if "--captions" not in sys.argv and len(sys.argv)>1 and slug not in sys.argv[1:]:continue
            if len(sys.argv)==1 and slug in records and (media/(slug+".mp4")).exists(): continue
            try:
                records[slug]=render(page,slug,scenes,Path(temp))
                metadata.write_text(json.dumps(records,indent=2,ensure_ascii=False,sort_keys=True)+"\n","utf8")
                print(slug,flush=True)
            except Exception as ex:
                failures.append(slug)
                print("ERROR",slug,str(ex)[:160],flush=True)
        browser.close()
    if failures or stories.keys()-records.keys():sys.exit(1)
