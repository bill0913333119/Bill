#!/usr/bin/env python3
"""把 web/ 合併成單一檔案。
  build_web.py                     → web/OneFX.html（可直接用瀏覽器開啟，連線取得最新匯率）
  build_web.py --artifact 快照 輸出  → 無法連外的展示頁用，附上標明日期的真實匯率存檔"""
import pathlib, re, sys
W = pathlib.Path(__file__).resolve().parent.parent/'web'
html = (W/'index.html').read_text('utf8')
inline = lambda s: re.sub(r'<script src="([\w.]+)"></script>', lambda m: '<script>\n'+(W/m[1]).read_text('utf8')+'</script>', s)
if len(sys.argv) > 3:
    body = html.split('<!--CONTENT-->')[1].split('</body>')[0]
    snap = pathlib.Path(sys.argv[2]).read_text('utf8').replace('<', '\\u003c')
    pathlib.Path(sys.argv[3]).write_text(inline(body.replace('<script src="currencies.js">', f'<script>globalThis.ONEFX_SNAPSHOT={snap};</script>\n<script src="currencies.js">')), 'utf8')
else:
    (W/'OneFX.html').write_text(inline(html), 'utf8')
