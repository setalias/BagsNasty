# Writes qdb_data.lua: QuestieDB Forever rows with field names, in chunks (Lua 5.1 constant limits).
import pickle, re
d = pickle.load(open('/tmp/qdb.pkl', 'rb'))
def keys(e):
    s = open(f'/tmp/sweep/{e}Meta.lua').read()
    return {int(n): k for k, n in re.findall(r"\['([a-zA-Z]+)'\] = (\d+)", s)}
K = {'Quest': keys('quest'), 'Item': keys('item'), 'Npc': keys('npc'), 'Object': keys('object')}
def lua(v):
    if v is None: return 'nil'
    if isinstance(v, bool): return 'true' if v else 'false'
    if isinstance(v, (int, float)): return repr(v)
    if isinstance(v, bytes): v = v.decode('utf-8', 'replace')
    if isinstance(v, str):
        return '"' + v.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n').replace('\r', '') + '"'
    if isinstance(v, (list, tuple)):
        return '{' + ','.join(lua(x) for x in v) + '}'
    if isinstance(v, dict):
        return '{' + ','.join(f'[{lua(k)}]={lua(x)}' for k, x in v.items() if not isinstance(k, bytes)) + '}'
    return 'nil'
out = open('/tmp/sweep/qdb_data.lua', 'w')
out.write('local D = { quests = {}, items = {}, npcs = {}, objects = {} }\nlocal f\n')
names = {'Quest': 'quests', 'Item': 'items', 'Npc': 'npcs', 'Object': 'objects'}
for ent, rows in d.items():
    keymap = K[ent]
    ids = sorted(rows)
    for c in range(0, len(ids), 1500):
        out.write('f = function(T)\n')
        for i in ids[c:c+1500]:
            row = rows[i]; named = {}
            for fk, val in row.items():
                if fk == 'S' and isinstance(val, dict):
                    for n, x in val.items():
                        if isinstance(n, int) and n in keymap: named[keymap[n]] = x
                elif isinstance(fk, str) and fk.isdigit() and int(fk) in keymap:
                    named[keymap[int(fk)]] = val
            out.write(f'T[{i}]={{' + ','.join(f'{k}={lua(v)}' for k, v in named.items()) + '}\n')
        out.write(f'end f(D.{names[ent]})\n')
out.write('return D\n')
