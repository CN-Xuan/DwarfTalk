param(
    [string]$PreviewPath,
    [string]$OutputRoot,
    [switch]$Force
)
$ErrorActionPreference='Stop'
$projectRoot=[IO.Path]::GetFullPath((Split-Path $PSScriptRoot -Parent)).TrimEnd('\','/')
$distRoot=Join-Path $projectRoot 'dist'
$fixtureRoot=Join-Path $projectRoot 'tests\fixtures'
if(-not $OutputRoot) { $OutputRoot=$distRoot }
$OutputRoot=[IO.Path]::GetFullPath($OutputRoot).TrimEnd('\','/')
if(-not $OutputRoot.Equals($distRoot,[StringComparison]::OrdinalIgnoreCase) -and
   -not $OutputRoot.StartsWith($fixtureRoot+'\',[StringComparison]::OrdinalIgnoreCase)) {
    throw 'OutputRoot must be the project dist directory or a directory under tests/fixtures.'
}
function Assert-NoReparse([string]$Path) {
    $cursor=[IO.Path]::GetFullPath($Path)
    while($cursor -and $cursor.StartsWith($projectRoot,[StringComparison]::OrdinalIgnoreCase)) {
        if(Test-Path -LiteralPath $cursor) {
            $item=Get-Item -LiteralPath $cursor -Force
            if($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Reparse point is not allowed: $cursor" }
        }
        $cursor=Split-Path $cursor -Parent
    }
}
function Assert-OutputPath([string]$Path) {
    $full=[IO.Path]::GetFullPath($Path)
    if(-not $full.StartsWith($OutputRoot+'\',[StringComparison]::OrdinalIgnoreCase)) { throw "Output escaped the bounded directory: $full" }
    Assert-NoReparse $full
    $full
}
function Write-Utf8([string]$Path,[string]$Value) {
    [IO.File]::WriteAllText($Path,$Value,[Text.UTF8Encoding]::new($false))
}
function Assert-Ascii([string]$Path) {
    foreach($byte in [IO.File]::ReadAllBytes($Path)) {
        if($byte -gt 127) { throw "Runtime Lua must use native ASCII: $Path" }
    }
}
function Safe-Token([string]$Name,[string]$Value) {
    if([string]::IsNullOrWhiteSpace($Value) -or $Value -match '[\[\]\r\n]') { throw "Invalid info token: $Name" }
    '['+$Name+':'+$Value+']'
}
Assert-NoReparse $OutputRoot
$metadataPath=Join-Path $projectRoot 'newrelease.json'
$release=[IO.File]::ReadAllText($metadataPath) | ConvertFrom-Json
if($release.id -ne 'dwarf_talk' -or $release.version -notmatch '^\d+\.\d+\.\d+(?:-[0-9A-Za-z]+(?:[.-][0-9A-Za-z]+)*)?$' -or
   [long]$release.numeric_version -lt 1 -or [long]$release.numeric_version -gt [int]::MaxValue -or
   $release.author -ne ([char]0x591c).ToString()+([char]0x8475).ToString() -or $release.license -ne 'MIT') {
    throw 'Unexpected release identity, version, author, or license.'
}
if(-not $PreviewPath) { $PreviewPath=Join-Path $projectRoot 'release-assets\preview.png' }
if([long]([regex]::Match([IO.File]::ReadAllText((Join-Path $projectRoot 'dfcn-extension.toml')),
        '(?m)^version\s*=\s*([0-9]+)\s*$').Groups[1].Value) -ne [long]$release.numeric_version) {
    throw 'DFCN extension version must match the release numeric version.'
}
$PreviewPath=[IO.Path]::GetFullPath($PreviewPath)
if(-not(Test-Path -LiteralPath $PreviewPath -PathType Leaf)) { throw 'Release preview missing. Supply -PreviewPath or create release-assets/preview.png.' }
$png=[IO.File]::ReadAllBytes($PreviewPath)
$signature=@(137,80,78,71,13,10,26,10)
if($png.Length -lt 33) { throw 'Preview must be a PNG image.' }
for($i=0;$i -lt 8;$i++) { if($png[$i] -ne $signature[$i]) { throw 'Preview must be a PNG image.' } }

$folderName='dwarf-talk-'+$release.version
$packagePath=Assert-OutputPath (Join-Path $OutputRoot $folderName)
$zipPath=Assert-OutputPath (Join-Path $OutputRoot ('DwarfTalk-'+$release.version+'-workshop.zip'))
$reportPath=Assert-OutputPath (Join-Path $OutputRoot ('release-report-'+$release.version+'.json'))
foreach($existing in @($packagePath,$zipPath,$reportPath)) {
    if((Test-Path -LiteralPath $existing) -and -not $Force) { throw "Output already exists; use -Force deliberately: $existing" }
}
if(Test-Path -LiteralPath $reportPath -PathType Leaf) {
    $previousReport=[IO.File]::ReadAllText($reportPath) | ConvertFrom-Json
    if($previousReport.steam_published) { throw 'Refusing to overwrite a published release report, even with -Force.' }
}
if(Test-Path -LiteralPath $packagePath) {
    if(-not(Test-Path -LiteralPath $packagePath -PathType Container)) { throw 'Package destination is not a directory.' }
    foreach($item in Get-ChildItem -LiteralPath $packagePath -Recurse -Force) {
        if($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Existing package has a reparse point: $($item.FullName)" }
    }
    $oldInfoPath=Join-Path $packagePath 'info.txt'
    if(-not(Test-Path -LiteralPath $oldInfoPath -PathType Leaf)) { throw 'Refusing to replace a directory without DwarfTalk metadata.' }
    $oldInfo=[IO.File]::ReadAllText($oldInfoPath)
    if($oldInfo -match '\[STEAM_FILE_ID\s*:') { throw 'Refusing to overwrite a published package containing STEAM_FILE_ID, even with -Force.' }
    if($oldInfo -notmatch '(?m)^\[ID:dwarf_talk\]\r?$') { throw 'Refusing to replace a directory for another mod.' }
}

# This explicit source/destination list is the complete distributable payload.
$payload=@(
    @{source='scripts/dwarf-talk.lua';target='scripts_modinstalled/dwarf-talk.lua'},
    @{source='scripts/dwarf-talk-launcher.lua';target='scripts_modinstalled/dwarf-talk-launcher.lua'},
    @{source='scripts/internal/dwarf-talk/anvilweave.lua';target='scripts_modinstalled/internal/dwarf-talk/anvilweave.lua'},
    @{source='scripts/internal/dwarf-talk/bubble-translation.lua';target='scripts_modinstalled/internal/dwarf-talk/bubble-translation.lua'},
    @{source='scripts/internal/dwarf-talk/core.lua';target='scripts_modinstalled/internal/dwarf-talk/core.lua'},
    @{source='scripts/internal/dwarf-talk/social.lua';target='scripts_modinstalled/internal/dwarf-talk/social.lua'},
    @{source='scripts/internal/dwarf-talk/preferences.lua';target='scripts_modinstalled/internal/dwarf-talk/preferences.lua'},
    @{source='scripts/internal/dwarf-talk/identity.lua';target='scripts_modinstalled/internal/dwarf-talk/identity.lua'},
    @{source='scripts/internal/dwarf-talk/semantics.lua';target='scripts_modinstalled/internal/dwarf-talk/semantics.lua'},
    @{source='scripts/internal/dwarf-talk/procedural.lua';target='scripts_modinstalled/internal/dwarf-talk/procedural.lua'},
    @{source='scripts/internal/dwarf-talk/player-talk.lua';target='scripts_modinstalled/internal/dwarf-talk/player-talk.lua'},
    @{source='scripts/internal/dwarf-talk/player-ai.lua';target='scripts_modinstalled/internal/dwarf-talk/player-ai.lua'},
    @{source='scripts/internal/dwarf-talk/player-orders.lua';target='scripts_modinstalled/internal/dwarf-talk/player-orders.lua'},
    @{source='scripts/internal/dwarf-talk/order-mood.lua';target='scripts_modinstalled/internal/dwarf-talk/order-mood.lua'},
    @{source='scripts/internal/dwarf-talk/order-labor.lua';target='scripts_modinstalled/internal/dwarf-talk/order-labor.lua'},
    @{source='scripts/internal/dwarf-talk/order-woodcutting.lua';target='scripts_modinstalled/internal/dwarf-talk/order-woodcutting.lua'},
    @{source='scripts/internal/dwarf-talk/instruction.lua';target='scripts_modinstalled/internal/dwarf-talk/instruction.lua'},
    @{source='scripts/internal/dwarf-talk/needs.lua';target='scripts_modinstalled/internal/dwarf-talk/needs.lua'},
    @{source='scripts/internal/dwarf-talk/news.lua';target='scripts_modinstalled/internal/dwarf-talk/news.lua'},
    @{source='scripts/internal/dwarf-talk/projects.lua';target='scripts_modinstalled/internal/dwarf-talk/projects.lua'},
    @{source='scripts/internal/dwarf-talk/presentation.lua';target='scripts_modinstalled/internal/dwarf-talk/presentation.lua'},
    @{source='scripts/internal/dwarf-talk/localization.lua';target='scripts_modinstalled/internal/dwarf-talk/localization.lua'},
    @{source='scripts/internal/dwarf-talk/journal.lua';target='scripts_modinstalled/internal/dwarf-talk/journal.lua'},
    @{source='scripts/internal/dwarf-talk/store.lua';target='scripts_modinstalled/internal/dwarf-talk/store.lua'},
    @{source='scripts/internal/dwarf-talk/async-history.lua';target='scripts_modinstalled/internal/dwarf-talk/async-history.lua'},
    @{source='native/build/history-budget-coop.dll';target='scripts_modinstalled/internal/dwarf-talk/history-budget.dll'},
    @{source='scripts/internal/dwarf-talk/inbox.lua';target='scripts_modinstalled/internal/dwarf-talk/inbox.lua'},
    @{source='scripts/internal/dwarf-talk/people.lua';target='scripts_modinstalled/internal/dwarf-talk/people.lua'},
    @{source='scripts/internal/dwarf-talk/contacts.lua';target='scripts_modinstalled/internal/dwarf-talk/contacts.lua'},
    @{source='scripts/internal/dwarf-talk/diagnostics.lua';target='scripts_modinstalled/internal/dwarf-talk/diagnostics.lua'},
    @{source='scripts/internal/dwarf-talk/compatibility.lua';target='scripts_modinstalled/internal/dwarf-talk/compatibility.lua'},
    @{source='scripts/internal/dwarf-talk/package.lua';target='scripts_modinstalled/internal/dwarf-talk/package.lua'},
    @{source='assets/dwarf-talk-launcher-v2.png';target='scripts_modinstalled/internal/dwarf-talk/assets/dwarf-talk-launcher-v2.png'},
    @{source='dfcn-extension.toml';target='dfcn-extension.toml'},
    @{source='dfcn/translations.tsv';target='dfcn/translations.tsv'},
    @{source='dfcn/rulesets/zh-Hans/dwarf_talk.toml';target='dfcn/rulesets/zh-Hans/dwarf_talk.toml'},
    @{source='release-docs/README.en.md';target='README.md'},
    @{source='release-docs/CHANGELOG.md';target='CHANGELOG.md'},
    @{source='release-docs/KNOWN-ISSUES.md';target='KNOWN-ISSUES.md'},
    @{source='release-docs/FEEDBACK.md';target='FEEDBACK.md'},
    @{source='COPYRIGHT.txt';target='COPYRIGHT.txt'}
)
foreach($entry in $payload) {
    $sourcePath=Join-Path $projectRoot $entry.source
    Assert-NoReparse $sourcePath
    if(-not(Test-Path -LiteralPath $sourcePath -PathType Leaf)) { throw "Required release source missing: $($entry.source)" }
    if($entry.target.EndsWith('.lua')) { Assert-Ascii $sourcePath }
}
$info=@(
    (Safe-Token 'ID' $release.id),
    (Safe-Token 'NUMERIC_VERSION' ([string]$release.numeric_version)),
    (Safe-Token 'DISPLAYED_VERSION' $release.version),
    (Safe-Token 'AUTHOR' $release.author),
    (Safe-Token 'NAME' $release.name),
    (Safe-Token 'DESCRIPTION' $release.description),
    (Safe-Token 'STEAM_TITLE' $release.name),
    (Safe-Token 'STEAM_DESCRIPTION' $release.steam_description)
)
foreach($tag in $release.steam_tags) { $info+=(Safe-Token 'STEAM_TAG' $tag) }
$info+=(Safe-Token 'STEAM_CHANGELOG' $release.steam_changelog)
$info=($info -join "`n")+"`n"
$copyright=[IO.File]::ReadAllText((Join-Path $projectRoot 'COPYRIGHT.txt'))
if($copyright -notmatch '(?m)^MIT License\r?$' -or $copyright -notmatch [regex]::Escape($release.author)) {
    throw 'Copyright notice must include the MIT License and identify the author.'
}
$stagePath=Assert-OutputPath (Join-Path $OutputRoot ('.'+$folderName+'.stage-'+[Guid]::NewGuid().ToString('N')))
$stageZip=Assert-OutputPath (Join-Path $OutputRoot ('.'+$folderName+'.'+[Guid]::NewGuid().ToString('N')+'.zip.tmp'))
$stageReport=Assert-OutputPath (Join-Path $OutputRoot ('.release-report.'+[Guid]::NewGuid().ToString('N')+'.json.tmp'))
[void][IO.Directory]::CreateDirectory($OutputRoot)
try {
    [void][IO.Directory]::CreateDirectory($stagePath)
    foreach($entry in $payload) {
        $destination=Join-Path $stagePath $entry.target
        [void][IO.Directory]::CreateDirectory((Split-Path $destination -Parent))
        [IO.File]::Copy((Join-Path $projectRoot $entry.source),$destination,$false)
    }
    Write-Utf8 (Join-Path $stagePath 'info.txt') $info
    [IO.File]::Copy($PreviewPath,(Join-Path $stagePath 'preview.png'),$false)
    $expected=@($payload.target)+@('info.txt','preview.png') | Sort-Object
    $actual=@(Get-ChildItem -LiteralPath $stagePath -Recurse -File -Force | ForEach-Object { $_.FullName.Substring($stagePath.Length+1).Replace('\','/') } | Sort-Object)
    if(@(Compare-Object $expected $actual).Count -ne 0) { throw 'Release payload differs from the allowlist.' }
    $inventory=@(foreach($relative in $actual) {
        $file=Join-Path $stagePath $relative
        [ordered]@{path=$relative;bytes=(Get-Item -LiteralPath $file).Length;sha256=(Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant()}
    })
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $stream=[IO.File]::Open($stageZip,[IO.FileMode]::CreateNew)
    $archive=[IO.Compression.ZipArchive]::new($stream,[IO.Compression.ZipArchiveMode]::Create,$false)
    try {
        foreach($relative in $actual) {
            $zipEntry=$archive.CreateEntry($relative,[IO.Compression.CompressionLevel]::Optimal)
            $zipEntry.LastWriteTime=[DateTimeOffset]::new(2000,1,1,0,0,0,[TimeSpan]::Zero)
            $input=[IO.File]::OpenRead((Join-Path $stagePath $relative))
            $output=$zipEntry.Open()
            try { $input.CopyTo($output) } finally { $input.Dispose();$output.Dispose() }
        }
    } finally { $archive.Dispose();$stream.Dispose() }
    $report=[ordered]@{version=$release.version;id=$release.id;author=$release.author;license=$release.license;
        target=$release.target;file_count=$inventory.Count;files=$inventory;package_directory=$folderName;
        archive=[ordered]@{name=[IO.Path]::GetFileName($zipPath);bytes=(Get-Item -LiteralPath $stageZip).Length;sha256=(Get-FileHash -LiteralPath $stageZip -Algorithm SHA256).Hash.ToLowerInvariant()};
        steam_published=$false;native_runtime_ascii=$true}
    Write-Utf8 $stageReport ($report | ConvertTo-Json -Depth 8)
    # Mutations are limited to these verified output paths after staging succeeds.
    foreach($existing in @($packagePath,$zipPath,$reportPath)) {
        [void](Assert-OutputPath $existing)
        if(Test-Path -LiteralPath $existing) { Remove-Item -LiteralPath $existing -Recurse -Force }
    }
    Move-Item -LiteralPath $stagePath -Destination $packagePath
    Move-Item -LiteralPath $stageZip -Destination $zipPath
    Move-Item -LiteralPath $stageReport -Destination $reportPath
    Write-Output "Built $($expected.Count) allowlisted files: $packagePath"
    Write-Output "Archive: $zipPath"
    Write-Output "Hashes: $reportPath"
} finally {
    foreach($temporary in @($stagePath,$stageZip,$stageReport)) {
        [void](Assert-OutputPath $temporary)
        if(Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary -Recurse -Force }
    }
}
