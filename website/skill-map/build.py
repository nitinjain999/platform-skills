#!/usr/bin/env python3
"""Build both skill maps from one data set.

Inputs : skills.json (lane, moments, use, example, handoffs, keywords per skill), icons.json (draw.io
         built-in shape styles), template.html, and each skills/<name>/SKILL.md frontmatter in the repo
         (name, description, argument-hint; "Preview:" in the description marks a preview skill).
Outputs: <repo>/website/static/skill-map/index.html and <repo>/docs/diagrams/skill-map.drawio.
Usage  : python3 website/skill-map/build.py [repo]      Exits non-zero when a check fails.
"""
import json, os, re, sys
from xml.sax.saxutils import escape

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.dirname(HERE))
DOCS = 'https://nitinjain999.github.io/platform-skills/commands/'  # docusaurus.config.js: url + baseUrl + routeBasePath 'commands'
NO_DOC_PAGE = {'platform-skills'}                                   # the router has no entry in website/sidebars-commands.js

data = json.load(open(f'{HERE}/skills.json', encoding='utf-8'))
icons = json.load(open(f'{HERE}/icons.json', encoding='utf-8'))
MOMENTS, LANES = data['moments'], data['lanes']
MID, LID = [m['id'] for m in MOMENTS], [l['id'] for l in LANES]


def front(name):
    text = open(f'{REPO}/skills/{name}/SKILL.md', encoding='utf-8').read()
    fm = text.split('\n---\n', 1)[0]

    def get(key):
        m = re.search(rf'^{key}:\s*(.*)$', fm, re.M)
        v = m.group(1).strip() if m else ''
        return json.loads(v) if v.startswith('"') else v
    return get('name'), get('description'), get('argument-hint'), text


# ---------- merge with frontmatter and check ----------
errors, skills = [], []
folders = sorted(d for d in os.listdir(f'{REPO}/skills') if os.path.isfile(f'{REPO}/skills/{d}/SKILL.md'))
names = [s['name'] for s in data['skills']]
dups = sorted({n for n in names if names.count(n) > 1})
if dups: errors.append(f'duplicate skills: {dups}')
if set(folders) - set(names): errors.append(f'folders missing from the data: {sorted(set(folders) - set(names))}')
if set(names) - set(folders): errors.append(f'data names with no folder: {sorted(set(names) - set(folders))}')
for s in data['skills']:
    n = s['name']
    if n not in folders: continue
    fm_name, desc, hint, text = front(n)
    if fm_name != n: errors.append(f'{n}: frontmatter name is {fm_name!r}')
    if s['lane'] not in LID: errors.append(f'{n}: unknown lane {s["lane"]}')
    if not s['moments'] or set(s['moments']) - set(MID): errors.append(f'{n}: bad moments {s["moments"]}')
    for to, _ in s['handoffs']:
        if to not in names or to == n: errors.append(f'{n}: hand-off to unknown skill {to}')
    low = text.lower()
    miss = [w for w in s['keywords'].split() if w.lower() not in low]
    if miss: errors.append(f'{n}: search keywords not found in its SKILL.md: {miss}')
    skills.append({
        'name': n, 'command': f'/platform-skills:{n}', 'lane': s['lane'], 'moments': s['moments'],
        'preview': desc.startswith('Preview:'), 'hint': hint, 'description': desc, 'use': s['use'],
        'example': s['example'], 'handoffs': [{'to': t, 'when': w} for t, w in s['handoffs']], 'keywords': s['keywords'],
    })
SK = {s['name']: s for s in skills}
edges_total = sum(len(s['handoffs']) for s in skills)

# ---------- index.html ----------
js = lambda v: json.dumps(v, ensure_ascii=False).replace('</', '<\\/')
page = open(f'{HERE}/template.html', encoding='utf-8').read()
page = page.replace('__SKILLS__', '[\n  ' + ',\n  '.join(js(s) for s in skills) + '\n]')
page = page.replace('__MOMENTS__', js(MOMENTS)).replace('__LANES__', js(LANES))
page = page.replace('__COUNT_COMMANDS__', str(len(skills) - 1))
if re.search(r'[\w.+-]+@[\w-]+\.[a-z]{2,}', page) or 'nitinjain' in page: errors.append('index.html holds an email address or a person name')
os.makedirs(f'{REPO}/website/static/skill-map', exist_ok=True)
open(f'{REPO}/website/static/skill-map/index.html', 'w', encoding='utf-8').write(page)

