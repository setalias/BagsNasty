# Lists every quest-class item from a /bn harvest that Bags Nasty would show as "Unknown quest
# item": no QuestieDB link, no link from our own lists (makes, summons, sameAs, learned), not a
# quest reward, not protected or retired. Mirrors QuestData.LinksFor + Engine.NotInDB, offline:
# QuestieDB's runtime corrections and the player's live quest log are not read.
# Run from the work folder holding qdb.json, harvest.tsv, learned.txt, itemdata.tsv (see README.md).
import json, re, csv, os
REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
q = json.load(open('qdb.json'))
items, quests = q['items'], q['quests']
def g(o, i):
    if isinstance(o, dict): return o.get(str(i))
    if isinstance(o, list): return o[i-1] if 0 < i <= len(o) else None
    return None
def num(x):
    try: return int(x)
    except: return None
by = {}
def add(item, qid):
    item, qid = num(item), num(qid)
    if item and qid: by.setdefault(item, set()).add(qid)
text, titles = {}, {}
for qid, Q in quests.items():
    qid = int(qid)
    obj = Q.get('10')
    for o in (g(obj, 3) or []):
        if isinstance(o, list) and o: add(o[0], qid)
    for o in (g(obj, 6) or []):
        if isinstance(o, list) and len(o) >= 3 and num(o[2]): add(o[2], qid)
    for i in (Q.get('21') or []): add(i, qid)
    if num(Q.get('11')): add(Q['11'], qid)
    for i in (g(Q.get('2'), 3) or []): add(i, qid)
    name = Q.get('1')
    if isinstance(name, str):
        parts = [name] + [s for s in (Q.get('8') or []) if isinstance(s, str)]
        text[qid] = ' | '.join(parts).lower()
        titles.setdefault(name.lower(), qid)
rewarded = set()
for iid, I in items.items():
    iid = int(iid)
    if num(I.get('5')): add(iid, I['5'])
    for x in (I.get('15') or []): add(iid, x)
    if [x for x in (I.get('6') or []) if num(x)]: rewarded.add(iid)
idata = {'makes': {}, 'summons': {}, 'sameAs': {}}
for line in open('itemdata.tsv'):
    k, a, b = line.split('\t'); idata[k][int(a)] = int(b)
learned = {int(x) for x in open('learned.txt') if x.strip()}
eng = open(os.path.join(REPO, 'Engine.lua')).read()
def table_ids(name):
    m = re.search(r'Engine\.%s = \{(.*?)\n\}' % name, eng, re.S)
    return {int(x) for x in re.findall(r'\[(\d+)\]', m.group(1))} if m else set()
protected, retired = table_ids('PROTECTED'), table_ids('RETIRED')
hand = table_ids('HAND')
qd = open(os.path.join(REPO, 'QuestData.lua')).read()
m = re.search(r'QuestData\.HAND_LINKS = \{(.*?)\n\}', qd, re.S)
hand |= {int(x) for x in re.findall(r'\[(\d+)\]', m.group(1))} if m else set()
missions = {}
for t, qid in titles.items():
    m = re.match(r'^(.+? mission [ivxl]+):', t)
    if m: missions.setdefault(m.group(1), qid)

def links(iid, depth=0, name=None):
    out = set(by.get(iid, set()))
    if iid in learned: out.add(-1)
    if not out and iid in idata['makes'] and depth < 3: out |= links(idata['makes'][iid], depth+1)
    if not out and iid in idata['summons'] and depth < 3: out |= links(idata['summons'][iid], depth+1)
    if not out and iid in idata['sameAs'] and depth < 3: out |= links(idata['sameAs'][iid], depth+1)
    if not out and name:
        m = re.match(r'^(?:nightmare incursions|deputization authorization): (.+ mission [ivxl]+)$', name.lower())
        if m and m.group(1) in missions: out.add(missions[m.group(1)])
    if not out and name and len(name) >= 5:
        low = name.lower()
        if low in titles: out.add(titles[low])
        else:
            for qid, t in text.items():
                if low in t: out.add(qid); break
    return out
QUAL = {0: 'Poor', 1: 'Common', 2: 'Uncommon', 3: 'Rare', 4: 'Epic', 5: 'Legendary'}
BIND = {0: 'None', 1: 'Soulbound on pickup', 2: 'On equip', 3: 'On use', 4: 'Quest'}
def money(c):
    c = int(c or 0)
    if c == 0: return ''
    gold, rest = divmod(c, 10000); s, cc = divmod(rest, 100)
    return ' '.join(p for p in [f'{gold}g' if gold else '', f'{s}s' if s else '', f'{cc}c' if cc else ''] if p)
PLACEHOLDER = re.compile(r'^(Deprecated|OLD)|DEPRECATED|UNUSED|\((old|OLD)\)|\bOLD$|\[PH\]|\bTEST\b|\bTest \d|^Quest Item Placeholder|DNT\b|\bREUSE\b|^DEBUG\b|\(MURP\)')
rows = []
for line in open('harvest.tsv', encoding='utf-8', errors='replace'):
    f = line.rstrip('\n').split('\t')
    iid, name, cls, sub, qual, price, bind, stack, use, spell = f
    if cls != '12': continue
    iid = int(iid)
    if iid in protected or iid in retired or iid in hand or links(iid, 0, name): continue
    if iid in rewarded: continue
    note = 'Placeholder or deprecated name' if PLACEHOLDER.search(name) else ''
    rows.append([iid, name, QUAL.get(num(qual), qual), money(price), BIND.get(num(bind), bind), stack, use, note,
                 f'https://www.wowhead.com/classic/item={iid}'])
rows.sort(key=lambda r: r[0])
hdr = ['Item ID', 'Name', 'Quality', 'Vendor price', 'Binds', 'Stack', 'Use line', 'Note', 'Wowhead (classic)']
with open(os.path.join(REPO, 'docs', 'unknown-quest-items.tsv'), 'w', newline='') as fh:
    w = csv.writer(fh, delimiter='\t', lineterminator='\n'); w.writerow(hdr); w.writerows(rows)
print(len(rows), 'unknown;', sum(1 for r in rows if r[6]), 'with a Use line;', sum(1 for r in rows if r[0] >= 200000), 'IDs >= 200000')
