#Requires -Version 7
# Downloads the pinned mcREPL release into skill/ and packages the skill as dist/mcrepl.skill.
[CmdletBinding()]
param(
    [string] $Version = '0.4.10',
    # SHA-256 of that release's mcrepl.jar. Update it together with $Version.
    [string] $JarSha256 = ''
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$skill = Join-Path $root 'skill'
$base = "https://github.com/obus-globus/mcrepl/releases/download/v$Version"

$licenses = Join-Path $skill 'licenses'
New-Item -ItemType Directory -Force $licenses | Out-Null
$jar = Join-Path $skill 'mcrepl.jar'
Invoke-WebRequest "$base/mcrepl.jar" -OutFile $jar
$published = ((Invoke-WebRequest "$base/mcrepl.jar.sha256").Content -split '\s+')[0]
$actual = (Get-FileHash -LiteralPath $jar -Algorithm SHA256).Hash.ToLowerInvariant()
$expected = if ($JarSha256) { $JarSha256.ToLowerInvariant() } else { $published.ToLowerInvariant() }
if ($actual -ne $expected -or $actual -ne $published.ToLowerInvariant()) {
    Remove-Item -LiteralPath $jar
    throw "mcrepl.jar $Version has SHA-256 $actual; expected $expected (release lists $published)"
}
foreach ($name in 'LICENSE.txt', 'THIRD_PARTY_NOTICES.md', 'ASM-LICENSE.txt', 'jattach-LICENSE.txt') {
    Invoke-WebRequest "$base/$name" -OutFile (Join-Path $licenses $name)
}

$dist = Join-Path $root 'dist'
New-Item -ItemType Directory -Force $dist | Out-Null
$package = Join-Path $dist 'mcrepl.skill'
if (Test-Path -LiteralPath $package) { Remove-Item -LiteralPath $package }
Add-Type -AssemblyName System.IO.Compression
$zip = [System.IO.Compression.ZipFile]::Open($package, 'Create')
try {
    foreach ($file in Get-ChildItem -LiteralPath $skill -File -Recurse) {
        $relative = [System.IO.Path]::GetRelativePath($skill, $file.FullName).Replace('\', '/')
        [void] [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
            $zip, $file.FullName, "mcrepl/$relative", 'Optimal')
    }
} finally {
    $zip.Dispose()
}
Write-Host "mcREPL $Version ($actual) packaged into $package"
