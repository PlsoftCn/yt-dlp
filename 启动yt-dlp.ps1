# yt-dlp 图形化启动器（PowerShell 版）
# 用法：powershell -ExecutionPolicy Bypass -File "启动yt-dlp.ps1" [-Engine exe|source] [-Url 链接] [-Extra 参数...] [-Open]
#   -Engine exe     用 portable\yt-dlp.exe（编译版，默认）
#   -Engine source  用 py -3.13 -m yt_dlp（源码版，改代码即时生效）
param(
    [ValidateSet('exe', 'source')]
    [string]$Engine = 'exe',
    [string]$Url,
    [string]$Extra,
    [switch]$Open
)

$ErrorActionPreference = 'Stop'

# ---- 编码：让子进程中文不乱码 ----
try { $null = & chcp.com 65001 } catch {}
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false } catch {}

$src = Split-Path -Parent $MyInvocation.MyCommand.Definition
$out = Join-Path $src 'downloads'
if (-not (Test-Path -LiteralPath $out)) { New-Item -ItemType Directory -Path $out -Force | Out-Null }

# ---- 选择引擎 ----
$exe = Join-Path $src 'portable\yt-dlp.exe'
$engineName = ''
if ($Engine -eq 'source') {
    if (Get-Command py -ErrorAction SilentlyContinue) {
        $cmd = 'py'; $base = @('-3.13', '-m', 'yt_dlp')
    } else {
        $cmd = 'python'; $base = @('-m', 'yt_dlp')
    }
    $engineName = "源码版 ($cmd -m yt_dlp)"
} elseif (Test-Path -LiteralPath $exe) {
    $cmd = $exe; $base = @()
    $engineName = "编译版 (portable\yt-dlp.exe)"
} else {
    Write-Host "[警告] 找不到 portable\yt-dlp.exe，改用源码版" -ForegroundColor Yellow
    $cmd = 'py'; $base = @('-3.13', '-m', 'yt_dlp')
    $engineName = "源码版 (py -3.13 -m yt_dlp)"
}

# ---- ffmpeg 定位 ----
$ffArgs = @()
$ffLocal = Join-Path $src 'portable\ffmpeg.exe'
$ffParent = Join-Path $src '..\tools\ffmpeg\bin\ffmpeg.exe'
if (Test-Path -LiteralPath $ffLocal) {
    $ffArgs = @('--ffmpeg-location', (Join-Path $src 'portable'))
} elseif (Test-Path -LiteralPath $ffParent) {
    $ffArgs = @('--ffmpeg-location', (Resolve-Path -LiteralPath (Join-Path $src '..\tools\ffmpeg\bin')).Path)
} else {
    $ffArgs = @()
}

# ---- 链接清洗：去掉 B 站/YouTube 分享链接里的跟踪参数 ----
$trackingKeys = @(
    'spm_id_from', 'vd_source', 'share_source', 'share_medium', 'share_plat',
    'share_session_id', 'share_tag', 'share_times', 'share_from', 'unique_k',
    'from_spmid', 'from_source', 'buvid', 'bbid', 'ts', 'seid', 'visit_id',
    'trackid', 'web_location', 'refer_from', 'is_room_feed', 'broadcast_type',
    'si', 'pp', 'feature', 'kw', 'spm', 'scm', 'from'
)

function Clean-Link([string]$text) {
    $m = [regex]::Match($text, 'https?://[^\s"<>]+')
    if (-not $m.Success) { return $text }
    $u = $m.Value
    if ($u -notmatch '\?') { return $u }
    $idx = $u.IndexOf('?')
    $basePart = $u.Substring(0, $idx)
    $query = $u.Substring($idx + 1)
    $kept = @()
    foreach ($pair in ($query -split '&')) {
        if ([string]::IsNullOrWhiteSpace($pair)) { continue }
        $key = ($pair -split '=', 2)[0]
        if ($trackingKeys -notcontains $key) { $kept += $pair }
    }
    if ($kept.Count -eq 0) { return $basePart }
    return $basePart + '?' + ($kept -join '&')
}

