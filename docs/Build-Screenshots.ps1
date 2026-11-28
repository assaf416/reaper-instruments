# Build-Screenshots.ps1 - takes the plugin-window screenshots used by the website (docs\img\*.png).
#
# It starts a PRIVATE, ISOLATED REAPER instance (own config folder, `-newinst`), so your normal REAPER is never touched:
#   * <CfgDir> gets a copy of REAPER.ini + the plugin-scan caches from %APPDATA%\REAPER (a fresh config would re-scan every VST),
#     and folder junctions  Effects -> %APPDATA%\REAPER\Effects  and  Data -> %APPDATA%\REAPER\Data  (plugins + samples).
#   * For every shot a tiny one-track project is written (plugin + a MIDI item), REAPER opens it with the plugin window shown,
#     the transport is started, and the window is captured with PrintWindow (works while it is behind other windows).
#   * REAPER is closed with WM_CLOSE (never killed by name).
#
# Needs the instruments installed first (Install-All.ps1). Guitar / Bass Rig shots need the Tukan plugins (see GuitarRig\README.md).
#
#   powershell -ExecutionPolicy Bypass -File docs\Build-Screenshots.ps1                 # all shots
#   powershell -ExecutionPolicy Bypass -File docs\Build-Screenshots.ps1 -Only piano,drums
param(
  [string]$ReaperExe = 'C:\Program Files\REAPER (x64)\reaper.exe',
  [string]$CfgDir    = (Join-Path $env:TEMP 'rcfg-web'),
  [string]$OutDir    = (Join-Path $PSScriptRoot 'img'),
  [string[]]$Only    = @(),
  [int]$LoadSeconds  = 8,        # wait after the window opened (sampled instruments load their samples)
  [int]$PlaySeconds  = 3,        # transport runs this long before the grab
  [switch]$NoCrop                # keep REAPER's FX window frame (FX list, preset bar, meter)
)
$ErrorActionPreference = 'Stop'
$UserCfg = Join-Path $env:APPDATA 'REAPER'
New-Item -ItemType Directory -Force $OutDir, $CfgDir | Out-Null

Add-Type -TypeDefinition @'
using System; using System.Text; using System.Collections.Generic; using System.Runtime.InteropServices; using System.Drawing; using System.Drawing.Imaging;
public static class Win {
  public delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc p, IntPtr l);
  [DllImport("user32.dll")] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr h, IntPtr dc, uint flags);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  public static List<string[]> List(uint pid) {
    var res = new List<string[]>();
    EnumWindows((h, l) => {
      uint p; GetWindowThreadProcessId(h, out p); if (p != pid) return true;
      var t = new StringBuilder(512); GetWindowText(h, t, 512); var c = new StringBuilder(256); GetClassName(h, c, 256);
      res.Add(new string[] { h.ToInt64().ToString(), t.ToString(), c.ToString(), IsWindowVisible(h) ? "1" : "0" }); return true; }, IntPtr.Zero);
    return res; }
  public static bool Grab(IntPtr h, string path, int crop) {
    RECT r; GetWindowRect(h, out r); int w = r.R - r.L, hh = r.B - r.T; if (w < 50 || hh < 50) return false;
    using (var bmp = new Bitmap(w, hh)) { using (var g = Graphics.FromImage(bmp)) { IntPtr dc = g.GetHdc(); PrintWindow(h, dc, 2); g.ReleaseHdc(dc); }
      if (crop > 0) { // the plugin's own area: right of the FX list (218 px), below the preset bar (108 px), left of the meter (38 px)
        // (the Tukan rigs draw their own level meters inside the area: crop 2 starts right of the left meter)
        int x0 = crop == 2 ? 247 : 218;
        int rcut = 36;
        if (crop == 1) { // REAPER shows its level meter at the right only for plugins with audio outputs: look for a continuous green strip
          int best = 0;
          foreach (int dx in new int[] { 32, 26, 20, 14 }) {
            int hit = 0, tot = 0;
            for (int y = 170; y < hh - 40; y += 6) { Color px = bmp.GetPixel(w - dx, y); tot++; if (px.G - px.R > 30) hit++; }
            if (tot > 0 && hit * 100 / tot > best) best = hit * 100 / tot;
          }
          rcut = best >= 70 ? 38 : 9;
        }
        var rc = new Rectangle(x0, 108, w - x0 - rcut, hh - 108 - 8);
        using (var c = bmp.Clone(rc, bmp.PixelFormat)) { c.Save(path, ImageFormat.Png); } }
      else bmp.Save(path, ImageFormat.Png); }
    return true; }
}
'@ -ReferencedAssemblies System.Drawing