# ---------- skill-map.drawio ----------
A = lambda v: escape(str(v), {'"': '&quot;', '\n': '&#xa;'})
LANE_FILL = ['#F7F8FA', '#F6F9FF', '#FFF7F2', '#F3FAF5', '#FFFAF0', '#FEF6F6']
NODE = 'rounded=1;arcSize=18;whiteSpace=wrap;html=1;fontSize=13;fontStyle=1;fontColor=#1B1F24;fillColor=#FFFFFF;strokeColor=#9DB8F2;'
TEXT = 'text;html=1;whiteSpace=wrap;strokeColor=none;fillColor=none;fontColor=#1B1F24;'
BTN = 'rounded=1;arcSize=30;whiteSpace=wrap;html=1;fontSize=12;fontStyle=1;'
EDGE = 'rounded=1;html=1;strokeColor=#B45309;strokeWidth=1;endArrow=block;endSize=5;jumpStyle=arc;jumpSize=6;'
# grid: 6 columns of nodes per lane, with free gutters between columns and free channels between rows for the connectors
NW, NH, COLS, GUT, RG, PAD, LGAP, HEAD, SIDE, LANE_X, STEP = 150, 40, 6, 40, 36, 22, 12, 110, 44, 20, 6
LANE_W = HEAD + 2 * SIDE + COLS * NW + (COLS - 1) * GUT
COL0 = LANE_X + HEAD + SIDE                      # absolute x of column 0
ENTRY_NOTE = ('<b>start</b> reads your repo and suggests the first three to five commands to run. '
              '<b>platform-skills</b> is the router: use it when a question spans several tools, or to ask which command to use.')


def vtx(i, label, style, x, y, w, h, parent='1', tooltip=None, link=None):
    geo = f'<mxGeometry x="{x:g}" y="{y:g}" width="{w:g}" height="{h:g}" as="geometry"/>'
    if tooltip or link:
        extra = (f' tooltip="{A(tooltip)}"' if tooltip else '') + (f' link="{A(link)}"' if link else '')
        return f'<UserObject id="{i}" label="{A(label)}"{extra}><mxCell style="{A(style)}" vertex="1" parent="{parent}">{geo}</mxCell></UserObject>'
    return f'<mxCell id="{i}" value="{A(label)}" style="{A(style)}" vertex="1" parent="{parent}">{geo}</mxCell>'


def tip(s):
    t = f'<b>{s["command"]}</b>'
    if s['preview']: t += '<br><i>Preview: a first draft, not yet proven in real use.</i>'
    t += f'<br><br><b>Use when:</b> {escape(s["use"])}<br><br><b>Example:</b> {escape(s["example"])}'
    if s['handoffs']:
        t += '<br><br><b>Use another skill instead:</b>' + ''.join(
            f'<br>&bull; Use <b>{h["to"]}</b> instead when {escape(h["when"])}.' for h in s['handoffs'])
    return t


def node(pid, s, x, y, parent, entry=False):
    """One skill: a labelled box, plus the built-in library icon inside it when draw.io ships one."""
    n, ic = s['name'], icons.get(s['name'])
    style = NODE + ('fillColor=#E7F6EC;strokeColor=#8BCB9F;' if entry else '')
    if s['preview']: style += 'dashed=1;dashPattern=4 3;strokeColor=#8E7BD6;'
    if ic: style += 'align=left;spacingLeft=40;'
    label = n + ('<br><font style="font-size: 9px; font-weight: normal;">PREVIEW</font>' if s['preview'] else '')
    link = None if n in NO_DOC_PAGE else DOCS + n
    out = [vtx(f'{pid}-n-{n}', label, style, x, y, NW, NH, parent, tip(s), link)]
    if ic:
        k = 26 / max(ic['w'], ic['h']); w, h = ic['w'] * k, ic['h'] * k
        out.append(vtx(f'{pid}-i-{n}', '', ic['style'] + ';html=1;', 8 + (26 - w) / 2, (NH - h) / 2, w, h, f'{pid}-n-{n}', tip(s), link))
    return out


