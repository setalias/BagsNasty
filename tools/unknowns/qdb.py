import base64, re, json, sys, cbor2
from collections import defaultdict
toc = sys.argv[1]
items = defaultdict(dict); quests = defaultdict(dict)
pat = re.compile(r'^## X-(Item|Quest)-(\d+)-(\w*): ?(.*)$')
for line in open(toc, encoding='utf-8', errors='replace'):
    m = pat.match(line.rstrip('\n'))
    if not m: continue
    kind, id_, suf, data = m.groups()
    try:
        v = cbor2.loads(base64.b64decode(data))
    except Exception as e:
        continue
    d = items if kind == 'Item' else quests
    id_ = int(id_)
    if suf == 'S':
        if isinstance(v, dict):
            d[id_].update({k: val for k, val in v.items() if isinstance(k, int)})
        elif isinstance(v, list):
            for i, val in enumerate(v):
                if val is not None: d[id_][i+1] = val
    elif suf.isdigit():
        d[id_][int(suf)] = v
    else:
        d[id_]['_'+suf] = v
print(len(items), len(quests), file=sys.stderr)
# sample
for k in list(quests)[:2]: print(k, {kk: (vv if len(repr(vv))<120 else '...') for kk, vv in quests[k].items()}, file=sys.stderr)
for k in list(items)[:2]: print(k, items[k], file=sys.stderr)
def ser(o):
    if isinstance(o, dict): return {str(k): ser(v) for k, v in o.items()}
    if isinstance(o, (list, tuple)): return [ser(x) for x in o]
    if isinstance(o, bytes): return o.decode('utf-8', 'replace')
    return o
json.dump({'items': ser(items), 'quests': ser(quests)}, open('qdb.json', 'w'))
