param(
    [string]$OutDir = ".\\data\\rate_my_professors",
    [int]$SchoolId = 1255,
    [string]$Query = "*",
    [int]$MaxPages = 20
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

$ingestedAt = [DateTime]::UtcNow.ToString("o")
$records = New-Object System.Collections.Generic.List[object]
$methodUsed = @()

$headers = @{
    "User-Agent" = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) CodexSkillIngest/1.0"
    "Accept" = "application/json, text/plain, */*"
}

# Method 0: Try PyPI package first (if Python is available).
try {
    $pythonCmd = Get-Command python -ErrorAction SilentlyContinue
    if ($null -eq $pythonCmd) { $pythonCmd = Get-Command py -ErrorAction SilentlyContinue }

    if ($null -ne $pythonCmd) {
        $tempPy = Join-Path $env:TEMP "rmp_pypi_probe.py"
        @"
import json
import os

sid = int(os.environ.get("RMP_SCHOOL_ID", "1255"))
q = os.environ.get("RMP_QUERY", "*")
records = []

try:
    from RateMyProfessor_Database_APIs.school import School
    school = School(sid)
    profs = school.get_professors(query=q)
    for p in profs:
        records.append({
            "professor_name": f"{getattr(p, 'first_name', '')} {getattr(p, 'last_name', '')}".strip(),
            "department": getattr(p, "department", None),
            "avg_rating": getattr(p, "avg_rating", None),
            "would_take_again_pct": getattr(p, "would_take_again_percent", None),
            "num_ratings": getattr(p, "num_ratings", None),
            "profile_url": getattr(p, "link", None)
        })
except Exception:
    pass

print(json.dumps({"records": records}))
"@ | Set-Content -Path $tempPy -Encoding UTF8

        $env:RMP_SCHOOL_ID = "$SchoolId"
        $env:RMP_QUERY = "$Query"
        $pyOutput = & $pythonCmd.Source $tempPy 2>$null
        if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($pyOutput)) {
            Set-Content -Path (Join-Path $rawDir "pypi-output.json") -Value $pyOutput -Encoding UTF8
            $parsed = $pyOutput | ConvertFrom-Json
            if ($parsed.records -and $parsed.records.Count -gt 0) {
                foreach ($r in $parsed.records) {
                    $records.Add([pscustomobject]@{
                        source = "ratemyprofessors"
                        ingested_at_utc = $ingestedAt
                        school_id = $SchoolId
                        professor_name = $r.professor_name
                        department = $r.department
                        avg_rating = $r.avg_rating
                        would_take_again_pct = $r.would_take_again_pct
                        num_ratings = $r.num_ratings
                        profile_url = $r.profile_url
                        method = "pypi"
                    })
                }
                $methodUsed += "pypi"
            } else {
                $methodUsed += "pypi_no_records"
            }
        } else {
            $methodUsed += "pypi_failed"
        }
    } else {
        $methodUsed += "pypi_skipped_no_python"
    }
} catch {
    $methodUsed += "pypi_failed"
}
# Method 1: GraphQL-style API access.
try {
    $graphqlQuery = @'
query NewSearchTeachersQuery(
  $query: TeacherSearchQuery!
  $first: Int
  $after: String
) {
  search: newSearch {
    teachers(query: $query, first: $first, after: $after) {
      didFallback
      edges {
        cursor
        node {
          id
          firstName
          lastName
          avgRating
          numRatings
          wouldTakeAgainPercent
          department
          school {
            id
            name
          }
        }
      }
      pageInfo {
        hasNextPage
        endCursor
      }
      resultCount
    }
  }
}
'@

    $after = $null
    for ($page = 1; $page -le $MaxPages; $page++) {
        $payload = @{
            operationName = "NewSearchTeachersQuery"
            query = $graphqlQuery
            variables = @{
                query = @{
                    text = $Query
                    schoolID = "$SchoolId"
                }
                first = 50
                after = $after
            }
        }

        $resp = Invoke-RestMethod -Method Post -Uri "https://www.ratemyprofessors.com/graphql" -Headers $headers -ContentType "application/json" -Body ($payload | ConvertTo-Json -Depth 20)
        Save-Json (Join-Path $rawDir ("graphql-page-{0}.json" -f $page)) $resp

        $edges = $resp.data.search.teachers.edges
        if ($null -eq $edges -or $edges.Count -eq 0) {
            break
        }

        foreach ($edge in $edges) {
            $n = $edge.node
            if ($null -eq $n) { continue }

            $records.Add([pscustomobject]@{
                source = "ratemyprofessors"
                ingested_at_utc = $ingestedAt
                school_id = $SchoolId
                professor_name = (("{0} {1}" -f $n.firstName, $n.lastName).Trim())
                department = $n.department
                avg_rating = $n.avgRating
                would_take_again_pct = $n.wouldTakeAgainPercent
                num_ratings = $n.numRatings
                profile_url = if ($n.id) { "https://www.ratemyprofessors.com/professor/{0}" -f $n.id } else { $null }
                method = "graphql"
            })
        }

        $methodUsed += "graphql"
        $hasNext = $resp.data.search.teachers.pageInfo.hasNextPage
        $after = $resp.data.search.teachers.pageInfo.endCursor
        if (-not $hasNext -or [string]::IsNullOrWhiteSpace($after)) {
            break
        }
    }
} catch {
    $methodUsed += "graphql_failed"
}

