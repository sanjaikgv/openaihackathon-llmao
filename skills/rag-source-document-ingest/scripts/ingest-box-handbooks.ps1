param(
    [string]$OutDir = ".\\data\\graduate_handbooks",
    [string]$SourceUrl = "https://utexas.app.box.com/v/UTAustinGraduateHandbooks",
    [int]$MaxDownloads = 300
)

$ErrorActionPreference = "Stop"

function Ensure-Dir([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -ItemType Directory -Path $Path | Out-Null
    }
}

function Save-Json([string]$Path, $Object) {
    $Object | ConvertTo-Json -Depth 20 | Set-Content -Path $Path -Encoding UTF8
}

$rawDir = Join-Path $OutDir "raw"
$normalizedDir = Join-Path $OutDir "normalized"
$downloadDir = Join-Path $rawDir "downloads"
Ensure-Dir $OutDir
Ensure-Dir $rawDir
Ensure-Dir $normalizedDir
Ensure-Dir $downloadDir

$headers = @{
    "User-Agent" = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) CodexSkillIngest/1.0"
}
$ingestedAt = [DateTime]::UtcNow.ToString("o")

$resp = Invoke-WebRequest -Uri $SourceUrl -Headers $headers
$html = $resp.Content
Set-Content -Path (Join-Path $rawDir "box-handbooks-landing.html") -Value $html -Encoding UTF8

$linkMatches = [regex]::Matches($html, 'href="(?<url>[^"]+)"')
$docLinks = New-Object System.Collections.Generic.List[string]
$seen = @{}
foreach ($m in $linkMatches) {
    $url = $m.Groups["url"].Value
    if ([string]::IsNullOrWhiteSpace($url)) { continue }

    if ($url.StartsWith("//")) {
        $url = "https:{0}" -f $url
    } elseif ($url.StartsWith("/")) {
        $base = [System.Uri]$SourceUrl
        $url = [System.Uri]::new($base, $url).AbsoluteUri
    }

    $isDocumentLike = ($url -match "\\.pdf($|\\?)") -or ($url -match "\\.docx?($|\\?)") -or ($url -match "/file/") -or ($url -match "box.com/s/") -or ($url -match "box.com/v/")
    if (-not $isDocumentLike) { continue }
    if ($seen.ContainsKey($url)) { continue }

    $seen[$url] = $true
    $docLinks.Add($url)
}

$results = New-Object System.Collections.Generic.List[object]
$downloadCount = 0
foreach ($url in $docLinks) {
    if ($downloadCount -ge $MaxDownloads) { break }

    $fileName = [System.IO.Path]::GetFileName(([System.Uri]$url).AbsolutePath)
    if ([string]::IsNullOrWhiteSpace($fileName)) {
        $fileName = "doc-{0}.bin" -f $downloadCount
    }
    if ($fileName.IndexOfAny([System.IO.Path]::GetInvalidFileNameChars()) -ge 0) {
        $fileName = $fileName -replace '[\\/:*?""<>|]', '_'
    }

    $localPath = Join-Path $downloadDir $fileName
    $status = "download_failed"
    $errorMessage = $null

    try {
        Invoke-WebRequest -Uri $url -Headers $headers -OutFile $localPath
        $status = "downloaded"
        $downloadCount += 1
    } catch {
        $errorMessage = $_.Exception.Message
    }

    $results.Add([pscustomobject]@{
        source = "ut_graduate_handbooks_box"
        ingested_at_utc = $ingestedAt
        source_url = $SourceUrl
        discovered_url = $url
        local_path = if ($status -eq "downloaded") { $localPath } else { $null }
        status = $status
        error = $errorMessage
    })
}

Save-Json (Join-Path $normalizedDir "documents.json") $results
Save-Json (Join-Path $OutDir "run_meta.json") ([pscustomobject]@{
    source = "ut_graduate_handbooks_box"
    source_url = $SourceUrl
    ingested_at_utc = $ingestedAt
    discovered_links = $docLinks.Count
    attempted_downloads = [Math]::Min($docLinks.Count, $MaxDownloads)
    successful_downloads = ($results | Where-Object { $_.status -eq "downloaded" }).Count
    out_dir = (Resolve-Path $OutDir).Path
})

Write-Host "Discovered links: $($docLinks.Count)"
Write-Host "Downloaded files: $(($results | Where-Object { $_.status -eq "downloaded" }).Count)"
