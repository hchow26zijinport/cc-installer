# speed_test.ps1 — Test and select the fastest mirror for each component

$script:SourcesFile = "$PSScriptRoot/sources.json"
$script:TimeoutSeconds = 5

function Get-Sources {
    param([string]$ComponentName)
    $sources = Get-Content $script:SourcesFile -Raw | ConvertFrom-Json
    return $sources.$ComponentName
}

function Test-MirrorSpeed {
    param([object]$Source, [string]$Url)
    try {
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $response = Invoke-WebRequest -Uri $Url -Method Head -TimeoutSec $script:TimeoutSeconds -UseBasicParsing -ErrorAction Stop
        $sw.Stop()
        $statusCode = $response.StatusCode
        if ($statusCode -ge 200 -and $statusCode -lt 400) {
            return @{ Success = $true; Latency = $sw.Elapsed.TotalSeconds; StatusCode = $statusCode }
        }
        return @{ Success = $false; Latency = $sw.Elapsed.TotalSeconds; StatusCode = $statusCode }
    } catch {
        return @{ Success = $false; Latency = $script:TimeoutSeconds; StatusCode = 0; Error = $_.Exception.Message }
    }
}

function Select-BestMirror {
    param([string]$ComponentName, [string]$Version = "")

    $sources = Get-Sources -ComponentName $ComponentName
    $candidates = @()

    foreach ($src in $sources) {
        $testUrl = $src.url
        if ($Version) {
            $testUrl = $testUrl.Replace("{version}", $Version)
        }
        if ($testUrl -match "registry\.(npmjs|npmmirror)\.com") {
            $testUrl = ($testUrl -split "/@anthropic")[0]
        }

        Write-Log "INFO" "speed_test" "Testing $($src.name): $testUrl"
        $result = Test-MirrorSpeed -Source $src -Url $testUrl

        if ($result.Success -and $result.StatusCode -ne 502 -and $result.StatusCode -ne 503) {
            $candidates += @{
                Name     = $src.name
                Url      = $src.url.Replace("{version}", $Version)
                Region   = $src.region
                Priority = $src.priority
                Latency  = $result.Latency
            }
            Write-Log "INFO" "speed_test" "$($src.name): $([math]::Round($result.Latency,2))s, status $($result.StatusCode)"
        } else {
            $reason = if ($result.StatusCode -eq 502) { "502 Bad Gateway" } elseif ($result.StatusCode -eq 503) { "503 Service Unavailable" } else { "unreachable" }
            Write-Log "WARN" "speed_test" "$($src.name): $reason, skipped"
        }
    }

    if ($candidates.Count -eq 0) {
        Write-Log "ERROR" "speed_test" "$($ComponentName): all sources exhausted"
        return $null
    }

    $best = $candidates | Sort-Object { if ($_.Region -eq "cn") { 0 } else { 1 } }, Priority, Latency | Select-Object -First 1
    Write-Log "OK" "speed_test" "$($ComponentName): selected $($best.Name) (latency=$([math]::Round($best.Latency,2))s)"
    return $best
}

function Test-OnlineAccess {
    $testUrls = @("https://gitee.com", "https://npmmirror.com", "https://mirrors.aliyun.com")
    foreach ($url in $testUrls) {
        try {
            Invoke-WebRequest -Uri $url -Method Head -TimeoutSec 3 -UseBasicParsing -ErrorAction Stop | Out-Null
            Write-Log "INFO" "speed_test" "Network: reachable (tested $url)"
            return $true
        } catch {}
    }
    Write-Log "WARN" "speed_test" "Network: all test URLs unreachable"
    return $false
}
