import os,sys,json,asyncio
from pathlib import Path
sys.path.insert(0,str(Path(os.environ['TEMP'])/'ec-voice'))
import edge_tts
root=Path('output/feature-videos'); films=json.loads((root/'source/storyboards.json').read_text('utf8'));voice_dir=root/'source/narration';voice_dir.mkdir(exist_ok=True)
async def main():
 for slug,title,scenes in films:
  for i,scene in enumerate(scenes):
   dest=voice_dir/f'{slug}-{i+1:02}.mp3'
   if dest.exists() and dest.stat().st_size>1000:continue
   await edge_tts.Communicate(scene[3],voice='en-IN-NeerjaNeural',rate='-12%').save(str(dest))
  print(slug,'narration ready',flush=True)
asyncio.run(main())
