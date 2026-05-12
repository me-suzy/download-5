param(
    [string]$StartUrl = "https://srgh.ro/",
    [string]$OutputDir = "G:\DOwnload 5\",
    [int]$MaxPages = 500
)

$ErrorActionPreference = "Stop"

function Get-AbsoluteUrl {
    param(
        [string]$BaseUrl,
        [string]$Href
    )

    if ([string]::IsNullOrWhiteSpace($Href)) { return $null }
    $Href = $Href.Trim()
    if ($Href.StartsWith("#") -or $Href.StartsWith("mailto:", [StringComparison]::OrdinalIgnoreCase) -or
        $Href.StartsWith("tel:", [StringComparison]::OrdinalIgnoreCase) -or
        $Href.StartsWith("javascript:", [StringComparison]::OrdinalIgnoreCase)) {
        return $null
    }

    try {
        return ([Uri]::new([Uri]$BaseUrl, $Href)).AbsoluteUri
    } catch {
        return $null
    }
}

function Get-SafeFileName {
    param([string]$Url)

    $uri = [Uri]$Url
    $name = [System.IO.Path]::GetFileName($uri.LocalPath)
    if ([string]::IsNullOrWhiteSpace($name)) {
        $name = "download.pdf"
    }
    $name = [Uri]::UnescapeDataString($name)

    foreach ($ch in [System.IO.Path]::GetInvalidFileNameChars()) {
        $name = $name.Replace($ch, "_")
    }
    return $name
}

function Get-UniquePath {
    param(
        [string]$Directory,
        [string]$FileName
    )

    $path = Join-Path $Directory $FileName
    if (-not (Test-Path -LiteralPath $path)) { return $path }

    $base = [System.IO.Path]::GetFileNameWithoutExtension($FileName)
    $ext = [System.IO.Path]::GetExtension($FileName)
    $i = 2
    do {
        $path = Join-Path $Directory ("{0} ({1}){2}" -f $base, $i, $ext)
        $i++
    } while (Test-Path -LiteralPath $path)

    return $path
}

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

$startUri = [Uri]$StartUrl
$hostName = $startUri.Host.ToLowerInvariant()

$queue = [System.Collections.Generic.Queue[string]]::new()
$visitedPages = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
$seenPdfs = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)

$queue.Enqueue($startUri.AbsoluteUri)

while ($queue.Count -gt 0 -and $visitedPages.Count -lt $MaxPages) {
    $pageUrl = $queue.Dequeue()
    if (-not $visitedPages.Add($pageUrl)) { continue }

    Write-Host ("[{0}/{1}] Scanez: {2}" -f $visitedPages.Count, $MaxPages, $pageUrl)

    try {
        $response = Invoke-WebRequest -Uri $pageUrl -UseBasicParsing -MaximumRedirection 5
    } catch {
        Write-Warning "Nu pot citi pagina: $pageUrl"
        continue
    }

    $html = [string]$response.Content
    $hrefMatches = [regex]::Matches($html, '<a\b[^>]*\bhref\s*=\s*["'']([^"'']+)["'']', 'IgnoreCase')

    foreach ($match in $hrefMatches) {
        $url = Get-AbsoluteUrl -BaseUrl $pageUrl -Href $match.Groups[1].Value
        if (-not $url) { continue }

        try { $uri = [Uri]$url } catch { continue }
        if ($uri.Host.ToLowerInvariant() -ne $hostName) { continue }

        $cleanUrl = $uri.GetLeftPart([UriPartial]::Path)

        if ($cleanUrl -match '\.pdf$') {
            if (-not $seenPdfs.Add($cleanUrl)) { continue }

            $fileName = Get-SafeFileName -Url $cleanUrl
            $targetPath = Get-UniquePath -Directory $OutputDir -FileName $fileName

            Write-Host "  Descarc PDF: $cleanUrl"
            try {
                Invoke-WebRequest -Uri $cleanUrl -OutFile $targetPath -UseBasicParsing -MaximumRedirection 5
            } catch {
                Write-Warning "  Nu pot descarca PDF-ul: $cleanUrl"
            }
            continue
        }

        if ($cleanUrl -match '\.(jpg|jpeg|png|gif|webp|svg|css|js|ico|zip|rar|7z|mp4|mp3|doc|docx|xls|xlsx|ppt|pptx)$') {
            continue
        }

        if (-not $visitedPages.Contains($cleanUrl) -and $queue.Count -lt ($MaxPages * 5)) {
            $queue.Enqueue($cleanUrl)
        }
    }
}

Write-Host ""
Write-Host ("Gata. PDF-uri gasite: {0}" -f $seenPdfs.Count)
Write-Host ("Folder: {0}" -f (Resolve-Path -LiteralPath $OutputDir).Path)
