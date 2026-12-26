// 用法：node make_snapshot.cjs er.json hist.json > snapshot.json（輸入為 API 原始回應，不修改數值）
const fs = require('fs'), FX = require('../web/core.js'), j = f => JSON.parse(fs.readFileSync(f));
process.stdout.write(JSON.stringify({ rates: FX.parseErApi(j(process.argv[2])), hist: FX.parseHistory(j(process.argv[3])) }));
