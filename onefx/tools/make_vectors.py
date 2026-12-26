#!/usr/bin/env python3
"""以 Python decimal（獨立於 JS / Swift 的第三方實作）產生換算驗證向量。
rates 為測試專用的固定數值，不會進入 App。"""
import json, pathlib, random
from decimal import Decimal as D, getcontext, ROUND_HALF_UP
getcontext().prec = 80
random.seed(20261226)
rates = dict(USD='1', TWD='31.4275', JPY='155.8123', CNY='7.0312', SGD='1.2874', EUR='0.8523', VND='26315.4471', KWD='0.306891', LBP='89500', KRW='1449.23')
bank = dict(USD=dict(buy='31.375', sell='31.475'), JPY=dict(buy='0.1996', sell='0.2036'), EUR=dict(buy='36.62', sell='37.02'), CNY=dict(buy='4.446', sell='4.496'), SGD=dict(buy='24.29', sell='24.47'))
def twd(c, mode, custom):
    if c in custom and c != 'TWD': return D(custom[c])
    if mode != 'market': return D(1) if c == 'TWD' else D(bank[c][mode])
    return D(rates['TWD'])/D(rates[c])
def q(x, p): return format(x.quantize(D(1).scaleb(-p), ROUND_HALF_UP), 'f')
conv = []
for i in range(400):
    mode = random.choice(['market','market','buy','sell'])
    custom = {'USD': '32.5'} if i % 7 == 0 else {}
    pool = list(rates) if mode == 'market' else ['TWD', *bank]
    a, b = random.sample(pool, 2)
    amount = random.choice(['1','100','1000','10000','100000','1000000','999999999999.99','0.01','88.88', str(random.randint(1,10**9))+'.'+str(random.randint(0,99)).zfill(2)])
    fee = random.choice([None, None, dict(percent='0.05', fixedTWD='100', spread='0.3'), dict(percent='1.5', fixedTWD='0', spread='0')])
    n = D(amount)
    if fee:
        n = n - n*D(fee['percent'])/100 - D(fee['fixedTWD'])/twd(a, mode, custom)
        n = max(n, D(0))
    v = n*twd(a, mode, custom)/twd(b, mode, custom)
    if fee: v = v*(100-D(fee['spread']))/100
    p = random.choice([0,2,2,2,4,6])
    conv.append(dict(amount=amount, **{'from':a}, to=b, mode=mode, custom=custom, fee=fee, places=p, expect=q(v,p)))
calc = [dict(expr=e, expect=x) for e, x in [
  ('1000+500','1500'),('100+50*2','200'),('0.1+0.2','0.3'),('100/8','12.5'),('10-20','-10'),('-10+4','-6'),('5*','5'),('1+2-','3'),('9/0',None),
  ('100-10*5+20/4','55'),('1.1*1.1','1.21'),('2/3*3','2'),('999999999999999*2','1999999999999998'),('8/2/2','2'),('10-3-2','5'),('0','0'),('12.','12')]]
keys = [dict(keys=k.split(), expr=e) for k, e in [
  ('1 000','1000'),('0 00 5','5'),('5 00 DEL','50'),('. 5','0.5'),('1 . 2 . 3','1.23'),('1 0 + - 5','10-5'),('1 0 + 5 =','15'),('1 0 + 5 = 7','7'),
  ('1 0 + 5 = + 1','15+1'),('1 2 3 AC','0'),('9 + 00','9+0'),('9 + 0 0 7','9+7'),('5 DEL','0'),('1 . 1 2 3 4 5 6 7 8 9','1.12345678'),
  ('1 000 000 000 000 000 000','100000000000000'),('3 - 5 = DEL','0'),('5 . + 1','5+1')]]
out = dict(rates=rates, bank=bank, conversions=conv, expressions=calc, keypresses=keys)
p = pathlib.Path(__file__).resolve().parent.parent/'shared/test-vectors.json'
p.write_text(json.dumps(out, ensure_ascii=False, indent=1)+'\n')
print(len(conv), 'conversions')
