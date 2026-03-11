param(
    [string]$OutDir = ".\\data\\syllabi",
    [string]$BaseUrl = "https://utdirect.utexas.edu/apps/student/coursedocs/nlogon/",
    [int]$Year = 2025,
    [int]$Semester = 2,
    [string]$Department = "",
    [string]$CourseNumber = "",
    [string]$CourseTitle = "",
    [string]$Unique = "",
    [string]$InstructorFirst = "",
    [string]$InstructorLast = "",
    [string]$CourseType = "In Residence"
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

$query = @{
    year = $Year
    semester = $Semester
    department = $Department
    course_number = $CourseNumber
    course_title = $CourseTitle
    unique = $Unique
    instructor_first = $InstructorFirst
    instructor_last = $InstructorLast
    course_type = $CourseType
    search = "Search"
}

$qsParts = @()
foreach ($k in $query.Keys) {
    $qsParts += ("{0}={1}" -f [uri]::EscapeDataString([string]$k), [uri]::EscapeDataString([string]$query[$k]))
}
$finalUrl = "{0}?{1}" -f $BaseUrl.TrimEnd('/'), ($qsParts -join "&")

$headers = @{
    "User-Agent" = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) CodexSkillIngest/1.0"
}
$ingestedAt = [DateTime]::UtcNow.ToString("o")

$resp = Invoke-WebRequest -Uri $finalUrl -Headers $headers
$html = $resp.Content
Set-Content -Path (Join-Path $rawDir "syllabi-results.html") -Value $html -Encoding UTF8

$records = New-Object System.Collections.Generic.List[object]
$trMatches = [regex]::Matches($html, "<tr[^>]*>(?<row>.*?)</tr>", [System.Text.RegularExpressions.RegexOptions]::Singleline)
foreach ($tr in $trMatches) {
    $tdMatches = [regex]::Matches($tr.Groups["row"].Value, "<t[dh][^>]*>(?<cell>.*?)</t[dh]>", [System.Text.RegularExpressions.RegexOptions]::Singleline)
    if ($tdMatches.Count -lt 3) { continue }

    $cells = @()
    foreach ($td in $tdMatches) {
        $cells += Strip-Tags($td.Groups["cell"].Value)
    }

    if ($cells -join " " -match "Search|Syllabus|Course") {
        $records.Add([pscustomobject]@{
            source = "utdirect_syllabi"
            ingested_at_utc = $ingestedAt
            source_url = $finalUrl
            cells = $cells
        })
    }
}

Save-Json (Join-Path $normalizedDir "records.json") $records
Save-Json (Join-Path $OutDir "run_meta.json") ([pscustomobject]@{
    source = "utdirect_syllabi"
    source_url = $finalUrl
    ingested_at_utc = $ingestedAt
    query = $query
    records_written = $records.Count
    out_dir = (Resolve-Path $OutDir).Path
})

Write-Host "Syllabi parsed rows: $($records.Count)"
