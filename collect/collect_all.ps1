# IDBOSS 车机全量采集 —— 电脑侧一键驱动（需 PowerShell 7）
# 用途：SSH 一通，一条命令把车机上所有需要的东西一次抓回来。
#
# 用法：
#   pwsh -File .\collect_all.ps1
#   pwsh -File .\collect_all.ps1 -CarIP 192.168.254.146
#   pwsh -File .\collect_all.ps1 -Full
#
# 做的事：探通 → 推脚本 → 车机跑 → 拉回打包件和清单 → 本地解包 → 打印结论

param(
    [string]$CarIP  = '10.173.189.1',
    [switch]$Full,
    [string]$Key    = 'C:\Users\Administrator\.ssh\agl_ed25519',
    [string]$OutDir = ''
)

if ($PSVersionTable.PSVersion.Major -lt 7) {
    Write-Host "需要 PowerShell 7，请在 pwsh 里运行：pwsh -File .\collect_all.ps1" -ForegroundColor Red
    exit 9
}

$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not $OutDir) { $OutDir = Join-Path $here 'out' }
$carScript = Join-Path $here 'collect_car.sh'

function Say($t) { Write-Host $t -ForegroundColor Cyan }
function Ok($t)  { Write-Host "  [OK] $t" -ForegroundColor Green }
function Bad($t) { Write-Host "  [X]  $t" -ForegroundColor Red }

Say "===== IDBOSS 车机全量采集 ====="
Say "目标车机：$CarIP"

if (-not (Test-Path -LiteralPath $Key))       { Bad "私钥不存在：$Key"; exit 1 }
if (-not (Test-Path -LiteralPath $carScript)) { Bad "采集脚本不存在：$carScript"; exit 1 }

$sshOpts = @(
    '-i', $Key, '-p', '22',
    '-o', 'StrictHostKeyChecking=no',
    '-o', 'UserKnownHostsFile=NUL',
    '-o', 'ConnectTimeout=8',
    '-o', 'BatchMode=yes',
    '-o', 'LogLevel=ERROR'
)
$scpOpts = @(
    '-i', $Key, '-P', '22',
    '-o', 'StrictHostKeyChecking=no',
    '-o', 'UserKnownHostsFile=NUL',
    '-o', 'LogLevel=ERROR'
)

# ---------- 1. 探通 ----------
Say "[1/5] 试连 SSH"
& ssh @sshOpts "root@$CarIP" "echo IDBOSS_OK" 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) {
    Bad "SSH 不通（$CarIP）。车机没通电、热点没起，或钥匙不对。"
    Say ""
    Say "现在走 U 盘："
    Say "  1) collect 目录已放在 G:\idboss\collect\（没放的话手动拷一份）"
    Say "  2) 车机上跑：sh /tmp/swdlusb/idboss/collect/collect_car.sh"
    Say "  3) 拔 U 盘插回，把 COLLECT_bundle.tar.gz 和 COLLECT_REPORT.txt 发我"
    exit 2
}
Ok "SSH 通了"

# ---------- 2. 推脚本 ----------
Say "[2/5] 推送采集脚本"
& scp @scpOpts $carScript "root@${CarIP}:/tmp/collect_car.sh" 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) { Bad "推送失败，车机可能没 scp；改走 U 盘路线"; exit 3 }
Ok "已推送"

# ---------- 3. 车机执行 ----------
Say "[3/5] 车机上开始采集（10~60 秒）"
$flag = if ($Full) { '--full' } else { '' }
& ssh @sshOpts "root@$CarIP" "mkdir -p /data/idboss/collect; sh /tmp/collect_car.sh $flag"
if ($LASTEXITCODE -ne 0) { Bad "车机执行失败（看上面输出）"; exit 4 }
Ok "车机侧完成"

# ---------- 4. 拉回 ----------
Say "[4/5] 拉回打包件"
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$stamp       = Get-Date -Format 'yyyyMMdd-HHmm'
$localBundle = Join-Path $OutDir "bundle-$stamp.tar.gz"
$localReport = Join-Path $OutDir "REPORT-$stamp.txt"

& scp @scpOpts "root@${CarIP}:/data/idboss/collect/bundle.tar.gz" $localBundle 2>$null | Out-Null
& scp @scpOpts "root@${CarIP}:/data/idboss/collect/REPORT.txt"     $localReport 2>$null | Out-Null

if (-not (Test-Path -LiteralPath $localBundle)) { Bad "打包件没拉回来"; exit 5 }
Ok "打包件 $('{0:N0}' -f (Get-Item $localBundle).Length) 字节"
if (Test-Path -LiteralPath $localReport) { Ok "清单 $localReport" }

# ---------- 5. 本地解包（不依赖系统 tar） ----------
Say "[5/5] 本地解包"
$extract = Join-Path $OutDir "unpack-$stamp"
New-Item -ItemType Directory -Force -Path $extract | Out-Null
$done = $false

if (Get-Command tar -ErrorAction SilentlyContinue) {
    & tar -xzf $localBundle -C $extract 2>$null
    if ($LASTEXITCODE -eq 0) { $done = $true }
}
if (-not $done) {
    try {
        $tmpTar = Join-Path $OutDir "tmp-$stamp.tar"
        $in  = [IO.File]::OpenRead($localBundle)
        $gz  = [IO.Compression.GZipStream]::new($in, [IO.Compression.CompressionMode]::Decompress)
        $out = [IO.File]::Create($tmpTar)
        $gz.CopyTo($out)
        $out.Dispose(); $gz.Dispose(); $in.Dispose()
        [System.Formats.Tar.TarFile]::ExtractToDirectory($tmpTar, $extract, $false)
        Remove-Item -LiteralPath $tmpTar -Force
        $done = $true
    } catch {
        Bad "解包失败：$_"
    }
}
if ($done) { Ok "已解包到 $extract" }

$filesDir = Join-Path $extract 'files'
if (Test-Path -LiteralPath $filesDir) {
    Ok "抓到附件 $((Get-ChildItem -LiteralPath $filesDir -File).Count) 个"
}

# ---------- 结论 ----------
Say ""
Say "===== 结论速览 ====="
if (Test-Path -LiteralPath $localReport) {
    $txt = Get-Content -LiteralPath $localReport -Encoding UTF8
    $i   = ($txt | Select-String -SimpleMatch '11 结论速览').LineNumber
    if ($i) {
        $end = [Math]::Min($i + 12, $txt.Count - 1)
        $txt[$i..$end] | ForEach-Object { $_.Trim() } | Where-Object { $_ }
    } else {
        $txt | Select-Object -First 40
    }
}

Say ""
Say "产物：$OutDir"
Say "把 unpack 目录发回来，我做 2995/3001 运行时比对。"
