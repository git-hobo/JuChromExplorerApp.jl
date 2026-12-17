"""
    JuChromExplorerApp

Desktop entry point for JuChromExplorer. Opens an empty explorer window that
accepts dropped Agilent ChemStation/MassHunter `.D` folders and Agilent FID
files, and keeps the process alive until the window closes.

AppBundler.jl packages this module, together with Julia and all dependencies,
as a DMG (macOS), MSIX (Windows) or Snap/AppImage (Linux). During development:

    julia --project=. -m JuChromExplorerApp [paths...]

`main` is exported because AppBundler's launchers start the app with
`julia --eval "using JuChromExplorerApp"`. As a consequence, a *script* that runs
`using JuChromExplorerApp` opens the app when the script ends; use
`import JuChromExplorerApp` in scripts instead. The REPL is not affected.
"""
module JuChromExplorerApp

using JuChrom
using JuChrom.ChemStationMSLoader: ChemStationMS, load # FileIO.load, extended by every loader
using JuChrom.MassHunterMSLoader: MassHunterMS
using JuChrom.AgilentFIDLoader: AgilentFID
using JuChromExplorer
using GLMakie: GLMakie
using PrecompileTools: @setup_workload, @compile_workload

# AppBundler's DMG and MSIX launchers run `julia --eval "using JuChromExplorerApp"`;
# exporting the @main function makes Julia call it after that expression.
export main, import_run

# JuChrom reads Shimadzu files only through PyCall (Python + conda), which is not
# bundled; analyse those from Julia with JuChromExplorer directly.
const WINDOW_HINT = "Drag Agilent .D folders onto this window to open them · Press H for help"

# ── Importer ─────────────────────────────────────────────────────────────────

is_masshunter(dir) = isfile(joinpath(dir, "AcqData", "MSScan.bin"))

# Mass spectra are binned to integer m/z, as in the JuChromExplorer examples, so
# that spectra from different scans and runs can be added and subtracted.
prepare(series) = series isa JuChrom.AbstractMassScanSeries ?
    binmzvalues(series, JuChrom.integer) : series

function read_directory(dir)
    isfile(joinpath(dir, "data.ms")) && return load(ChemStationMS(dir; mode=:ms))
    if is_masshunter(dir)
        # Profile-only acquisitions have no MSPeak.bin; show their TIC instead.
        mode = isfile(joinpath(dir, "AcqData", "MSPeak.bin")) ? :ms : :tic
        return load(MassHunterMS(dir; mode))
    end
    isfile(joinpath(dir, "FID1A.ch")) && return load(AgilentFID(dir))
    throw(ArgumentError("'$(basename(dir))' contains no data.ms (ChemStation), " *
        "AcqData/MSScan.bin (MassHunter) or FID1A.ch (Agilent FID)."))
end

function read_file(file)
    extension = lowercase(last(splitext(file)))
    extension == ".ms" && return load(ChemStationMS(file; mode=:ms))
    extension == ".ch" && return load(AgilentFID(file))
    extension == ".qgd" && throw(ArgumentError(
        "Shimadzu .qgd files need Python and are not supported by this app."))
    throw(ArgumentError("Unsupported file type '$extension'. Drop an Agilent .D " *
        "folder, a ChemStation .ms file or an Agilent FID .ch file."))
end

"""
    import_run(path) -> Pair{String}

Read a dropped file or directory with the matching JuChrom loader and prepare it
for the explorer. Files inside a `.D` folder are named after that folder.
"""
function import_run(path::AbstractString)
    path = String(rstrip(path, ['/', '\\'])) # JuChrom loaders take a String
    if isdir(path)
        series = read_directory(path)
        name = first(splitext(basename(path)))
    else
        series = read_file(path)
        parent = basename(dirname(path))
        name = endswith(lowercase(parent), ".d") ? first(splitext(parent)) :
            first(splitext(basename(path)))
    end
    return name => prepare(series)
end

# ── Error reporting without a console ────────────────────────────────────────

