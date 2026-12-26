#!/usr/bin/env python3
"""由 shared/currencies.tsv 產生網頁版與 iOS 版共用的幣別資料。"""
import json, pathlib
R = pathlib.Path(__file__).resolve().parent.parent
rows = []
for line in (R/'shared/currencies.tsv').read_text('utf8').splitlines():
    code, cc, zh, places, en, countries = line.split('|')
    rows.append(dict(code=code, flag=''.join(chr(0x1F1E6+ord(c)-65) for c in cc), zh=zh, places=places, en=en, countries=countries))
assert len({r['code'] for r in rows}) == len(rows) >= 100
s = json.dumps(rows, ensure_ascii=False, indent=0)
(R/'web/currencies.js').write_text('/* 由 tools/build_data.py 產生，請勿手動修改 */\nconst CURRENCIES = '+s+';\n', 'utf8')
(R/'ios/OneFX/Resources/currencies.json').write_text(s+'\n', 'utf8')
print(len(rows), 'currencies')
