// AutoJS6：把音乐 App 桌面歌词（当前那一行）推给车机 HUD
// 用法：手机和车机同一热点，改下面的 IP；AutoJS 里跑本脚本，开无障碍+悬浮窗权限
// 原理：蓝牙放歌时，歌词只在手机这侧有（蓝牙协议不传歌词），所以读手机界面上的歌词行。

const CAR_IP = "10.173.189.1";     // 车机热点地址
const PORT = 8099;
const INTERVAL = 700;              // 检查间隔 ms

let last = "";

function post(text) {
    try {
        http.postJson("http://" + CAR_IP + ":" + PORT + "/lyric", { text: text });
        return true;
    } catch (e) {
        return false;
    }
}

// 找屏幕上最可能的"歌词行"：可见文本里最长的一条，且不是标题/进度/按钮
function findLyric() {
    let best = "";
    let nodes = classNameMatches(/TextView|Button/).visibleToUser(true).find();
    for (let i = 0; i < nodes.size(); i++) {
        let n = nodes.get(i);
        let t = (n.text() || "").trim();
        if (!t || t.length < 4) continue;
        if (/^\d{1,2}:\d{2}/.test(t)) continue;          // 时间 12:34
        if (/播放|暂停|下一首|上一首|收藏|评论|分享|歌单|首页|发现|我的/.test(t)) continue;
        if (/^[0-9.%\-+ ]+$/.test(t)) continue;           // 纯数字
        if (t.length > best.length) best = t;
    }
    return best;
}

setInterval(function () {
    let t = findLyric();
    if (t && t !== last && t.length <= 30) {
        if (post(t)) last = t;
    }
}, INTERVAL);
