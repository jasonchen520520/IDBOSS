#!/usr/bin/python
# -*- coding: utf-8 -*-
# VIWI 全树踩点：从根开始 BFS，把每个服务/资源/元素都 GET 一遍，原样落盘
# 兼容 python2.7 与 python3
import sys, os, json, re, time

try:
    from urllib2 import urlopen, Request
    from urllib2 import HTTPError, URLError
except ImportError:
    from urllib.request import urlopen, Request
    from urllib.error import HTTPError, URLError

BASE = sys.argv[1] if len(sys.argv) > 1 else "http://127.0.0.1:80"
OUT = sys.argv[2] if len(sys.argv) > 2 else "/data/idboss/state/recon/viwi"
MAXN = int(sys.argv[3]) if len(sys.argv) > 3 else 240
if not os.path.isdir(OUT):
    os.makedirs(OUT)

def safe(name):
    s = re.sub(r'[^0-9A-Za-z._-]+', '_', name).strip('_')
    return s[:120] or "root"

def fetch(path):
    url = BASE.rstrip('/') + path
    try:
        req = Request(url, headers={'Accept': 'application/json'})
        r = urlopen(req, timeout=3)
        return r.read(), None
    except HTTPError as e:
        try:
            return e.read(), 'http_%s' % e.code
        except Exception:
            return b'', 'http_%s' % e.code
    except URLError as e:
        return b'', 'url_error:%s' % str(e)[:80]
    except Exception as e:
        return b'', 'error:%s' % str(e)[:80]

def uris_in(obj, acc):
    if isinstance(obj, dict):
        for k, v in obj.items():
            if k == 'uri' and isinstance(v, str) and v.startswith('/'):
                acc.append(v)
            else:
                uris_in(v, acc)
    elif isinstance(obj, list):
        for v in obj:
            uris_in(v, acc)

queue = ['/']
seen = set(['/'])
index = []
services = []

while queue and len(seen) <= MAXN:
    p = queue.pop(0)
    body, err = fetch(p)
    idx = {'path': p, 'bytes': len(body), 'error': err}
    index.append(idx)
    fn = os.path.join(OUT, safe(p.strip('/') or 'root') + '.json')
    try:
        f = open(fn, 'wb')
        f.write(body)
        f.close()
    except Exception as e:
        idx['write_error'] = str(e)[:60]

    if not body:
        continue
    try:
        j = json.loads(body.decode('utf-8', 'replace'))
    except Exception:
        idx['json'] = 'parse_fail'
        continue
    idx['json'] = 'ok'

    found = []
    uris_in(j, found)
    # 顶层如果是服务列表，把每个服务也排进队列（含列表页与 $spec）
    if isinstance(j, dict) and isinstance(j.get('data'), list):
        for it in j['data']:
            if isinstance(it, dict):
                u = it.get('uri') or ''
                nm = it.get('name') or ''
                if u.startswith('/') and p == '/':
                    services.append({'name': nm, 'uri': u})
                    for q in (u.rstrip('/') + '/', u.rstrip('/') + '/$spec'):
                        if q not in seen:
                            seen.add(q); queue.append(q)
    for u in found:
        if u in seen:
            continue
        seen.add(u)
        queue.append(u)
        if p == '/' or len(u.strip('/').split('/')) < 2:
            for q in (u.rstrip('/') + '/', u.rstrip('/') + '/$spec'):
                if q not in seen:
                    seen.add(q); queue.append(q)

sm = {'base': BASE, 'when': time.strftime('%Y-%m-%d %H:%M:%S'), 'count': len(index),
      'services': services, 'paths': index}
f = open(os.path.join(OUT, '_index.json'), 'wb')
f.write(json.dumps(sm, ensure_ascii=False, indent=1).encode('utf-8'))
f.close()

print("抓了 %d 个地址，服务 %d 个" % (len(index), len(services)))
for s in services:
    print("  服务 %-22s %s" % (s['name'], s['uri']))
