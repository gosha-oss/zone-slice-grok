# строки по умолчанию для жилых домов без наблюдений (сторона подъездов — по входам OSM или по проезду)
import json
N={'С':'север','СВ':'северо-восток','В':'восток','ЮВ':'юго-восток','Ю':'юг','ЮЗ':'юго-запад','З':'запад','СЗ':'северо-запад'}
def auto(slug,have):
    w=json.load(open(slug+'_work.json')); e=json.load(open(slug+'_entr.json')); out=[]
    for o in w:
        t=o['tags']; n=o['n']
        if n in have: continue
        if t.get('building') in('apartments','dormitory','residential'):
            v=e[str(n)]; lv=t.get('building:levels','?')
            if v['entr']: ent=', '.join(N[a] for a,_ in v['entr'][:3])+' (входы с карты)'; conf='средняя'
            elif v['svc']: ent=N[v['svc'][1]]+' (сторона дворового проезда по карте)'; conf='низкая'
            else: ent='?'; conf='низкая'
            what='общежитие' if t.get('building')=='dormitory' else 'жилой дом'
            out.append((n,what,lv,ent,conf,'без уличного кадра фасада; тип — по карте',', '.join(o['sat'][:1]) or '—'))
    return out
