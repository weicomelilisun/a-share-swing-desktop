import urllib.request as u,json,datetime as dt,time,re,concurrent.futures as cf,os
from pathlib import Path
os.chdir(Path(__file__).parent)
def save(data):
    Path('market.tmp').write_text(json.dumps(data,ensure_ascii=False),encoding='utf8')
    os.replace('market.tmp','market.json')
def get(url):
    for i in range(3):
        try:
            with u.urlopen(u.Request(url,headers={'User-Agent':'Mozilla/5.0'}),timeout=9) as f:
                return json.loads(f.read().decode('gb18030' if 'sina' in url else 'utf8'))
        except Exception:
            if i==2: raise
            time.sleep(1+i)
base='https://vip.stock.finance.sina.com.cn/quotes_service/api/json_v2.php/Market_Center.'
def page(i):
    time.sleep(.18)
    return get(base+f'getHQNodeData?page={i}&num=80&sort=symbol&asc=1&node=hs_a&_='+str(time.time_ns()))
def detail(x):
    s=x['symbol']
    try:
        time.sleep(.2)
        d=get(f'https://web.ifzq.gtimg.cn/appstock/app/fqkline/get?param={s},day,,,60,qfq')['data'][s]
        k=d.get('qfqday') or d['day']
        if len(k)<50:return None
        c=[float(a[2]) for a in k]
        v=float(k[-1][5])*5/sum(float(a[5]) for a in k[-6:-1])
        m=sum(c[-5:])/5
        n=sum(c[-20:])/20
        if not (c[-1]>m>n and 1.2<=v<=3 and c[-1]/n<1.1 and 0<c[-1]/c[-2]-1<.055):return None
        return dict(date=k[-1][0],code=s,name=x['name'],price=c[-1],ratio=round(v,2),gap=round((c[-1]/n-1)*100,2))
    except Exception:return False
def run():
    total=int(get(base+'getHQNodeStockCount?node=hs_a&_='+str(time.time_ns())))
    if not 4500<total<9000:raise ValueError('count')
    with cf.ThreadPoolExecutor(3) as pool:
        pages=list(pool.map(page,range(1,(total+79)//80+1)))
        allrows={x['symbol']:x for rows in pages for x in rows}
        if len(allrows)!=total:raise ValueError(('incomplete',len(allrows),total))
        rows=[x for s,x in allrows.items() if re.fullmatch('sh6[0-9]{5}|sz[03][0-9]{5}',s)]
        if len(rows)<4500:raise ValueError('coverage')
        picks=[x for x in rows if not re.search('ST|退|^[NC]|风险',x['name'],re.I) and float(x['volume'])>0 and float(x['open'])>0 and float(x['amount'])>=100000000 and .3<=float(x['changepercent'])<=5 and 1<=float(x['turnoverratio'])<=12]
        top=sorted(picks,key=lambda x:-float(x['amount']))[:60]
        a=list(pool.map(detail,top))
        if not a or a.count(False)>len(a)*.1:raise ValueError('daily bars')
        valid=[x for x in a if x]
        day=max((x['date'] for x in valid),default='')
        out=sorted([x for x in valid if x['date']==day],key=lambda x:-x['ratio'])[:5]
        save(dict(time=dt.datetime.now().strftime('%Y-%m-%d %H:%M'),count=len(rows),pool=len(picks),checked=len(a)-a.count(False),date=day,items=out))
if __name__=='__main__':run()