# ---- private config ----------------------------------------------------------------------------------------------------
foreach ($f in 'REAPER.ini', 'reaper-vstplugins64.ini', 'reaper-clap-win64.ini', 'reaper-jsfx.ini', 'reaper-fxtags.ini', 'reaper-reginfo2.ini') {
  $src = Join-Path $UserCfg $f; $dst = Join-Path $CfgDir $f
  if ((Test-Path $src) -and -not (Test-Path $dst)) { Copy-Item $src $dst }
}
foreach ($j in 'Effects', 'Data') {
  $link = Join-Path $CfgDir $j
  if (-not (Test-Path $link)) { New-Item -ItemType Junction -Path $link -Target (Join-Path $UserCfg $j) | Out-Null }
}

# ---- shots -------------------------------------------------------------------------------------------------------------
# notes: @(startBeat, lengthBeats, midiNote, velocity)
function Chord($beat, $len, $notes, $vel) { $notes | ForEach-Object { , @($beat, $len, $_, $vel) } }
$keys = @(); $keys += Chord 0 3.5 @(57, 60, 64, 69) 70; $keys += Chord 4 3.5 @(53, 57, 60, 65) 100; $keys += Chord 8 3.5 @(48, 55, 60, 64) 120; $keys += Chord 12 3.5 @(55, 59, 62, 67) 90
$pads = @(); $pads += Chord 0 7.5 @(48, 55, 64) 90; $pads += Chord 8 7.5 @(46, 53, 62) 100
$gtr  = @(); $gtr += Chord 0 3.5 @(52, 59, 64, 67) 90; $gtr += Chord 4 3.5 @(53, 60, 65, 69) 110; $gtr += Chord 8 3.5 @(55, 62, 67, 71) 100
$bass = @(); 0..7 | ForEach-Object { $bass += , @(($_ * 2), 1.8, @(33, 33, 36, 38, 40, 38, 36, 31)[$_], 100) }
$drum = @(); 0..15 | ForEach-Object { $b = $_ * 0.5
  $drum += , @($b, 0.2, 42, 80 + (($_ % 2) * 25))
  if ($_ % 8 -eq 0 -or $_ % 8 -eq 5) { $drum += , @($b, 0.2, 36, 115) }
  if ($_ % 8 -eq 4) { $drum += , @($b, 0.2, 38, 105) } }
$drum += , @(8, 0.2, 49, 110); $drum += , @(14, 0.2, 45, 100); $drum += , @(14.5, 0.2, 43, 100); $drum += , @(15, 0.2, 41, 110)
$gmDrum = $drum
$chords = @(); $chords += Chord 0 3.5 @(55, 59, 62, 65, 68) 90; $chords += Chord 4 3.5 @(48, 58, 62, 64) 90; $chords += Chord 8 3.5 @(57, 60, 64, 67, 71) 90; $chords += Chord 12 3.5 @(50, 60, 66, 69) 90
$scaleNotes = @(); 0..15 | ForEach-Object { $scaleNotes += , @(($_ * 0.5), 0.4, @(60, 62, 64, 66, 67, 70, 71, 73, 72, 70, 67, 65, 64, 62, 60, 59)[$_], 100) }

