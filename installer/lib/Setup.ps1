# Installs into, and removes from, one self-contained folder. Never writes to the game folder.
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$script:Marker = '.daybreak-coop'
$script:ShortcutName = 'Nightreign Daybreak Co-op.lnk'

function Get-FreeBytes([string]$Path) { (New-Object IO.DriveInfo ([IO.Path]::GetPathRoot([IO.Path]::GetFullPath($Path)))).AvailableFreeSpace }
function Test-Ours([string]$Dir) { [IO.File]::Exists([IO.Path]::Combine($Dir, $script:Marker)) }
function Get-FileSha([string]$Path) {
    $s = [IO.File]::OpenRead($Path); $sha = [Security.Cryptography.SHA256]::Create()
    try { [BitConverter]::ToString($sha.ComputeHash($s)).Replace('-', '') } finally { $s.Close(); $sha.Dispose() }
}
# Antivirus often holds new files for a moment, so moves are retried.
function Move-Folder([string]$From, [string]$To) {
    for ($i = 1; ; $i++) {
        try { [IO.Directory]::Move($From, $To); return }
        catch { if ($i -ge 10) { throw "Could not move $From. Close Nightreign and any windows showing that folder, then try again." }; Start-Sleep -Milliseconds 500 }
    }
}

function Assert-GameClosed { if (Get-Process -Name nightreign -ErrorAction SilentlyContinue) { throw 'Close Nightreign first, then try again.' } }
function Assert-Target([string]$Target, [string]$GameDir) {
    $Target = [IO.Path]::GetFullPath($Target).TrimEnd('\')
    if ($GameDir) {
        $root = [IO.Path]::GetDirectoryName([IO.Path]::GetFullPath($GameDir).TrimEnd('\'))
        if (($Target + '\').StartsWith($root + '\', 'OrdinalIgnoreCase')) { throw 'Choose a folder outside the Nightreign game folder.' }
    }
    if ([IO.Directory]::Exists($Target) -and -not (Test-Ours $Target) -and [IO.Directory]::GetFileSystemEntries($Target).Length) { throw "$Target already has other files in it. Choose an empty or new folder." }
}

function Backup-Saves([string]$SaveDir, [string]$BackupRoot) {
    if (-not [IO.Directory]::Exists($SaveDir)) { return $null }
    $base = [IO.Path]::Combine($BackupRoot, (Get-Date -Format 'yyyy-MM-dd_HH-mm-ss')); $dest = $base
    for ($i = 2; [IO.Directory]::Exists($dest); $i++) { $dest = "$base-$i" }
    foreach ($f in [IO.Directory]::GetFiles($SaveDir, '*', 'AllDirectories')) {
        $to = $dest + $f.Substring($SaveDir.TrimEnd('\').Length)
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($to)); [IO.File]::Copy($f, $to)
        if ((Get-FileSha $f) -ne (Get-FileSha $to)) { throw "The save backup did not match: $f" }
    }
    return $dest
}

function Install-Setup {
    param([object]$Manifest, [hashtable]$Files, [string]$Target, [string]$InstallerDir, [string]$GameDir, [scriptblock]$Progress = { })
    $Target = [IO.Path]::GetFullPath($Target).TrimEnd('\')
    Assert-Target $Target $GameDir

    $lists = @{}; $total = 0L
    foreach ($m in $Manifest.mods) { $lists[$m.id] = @(Import-Csv ([IO.Path]::Combine($InstallerDir, "files\$($m.id).csv"))); foreach ($r in $lists[$m.id]) { $total += [long]$r.size } }
    $partial = "$Target.partial"
    if ([IO.Directory]::Exists($partial)) {
        if (-not (Test-Ours $partial)) { throw "$partial is in the way. Move or rename it, then try again." }
        [IO.Directory]::Delete($partial, $true)
    }
    $need = $total + 500MB
    $free = Get-FreeBytes $Target
    if ($free -lt $need) { throw ('Not enough free space on {0} It needs {1:N1} GB and has {2:N1} GB.' -f [IO.Path]::GetPathRoot($Target), ($need / 1GB), ($free / 1GB)) }

    try {
        [void][IO.Directory]::CreateDirectory($partial); [IO.File]::WriteAllText("$partial\$script:Marker", '')
        $done = 0L; $made = @{}
        foreach ($m in $Manifest.mods) {
            $src = $Files[$m.id]; $zip = $null; $entries = @{}
            try {
                if ($src.Kind -eq 'Archive') { $zip = [IO.Compression.ZipFile]::OpenRead($src.Path); foreach ($e in $zip.Entries) { $entries[$e.FullName.Replace('\', '/')] = $e } }
                foreach ($r in $lists[$m.id]) {
                    $to = [IO.Path]::Combine($partial, $r.dst.Replace('/', '\')); [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($to))
                    if ($zip) {
                        $e = $entries[$m.archivePrefix + $r.src]
                        if (-not $e) { throw "$($m.name) is missing $($r.src). Download it again." }
                        [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $to)
                        $i = New-Object IO.FileInfo $to
                        if (-not $i.Exists) { throw "$($r.dst) disappeared during the install. Your antivirus may have removed it. Check its history, allow the file, then try again." }
                        if ($i.Length -ne [long]$r.size) { throw "$($m.name): $($r.src) did not extract correctly. Download it again." }
                    } else {
                        $from = [IO.Path]::Combine($src.Path, $r.src.Replace('/', '\'))
                        if (-not [IO.File]::Exists($from)) { throw "$($src.Path) is missing $($r.src). Download $($m.name) again." }
                        [IO.File]::Copy($from, $to); [IO.File]::SetAttributes($to, 'Normal')
                        if ((Get-FileSha $to) -ne $r.sha256) { throw "$($src.Path) has a different $($r.src). Download $($m.name) again." }
                    }
                    $made[$r.dst] = [long]$r.size; $done += [long]$r.size
                    & $Progress $done $total $m.name
                }
            } finally { if ($zip) { $zip.Dispose() } }
        }

        & $Progress $total $total 'Finishing'
        $me3 = [IO.Path]::Combine($InstallerDir, $Manifest.me3Zip)
        if ((Get-FileSha $me3) -ne $Manifest.me3Sha256) { throw 'The installer is damaged. Ask for a new copy.' }
        $zip = [IO.Compression.ZipFile]::OpenRead($me3)
        try { foreach ($e in $zip.Entries) { $n = $e.FullName.Replace('\', '/'); if ($n -match '^(bin/[^/]+|LICENSE-[A-Z]+)$') { $to = "$partial\me3\" + $n.Replace('/', '\'); [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($to)); [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $to); $made["me3/$n"] = $e.Length } } } finally { $zip.Dispose() }
        foreach ($p in @('files\daybreak-coop.me3', 'daybreak-coop.me3'), @('files\nrsc_settings.ini', 'dll\SeamlessCoop\nrsc_settings.ini'), @('files\Play Daybreak Co-op.cmd', 'Play Daybreak Co-op.cmd'), @('files\Uninstall Daybreak Co-op.cmd', 'Uninstall Daybreak Co-op.cmd'), @('lib\Setup.ps1', 'Setup.ps1')) {
            $to = "$partial\$($p[1])"; [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($to)); [IO.File]::Copy("$InstallerDir\$($p[0])", $to); $made[$p[1]] = (New-Object IO.FileInfo "$InstallerDir\$($p[0])").Length
        }
        $reconnect = 'dll\RevenantFix\RevenantFixReconnect.ini'
        if ([IO.File]::Exists("$Target\$reconnect")) { [void][IO.Directory]::CreateDirectory("$partial\dll\RevenantFix"); [IO.File]::Copy("$Target\$reconnect", "$partial\$reconnect") }
        [IO.File]::WriteAllText("$partial\install.json", (ConvertTo-Json @{ setupVersion = $Manifest.setupVersion; files = @($made.Keys) }))
        # Antivirus can remove a file after it was written, so check everything once more at the end.
        foreach ($f in $made.Keys) {
            $i = New-Object IO.FileInfo "$partial\$($f.Replace('/', '\'))"
            if (-not $i.Exists -or $i.Length -ne $made[$f]) { throw "$f disappeared during the install. Your antivirus may have removed it. Check its history, allow the file, then try again." }
        }
    } catch {
        $err = $_
        try { if (Test-Ours $partial) { [IO.Directory]::Delete($partial, $true) } } catch { }
        throw $err
    }

    if ([IO.Directory]::Exists($Target)) {
        if (Test-Ours $Target) {
            $old = "$Target.old-" + (Get-Date -Format 'yyyyMMddHHmmss'); Move-Folder $Target $old
            try { Move-Folder $partial $Target } catch { Move-Folder $old $Target; throw }
            Uninstall-Setup $old
        } else { [IO.Directory]::Delete($Target); Move-Folder $partial $Target }
    } else { Move-Folder $partial $Target }
}

function New-PlayShortcut([string]$Target, [string]$Folder = [Environment]::GetFolderPath('Desktop'), [string]$IconPath) {
    [void][IO.Directory]::CreateDirectory($Folder); $path = [IO.Path]::Combine($Folder, $script:ShortcutName)
    $s = (New-Object -ComObject WScript.Shell).CreateShortcut($path)
    $s.TargetPath = "$Target\Play Daybreak Co-op.cmd"; $s.WorkingDirectory = $Target; $s.WindowStyle = 1
    if ($IconPath) { $s.IconLocation = "$IconPath,0" }
    $s.Save(); [IO.File]::WriteAllText("$Target\shortcut.txt", $path)
    return $path
}

# Removes the files this installer made plus the mods' own logs. Anything else stays.
function Uninstall-Setup([string]$Target) {
    $Target = [IO.Path]::GetFullPath($Target).TrimEnd('\')
    if (-not (Test-Ours $Target)) { throw "$Target is not a Daybreak Co-op folder." }
    Assert-GameClosed
    if ([IO.File]::Exists("$Target\shortcut.txt")) { try {
        $l = [IO.File]::ReadAllText("$Target\shortcut.txt")
        if ([IO.Path]::GetFileName($l) -eq $script:ShortcutName -and [IO.File]::Exists($l) -and (New-Object -ComObject WScript.Shell).CreateShortcut($l).TargetPath -eq "$Target\Play Daybreak Co-op.cmd") { [IO.File]::Delete($l) }
    } catch { } }
    $files = @(); if ([IO.File]::Exists("$Target\install.json")) { $files = @((ConvertFrom-Json ([IO.File]::ReadAllText("$Target\install.json"))).files) }
    foreach ($f in $files) {
        $p = [IO.Path]::GetFullPath([IO.Path]::Combine($Target, $f.Replace('/', '\')))
        if ($p.StartsWith("$Target\", 'OrdinalIgnoreCase') -and [IO.File]::Exists($p)) { [IO.File]::SetAttributes($p, 'Normal'); [IO.File]::Delete($p) }
    }
    foreach ($g in @('logs', '*.log'), @('dll\logs', '*.log'), @('tools\logs', '*.log'), @('SixUI\dll', '*.log'), @('dll\RevenantFix', 'RevenantFix*.log'), @('dll\RevenantFix', 'RevenantFix*.ini')) {
        if ([IO.Directory]::Exists("$Target\$($g[0])")) { foreach ($p in [IO.Directory]::GetFiles("$Target\$($g[0])", $g[1])) { [IO.File]::Delete($p) } }
    }
    foreach ($f in 'install.json', 'shortcut.txt', $script:Marker) { [IO.File]::Delete("$Target\$f") }
    foreach ($d in @([IO.Directory]::GetDirectories($Target, '*', 'AllDirectories') | Sort-Object Length -Descending) + $Target) {
        if (-not [IO.Directory]::GetFileSystemEntries($d).Length) { try { [IO.Directory]::Delete($d) } catch [IO.IOException] { } }
    }
}
