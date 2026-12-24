#Requires -Version 7
# Downloads the pinned mcREPL release into skill/ and packages the skill as dist/mcrepl.skill.
[CmdletBinding()]
param(
    [string] $Version = "0.4.11",
    # SHA-256 of that release's mcrepl.jar. Update it together with $Version.
    [string] $JarSha256 = "1ee55fcf135405477da1561d66392bb9e8581451a079d137a5acad0750c6841d"
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$skill = Join-Path $root "skill"
$dist = Join-Path $root "dist"
$package = Join-Path $dist "mcrepl.skill"
$base = "https://github.com/obus-globus/mcrepl/releases/download/v$Version"

function Get-ReleaseText([string] $Name) {
    # Release assets are served as application/octet-stream, so Content is a byte array.
    [Text.Encoding]::UTF8.GetString((Invoke-WebRequest "$base/$Name").Content)
}

if (Test-Path -LiteralPath $package) { Remove-Item -LiteralPath $package }
$jar = Join-Path $skill "mcrepl.jar"
Invoke-WebRequest "$base/mcrepl.jar" -OutFile $jar
$published = ((Get-ReleaseText "mcrepl.jar.sha256").Trim() -split "\s+")[0].ToLowerInvariant()
$actual = (Get-FileHash -LiteralPath $jar -Algorithm SHA256).Hash.ToLowerInvariant()
$expected = if ($JarSha256) { $JarSha256.ToLowerInvariant() } else { $published }
if ($actual -ne $expected -or $actual -ne $published) {
    Remove-Item -LiteralPath $jar
    throw "mcrepl.jar $Version has SHA-256 $actual; expected $expected (release lists $published)"
}

$licenses = Join-Path $skill "licenses"
if (Test-Path -LiteralPath $licenses) { Remove-Item -LiteralPath $licenses -Recurse }
New-Item -ItemType Directory $licenses | Out-Null
foreach ($name in "LICENSE.txt", "THIRD_PARTY_NOTICES.md", "ASM-LICENSE.txt", "jattach-LICENSE.txt") {
    Invoke-WebRequest "$base/$name" -OutFile (Join-Path $licenses $name)
}

# Only the skill's own files go into the package, so local build outputs stay out of it.
$files = @(
    Get-Item -LiteralPath (Join-Path $skill "SKILL.md"), $jar
    Get-ChildItem -LiteralPath (Join-Path $skill "references") -Filter "*.md" -File
    Get-ChildItem -LiteralPath (Join-Path $skill "examples") -Filter "*.java" -File
    Get-ChildItem -LiteralPath $licenses -File
)
New-Item -ItemType Directory -Force $dist | Out-Null
Add-Type -AssemblyName System.IO.Compression
$timestamp = [DateTimeOffset]::new(1980, 1, 1, 0, 0, 0, [TimeSpan]::Zero)
$zip = [System.IO.Compression.ZipFile]::Open($package, "Create")
try {
    foreach ($file in $files | Sort-Object FullName) {
        $relative = [System.IO.Path]::GetRelativePath($skill, $file.FullName).Replace("\", "/")
        $entry = $zip.CreateEntry("mcrepl/$relative", "Optimal")
        $entry.LastWriteTime = $timestamp
        $output = $entry.Open()
        $source = [System.IO.File]::OpenRead($file.FullName)
        try { $source.CopyTo($output) } finally { $source.Dispose(); $output.Dispose() }
    }
} finally {
    $zip.Dispose()
}
Write-Host "mcREPL $Version ($actual) packaged into $package"
