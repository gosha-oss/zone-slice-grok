# Общий сборщик документа паспорта: python3 mkdoc.py slug  (читает slug_rows.py)
import json,sys,runpy
slug=sys.argv[1]
R=runpy.run_path(slug+'_rows.py')
w={o['n']:o for o in json.load(open(slug+'_work.json'))}
def addr(o):
    t=o['tags']; s=t.get('addr:street','')
    for x in ('вулиця ',' вулиця','Святителя-хірурга ','Митрополита ','Петра ','Сержанта ','Вікентія ','Романа ','Спиридона '): s=s.replace(x,'')
    return (s+' '+t.get('addr:housenumber','')).strip() or '—'
L=[];A=L.append
rows=[r for z in R['ZONES'] for r in z[1]]
sat=R.get('SATONLY',[]); t2=R.get('T2',[])  # T2: [(название правила, текст, [n...])]
t2n=[n for g in t2 for n in g[2]]
used=set(r[0] for r in rows)|set(n for n,_ in sat)|set(t2n)
rest=sorted(n for n in w if n not in used)
hi=sum(1 for r in rows if r[4]=='высокая'); mid=sum(1 for r in rows if r[4]=='средняя'); lo=len(rows)-hi-mid
A(f"# Игра 01 · Паспорт района {R['NUM']} «{R['NAME']}»\n")
A(f"Статус ({R['DATE']}): первый проход. Крупных зданий (от 250 м²) в районе {len(w)}: **{len(rows)+len(sat)} зданий Т1** ({len(rows)} со строкой паспорта по уличным кадрам, {len(sat)} только по спутнику), {len(t2n)+len(rest)} — по правилам зон (Т2). Уверенность строк: высокая {hi}, средняя {mid}, низкая {lo}.")
A(f"Источники: спутник A, уличные кадры P (в основном июнь 2015), контуры OSM. Google — только справка, в игру не идёт. В скобках — номер здания в рабочем списке и номер OSM.\n")
A('Уверенность: **высокая** = видно на снимке; **средняя** = по косвенным признакам; **низкая** = догадка (здание закрыто деревьями или забором). Закрытые здания остаются догадкой — по решению владельца от 23.11.\n')
A(R['INTRO']+'\n')
for title,zr,notes in R['ZONES']:
    A(f'## {title}\n'); A('| Здание | Адрес (OSM) | Размер, м | Эт. | Вход: сторона | Уверенность | Стены и приметы | Кадры |'); A('|---|---|---|---|---|---|---|---|')
    for n,what,lv,ent,conf,desc,src in zr:
        o=w[n]; A(f"| {what} (№{n}, {o['id']}) | {addr(o)} | {o['size']} | {lv} | {ent} | {conf} | {desc} | {src} |")
    A('')
    if notes: A(notes+'\n')
if sat:
    A('## Только по спутнику (уверенность низкая, вход неизвестен)\n'); A('| Здание | Размер, м | Спутник |'); A('|---|---|---|')
    for n,what in sat:
        o=w[n]; A(f"| {what} (№{n}, {o['id']}) | {o['size']} | {', '.join(o['sat'][:2]) or '—'} |")
    A('')
A('## Правила зон (Т2)\n')
for name,text,ns in t2:
    A(f"**{name}** — {len(ns)} зд. (№ {', '.join(map(str,sorted(ns)))}).\n\n{text}\n")
if rest:
    A(f"**{R['RESTNAME']}** — {len(rest)} зд. (№ {', '.join(map(str,rest))}).\n\n{R['RESTTEXT']}\n")
A('## Что не видно\n'); A(R['UNSEEN']+'\n')
open(slug+'_passport.md','w').write('\n'.join(L))
json.dump({'t1':[{'n':r[0],'id':w[r[0]]['id'],'what':r[1],'levels':r[2],'entr':r[3],'conf':r[4],'walls':r[5],'src':r[6]} for r in rows],'sat_only':[{'n':n,'id':w[n]['id'],'what':t} for n,t in sat],'t2':[{'rule':g[0],'n':g[2]} for g in t2]+[{'rule':R['RESTNAME'],'n':rest}]},open(slug+'_passport.json','w'),ensure_ascii=False,indent=0)
print(len(w),len(rows),len(sat),len(t2n)+len(rest),'| conf',hi,mid,lo)
