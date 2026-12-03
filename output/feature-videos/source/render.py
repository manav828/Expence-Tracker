from pathlib import Path
import os,json,subprocess,re,math,textwrap,sys
from PIL import Image,ImageDraw,ImageFont
root=Path(__file__).resolve().parents[1]
ff=next((Path(os.environ['TEMP'])/'ec-render-lib/imageio_ffmpeg/binaries').glob('*.exe'))
films=json.loads((root/'source/storyboards.json').read_text('utf8'))
parts=root/'source/rendered';parts.mkdir(exist_ok=True)
def run(cmd):subprocess.run(cmd,check=True)
def font(face,size):return ImageFont.truetype('C:/Windows/Fonts/'+face+'.ttf',size)
def duration(path):
 r=subprocess.run([str(ff),'-i',str(path)],capture_output=True,text=True)
 m=re.search(r'Duration: (\d+):(\d+):(\d+\.\d+)',r.stderr)
 return int(m[1])*3600+int(m[2])*60+float(m[3])
def stamp(t):
 h=int(t//3600);m=int(t//60)%60;s=t%60
 return f'{h}:{m:02}:{s:05.2f}'
def srtstamp(t):return stamp(t).replace('.',',').rjust(11,'0')+'0'
manifest=json.loads((root/'videos.json').read_text('utf8')) if (root/'videos.json').exists() else []
timings=json.loads((root/'source/scene-timing.json').read_text('utf8')) if (root/'source/scene-timing.json').exists() else {}
only=set(sys.argv[1:])
for slug,title,scenes in films:
 chunks=[];total=0;allcaptions=[];transcript=[];scene_times=[]
 for i,(heading,benefit,label,voice) in enumerate(scenes):
  stem=f'{slug}-{i+1:02}';cap=root/'source/captures'/stem
  if not (cap/'end.png').exists():raise RuntimeError('Missing '+stem)
  audio=root/'source/narration'/(stem+'.mp3');length=duration(audio)+1.2
  plate=Image.new('RGB',(3840,2160),'#103d30');d=ImageDraw.Draw(plate)
  d.rectangle((2530,0,3840,2160),fill='#dce9c6')
  d.text((150,100),'ExpenCircle',font=font('segoeuib',66),fill='#f9f8eb')
  d.text((150,230),title.upper(),font=font('consolab',35),fill='#cfe5a6')
  y=420
  for line in textwrap.wrap(benefit,width=23):
   d.text((145,y),line,font=font('segoeuib',128),fill='#fff9e5');y+=160
  d.text((150,y+65),heading,font=font('segoeui',62),fill='#dfedc9')
  d.text((150,1350),label.upper(),font=font('consolab',39),fill='#d8eaa8')
  note='Sample household preview' if slug.startswith('05') else 'Actual app screens / sample data'
  d.text((150,2020),note,font=font('segoeui',35),fill='#b6cfb8')
  d.text((2130,2016),f'{i+1} / {len(scenes)}',font=font('consolab',40),fill='#d5e6c4')
  for n in range(len(scenes)):d.rectangle((150+n*355,1930,460+n*355,1938),fill='#d0e6a7' if n<=i else '#476956')
  platepath=parts/(stem+'-plate.png');plate.save(platepath)
  seq=json.loads((cap/'frames.json').read_text())
  if len(seq)<2:seq=[('start.png',0),('end.png',1.5)]
  elapsed=max(1.5,seq[-1][1]);concat=parts/(stem+'.txt')
  with concat.open('w',encoding='utf8') as f:
   for n,(name,t) in enumerate(seq):
    nextt=seq[n+1][1] if n+1<len(seq) else elapsed+.65
    f.write(f"file '{(cap/name).as_posix()}'\nduration {max(.05,(nextt-t)*length/(elapsed+.65)):.4f}\n")
   f.write(f"file '{(cap/seq[-1][0]).as_posix()}'\n")
  sentences=re.findall(r'[^.!?]+[.!?]?',voice)
  words=voice.split();segments=[' '.join(words[j:j+13]) for j in range(0,len(words),13)]
  captions=parts/(stem+'.ass')
  ass='[Script Info]\nScriptType: v4.00+\nPlayResX: 3840\nPlayResY: 2160\n[V4+ Styles]\nFormat: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding\nStyle: Default,Segoe UI,62,&H00F8FAEF,&H00FFFFFF,&H00103D30,&H00103D30,0,0,0,0,100,100,0,0,1,0,0,7,150,1550,1500,1\n[Events]\nFormat: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n'
  for j,segment in enumerate(segments):
   start=.3+j*(length-1)/len(segments);end=0.3+(j+1)*(length-1)/len(segments)
   ass+=f'Dialogue: 0,{stamp(start)},{stamp(end)},Default,,0,0,0,,{{\\fad(160,120)}}{segment}\n'
   allcaptions.append((total+start,total+end,segment))
  captions.write_text(ass,'utf8')
  dest=parts/(stem+'.mp4')
  # The run starts in the parts directory, keeping Windows drive colons out of filter paths.
  filters=f"[1:v]scale=920:1880,setsar=1,fps=24[screen];[0:v][screen]overlay=x='2700+70*max(0,1-t/.7)':y=140:shortest=1,subtitles='{captions.name}',fade=t=in:d=0.3,format=yuv420p[out]"
  cmd=[str(ff),'-loglevel','error','-y','-loop','1','-framerate','24','-i',str(platepath),'-f','concat','-safe','0','-i',str(concat),'-i',str(audio),'-filter_complex',filters,'-map','[out]','-map','2:a','-af','apad=pad_dur=1.2','-t',str(length),'-c:v','libx264','-preset','ultrafast','-crf','21','-c:a','aac','-b:a','192k','-movflags','+faststart',str(dest)]
  if (not only or slug in only) and (not dest.exists() or dest.stat().st_size<1000):
   subprocess.run(cmd,cwd=parts,check=True)
  chunks.append(dest);scene_times.append({'start':total,'end':total+length});total+=length;transcript.append(f'{i+1}. {heading}\n{voice}\n')
  print(stem,'rendered',flush=True)
 listing=parts/(slug+'-list.txt');listing.write_text(''.join(f"file '{p.as_posix()}'\n" for p in chunks),'utf8')
 output=root/(slug+'.mp4')
 if not only or slug in only:
  run([str(ff),'-loglevel','error','-y','-f','concat','-safe','0','-i',str(listing),'-c','copy','-movflags','+faststart',str(output)])
  run([str(ff),'-loglevel','error','-y','-ss','1','-i',str(output),'-frames:v','1','-update','1',str(root/(slug+'.jpg'))])
 (root/(slug+'.srt')).write_text(''.join(f'{j+1}\n{srtstamp(a)} --> {srtstamp(b)}\n{text}\n\n' for j,(a,b,text) in enumerate(allcaptions)),'utf8')
 (root/(slug+'-script.txt')).write_text(title+'\n\n'+'\n'.join(transcript),'utf8')
 def vttstamp(t):
  return f'{int(t)//3600:02}:{int(t)//60%60:02}:{t%60:06.3f}'
 (root/(slug+'.vtt')).write_text('WEBVTT\n\n'+''.join(f'{vttstamp(a)} --> {vttstamp(b)}\n{text}\n\n' for a,b,text in allcaptions).rstrip()+'\n','utf8')
 manifest=[m for m in manifest if m['file']!=output.name]
 manifest.append({'file':output.name,'title':title,'seconds':round(total,1),'width':3840,'height':2160,'voice':'en-IN-NeerjaNeural','rate':'-12%'})
 timings[slug]=scene_times
 (root/'source/scene-timing.json').write_text(json.dumps(timings,indent=2),'utf8')
 (root/'videos.json').write_text(json.dumps(manifest,indent=2),'utf8')
 print(slug,'FINISHED',round(total,1),'seconds',flush=True)
