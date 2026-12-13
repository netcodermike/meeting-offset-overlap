param([Parameter(Mandatory=$true, Position=0)][string] $InputPath)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
function Read-Minute($value, [string] $Label, [int] $Min, [int] $Max) {
    if (($value -isnot [long] -and $value -isnot [double]) -or
        ![double]::IsFinite($value) -or $value -ne [Math]::Truncate($value) -or $value -lt $Min -or $value -gt $Max) {
        throw "$Label must be a whole number from $Min to $Max"
    }
    [int] $value
}
function Invoke-Analysis($data) {
    $participants = $data['participants']
    if ($participants -isnot [array] -or $participants.Count -eq 0) { throw 'Enter at least one participant' }
    $windows = @(foreach ($person in $participants) {
        if ($person -isnot [array] -or $person.Count -ne 4 -or $person[0] -isnot [string] -or [string]::IsNullOrWhiteSpace($person[0])) {
            throw 'Name, offset, start and end are required'
        }
        $offset = Read-Minute $person[1] 'UTC offset' -720 840
        $open = Read-Minute $person[2] 'Local start' 0 1439
        $close = Read-Minute $person[3] 'Local end' ($open + 1) 1440
        @{ name = $person[0]; offset = $offset; start = $open - $offset; end = $close - $offset }
    })
    $start = ($windows | ForEach-Object { $_.start } | Measure-Object -Maximum).Maximum
    $end = ($windows | ForEach-Object { $_.end } | Measure-Object -Minimum).Minimum
    if ($start -ge $end) { return @{ overlap = $null; minutes = 0; local_overlap = @() } }
    $local = @(foreach ($window in $windows) {
        @{ name = $window.name; start = $start + $window.offset; end = $end + $window.offset }
    })
    @{ overlap = @($start, $end); minutes = $end - $start; local_overlap = $local }
}

try {
    $payload = Get-Content -LiteralPath $InputPath -Raw | ConvertFrom-Json -AsHashtable
    if ($payload -isnot [System.Collections.IDictionary]) { throw 'Input must be a JSON object' }
    Invoke-Analysis $payload | ConvertTo-Json -Depth 30 -Compress
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 2
}