# ---- srt -> txt：去掉序号和时间轴，只留台词（相邻重复行合并）----
function Convert-SrtToTxt([string]$srtPath, [string]$txtPath) {
    $raw = Get-Content -LiteralPath $srtPath -Raw -Encoding utf8 -ErrorAction Stop
    $raw = $raw -replace "`r`n", "`n"
    $blocks = $raw -split "`n`n"
    $lines = New-Object System.Collections.ArrayList
    foreach ($b in $blocks) {
        $bl = @($b -split "`n" | Where-Object { $_.Trim() -ne '' })
        if ($bl.Count -eq 0) { continue }
        $startIdx = 0
        if ($bl[0] -match '^\d+$') { $startIdx = 1 }
        if ($startIdx -lt $bl.Count -and $bl[$startIdx] -match '-->') { $startIdx++ }
        for ($k = $startIdx; $k -lt $bl.Count; $k++) {
            $t = ($bl[$k] -replace '<[^>]+>', '').Trim()
            if ($t -ne '') {
                if ($lines.Count -gt 0 -and $lines[$lines.Count - 1] -eq $t) { continue }
                [void]$lines.Add($t)
            }
        }
    }
    [System.IO.File]::WriteAllText($txtPath, (($lines -join "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding $false))
    return $lines.Count
}

Write-Host '============================================' -ForegroundColor DarkCyan
Write-Host '  yt-dlp 启动器' -ForegroundColor Cyan
Write-Host ("  引擎    ：" + $engineName)
Write-Host ("  源码目录：" + $src)
Write-Host ("  下载目录：" + $out)
Write-Host ("  ffmpeg  ：" + ($(if ($ffArgs.Count) { $ffArgs[1] } else { '使用系统 PATH' })))
Write-Host '  粘贴链接回车即可；多个链接用空格分隔；带 & 的分享链接直接粘' -ForegroundColor Gray
Write-Host '  其它参数原样跟在链接后面，例如 -F 只看格式、-x --audio-format mp3 只取音频' -ForegroundColor Gray
Write-Host '  直接回车退出' -ForegroundColor Gray
Write-Host '============================================' -ForegroundColor DarkCyan
Write-Host ''

$once = $false
if ($Url) { $once = $true }

while ($true) {
    if ($once) {
        $line = $Url
    } else {
        Write-Host '链接> ' -ForegroundColor Green -NoNewline
        $line = [Console]::ReadLine()
    }

    if ([string]::IsNullOrWhiteSpace($line)) { break }

    # 逐 token 分类：URL 清洗后保留；-开头的是参数；需要带值的参数保留其值；其余（标题等噪声）丢弃
    $valueOpts = @(
        'f', 'format', 'o', 'output', 'P', 'paths', 'audio-format', 'audio-quality',
        'sub-langs', 'sub-format', 'convert-subs', 'merge-output-format', 'download-sections',
        'batch-file', 'proxy', 'rate-limit', 'limit-rate', 'cookies', 'cookies-from-browser',
        'ffmpeg-location', 'postprocessor-args', 'ppa', 'external-downloader',
        'external-downloader-args', 'referer', 'user-agent', 'sleep-interval',
        'max-sleep-interval', 'retries', 'fragment-retries', 'playlist-items',
        'playlist-start', 'playlist-end', 'concurrent-fragments', 'playlist-reverse',
        'username', 'password', 'video-password', 'recode-video', 'remux-video',
        'embed-metadata', 'trim-start', 'trim-end', 'match-filter', 'date', 'datebefore',
        'dateafter', 'max-filesize', 'min-filesize', 'cookies-profile', 'impersonate',
        'extractor-args', 'config-location', 'cache-dir', 'js-runtime', 'source-address',
        'print', 'exec', 'progress-template', 'sponsorblock-remove', 'matchtitle',
        'rejecttitle', 'min-views', 'max-views', 'age-limit', 'download-archive',
        'format-sort', 'sleep-requests', 'windows-filenames'
    )
    $tokens = @()
    $noise = @()
    $wantTxt = $false
    $raw = @($line -split '\s+' | Where-Object { $_ })
    $i = 0
    while ($i -lt $raw.Count) {
        $tk = $raw[$i]
        if ($tk -match '^--?txt$') {
            $wantTxt = $true
        } elseif ($tk -match 'https?://') {
            $tokens += (Clean-Link $tk)
        } elseif ($tk -match '^-{1,2}[A-Za-z]') {
            $tokens += $tk
            $name = ($tk.TrimStart('-') -split '=', 2)[0]
            if ($tk -notmatch '=' -and $valueOpts -contains $name -and ($i + 1) -lt $raw.Count) {
                $i++
                $tokens += $raw[$i]
            }
        } elseif ($tk -match '^(BV|av\d+|ep\d+|ss\d+)') {
            $tokens += ('https://www.bilibili.com/video/' + $tk)
        } elseif ($tk -match '^(www\.)' -or $tk -match '(\.com|\.cn|\.net|\.tv|\.be)/') {
            $tokens += (Clean-Link ('https://' + $tk))
        } else {
            $noise += $tk
        }
        $i++
    }
    if ($noise.Count -gt 0) { Write-Host ('[忽略非链接文本] ' + ($noise -join ' ')) -ForegroundColor DarkGray }

    if ($wantTxt) {
        if (-not ($tokens | Where-Object { $_ -match '^--write-subs|^--write-auto-subs' })) { $tokens += '--write-subs' }
        if (-not ($tokens | Where-Object { $_ -match '^--sub-langs' })) {
            $tokens += @('--sub-langs', 'zh-CN,zh-Hans,zh-Hant,ai-zh,en,en-US')
        }
    }

    $full = @()
    $full += $base
    $full += $ffArgs
    $full += @('--no-mtime', '-P', $out)
    $full += $tokens
    if ($Extra) { $full += @($Extra -split '\s+' | Where-Object { $_ }) }

    $runStart = Get-Date
    try {
        & $cmd @full
        $code = $LASTEXITCODE
        if ($code -eq 0) { Write-Host '[完成]' -ForegroundColor Green } else { Write-Host "[结束] 退出码 $code" -ForegroundColor Yellow }
    } catch {
        Write-Host ("[错误] " + $_.Exception.Message) -ForegroundColor Red
    }

    if ($wantTxt) {
        $srts = @(Get-ChildItem -LiteralPath $out -Filter '*.srt' -File -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -gt $runStart })
        if ($srts.Count -eq 0) {
            Write-Host '[提示] 本次没拿到字幕，txt 未生成。原因可能是：① 视频本身没 CC 字幕；② 字幕需要登录（加 --cookies-from-browser edge 试试）；③ 浏览器没关导致 cookie 读不了' -ForegroundColor Yellow
        } else {
            foreach ($s in $srts) {
                $txtPath = [System.IO.Path]::ChangeExtension($s.FullName, '.txt')
                try {
                    $n = Convert-SrtToTxt $s.FullName $txtPath
                    Write-Host ('[txt] ' + (Split-Path -Leaf $txtPath) + "  ($n 行)") -ForegroundColor Cyan
                } catch {
                    Write-Host ('[错误] txt 生成失败: ' + $_.Exception.Message) -ForegroundColor Red
                }
            }
        }
    }

    Write-Host ''

    if ($once) { break }
}

if ($Open) { try { Start-Process -FilePath $out } catch {} }
