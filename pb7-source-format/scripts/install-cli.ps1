<#
.SYNOPSIS
    从 GitHub 发布页下载 pblbridge-cli，安装到 %USERPROFILE%\.pblbridge\cli\<版本>\。

.DESCRIPTION
    pb7-* skill 找不到 CLI（或版本太低）时使用。先用 -Info 查询要下载什么，告诉用户并征得同意后，再不带 -Info 运行安装。
    下载后核对 .sha256，解压，运行 `version --json` 确认版本。不修改任何环境变量。
    结果以 JSON 写到 stdout：ok、version、path（pblbridge-cli.exe 的完整路径）等；失败时 ok 为 false，error 说明原因，退出码 1。

.PARAMETER Info
    只查询，不下载：输出版本、文件名、大小、下载地址、安装目录，以及是否已经安装。

.PARAMETER Version
    指定版本（如 1.0.2）；不指定时用最新发布版。

.PARAMETER Root
    安装根目录，默认 %USERPROFILE%\.pblbridge\cli。
#>
param(
    [switch] $Info,
    [string] $Version,
    [string] $Root = (Join-Path $env:USERPROFILE '.pblbridge\cli')
)

$ErrorActionPreference = 'Stop'
$Repo = 'dearming623/PblBridge'

function Write-Result($obj) { $obj | ConvertTo-Json -Depth 4 }

try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $headers = @{ 'User-Agent' = 'pb7-skills-install-cli' }

    $api = if ($Version) { "https://api.github.com/repos/$Repo/releases/tags/v$($Version.TrimStart('v'))" }
           else { "https://api.github.com/repos/$Repo/releases/latest" }
    try { $rel = Invoke-RestMethod -Uri $api -Headers $headers }
    catch { throw "查询发布版失败（$api）：$($_.Exception.Message.TrimEnd('.'))。版本号不存在，或无法访问 GitHub。" }
    $ver = $rel.tag_name.TrimStart('v')
    $zip = $rel.assets | Where-Object { $_.name -like 'PblBridge-*.zip' } | Select-Object -First 1
    $sha = $rel.assets | Where-Object { $_.name -eq "$($zip.name).sha256" } | Select-Object -First 1
    if (-not $zip) { throw "发布版 $($rel.tag_name) 中没有 PblBridge-*.zip。" }
    if (-not $sha) { throw "发布版 $($rel.tag_name) 中没有 $($zip.name).sha256，无法核对，不安装。" }

    $target = Join-Path $Root $ver
    $exe = Join-Path $target 'pblbridge-cli.exe'

    if ($Info) {
        Write-Result ([ordered]@{
            ok = $true; version = $ver; release = $rel.html_url
            file = $zip.name; size = $zip.size; url = $zip.browser_download_url
            target = $target; installed = (Test-Path $exe)
        })
        exit 0
    }

    if (-not (Test-Path $exe)) {
        $tmp = Join-Path ([IO.Path]::GetTempPath()) ('pblbridge-dl-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $tmp | Out-Null
        try {
            $zipPath = Join-Path $tmp $zip.name
            Invoke-WebRequest -Uri $zip.browser_download_url -OutFile $zipPath -Headers $headers -UseBasicParsing
            Invoke-WebRequest -Uri $sha.browser_download_url -OutFile "$zipPath.sha256" -Headers $headers -UseBasicParsing

            $expected = ((Get-Content "$zipPath.sha256" -Raw).Trim() -split '\s+')[0]
            $actual = (Get-FileHash $zipPath -Algorithm SHA256).Hash
            if ($actual -ne $expected) { throw "SHA256 不一致（期望 $expected，实际 $actual），不安装。" }

            $unz = Join-Path $tmp 'unzip'
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            [IO.Compression.ZipFile]::ExtractToDirectory($zipPath, $unz)
            $found = Get-ChildItem $unz -Recurse -Filter 'pblbridge-cli.exe' | Select-Object -First 1
            if (-not $found) { throw "$($zip.name) 中没有 pblbridge-cli.exe。" }

            New-Item -ItemType Directory -Path $target -Force | Out-Null
            Copy-Item (Join-Path $found.DirectoryName '*') $target -Recurse -Force
        }
        finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
    }

    $out = & $exe version --json --quiet | Out-String
    $v = $out | ConvertFrom-Json
    if ($v.version -ne $ver) { throw "安装后 version 报告 $($v.version)，与发布版 $ver 不一致。" }

    Write-Result ([ordered]@{ ok = $true; version = $v.version; path = $exe; features = $v.features })
    exit 0
}
catch {
    Write-Result ([ordered]@{ ok = $false; error = $_.Exception.Message })
    exit 1
}