def buttons(pid, y, cur, with_home):
    items = ([('p-overview', 'All skills', f'{len(skills)} on one page', False)] if with_home else []) + [
        (f'p-{m["id"]}', m['label'], f'{sum(m["id"] in s["moments"] for s in skills)} skills', m['id'] == cur) for m in MOMENTS]
    w = (LANE_W - 8 * (len(items) - 1)) / len(items)
    out = []
    for k, (target, label, sub, here) in enumerate(items):
        style = BTN + ('fillColor=#1E3A8A;strokeColor=#1E3A8A;fontColor=#FFFFFF;' if here else 'fillColor=#EEF4FF;strokeColor=#2563EB;fontColor=#1E3A8A;')
        text = f'{label}<br><font style="font-size: 10px; font-weight: normal;">{sub}</font>'
        out.append(vtx(f'{pid}-b-{target}', text, style, LANE_X + k * (w + 8), y, w, 48, '1',
                       'You are on this page.' if here else f'Open the page: {label}', None if here else f'data:page/id,{target}'))
    return out


def pack(items):
    """Greedy interval colouring: give each (lo, hi, key) a track so that overlapping runs never share one."""
    ends, out = [], {}
    for lo, hi, key in sorted(items):
        t = next((k for k, e in enumerate(ends) if lo > e + 4), len(ends))
        if t == len(ends): ends.append(hi)
        ends[t] = hi; out[key] = t
    return out, len(ends)


def route(pos, pairs, tops):
    """Right-angle paths that stay in the gutters and channels of the grid, so no connector crosses a skill box.
    Returns {(a, b): (style, [absolute waypoints])}."""
    R = len(tops)
    cx = lambda n: pos[n]['x'] + NW / 2
    gut = lambda g: COL0 + g * (NW + GUT) - GUT / 2            # centre of the gutter left of column g

    def chan(k):                                                 # centre and usable height of the channel above row k
        if k == 0: return tops[0] - PAD / 2, 12
        if k == R: return tops[-1] + NH + PAD / 2, 12
        lo, hi = tops[k - 1] + NH, tops[k]
        return (lo + hi) / 2, hi - lo - 14

    plans, out = {}, {}
    for a, b in pairs:
        ra, ca, rb, cb = pos[a]['row'], pos[a]['col'], pos[b]['row'], pos[b]['col']
        if ra == rb and abs(ca - cb) == 1:                       # neighbours in one row: a straight line
            out[(a, b)] = ('exitX=1;exitY=0.5;entryX=0;entryY=0.5;' if ca < cb else 'exitX=0;exitY=0.5;entryX=1;entryY=0.5;', [])
        elif ra == rb:                                           # same row, further apart: dip under the row
            plans[(a, b)] = dict(sa='b', sb='b', k1=ra + 1, g=None)
        elif abs(ra - rb) == 1:                                  # neighbouring rows: one channel
            plans[(a, b)] = dict(sa='b' if rb > ra else 't', sb='t' if rb > ra else 'b', k1=max(ra, rb), g=None)
        else:                                                    # further: channel, gutter, channel
            down = rb > ra
            plans[(a, b)] = dict(sa='b' if down else 't', sb='t' if down else 'b', k1=ra + 1 if down else ra,
                                 k2=rb if down else rb + 1, g=cb if ca <= cb else cb + 1)
    ports = {}
    for (a, b), p in plans.items():                              # spread the connectors along each box side
        far = gut(p['g']) if p['g'] is not None else None
        ports.setdefault((a, p['sa']), []).append((far or cx(b), (a, b), 'fa'))
        ports.setdefault((b, p['sb']), []).append((far or cx(a), (a, b), 'fb'))
    for (n, _), lst in ports.items():
        for k, (_, key, f) in enumerate(sorted(lst)):
            plans[key][f] = (k + 1) / (len(lst) + 1)
    H, V = {}, {}
    for key, p in plans.items():
        a, b = key
        p['xa'], p['xb'] = pos[a]['x'] + p['fa'] * NW, pos[b]['x'] + p['fb'] * NW
        if p['g'] is None:
            H.setdefault(p['k1'], []).append((min(p['xa'], p['xb']), max(p['xa'], p['xb']), (key, 'y1')))
        else:
            xg = gut(p['g'])
            H.setdefault(p['k1'], []).append((min(p['xa'], xg) - 20, max(p['xa'], xg) + 20, (key, 'y1')))
            H.setdefault(p['k2'], []).append((min(p['xb'], xg) - 20, max(p['xb'], xg) + 20, (key, 'y2')))
            ys = [chan(p['k1'])[0], chan(p['k2'])[0]]
            V.setdefault(p['g'], []).append((min(ys) - 28, max(ys) + 28, (key, 'xg')))
    for k, items in H.items():
        tracks, n = pack(items); mid, room = chan(k); step = min(STEP, room / max(n - 1, 1))
        for (key, f), t in tracks.items(): plans[key][f] = mid + (t - (n - 1) / 2) * step
    for g, items in V.items():
        tracks, n = pack(items); step = min(STEP, (GUT - 10) / max(n - 1, 1))
        for (key, f), t in tracks.items(): plans[key][f] = gut(g) + (t - (n - 1) / 2) * step
    for key, p in plans.items():
        pts = [(p['xa'], p['y1']), (p['xb'], p['y1'])] if p['g'] is None else \
              [(p['xa'], p['y1']), (p['xg'], p['y1']), (p['xg'], p['y2']), (p['xb'], p['y2'])]
        side = lambda s: 1 if s == 'b' else 0
        style = f'exitX={p["fa"]:.3f};exitY={side(p["sa"])};entryX={p["fb"]:.3f};entryY={side(p["sb"])};'
        out[key] = (style, pts)
        # self-check: every piece is horizontal or vertical and misses every skill box except its own two ends
        a, b = key
        full = [(p['xa'], pos[a]['y'] + NH * side(p['sa']))] + pts + [(p['xb'], pos[b]['y'] + NH * side(p['sb']))]
        for i, ((x1, y1), (x2, y2)) in enumerate(zip(full, full[1:])):
            assert abs(x1 - x2) < 1e-6 or abs(y1 - y2) < 1e-6, f'{key}: slanted piece'
            for n, q in pos.items():
                if (n == a and i == 0) or (n == b and i == len(full) - 2): continue
                hit = min(x1, x2) < q['x'] + NW - .5 and max(x1, x2) > q['x'] + .5 and min(y1, y2) < q['y'] + NH - .5 and max(y1, y2) > q['y'] + .5
                assert not hit, f'{key}: connector crosses {n}'
    return out


