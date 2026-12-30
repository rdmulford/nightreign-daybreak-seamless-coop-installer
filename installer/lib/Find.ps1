# Locates the game and the mod files. Reads only; never changes anything.

function Find-Nightreign {
    param([string]$SteamPath, [string]$AppId = '2622380', [string]$DlcAppId = '3531720')
    if (-not $SteamPath) {
        $k = Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue
        if ($k) { $SteamPath = $k.SteamPath }
    }
    if (-not $SteamPath) { return $null }
    $SteamPath = $SteamPath.Replace('/', '\')
    $libs = @($SteamPath)
    $vdf = [IO.Path]::Combine($SteamPath, 'steamapps\libraryfolders.vdf')
    if ([IO.File]::Exists($vdf)) {
        $libs += [regex]::Matches([IO.File]::ReadAllText($vdf), '"path"\s+"([^"]+)"') | ForEach-Object { $_.Groups[1].Value.Replace('\\', '\') }
    }
    foreach ($lib in $libs) {
        $acf = [IO.Path]::Combine($lib, "steamapps\appmanifest_$AppId.acf")
        if (-not [IO.File]::Exists($acf)) { continue }
        $text = [IO.File]::ReadAllText($acf)
        $dir = [regex]::Match($text, '"installdir"\s+"([^"]+)"').Groups[1].Value
        $game = [IO.Path]::Combine($lib, 'steamapps\common', $dir, 'Game')
        $exe = [IO.Path]::Combine($game, 'nightreign.exe')
        if (-not [IO.File]::Exists($exe)) { continue }
        $v = [Diagnostics.FileVersionInfo]::GetVersionInfo($exe)
        return @{
            Path    = $game
            Version = '{0}.{1}.{2}.{3}' -f $v.FileMajorPart, $v.FileMinorPart, $v.FileBuildPart, $v.FilePrivatePart
            HasDlc  = $text -match ('"dlcappid"\s+"' + $DlcAppId + '"')
        }
    }
    return $null
}

function Get-DownloadsPath {
    $k = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders' -ErrorAction SilentlyContinue
    $p = $k.'{374DE290-123F-4565-9164-39C4925E467B}'
    if ($p) { return [Environment]::ExpandEnvironmentVariables($p) }
    return [IO.Path]::Combine($env:USERPROFILE, 'Downloads')
}

function Get-DefaultSearchFolders([string]$InstallerDir) { @($InstallerDir, (Get-DownloadsPath)) }

# Junctions and symlinks only. OneDrive marks ordinary folders as reparse points too, and those must be searched.
function Test-IsLink($Dir) {
    if (-not ($Dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return $false }
    return [bool](Get-Item -LiteralPath $Dir.FullName -Force -ErrorAction SilentlyContinue).LinkType
}

# Files and folders up to 4 levels down; breadth first, capped so a huge folder cannot hang the window.
function Get-Inventory([string[]]$Folders) {
    $dirs = New-Object Collections.Generic.List[string]; $files = New-Object Collections.Generic.List[IO.FileInfo]
    $queue = New-Object Collections.Queue; $seen = @{}
    foreach ($f in $Folders) { if ($f -and [IO.Directory]::Exists($f)) { $queue.Enqueue(@($f, 0)) } }
    while ($queue.Count -and $dirs.Count -lt 5000) {
        $path, $depth = $queue.Dequeue()
        if ($seen[$path]) { continue }; $seen[$path] = $true; $dirs.Add($path)
        try {
            $di = New-Object IO.DirectoryInfo $path
            foreach ($x in $di.GetFiles()) { $files.Add($x) }
            if ($depth -lt 4) { foreach ($x in $di.GetDirectories()) { if (-not (Test-IsLink $x)) { $queue.Enqueue(@($x.FullName, ($depth + 1))) } } }
        } catch [UnauthorizedAccessException], [IO.IOException] { }
    }
    return @{ Dirs = $dirs; Files = $files }
}

$script:HashCache = @{}
# SHA-256 of a file, or $null while another program is still writing it.
function Get-Sha256([string]$Path) {
    $i = New-Object IO.FileInfo $Path
    $key = '{0}|{1}|{2}' -f $Path, $i.Length, $i.LastWriteTimeUtc.Ticks
    if ($script:HashCache[$key]) { return $script:HashCache[$key] }
    try { $s = [IO.File]::Open($Path, 'Open', 'Read', 'Read') } catch { return $null }
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $h = [BitConverter]::ToString($sha.ComputeHash($s)).Replace('-', '') } catch [IO.IOException] { return $null } finally { $s.Close(); $sha.Dispose() }
    $script:HashCache[$key] = $h
    return $h
}

function Find-ModFile {
    param([object]$Mod, [string[]]$Folders, [hashtable]$Inventory)
    if (-not $Inventory) { $Inventory = Get-Inventory $Folders }
    $wrong = $null; $busy = $null
    foreach ($f in $Inventory.Files) {
        if ($f.Extension -in '.crdownload', '.part', '.partial', '.opdownload', '.download') {
            if ($f.Name -match $Mod.pattern -or $f.Name -like 'Unconfirmed *') { $busy = $f.FullName }
            continue
        }
        if ($f.Length -eq 0 -and $f.Name -match $Mod.pattern) { $busy = $f.FullName; continue }
        if ($f.Length -eq $Mod.archiveSize) {
            $h = Get-Sha256 $f.FullName
            if ($h -eq $Mod.archiveSha256) { return @{ Status = 'Found'; Path = $f.FullName; Kind = 'Archive' } }
            if (-not $h) { $busy = $f.FullName; continue }
        }
        if ($f.Extension -in '.zip', '.7z', '.rar' -and $f.Name -match $Mod.pattern) { $wrong = $f.FullName }
    }
    $key = $Mod.keyFile.Replace('/', '\')
    foreach ($d in $Inventory.Dirs) {
        $k = [IO.Path]::Combine($d, $key)
        if (-not [IO.File]::Exists($k)) { continue }
        if ((New-Object IO.FileInfo $k).Length -eq $Mod.keySize -and (Get-Sha256 $k) -eq $Mod.keySha256) { return @{ Status = 'Found'; Path = $d; Kind = 'Folder' } }
        if ([IO.Path]::GetFileName($d) -match $Mod.pattern) { $wrong = $d }
    }
    if ($busy) { return @{ Status = 'Incomplete'; Path = $busy; Kind = '' } }
    if ($wrong) { return @{ Status = 'WrongVersion'; Path = $wrong; Kind = '' } }
    return @{ Status = 'Missing'; Path = ''; Kind = '' }
}
