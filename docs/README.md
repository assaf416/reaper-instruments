# Website (GitHub Pages)

This folder is a static website for the instruments: plain HTML + CSS, no build step, no JavaScript. `index.html` is the landing page,
there is one page per instrument (`mellotron.html`, `piano.html`, `drums.html`, `guitar.html`, `organ.html`, `synth.html`, `generalmidi.html`,
`guitar-rig.html`, `bass-rig.html`, `controllers.html`) and `music-tools.html` (Chord / Tab / Notes Viewer, Chord Display, Scale Filter,
Solo Generator, Riff Generator). `style.css` is the shared dark theme, `img/` holds the screenshots.

## Publish it on GitHub Pages

1. Push the repository (the `docs/` folder included) to GitHub.
2. **Settings -> Pages -> Build and deployment**: Source = *Deploy from a branch*, Branch = `master`, folder = `/docs`, Save.
3. After a minute the site is at `https://<user>.github.io/<repository>/` (for this repository: `https://assaf416.github.io/reaper-instruments/`).

All links between the pages and to the images are relative, so the site also works when opened straight from disk (`docs\index.html`).
Links to the READMEs and folders point to `https://github.com/assaf416/reaper-instruments/blob/master/...`; change `assaf416/reaper-instruments`
in the pages if the repository moves.

## Regenerate the screenshots

`Build-Screenshots.ps1` takes the pictures of the real plugin windows with a **private, isolated REAPER instance** (own config folder,
`reaper.exe -newinst`), so a REAPER you have open is not touched:

```powershell
powershell -ExecutionPolicy Bypass -File docs\Build-Screenshots.ps1                    # all 14 shots -> docs\img\*.png
powershell -ExecutionPolicy Bypass -File docs\Build-Screenshots.ps1 -Only piano,drums  # just some
powershell -ExecutionPolicy Bypass -File docs\Build-Screenshots.ps1 -NoCrop            # keep REAPER's FX window frame
```

What it does, per shot: writes a one-track project (the plugin, with the settings saved in the repository's demo project, plus a short MIDI item),
starts REAPER with it so the FX window opens, waits for the samples to load, starts the transport (action 1007) so keys, meters and
activity bars show something, captures the window with `PrintWindow`, crops it to the plugin's own area and closes REAPER with `WM_CLOSE`.

Requirements: REAPER installed (`-ReaperExe` if it is not in `C:\Program Files\REAPER (x64)`), the instruments installed with `Install-All.ps1`,
and for `guitar-rig.png` / `bass-rig.png` the Tukan Studios plugins (see `GuitarRig\README.md`). The private config is created in
`%TEMP%\rcfg-web` (`-CfgDir`); it copies `REAPER.ini` and the plug-in caches from `%APPDATA%\REAPER` once and links `Effects` and `Data` to your
REAPER's, so no plug-in scan is needed. Delete that folder to start fresh. The crop offsets assume the default REAPER FX window layout.

The shots show each plugin in the state saved in its demo project (the sampled instruments, whose preset display is part of the picture,
therefore show that demo's sound), so re-run the script after changing a plugin's UI.