# Method 2: Scrape embedded Next.js JSON from the search page.
if ($records.Count -eq 0) {
    try {
        $searchUrl = "https://www.ratemyprofessors.com/search/professors/{0}?q={1}" -f $SchoolId, [uri]::EscapeDataString($Query)
        $resp = Invoke-WebRequest -Uri $searchUrl -Headers $headers
        $html = $resp.Content
        Set-Content -Path (Join-Path $rawDir "search-page.html") -Value $html -Encoding UTF8

        $nextDataMatch = [regex]::Match($html, '<script id="__NEXT_DATA__" type="application/json">(?<json>.*?)</script>', [System.Text.RegularExpressions.RegexOptions]::Singleline)
        if ($nextDataMatch.Success) {
            $nextData = $nextDataMatch.Groups["json"].Value | ConvertFrom-Json
            Save-Json (Join-Path $rawDir "next-data.json") $nextData

            $allText = $nextData | ConvertTo-Json -Depth 50
            $idMatches = [regex]::Matches($allText, '"id"\s*:\s*"?(?<id>[0-9]{2,})"?')
            $nameMatches = [regex]::Matches($allText, '"firstName"\s*:\s*"(?<first>[^"]+)"\s*,\s*"lastName"\s*:\s*"(?<last>[^"]+)"')

            $count = [Math]::Min($idMatches.Count, $nameMatches.Count)
            for ($i = 0; $i -lt $count; $i++) {
                $id = $idMatches[$i].Groups["id"].Value
                $first = $nameMatches[$i].Groups["first"].Value
                $last = $nameMatches[$i].Groups["last"].Value
                $records.Add([pscustomobject]@{
                    source = "ratemyprofessors"
                    ingested_at_utc = $ingestedAt
                    school_id = $SchoolId
                    professor_name = (("{0} {1}" -f $first, $last).Trim())
                    department = $null
                    avg_rating = $null
                    would_take_again_pct = $null
                    num_ratings = $null
                    profile_url = "https://www.ratemyprofessors.com/professor/{0}" -f $id
                    method = "next_data"
                })
            }
        }

        if ($records.Count -gt 0) {
            $methodUsed += "next_data"
        }
    } catch {
        $methodUsed += "next_data_failed"
    }
}

# Method 3: Parse visible professor links and card text from HTML.
if ($records.Count -eq 0) {
    try {
        $searchUrl = "https://www.ratemyprofessors.com/search/professors/{0}?q={1}" -f $SchoolId, [uri]::EscapeDataString($Query)
        $resp = Invoke-WebRequest -Uri $searchUrl -Headers $headers
        $html = $resp.Content
        Set-Content -Path (Join-Path $rawDir "search-page-fallback.html") -Value $html -Encoding UTF8

        $linkMatches = [regex]::Matches($html, 'href="(?<url>/professor/[0-9]+)"')
        $seen = @{}
        foreach ($m in $linkMatches) {
            $url = $m.Groups["url"].Value
            if ($seen.ContainsKey($url)) { continue }
            $seen[$url] = $true
            $records.Add([pscustomobject]@{
                source = "ratemyprofessors"
                ingested_at_utc = $ingestedAt
                school_id = $SchoolId
                professor_name = $null
                department = $null
                avg_rating = $null
                would_take_again_pct = $null
                num_ratings = $null
                profile_url = "https://www.ratemyprofessors.com{0}" -f $url
                method = "html_links"
            })
        }

        if ($records.Count -gt 0) {
            $methodUsed += "html_links"
        }
    } catch {
        $methodUsed += "html_links_failed"
    }
}

# De-duplicate by profile URL.
$unique = @{}
$final = New-Object System.Collections.Generic.List[object]
foreach ($r in $records) {
    $key = if ($r.profile_url) { $r.profile_url } else { "{0}|{1}" -f $r.professor_name, $r.method }
    if (-not $unique.ContainsKey($key)) {
        $unique[$key] = $true
        $final.Add($r)
    }
}

Save-Json (Join-Path $normalizedDir "professors.json") $final
Save-Json (Join-Path $OutDir "run_meta.json") ([pscustomobject]@{
    source = "ratemyprofessors"
    source_url = "https://www.ratemyprofessors.com/search/professors/$SchoolId?q=$([uri]::EscapeDataString($Query))"
    ingested_at_utc = $ingestedAt
    methods_attempted = $methodUsed
    records_written = $final.Count
    out_dir = (Resolve-Path $OutDir).Path
})

Write-Host "Wrote $($final.Count) normalized records to $normalizedDir"



