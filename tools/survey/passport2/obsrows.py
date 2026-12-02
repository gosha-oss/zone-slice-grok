def load(slug):
    rows=[]
    for l in open(slug+'_obs.txt'):
        p=l.rstrip('\n').split('|')
        if len(p)==7: rows.append((int(p[0]),p[1],p[2],p[3],p[4],p[5],p[6]))
    return rows
