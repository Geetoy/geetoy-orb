param(
    [string]$Output = '',
    [switch]$Force
)
$ErrorActionPreference = 'Stop'
$base = 'ai-elf-0.2.1-ohos-signed-interconnect-control-r7.hap'
if ([string]::IsNullOrWhiteSpace($Output)) { $Output = Join-Path $PSScriptRoot $base }
$expected = '2864036c64263a629301ff8899b74bb1f5fbb34077ad5495ad40ebea07ce1727'
$parts = @(Get-ChildItem -LiteralPath $PSScriptRoot -Filter ($base + '.part*') -File | Sort-Object Name)
if ($parts.Count -eq 0) { throw 'No HAP parts found beside this script.' }
if ((Test-Path -LiteralPath $Output) -and (-not $Force)) { throw ('Output already exists. Pass -Force or choose another -Output: ' + $Output) }
$out = [IO.File]::Create($Output)
try {
    foreach ($part in $parts) {
        $input = [IO.File]::OpenRead($part.FullName)
        try { $input.CopyTo($out) } finally { $input.Dispose() }
    }
} finally { $out.Dispose() }
$actual = (Get-FileHash -LiteralPath $Output -Algorithm SHA256).Hash.ToLowerInvariant()
if ($actual -ne $expected) { Remove-Item -LiteralPath $Output -Force; throw ('SHA256 mismatch: ' + $actual) }
Write-Host ('Reassembled OK: ' + $Output) -ForegroundColor Green
Write-Host ('SHA256: ' + $actual)
