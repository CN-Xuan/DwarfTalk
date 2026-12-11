param()
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$source=Join-Path $root 'translations/zh-Hans/interface.toml'
$destination=Join-Path $root 'dfcn/rulesets/zh-Hans/dwarf_talk.toml'
$text=[IO.File]::ReadAllText($source)
if($text -match '(?m)^name = "(?:speech|generated_speech)"$'){throw 'Generated dialogue needs a separate language pack'}
[IO.File]::WriteAllText($destination,"# DwarfTalk optional DFCN interface resources; generated speech stays English.`nbase = `"dwarf_talk`"`n`n"+$text.TrimEnd()+"`n",[Text.UTF8Encoding]::new($false))
Write-Output 'Built interface-only DFCN resources. No authored dialogue bank packaged.'
