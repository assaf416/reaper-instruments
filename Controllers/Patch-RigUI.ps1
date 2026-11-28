# Patch-RigUI.ps1 - gives a local copy of a Tukan "Station S2" rig (Guitar or Bass) the dark panel window of the other instruments.
# Called by Install-GuitarRig.ps1 / Install-BassRig.ps1 after Patch-Rig.ps1 (the window uses the rig-preset code that patch adds).
# It copies RigUI.jsfx-inc next to the plugin and replaces the plugin's own @gfx section (the window) with a call to it. The sound engine,
# the sliders and everything else stay as they are. Only the LOCAL copy is edited (the plugin is not part of this repository).
# Safe to run again: it does nothing when the window is already replaced.
param([Parameter(Mandatory)][string]$File, [ValidateSet('guitar','bass')][string]$Kind = 'guitar')
if (-not (Test-Path $File)) { throw "not found: $File" }
$raw = [IO.File]::ReadAllText($File)
if ($raw -match 'RI-RIGUI-PATCH') { Write-Host "window already replaced: $File"; return }
if ($raw -notmatch 'RI-CONTROLLER-PATCH') { throw 'run Patch-Rig.ps1 first (the window uses its rig presets)' }
$nl = if ($raw -match "`r`n") { "`r`n" } else { "`n" }
$m = [regex]::Match($raw, '(?m)^@gfx\b.*$')
if (-not $m.Success) { throw 'no @gfx section found - unexpected plugin layout' }
if ($raw.IndexOf("`n@", $m.Index + $m.Length) -ge 0 -and ([regex]::Matches($raw.Substring($m.Index + $m.Length), '(?m)^@[a-z]')).Count -gt 0) { throw 'sections after @gfx - unexpected plugin layout' }
Copy-Item (Join-Path $PSScriptRoot 'RigUI.jsfx-inc') (Join-Path (Split-Path $File) 'RigUI.jsfx-inc') -Force
$k = if ($Kind -eq 'bass') { 1 } else { 0 }
$stub = "@gfx 1000 640$nl// RI-RIGUI-PATCH (Reaper Instruments): the window is drawn by RigUI.jsfx-inc$($nl)rig_kind = $k;$($nl)rigui();$($nl)rg_pstep != 0 ? ( ri_prog = (ri_prog + rg_pstep + ri_npre) % ri_npre; ri_apply(ri_prog); caller = 1; rg_pstep = 0; );$nl"
$raw = $raw.Substring(0, $m.Index) + $stub
$imp = [regex]::Matches($raw, '(?m)^import .*$') | Select-Object -Last 1
$raw = $raw.Insert($imp.Index + $imp.Length, "$($nl)import RigUI.jsfx-inc")
[IO.File]::WriteAllText($File, $raw)
Write-Host "dark panel window installed: $File"