function log_directory()
    # AppBundler's startup script loads AppEnv into Main and sets USER_DATA to a
    # per-user, writable folder. AppImages get a throwaway temp folder instead,
    # deleted at exit, and outside a bundle there is none: use the temp folder.
    if isdefined(Main, :AppEnv) && isdefined(Main.AppEnv, :USER_DATA)
        dir = Main.AppEnv.USER_DATA
        isdir(dir) && !startswith(dir, tempdir()) && return dir
    end
    return tempdir()
end

function show_error_dialog(title, message)
    if Sys.iswindows()
        MB_ICONERROR = 0x00000010
        ccall((:MessageBoxW, "user32"), stdcall, Cint,
            (Ptr{Cvoid}, Cwstring, Cwstring, Cuint), C_NULL, message, title, MB_ICONERROR)
    elseif Sys.isapple()
        # Title and message travel as arguments, never as AppleScript source.
        script = ("on run argv",
            "display alert (item 1 of argv) message (item 2 of argv) as critical",
            "end run")
        run(`osascript -e $(script[1]) -e $(script[2]) -e $(script[3]) $title $message`)
    else
        for cmd in (`zenity --error --no-markup --title=$title --text=$message`,
                    `kdialog --title $title --error $message`)
            isnothing(Sys.which(first(cmd.exec))) && continue
            run(ignorestatus(cmd))
            return
        end
    end
    return
end

function report_fatal(error, backtrace)
    details = sprint(showerror, error, backtrace)
    logfile = joinpath(log_directory(), "JuChromExplorer-error.log")
    try
        write(logfile, details)
    catch
        logfile = nothing
    end
    println(stderr, details)
    summary = first(sprint(showerror, error), 600)
    hint = occursin(r"GLFW|OpenGL|context|display"i, summary) ?
        "\n\nJuChromExplorer needs a graphical desktop and a graphics driver with " *
        "OpenGL 3.3 or newer. Remote desktop sessions and virtual machines often lack it." : ""
    where = isnothing(logfile) ? "" : "\n\nFull details: $logfile"
    try
        show_error_dialog("JuChromExplorer could not start", summary * hint * where)
    catch dialog_error
        @error "Could not show the error dialog" exception = dialog_error
    end
    return
end

# ── Entry point ──────────────────────────────────────────────────────────────

function open_window(paths=String[]; screen::NamedTuple=(;))
    session = explore(; importer=import_run, retentionunit=u"minute",
        axis=(; subtitle=WINDOW_HINT), screen)
    paths = filter(ispath, paths)
    isempty(paths) || loadpaths!(session, paths)
    return session
end

function (@main)(ARGS)
    try
        # Launched from Finder, the Start menu or a desktop file, the working
        # directory is the bundle or a system folder. Start the dialogs at home.
        cd(homedir())
        session = open_window(collect(String, ARGS))
        wait(session.screen)
        return 0
    catch error
        error isa InterruptException && return 130
        report_fatal(error, catch_backtrace())
        return 1
    end
end

# ── Precompilation ───────────────────────────────────────────────────────────
#
# Run the real startup path once while building, so the bundled package images
# contain native code for reading, binning and plotting. Without this, every
# launch would spend a long time compiling GLMakie code before the window draws.
# Opening a window needs OpenGL: build machines without it still succeed but
# skip the GUI part (CI runs under Xvfb on Linux and Mesa on Windows for this).

@setup_workload begin
    sample = joinpath(JuChrom.agilent, "C7-C40_ChemStationMS.D")
    @compile_workload begin
        if isdir(sample)
            import_run(sample)
            try
                session = open_window([sample]; screen=(; visible=false, focus_on_show=false))
                GLMakie.Makie.colorbuffer(session.screen)
                close(session.screen)
            catch error
                @warn "Skipping the GUI precompile workload; the app will start more slowly." exception = error
            finally
                GLMakie.closeall()
            end
        end
        # As in GLMakie's own workload: don't serialize fonts, figures or tasks.
        isdefined(GLMakie.Makie, :cleanup_globals) && GLMakie.Makie.cleanup_globals()
    end
end

end # module JuChromExplorerApp
