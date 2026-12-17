# JuChromExplorer desktop app

Installers for [JuChromExplorer.jl](https://github.com/oniehuis/JuChromExplorer.jl),
the interactive GC/MS chromatogram and mass spectrum viewer. Each installer contains Julia, JuChrom, JuChromExplorer and everything else
the app needs. Can be used to create installers or start the Explorer up via Julia.

## For users

### Install

Download the file for your computer from the **Releases** page.

| Computer | File | How to install |
|---|---|---|
| Windows 10/11 | `JuChromExplorer-…-x86_64.exe` | Double-click it. Windows asks once for administrator rights to trust the app's certificate, then installs it into the Start menu. If SmartScreen says "Windows protected your PC", click **More info → Run anyway**. |
| Mac with Apple chip (M1 or newer) | `JuChromExplorer-…-aarch64.dmg` | Open the DMG and drag JuChromExplorer into Applications. On first start macOS blocks it: open **System Settings → Privacy & Security** and click **Open Anyway**. |
| Mac with Intel chip | `JuChromExplorer-…-x86_64.dmg` | As above. |
| Linux | `JuChromExplorer-…-x86_64.AppImage` | Make it executable (right-click → Properties → "Allow executing", or `chmod +x`) and double-click it. |
| Linux with Snap | `JuChromExplorer-…-x86_64.snap` | `sudo snap install --classic --dangerous JuChromExplorer-*.snap` |

The extra steps on Windows and macOS are needed because the installers are signed
with a self-made certificate, not a purchased one (see [Code signing](#code-signing)).

The download is large, about 650 MB, because it contains a complete Julia with its
plotting and optimization libraries. After installation the app takes about ten
seconds to open its window.


### Use

Start JuChromExplorer and **drag data onto its window**:

- Agilent ChemStation `.D` folders (`data.ms` inside) or `data.ms` files
- Agilent MassHunter GC/MS `.D` folders (`AcqData/MSScan.bin` inside)
- Agilent FID `.D` folders (`FID1A.ch` inside) or `.ch` files

Each dropped folder becomes a run named after the folder. Press **H** in the window
for all keyboard and mouse controls. **Ctrl+S** (Cmd+S on a Mac) saves the session,
**Ctrl+O** (Cmd+O) opens a saved session.

Shimadzu files are not supported by the app: JuChrom reads them through Python.

### Run it from the repo without building

```sh
julia --project=. -e 'using Pkg; Pkg.instantiate()'
julia --project=. -m JuChromExplorerApp            # empty window
julia --project=. -m JuChromExplorerApp path/to/Sample.D
```


### Build an installer locally

Julia can't cross-compile, so each OS builds its own installer. Execute in terminal from the repository root.

```sh
julia --project=meta -e 'using Pkg; Pkg.instantiate()'
julia --project=. meta/fix_weakdeps.jl
julia --project=meta -m AppBundler build . --build-dir=build --selfsign
```

`meta/fix_weakdeps.jl` works around a Julia 1.13 bug that AppBundler builds run into:
some packages list a dependency as both normal and weak, and Julia's precompile
planner fails on that when packages live in the stdlib folder, as they do in a bundle
(`KeyError: … "ChangesOfVariables" not found`). The script installs the app's
dependencies and writes corrected copies of those packages' `Project.toml` to
`meta/patches/`, which AppBundler applies. Rerun it whenever `Manifest.toml` changes;
CI always does.

That writes a `.dmg` on macOS, `.msix` plus `.exe` on Windows, and `.snap` on Linux.
Add `--target-bundle=appimage` for an AppImage. `julia --project=meta -m AppBundler status .`
shows every setting.

A build takes a long time, about 45 minutes on a 4-core Linux machine: it compiles
Makie and every other package for a range of CPU generations. It also opens a hidden
GLMakie window to precompile the plotting code. **Build on a machine with working
OpenGL**, or under `xvfb-run` on a Linux server. Without OpenGL the build still
succeeds, but prints *"Skipping GLMakie's OpenGL precompile workload"*, and that
installer compiles plotting code at every launch, which is much slower.

If an installed app closes or shows an error, build with `--debug` instead of
`--selfsign`. That writes an unpacked folder, `build/JuChromExplorer-<version>-<arch>/`,
and keeps the console. Run the bundled Julia inside it to see the errors:
`bin/julia -m JuChromExplorerApp` (`bin\julia.exe` on Windows,
`Contents/Libraries/bin/julia` inside the app on macOS). The normal Windows build
turns `julia.exe` into a GUI program, which is why it prints nothing.

### If it doesn't start

JuChromExplorer needs a graphics driver that supports **OpenGL 3.3**. Most computers
from the last ten years do. Remote desktop sessions and virtual machines often don't.

If the app can't start it shows an error message, and saves the details to
`JuChromExplorer-error.log` in the app's data folder:

- macOS: `~/.config/JuChromExplorer/`
- Windows: `%LOCALAPPDATA%\Packages\io.github.oniehuis.juchromexplorer_…\LocalState\`
- Linux: `~/snap/juchromexplorer/current/` for the Snap; the system temp folder (usually `/tmp`) for the AppImage

## For maintainers

This Julia package builds and starts the JuChromExplorer(https://github.com/oniehuis/JuChromExplorer.jl) as a standalone executable.
`JuChromExplorerApp`, with an `@main` entry point
([src/JuChromExplorerApp.jl](src/JuChromExplorerApp.jl)) that opens an empty
explorer with a built-in importer and waits until the window closes.
[AppBundler.jl](https://github.com/PeaceFounder/AppBundler.jl) turns it into a
DMG, MSIX, Snap or AppImage.

| File | Purpose |
|---|---|
| `Project.toml`, `Manifest.toml` | The app and the exact versions it ships, including the Julia version. JuChrom and JuChromExplorer are pinned to git commits in `[sources]`. |
| `src/JuChromExplorerApp.jl` | Importer, entry point, error dialog, precompile workload |
| `LocalPreferences.toml` | AppBundler settings: name, description, windowed mode, MSIX publisher and `.exe` installer |
| `meta/icon.svg` | App icon: the four traces of the [JuChrom logo](https://oniehuis.github.io/JuChrom.jl/dev/assets/logo.svg), narrowed to fit a square tile. AppBundler derives the macOS, Windows and Linux icons from it |
| `meta/Project.toml` | Build-only environment with AppBundler |
| `meta/fix_weakdeps.jl`, `meta/patches/` | Workaround for a Julia 1.13 precompile bug in bundles (see below) |
| `.github/workflows/Release.yml` | Builds all installers on GitHub Actions |
| `.github/workflows/Retry.yml` | Re-runs build jobs that GitHub never gave a machine |


#### On Windows

Use a PC with a real graphics driver. Virtual machines, especially Windows under
Parallels on an Apple Silicon Mac, often have a broken OpenGL 3.3, and GLMakie's
precompilation can then fail with *"Compiled fragment shader was corrupt"*
([Makie#5342](https://github.com/MakieOrg/Makie.jl/issues/5342)).

1. Copy the repository without `build/` to a short path such as `C:\jce`; some
   paths in the bundle are deep, and Windows still enforces a 260-character limit
   in places.
2. Install Julia with juliaup, at the version in `Manifest.toml`:
   ```powershell
   winget install --name Julia --id 9NJNWW8PVKMN -e -s msstore
   juliaup add 1.13.5
   juliaup default 1.13.5
   ```
3. Run the three commands above in PowerShell in that folder. Expect 45–90 minutes.
   The result is `build\JuChromExplorer-<version>-x86_64.msix` and the `.exe`
   installer next to it.

If the build fails on paths or missing files deep in `share\julia\…`, enable
Windows long-path support (`LongPathsEnabled`, needs admin) or use a shorter folder.
Windows Defender scanning makes the build much slower; excluding
`%USERPROFILE%\.julia` from real-time scanning helps, but that is a trade-off for
your machine's protection.

#### Testing a Windows installer

- The `.exe` adds the build's self-signed certificate to the computer's *Trusted
  People* store (one admin prompt) and opens the App Installer.
- Uninstall the app under **Settings → Apps** before installing another build of the
  same version. The MSIX version is `<version>.<number of git commits>`, so builds
  from the same commit, or from a copy without `.git` (always `.0`), share it.
- When you are done testing, remove the certificate: run `certlm.msc`, open
  **Trusted People → Certificates** and delete "JuChromExplorer".

### Release with GitHub Actions

[Release.yml](.github/workflows/Release.yml) builds every installer in parallel:
macOS Apple Silicon and Intel, Windows x64, and Linux x64 (Snap and AppImage).

- **Create a GitHub release** → the installers are attached to it when the builds finish.
- Or run **Actions → Build installers → Run workflow**. The installers are then
  available as workflow artifacts for two weeks, and attached to a release if you
  enter its tag.

Linux builds run under Xvfb and Windows builds use Mesa's software OpenGL, so the
hidden precompile window can open. If a platform still has no OpenGL, the run shows a
"will start slowly" warning for that installer.

When GitHub is short of runners (macOS ones especially), it cancels a job that waited
about 15 minutes without getting a machine. [Retry.yml](.github/workflows/Retry.yml)
then re-runs just those jobs, up to 6 attempts in all, and attaches the installers to
the release afterwards. Builds that ran and failed are not retried.

### Update JuChromExplorer or JuChrom

1. Change the commit hash (`rev`) in `[sources]` in `Project.toml`.
2. Run `julia --project=. -e 'using Pkg; Pkg.update()'` and `julia --project=. meta/fix_weakdeps.jl`,
   then commit `Manifest.toml` and `meta/patches/`.
   The Julia version recorded in `Manifest.toml` is the Julia that gets bundled;
   CI reads it from there.
3. Increase `version` in `Project.toml`, then create a release.

### Startup time

On a 4-core Linux machine the AppImage loads all packages in about 9.5 s, then
shows the window in 1 s and plots a dropped run in about 1 s. The loading step
reads precompiled package images; baking the packages into a custom system
image (`juliaimg.sysimg = ["JuChromExplorerApp"]` under `[AppBundler.juliaimg]`)
should shorten it, at the cost of a much longer build. Not tried yet.

### Code signing

CI signs each build with a new, throwaway self-signed certificate (`--selfsign`).
No signing secrets have to be stored, but users see the extra steps above. To remove
them:

- **Windows:** buy a code-signing certificate (Certum's open-source certificate is
  about €25/year), save it as `meta/msix/certificate.pfx`, set `msix.publisher` in
  `LocalPreferences.toml` to the certificate's subject, store the password as the
  secret `WINDOWS_PFX_PASSWORD`, and pass `--password` instead of `--selfsign`.
- **macOS:** join the Apple Developer Program (US$99/year) and do the same with
  `meta/dmg/certificate.pfx` and `MACOS_PFX_PASSWORD`. Notarization needs
  `dmg.shallow_signing = false`.

See AppBundler's [deployment guide](https://peacefounder.org/AppBundler.jl/) for details.
