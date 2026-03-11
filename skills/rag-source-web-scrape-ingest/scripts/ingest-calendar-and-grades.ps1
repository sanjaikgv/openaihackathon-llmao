param(
    [string]$OutDir = ".\\data\\web_sources",
    [string]$CalendarUrl = "https://registrar.utexas.edu/calendars/25-26",
    [string]$GradesUrl = "https://reports.utexas.edu/spotlight-data/ut-course-grade-distributions"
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

function Strip-Tags([string]$HtmlText) {
    if ([string]::IsNullOrWhiteSpace($HtmlText)) { return "" }
    $withoutTags = [regex]::Replace($HtmlText, "<[^>]+>", " ")
    $decoded = [System.Net.WebUtility]::HtmlDecode($withoutTags)
    return [regex]::Replace($decoded, "\\s+", " ").Trim()
}

$rawDir = Join-Path $OutDir "raw"
$normalizedDir = Join-Path $OutDir "normalized"
Ensure-Dir $OutDir
Ensure-Dir $rawDir
Ensure-Dir $normalizedDir

$headers = @{
    "User-Agent" = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) CodexSkillIngest/1.0"
}
$ingestedAt = [DateTime]::UtcNow.ToString("o")

# Calendar capture and parse.
$calendarResp = Invoke-WebRequest -Uri $CalendarUrl -Headers $headers
$calendarHtml = $calendarResp.Content
Set-Content -Path (Join-Path $rawDir "calendar.html") -Value $calendarHtml -Encoding UTF8

$calendarRows = New-Object System.Collections.Generic.List[object]
$trMatches = [regex]::Matches($calendarHtml, "<tr[^>]*>(?<row>.*?)</tr>", [System.Text.RegularExpressions.RegexOptions]::Singleline)
foreach ($tr in $trMatches) {
    $tdMatches = [regex]::Matches($tr.Groups["row"].Value, "<t[dh][^>]*>(?<cell>.*?)</t[dh]>", [System.Text.RegularExpressions.RegexOptions]::Singleline)
    if ($tdMatches.Count -lt 2) { continue }

    $dateText = Strip-Tags($tdMatches[0].Groups["cell"].Value)
    $eventText = Strip-Tags($tdMatches[1].Groups["cell"].Value)
    if ([string]::IsNullOrWhiteSpace($dateText) -or [string]::IsNullOrWhiteSpace($eventText)) { continue }

    $calendarRows.Add([pscustomobject]@{
        source = "ut_calendar"
        ingested_at_utc = $ingestedAt
        date_text = $dateText
        event_text = $eventText
        source_url = $CalendarUrl
    })
}

# Grade page capture and parse links.
$gradesResp = Invoke-WebRequest -Uri $GradesUrl -Headers $headers
$gradesHtml = $gradesResp.Content
Set-Content -Path (Join-Path $rawDir "grade-distributions.html") -Value $gradesHtml -Encoding UTF8

$linkRows = New-Object System.Collections.Generic.List[object]
$linkMatches = [regex]::Matches($gradesHtml, 'href="(?<url>[^"]+)"')
$seen = @{}
foreach ($m in $linkMatches) {
    $url = $m.Groups["url"].Value
    if ([string]::IsNullOrWhiteSpace($url)) { continue }

    if ($url.StartsWith("/")) {
        $base = [System.Uri]$GradesUrl
        $url = [System.Uri]::new($base, $url).AbsoluteUri
    }

    if ($seen.ContainsKey($url)) { continue }
    $seen[$url] = $true

    $fileType = "other"
    if ($url -match "\\.csv($|\\?)") { $fileType = "csv" }
    elseif ($url -match "\\.xlsx?($|\\?)") { $fileType = "excel" }
    elseif ($url -match "\\.pdf($|\\?)") { $fileType = "pdf" }
    elseif ($url -match "json") { $fileType = "json_like" }

    $linkRows.Add([pscustomobject]@{
        source = "ut_grade_distributions"
        ingested_at_utc = $ingestedAt
        source_url = $GradesUrl
        discovered_url = $url
        file_type = $fileType
    })
}

Save-Json (Join-Path $normalizedDir "calendar_records.json") $calendarRows
Save-Json (Join-Path $normalizedDir "grade_distribution_links.json") $linkRows
Save-Json (Join-Path $OutDir "run_meta.json") ([pscustomobject]@{
    ingested_at_utc = $ingestedAt
    calendar_url = $CalendarUrl
    grades_url = $GradesUrl
    calendar_rows = $calendarRows.Count
    grade_links = $linkRows.Count
    out_dir = (Resolve-Path $OutDir).Path
})

Write-Host "Calendar rows: $($calendarRows.Count)"
Write-Host "Grade links: $($linkRows.Count)"