def diagram(pid, tab, title, sub, on_page, cur):
    """One page. cur is None for the overview, else the moment id."""
    c, pos, tops = [], {}, []
    c.append(vtx(f'{pid}-title', title, TEXT + 'fontSize=22;fontStyle=1;align=left;verticalAlign=middle;', LANE_X, 14, 900, 34))
    c.append(vtx(f'{pid}-sub', sub, TEXT + 'fontSize=13;fontColor=#5A626E;align=left;verticalAlign=middle;', LANE_X, 48, LANE_W, 24))
    c.append(vtx(f'{pid}-ask', 'What are you doing right now? Click a moment to open its page.', TEXT + 'fontSize=14;fontStyle=1;align=left;verticalAlign=middle;', LANE_X, 84, LANE_W, 24))
    c += buttons(pid, 112, cur, cur is not None)
    y, k = 180, 0
    for l in LANES:
        mine = [s for s in on_page if s['lane'] == l['id']]
        if not mine: continue
        entry = l['id'] == 'entry'
        rows = -(-len(mine) // COLS)
        h = 2 * PAD + rows * NH + (rows - 1) * RG
        lid = f'{pid}-lane-{l["id"]}'
        fill = '#F3FAF5' if entry else LANE_FILL[k % len(LANE_FILL)]
        c.append(vtx(lid, '', f'swimlane;horizontal=0;startSize={HEAD};html=1;collapsible=0;fillColor={fill};strokeColor={"#8BCB9F" if entry else "#D5DAE1"};swimlaneFillColor={fill};', LANE_X, y, LANE_W, h))
        c.append(vtx(f'{lid}-h', 'Not sure? Start here' if entry else l['label'], TEXT + 'fontSize=12;fontStyle=1;align=center;verticalAlign=middle;', 4, 0, HEAD - 8, h, lid))
        for r in range(rows): tops.append(y + PAD + r * (NH + RG))
        for j, s in enumerate(mine):
            col, r = j % COLS, j // COLS
            rx, ry = HEAD + SIDE + col * (NW + GUT), PAD + r * (NH + RG)
            c += node(pid, s, rx, ry, lid, entry=entry)
            pos[s['name']] = dict(x=LANE_X + rx, y=y + ry, col=col, row=len(tops) - rows + r)
        if entry:
            c.append(vtx(f'{lid}-note', ENTRY_NOTE, TEXT + 'fontSize=11;fontColor=#5A626E;align=left;verticalAlign=middle;',
                         HEAD + SIDE + len(mine) * (NW + GUT), PAD - 8, LANE_W - HEAD - 2 * SIDE - len(mine) * (NW + GUT), NH + 16, lid))
        y += h + LGAP
        if not entry: k += 1
    # hand-off connectors: one per pair of skills on this page, with an arrowhead per direction
    pairs, tips = [], {}
    for s in on_page:
        for hf in s['handoffs']:
            a, b = s['name'], hf['to']
            if b not in pos or (a, b) in tips or (b, a) in tips: continue
            back = next((x for x in SK[b]['handoffs'] if x['to'] == a), None)
            t = f'Use <b>{b}</b> instead of <b>{a}</b> when {escape(hf["when"])}.'
            if back: t += f'<br>Use <b>{a}</b> instead of <b>{b}</b> when {escape(back["when"])}.'
            pairs.append((a, b)); tips[(a, b)] = (t, bool(back))
    for (a, b), (ports, pts) in route(pos, pairs, tops).items():
        t, both = tips[(a, b)]
        way = ('<Array as="points">' + ''.join(f'<mxPoint x="{x:g}" y="{yy:g}"/>' for x, yy in pts) + '</Array>') if pts else ''
        style = EDGE + ports + 'exitDx=0;exitDy=0;entryDx=0;entryDy=0;' + ('startArrow=block;startSize=5;' if both else '') + ('opacity=55;' if cur is None else '')
        c.append(f'<UserObject id="{pid}-e-{a}--{b}" label="" tooltip="{A(t)}"><mxCell style="{A(style)}" edge="1" parent="{pid}-handoffs" '
                 f'source="{pid}-n-{a}" target="{pid}-n-{b}"><mxGeometry relative="1" as="geometry">{way}</mxGeometry></mxCell></UserObject>')
    legend = ('<b>How to read it.</b> Hover a skill for its command, when to use it and what to use instead. '
              'An arrow from A to B means: when A is the wrong fit, use B (hover the arrow for the reason). '
              'A dashed border marks a preview skill. Each skill links to its page on the docs site. To hide the arrows, turn off the Hand-offs layer (View, then Layers).')
    c.append(vtx(f'{pid}-legend', legend, TEXT + 'fontSize=11;fontColor=#5A626E;align=left;verticalAlign=top;', LANE_X, y + 4, LANE_W, 36))
    model = (f'<mxGraphModel dx="1400" dy="900" grid="1" gridSize="10" guides="1" tooltips="1" connect="1" arrows="1" fold="1" '
             f'page="0" pageScale="1" pageWidth="{LANE_W + 2 * LANE_X}" pageHeight="{y + 60:g}" math="0" shadow="0" adaptiveColors="auto">'
             f'<root><mxCell id="0"/><mxCell id="1" value="Skills" parent="0"/><mxCell id="{pid}-handoffs" value="Hand-offs" parent="0"/>{"".join(c)}</root></mxGraphModel>')
    return f'<diagram id="{pid}" name="{A(tab)}">{model}</diagram>', len(pos), len(pairs)


pages, stats = [], []
d, n, e = diagram('p-overview', 'All skills', 'Platform Skills: which skill when',
                  f'{len(skills) - 1} commands and one router. Each runs as /platform-skills:&lt;name&gt;. Rows are domains.', skills, None)
pages.append(d); stats.append(('p-overview', n, e))
for m in MOMENTS:
    on = [s for s in skills if m['id'] in s['moments']]
    d, n, e = diagram(f'p-{m["id"]}', m['label'], m['label'], f'{m["hint"]}. {len(on)} skills fit this moment.', on, m['id'])
    pages.append(d); stats.append((f'p-{m["id"]}', n, e))
os.makedirs(f'{REPO}/docs/diagrams', exist_ok=True)
out = f'{REPO}/docs/diagrams/skill-map.drawio'
open(out, 'w', encoding='utf-8').write(f'<mxfile host="drawio" pages="{len(pages)}">{"".join(pages)}</mxfile>\n')

print(json.dumps({
    'folders': len(folders), 'skills_in_data': len(skills), 'duplicates': dups,
    'handoffs': edges_total, 'preview': sorted(s['name'] for s in skills if s['preview']),
    'per_moment': {m['id']: sum(m['id'] in s['moments'] for s in skills) for m in MOMENTS},
    'per_lane': {l['id']: sum(s['lane'] == l['id'] for s in skills) for l in LANES},
    'drawio_pages': stats, 'icons': sorted(icons), 'errors': errors,
}, indent=1))
sys.exit(1 if errors else 0)
