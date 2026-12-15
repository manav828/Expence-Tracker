"""Build the landing page portrait tours from the app capture set in output/refresh."""
import asyncio, hashlib, os, re, subprocess, sys
from pathlib import Path
sys.path.insert(0,os.environ.get('TEMP','')+'/ec-refresh-tools')
import edge_tts

root = Path('output/refresh').resolve()
out = Path('web/discover/media/tour')
ffmpeg = os.getenv('FFMPEG','ffmpeg')
voice = 'en-IN-NeerjaNeural'
# Touch coordinates in the 412 x 842 app viewport. An s prefix selects the opening frame.
stories = {
'family-invite': [
 ('s51',379,31,"As the Family owner, tap your profile photo and choose Invite family members."),
 ('create',139,180,"Tap Create invite link if you don't already have one."),
 ('share',117,204,"Tap Share link and send it privately to Priya."),
 ('join',206,609,"On her phone, Priya opens the link, signs in, and taps Request to join."),
 ('approve',76,366,"Back in Family invitations, check the name and contact before you tap Approve."),
 ('approved',0,0,"Priya now appears under Members. She can switch to Family on Home.")],
'family-ledgers': [
 ('s51',265,98,"Personal shows your own spending. Tap Family to see the household."),
 ('51',0,0,"Together, this family spent eighteen thousand four hundred rupees this month."),
 ('51',131,786,"Tap Analytics to check the shared entries."),
 ('52',309,160,"Open Entire family to narrow the list."),
 ('56',304,410,"Select Priya. You can choose more than one person if they've allowed individual access."),
 ('selected',307,543,"Tap Apply to see just the selected members."),
 ('priyaview',0,0,"Here are Priya's shared entries. Hidden purchases stay out of this list.")],
'family-hide': [
 ('51',206,771,"Planning a surprise dinner? Tap plus on Home and enter the expense as usual."),
 ('cost',381,468,"Before saving, expand Receipt and privacy."),
 ('expand',366,529,"Turn on Hide this transaction."),
 ('hide',206,801,"Check that it says Hidden from family, then save the entry."),
 ('51',0,0,"The amount counts toward the full month's spending, but your family can't see the purchase details.")],
'log-expense': [
 ('11',206,771,"Just paid for lunch? Tap plus on Home."),
 ('s12',255,587,"The category list opens straight away. Choose Food and Dining."),
 ('choosepay',254,590,"The payment options pop up automatically. Let's pick UPI."),
 ('focusamount',92,275,"See how the cursor jumps straight to the amount?"),
 ('typed',102,275,"Just type 180 for lunch."),
 ('typed',206,803,"Tap Save Entry."),
 ('saved',0,0,"You're back on Home. Your monthly total has gone up by 180 rupees.")],
'monthly-budget': [
 ('11',356,787,"Want to keep an eye on eating out? Open Plan from Home."),
 ('31',338,163,"Under Budgets, tap Add Budget."),
 ('32',83,578,"Choose Food and Dining."),
 ('limit',114,672,"Let's set a monthly limit of 2,500 rupees."),
 ('limit',206,801,"Tap Save Budget."),
 ('31',0,0,"See the food budget below? After spending 720 rupees, you've got 1,780 left.")],
'payment-reminders': [
 ('11',356,787,"Your credit card bill changes every month. Start by tapping Plan."),
 ('31',306,94,"Open Bills and Reminders."),
 ('33',330,224,"Tap Add Bill."),
 ('cardform',94,319,"Name your card. You can leave the amount blank until the statement arrives."),
 ('cardform',271,411,"Choose Monthly, then set your next due date."),
 ('cardform',206,799,"Tap Set Payment Reminder."),
 ('bluehome',85,384,"When the reminder appears on Home, tap Mark Paid to enter the amount, or snooze it for later.")],
'trip-splits': [
 ('11',280,787,"Tap Split on Home, then open your trip group."),
 ('41',116,242,"In Jaipur Weekend, tap Add Expense."),
 ('42',122,190,"Enter the cost and choose who paid."),
 ('42',50,558,"Only sharing dinner with a few friends? Leave just those people checked."),
 ('41',292,242,"After saving your expenses, open Settle Up."),
 ('44',0,0,"Here, Dev owes you 500 rupees and Aarav owes you 200."),
 ('44',306,439,"Once Dev pays you, tap Mark Received on his row.")],
'family-finance': [
 ('s51',268,101,"On a Family plan, tap Family at the top of Home."),
 ('51',0,0,"Now you're looking at the household total. This family has spent 18,400 rupees this month."),
 ('51',132,787,"Tap Analytics to see the shared transactions."),
 ('52',314,161,"To narrow it down, open Entire Family."),
 ('56',306,412,"Choose the members you want to see, then tap Apply."),
 ('51',356,787,"Back on Family Home, tap Plan to check the budgets."),
 ('54',0,0,"You can see Priya's budget alongside the household budget. Hidden purchases still count toward monthly totals, but their details stay private.")]
}