# name = file name; fx = list of JS names (the FIRST one gets the window); bpm; secs = extra wait
$shots = @(
  @{ name='mellotron';     fx=@('Mellotron/Mellotron.jsfx');           notes=$pads;  load=14; demo='Mellotron/projects/Mellotron_Demo.rpp' },
  @{ name='piano';         fx=@('Piano/Piano.jsfx');                   notes=$keys;  load=10; demo='Piano/projects/Piano_Demo.rpp' },
  @{ name='drums';         fx=@('Drums/Drums.jsfx');                   notes=$drum;  load=14; bpm=100; demo='Drums/projects/Drums_Demo.rpp' },
  @{ name='guitar';        fx=@('Guitar/Guitar.jsfx');                 notes=$gtr;   load=10; demo='Guitar/projects/Guitar_Demo.rpp' },
  @{ name='organ';         fx=@('Organ/OrganSingle.jsfx');             notes=$keys;  load=4;  demo='Organ/projects/Organ_Demo.rpp' },
  @{ name='synth';         fx=@('Synth/RetroSynth.jsfx');              notes=$pads;  load=4;  demo='Synth/projects/Synth_Demo.rpp' },
  @{ name='generalmidi';   fx=@('GeneralMIDI/GeneralMIDI.jsfx');       notes=$keys;  load=10; demo='GeneralMIDI/projects/GeneralMIDI_Demo.rpp' },
  @{ name='guitar-rig';    fx=@('GuitarRig/Guitar Station S2 (Tukan)'); notes=@();    load=6 },
  @{ name='bass-rig';      fx=@('BassRig/Bass Station S2 (Tukan)');     notes=@();    load=6 },
  @{ name='chord-tab-viewer'; fx=@('MusicTools/ChordTabViewer.jsfx');  notes=$chords; load=4; demo='MusicTools/projects/MusicTools_Demo.rpp' },
  @{ name='solo-generator';   fx=@('MusicTools/SoloGenerator.jsfx');   notes=@();    load=4; bpm=80; demo='MusicTools/projects/MusicTools_Demo.rpp' },
  @{ name='riff-generator';   fx=@('MusicTools/RiffGenerator.jsfx');   notes=@();    load=4; bpm=80; demo='MusicTools/projects/MusicTools_Demo.rpp' },
  @{ name='chord-display';    fx=@('MusicTools/ChordDisplay.jsfx');    notes=$chords; load=4 },
  @{ name='scale-filter';     fx=@('MusicTools/ScaleFilter.jsfx');     notes=$scaleNotes; load=4 }
)
if ($Only.Count) { $shots = $shots | Where-Object { $Only -contains $_.name } }

$RepoRoot = Split-Path $PSScriptRoot -Parent
# the plugin's state (parameter line + serialized state) as saved in a demo project of the repo, so the shot shows a typical setup
function Get-DemoFx($file, $js) {
  if (-not (Test-Path $file)) { return $null }
  $lines = [IO.File]::ReadAllLines($file); $esc = [regex]::Escape($js)
  for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match ('^\s*<JS "?' + $esc + '"? ')) {
      $out = @(); $depth = 0
      for ($k = $i; $k -lt $lines.Count; $k++) {
        $out += $lines[$k]; $t = $lines[$k].Trim()
        if ($t.StartsWith('<')) { $depth++ } elseif ($t -eq '>') { $depth-- }
        if ($depth -eq 0) {
          # an immediately following <JS_SER ...> block belongs to this plugin
          if ($k + 1 -lt $lines.Count -and $lines[$k + 1].Trim().StartsWith('<JS_SER')) {
            $d2 = 0
            for ($m = $k + 1; $m -lt $lines.Count; $m++) {
              $out += $lines[$m]; $u = $lines[$m].Trim()
              if ($u.StartsWith('<')) { $d2++ } elseif ($u -eq '>') { $d2--; if ($d2 -eq 0) { break } }
            }
          }
          break
        }
      }
      return (($out -join "`n") + "`n")
    }
  }
  return $null
}

