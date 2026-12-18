# -*- coding: utf-8 -*-
"""车机端点录制：放歌/导航时跑，把各端点真实 JSON 存成回放样本包。
上车跑（车机上 python3），或本地对模拟器跑。
用法：
  python3 record_endpoints.py --secs 30 --out samples
  python3 record_endpoints.py --secs 30 --out samples URL1 URL2 ...
默认端点（车机本地）：
  http://[::1]:49533/smartphoneintegration/playbackItems/
  http://[::1]:49252/audiomanagement/globals/
  http://[::1]:43600/  http://[::1]:43610/
输出：samples/NNNN_<端点名>.json，每条 {ts, url, data}；末尾 summary.txt 列出
抓到的 position/title/lightcolor 字段，供本地回放。"""
import json, os, sys, time, re

try:
    from urllib.request import urlopen
except ImportError:
    from urllib2 import urlopen

DEFAULT_URLS = [
    "http://[::1]:49533/smartphoneintegration/playbackItems/",
    "http://[::1]:49252/audiomanagement/globals/",
    "http://[::1]:43600/",
    "http://[::1]:43610/",
]

KEYS_OF_INTEREST = ("position", "currenttime", "progress", "elapsed",
                    "title", "artist", "lyric", "lightcolor", "countdown")


def fetch(url, timeout=1.0):
    try:
        with urlopen(url, timeout=timeout) as r:
            return json.loads(r.read().decode("utf-8", "ignore"))
    except Exception as e:
        return {"_error": str(e)}


def walk(obj, out, path=""):
    if isinstance(obj, dict):
        for k, v in obj.items():
            walk(v, out, path + "/" + str(k))
    elif isinstance(obj, list):
        for i, v in enumerate(obj):
            walk(v, out, path + "[%d]" % i)
    else:
        out.append((path, obj))


def summarize(data):
    found = []
    out = []
    walk(data, out)
    for path, val in out:
        lk = path.lower().split("/")[-1].split("[")[0]
        if lk in KEYS_OF_INTEREST:
            found.append("%s=%s" % (lk, str(val)[:40]))
    return found


def main():
    args = sys.argv[1:]
    secs, outdir = 30, "samples"
    urls = []
    i = 0
    while i < len(args):
        a = args[i]
        if a == "--secs" and i + 1 < len(args):
            secs = int(args[i + 1]); i += 2
        elif a == "--out" and i + 1 < len(args):
            outdir = args[i + 1]; i += 2
        else:
            urls.append(a); i += 1
    if not urls:
        urls = DEFAULT_URLS
    os.makedirs(outdir, exist_ok=True)
    t0 = time.time()
    n = 0
    print("录制 %d 个端点 %d 秒 -> %s" % (len(urls), secs, outdir))
    while time.time() - t0 < secs:
        for u in urls:
            data = fetch(u)
            n += 1
            name = re.sub(r"[^a-z0-9]+", "_", u.lower()).strip("_")[:40]
            fn = os.path.join(outdir, "%04d_%s.json" % (n, name))
            with open(fn, "w", encoding="utf-8") as f:
                json.dump({"ts": round(time.time() - t0, 2), "url": u, "data": data},
                          f, ensure_ascii=False, indent=1)
            hits = summarize(data)
            if hits:
                print("t=%5.1fs %s | %s" % (time.time() - t0, name, " ; ".join(hits[:6])))
        time.sleep(0.5)
    with open(os.path.join(outdir, "summary.txt"), "w", encoding="utf-8") as f:
        f.write("录制完成 %d 条，时长 %ds\n" % (n, secs))
    print("完成，%d 条样本在 %s" % (n, outdir))


if __name__ == "__main__":
    main()