def stamp(t):
    return f"00:{int(t//60):02d}:{t%60:06.3f}"

async def build(slug, steps):
    files, audio, filters, cues = [], [], [], ['WEBVTT','']
    time = 0
    for i,(key,x,y,line) in enumerate(steps,1):
        frame = root/(key+'.png')
        if key[-1].isdigit():
            name = 'start' if key.startswith('s') else 'end'
            frame = next((root/'captures').glob(f'0{key[-2]}-*-0{key[-1]}/{name}.png'))
        mp3 = root/(hashlib.sha256((voice+line).encode()).hexdigest()+'.mp3')
        if not mp3.exists() or mp3.stat().st_size < 1000:
            for attempt in range(4):
                try:
                    await edge_tts.Communicate(line,voice=voice).save(str(mp3))
                    break
                except Exception:
                    if attempt==3: raise
                    await asyncio.sleep(2)
        info = subprocess.run([ffmpeg,'-i',str(mp3)],capture_output=True).stderr
        length = float(re.search(rb'Duration: 00:00:([0-9.]+)',info)[1])+.45
        # Normalize captures before concat so a change of device scale cannot reset timestamps.
        normalized = root/f'{slug}-{i}-tour.png'
        subprocess.run([ffmpeg,'-loglevel','error','-y','-i',str(frame),'-vf','scale=824:1684',str(normalized)],check=True)
        frame = normalized
        files.extend([f"file '{frame.as_posix()}'",f'duration {length}'])
        audio.extend(['-i',str(mp3)])
        filters.append(f'[{i}:a]apad,atrim=duration={length}[a{i}]')
        cues.extend([f'{i}-{x}-{y}',stamp(time)+' --> '+stamp(time+length),line,''])
        time += length
    playlist = root/(slug+'.txt')
    playlist.write_text(chr(10).join(files+[files[-2]]),encoding='utf8')
    filters.append(''.join(f'[a{i}]' for i in range(1,len(steps)+1))+f'concat=n={len(steps)}:v=0:a=1[a]')
    subprocess.run([ffmpeg,'-loglevel','error','-y','-f','concat','-safe','0','-i',str(playlist),*audio,
        '-filter_complex',';'.join(filters),'-map','0:v','-map','[a]','-vf','fps=15,scale=824:1684,format=yuv420p',
        '-c:v','libx264','-threads','4','-preset','veryfast','-crf','15','-c:a','aac','-movflags','+faststart',str(out/(slug+'.mp4'))],check=True)
    (out/(slug+'.vtt')).write_text(chr(10).join(cues),encoding='utf8')
    print(slug,time,flush=True)

async def main():
    await asyncio.gather(*(build(k,v) for k,v in stories.items() if not sys.argv[1:] or k in sys.argv[1:]))

if __name__ == '__main__':
    asyncio.run(main())