function New-Rpp($shot, $path) {
  $bpm = if ($shot.bpm) { $shot.bpm } else { 100 }
  $ppq = 960
  $ev = @()
  foreach ($n in $shot.notes) { $ev += , @([int]($n[0] * $ppq), 1, $n[2], $n[3]); $ev += , @([int](($n[0] + $n[1]) * $ppq), 0, $n[2], 0) }
  $ev = $ev | Sort-Object { $_[0] }, { $_[1] }   # note-offs before note-ons at the same tick
  $last = 0; $lines = @()
  foreach ($e in $ev) { $d = $e[0] - $last; $last = $e[0]; $st = if ($e[1]) { '90' } else { '80' }
    $lines += ('        E {0} {1} {2:x2} {3:x2}' -f $d, $st, $e[2], $e[3]) }
  $first = $true; $fx = ''
  foreach ($j in $shot.fx) {
    $blk = $null
    if ($shot.demo) { $blk = Get-DemoFx (Join-Path $RepoRoot $shot.demo) $j }
    if ($blk) { $fx += $blk } else { $fx += "      <JS `"$j`" `"`"`n      >`n" }
    if ($first) { $fx += "      FLOATPOS 40 40 0 0`n"; $first = $false }
  }
  $item = ''
  if ($lines.Count) { $item = "    <ITEM`n      POSITION 0`n      LENGTH 16`n      LOOP 1`n      <SOURCE MIDI`n        HASDATA 1 960 QN`n" + ($lines -join "`n") + "`n      >`n    >`n" }
  $txt = "<REAPER_PROJECT 0.1 `"7.78/win64`" 0`n  TEMPO $bpm 4 4`n  LOOP 1`n  <TRACK`n    NAME `"shot`"`n    NCHAN 2`n    <FXCHAIN`n      SHOW 1`n      LASTSEL 0`n      DOCKED 0`n$fx    >`n$item  >`n>`n"
  [IO.File]::WriteAllText($path, $txt, (New-Object Text.UTF8Encoding($true)))
}

function Close-Dialogs($pid_) {
  foreach ($w in [Win]::List($pid_)) {
    if ($w[3] -eq '1' -and $w[1] -match 'ReaPack|About REAPER|New Version|Installation path') { [Win]::PostMessage([IntPtr][int64]$w[0], 0x10, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null }
  }
}

$tmp = Join-Path $CfgDir 'shots'; New-Item -ItemType Directory -Force $tmp | Out-Null
foreach ($shot in $shots) {
  $rpp = Join-Path $tmp ($shot.name + '.rpp'); New-Rpp $shot $rpp
  $png = Join-Path $OutDir ($shot.name + '.png')
  Write-Host ("== {0}" -f $shot.name)
  $p = Start-Process -FilePath $ReaperExe -ArgumentList @('-newinst', '-nosplash', '-cfgfile', (Join-Path $CfgDir 'reaper.ini'), $rpp) -PassThru
  $found = $null; $deadline = (Get-Date).AddSeconds(60)
  while ((Get-Date) -lt $deadline -and -not $found) {
    Start-Sleep -Milliseconds 700; Close-Dialogs $p.Id
    $found = [Win]::List($p.Id) | Where-Object { $_[3] -eq '1' -and $_[1] -match '^(FX|JS|VST\w*|Track): .*|^FX: ' -and $_[1] -notmatch '^REAPER' } | Select-Object -First 1
    if (-not $found) { $found = [Win]::List($p.Id) | Where-Object { $_[3] -eq '1' -and $_[1] -match 'Track 1' -and $_[2] -ne 'REAPERwnd' } | Select-Object -First 1 }
  }
  if (-not $found) { Write-Warning "no FX window for $($shot.name)"; [Win]::List($p.Id) | ForEach-Object { Write-Host ('   ' + ($_ -join ' | ')) } }
  else {
    $main = [Win]::List($p.Id) | Where-Object { $_[2] -eq 'REAPERwnd' } | Select-Object -First 1
    Start-Sleep -Seconds $shot.load
    if ($main -and $shot.name -notmatch 'rig$') { [Win]::PostMessage([IntPtr][int64]$main[0], 0x111, [IntPtr]1007, [IntPtr]::Zero) | Out-Null }  # Transport: Play
    Start-Sleep -Seconds $PlaySeconds
    Close-Dialogs $p.Id
    $mode = if ($NoCrop) { 0 } elseif ($shot.name -match 'rig$') { 2 } else { 1 }
    $ok = $false
    for ($try = 0; $try -lt 6 -and -not $ok; $try++) {
      $w2 = [Win]::List($p.Id) | Where-Object { $_[1] -match '^FX: ' } | Select-Object -First 1
      if ($w2) { $ok = [Win]::Grab([IntPtr][int64]$w2[0], $png, $mode) }
      if (-not $ok) { Start-Sleep -Seconds 2 }
    }
    if ($ok) { Write-Host ("   {0}  ({1})" -f $png, $found[1]) } else { Write-Warning 'grab failed' }
  }
  # close politely
  foreach ($w in [Win]::List($p.Id)) { if ($w[2] -eq 'REAPERwnd') { [Win]::PostMessage([IntPtr][int64]$w[0], 0x10, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null } }
  if (-not $p.WaitForExit(15000)) {
    Close-Dialogs $p.Id
    foreach ($w in [Win]::List($p.Id)) { [Win]::PostMessage([IntPtr][int64]$w[0], 0x10, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null }
    if (-not $p.WaitForExit(10000)) { Write-Warning "stopping our own instance by PID $($p.Id)"; Stop-Process -Id $p.Id -Force }
  }
  Start-Sleep -Seconds 2
}
Write-Host 'done'
