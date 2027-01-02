import requests, urllib.parse, subprocess
from faster_whisper import WhisperModel
items = ['Islamic_Tape-899_uP_bY_mUSLEm','Athan_Mawsoa_mp3',
         'AshSheekhFars3badAzanAlJumu3aM3AsSlatSurteeAt6ariqWaAdDhu7aBtareekhAlYum1161435','adhan.notifications']
q = requests.get('https://archive.org/advancedsearch.php', params={
    'q':'(القطامي OR Qatami OR Qetami OR Qtamee) AND (اذان OR أذان OR الأذان OR adhan OR azan OR athan)',
    'fl[]':'identifier','rows':60,'output':'json'}).json()
items += [d['identifier'] for d in q['response']['docs'] if d['identifier'] not in items]
print('ITEMS', items)
want=[]
for it in items:
    files = requests.get(f'https://archive.org/metadata/{it}').json().get('files', [])
    for f in files:
        n=f['name']; low=n.lower()
        if not low.endswith('.mp3') or float(f.get('size',0))>12e6: continue
        text = (n+' '+str(f.get('title',''))).lower()
        named = any(k in text for k in ['قطامي','qatami','qetami','qtamee','qtamee','qtamy'])
        adhan = any(k in text for k in ['اذان','أذان','الأذان','الاذان','آذان','الآذان','adhan','azan','athan','aazan'])
        if named and adhan or it.startswith('Islamic_Tape-899') and n.startswith('427') or it=='Athan_Mawsoa_mp3' and named:
            want.append((it,n))
print('CANDIDATES', len(want))
m = WhisperModel('medium', compute_type='int8')
for it,n in want[:45]:
    print('FILE',it,n,flush=True)
    url=f'https://archive.org/download/{it}/{urllib.parse.quote(n)}'
    try:
        open('a.mp3','wb').write(requests.get(url,timeout=120).content)
        segs,info=m.transcribe('a.mp3',language='ar',condition_on_previous_text=False)
        if info.duration>480: print('SKIP long',url,info.duration); continue
        dur=f'{info.duration:.0f}s {len(open("a.mp3","rb").read())}b'
        t=' | '.join(f'[{s.start:.0f}-{s.end:.0f}] {s.text.strip()}' for s in segs)
        print('RESULT',url,dur,'FAJR' if 'خير من النوم' in t else '-',t,flush=True)
    except Exception as e:
        print('ERR',url,e)
