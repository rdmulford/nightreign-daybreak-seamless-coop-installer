param([switch]$Unattended, [string]$Target, [string[]]$SearchFolders, [string]$SaveDir = "$env:APPDATA\Nightreign", [switch]$NoShortcut, [string]$Screenshot)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
# Anything that goes wrong before the window opens is shown in a message box.
trap {
    if (-not $Unattended) { Add-Type -AssemblyName System.Windows.Forms; [void][Windows.Forms.MessageBox]::Show("Setup could not start. Send a photo of this message to whoever sent you the installer.`n`n$($_.Exception.Message)", 'Nightreign Daybreak Co-op setup') } else { Write-Output "FAILED: $_" }
    exit 1
}
. "$here\lib\Find.ps1"; . "$here\lib\Setup.ps1"
$manifest = Get-Content "$here\manifest.json" -Raw | ConvertFrom-Json
if (-not $SearchFolders) { $SearchFolders = Get-DefaultSearchFolders $here }

function Get-GameProblem($Game) {
    if (-not $Game) { return 'Nightreign was not found. Install it in Steam, then open this installer again.' }
    if ([version]$Game.Version -lt [version]$manifest.gameVersion) { return "Nightreign needs an update. Update it in Steam, then open this installer again." }
    if ([version]$Game.Version -gt [version]$manifest.gameVersion) { return "Nightreign has been updated since this installer was made. Ask for a newer installer." }
    if (-not $Game.HasDlc) { return "$($manifest.dlcName) DLC is not installed. Daybreak needs it." }
}
$game = Find-Nightreign -AppId $manifest.gameAppId -DlcAppId $manifest.dlcAppId
$problem = Get-GameProblem $game
if (-not $Target) { $root = if ($game) { [IO.Path]::GetPathRoot($game.Path) } else { 'C:\' }; $Target = [IO.Path]::Combine($root, 'Games\Nightreign Daybreak Co-op') }

# The whole job, shared by the window and the unattended mode.
$installJob = {
    param($here, $manifest, $files, $target, $game, $saveDir, $noShortcut, $sync)
    try {
        . "$here\lib\Setup.ps1"
        Assert-GameClosed; Assert-Target $target $game.Path
        $sync.Text = 'Backing up your saves...'
        $sync.Backup = Backup-Saves $saveDir ([IO.Path]::Combine([IO.Path]::GetDirectoryName($target.TrimEnd('\')), 'Nightreign save backups'))
        Install-Setup -Manifest $manifest -Files $files -Target $target -InstallerDir $here -GameDir $game.Path -Progress {
            param($done, $total, $text) $sync.Percent = [int](100 * $done / $total); $sync.Text = "Installing $text... $($sync.Percent)%"
        }
        # The mods are in place by now, so a shortcut problem must not look like a failed install.
        if (-not $noShortcut) { try { [void](New-PlayShortcut $target -IconPath "$($game.Path)\nightreign.exe") } catch { $sync.NoShortcut = $true } }
        $sync.Result = 'ok'
    } catch { $sync.Error = $_.Exception.Message; $sync.Result = 'failed' }
}

if ($Unattended) {
    if ($problem) { Write-Output "PROBLEM: $problem"; exit 2 }
    $inv = Get-Inventory $SearchFolders; $files = @{}; $ready = $true
    foreach ($m in $manifest.mods) { $r = Find-ModFile $m -Inventory $inv; "{0}: {1}" -f $m.name, $r.Status; if ($r.Status -eq 'Found') { $files[$m.id] = $r } else { $ready = $false } }
    if (-not $ready) { exit 3 }
    $sync = @{}; & $installJob $here $manifest $files $Target $game $SaveDir $NoShortcut $sync
    if ($sync.Result -ne 'ok') { "FAILED: $($sync.Error)"; exit 1 }
    "Installed to $Target"; "Saves backed up to $($sync.Backup)"; exit 0
}

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$first = $false; $mutex = New-Object Threading.Mutex $true, 'Local\DaybreakCoopSetup', ([ref]$first)
if (-not $first) { [void][Windows.Forms.MessageBox]::Show('Setup is already open.', 'Nightreign Daybreak Co-op setup'); exit 0 }
[Windows.Forms.Application]::EnableVisualStyles()
$font = New-Object Drawing.Font 'Segoe UI', 10
$form = New-Object Windows.Forms.Form -Property @{ Text = 'Nightreign Daybreak Co-op setup'; ClientSize = '760,560'; Font = $font; FormBorderStyle = 'FixedSingle'; MaximizeBox = $false; StartPosition = 'CenterScreen'; BackColor = 'White' }
function Add-Control($Type, $X, $Y, $W, $H, $Text) { $c = New-Object "Windows.Forms.$Type"; $c.SetBounds($X, $Y, $W, $H); $c.Text = $Text; $form.Controls.Add($c); $c }
$title = Add-Control Label 24 18 712 32 'Set up Daybreak co-op'; $title.Font = New-Object Drawing.Font 'Segoe UI Semibold', 15
$gameLabel = Add-Control Label 24 54 712 24 $(if ($problem) { $problem } else { "Nightreign found, with $($manifest.dlcName)." })
$gameLabel.ForeColor = if ($problem) { 'Firebrick' } else { 'DarkGreen' }
[void](Add-Control Label 24 86 712 44 "Mods you already have are found automatically. For the rest, open the page, sign in to Nexus and download the file named below. Leave it in Downloads.")
$rows = @{}; $y = 142
foreach ($m in $manifest.mods) {
    $n = Add-Control Label 24 ($y + 5) 176 24 $m.name; $n.Font = New-Object Drawing.Font 'Segoe UI Semibold', 10
    $s = Add-Control Label 204 ($y + 5) 392 24 'Checking...'; $s.AutoEllipsis = $true
    $b = Add-Control Button 604 $y 132 30 'Open page'; $b.Tag = $m.url; $b.AccessibleName = "Open download page for $($m.name)"; $b.Add_Click({ Start-Process $this.Tag })
    $rows[$m.id] = @{ Status = $s; Button = $b; Mod = $m }; $y += 38
}
$choose = Add-Control Button 24 ($y + 8) 270 32 'My mods are in another folder...'
[void](Add-Control Label 24 ($y + 59) 76 24 'Install to')
$targetBox = Add-Control TextBox 104 ($y + 56) 492 26 $Target
$browse = Add-Control Button 604 ($y + 54) 132 30 'Change...'
$bar = Add-Control ProgressBar 24 ($y + 100) 500 14 ''
$status = Add-Control Label 24 ($y + 120) 560 40 ''
$go = Add-Control Button 604 ($y + 96) 132 40 'Install'; $go.Enabled = $false; $form.AcceptButton = $go

$sync = [hashtable]::Synchronized(@{ Folders = $SearchFolders; Results = @{}; Stop = $false; Scans = 0 })
function Start-Background($Script, [object[]]$Arguments) { $p = [PowerShell]::Create(); [void]$p.AddScript($Script.ToString()); foreach ($a in $Arguments) { [void]$p.AddArgument($a) }; [void]$p.BeginInvoke(); $p }
$scan = Start-Background {
    param($here, $mods, $sync)
    . "$here\lib\Find.ps1"
    while (-not $sync.Stop) {
        try { $inv = Get-Inventory $sync.Folders; foreach ($m in $mods) { if ($sync.Stop) { break }; $res = Find-ModFile $m -Inventory $inv; $sync.Results[$m.id] = $res }; $sync.Scans++ } catch { $sync.ScanError = "$_" }
        Start-Sleep -Seconds 2
    }
} @($here, $manifest.mods, $sync)

$state = @{ Installing = $false }
function Update-Window {
    if ($state.Installing) {
        $bar.Value = [Math]::Min(100, [int]$sync.Percent); $status.Text = $sync.Text
        if ($sync.Result) {
            $state.Installing = $false
            if ($sync.Result -eq 'ok') {
                $bar.Value = 100; $status.Text = if ($sync.NoShortcut) { "Done, but the shortcut could not be made. Run Play Daybreak Co-op in $($targetBox.Text)" } else { 'Done. Use the "Nightreign Daybreak Co-op" shortcut on your desktop.' }; $go.Text = 'Close'; $go.Enabled = $true; $state.Finished = $true; $sync.Stop = $true
            } else { $bar.Value = 0; $status.ForeColor = 'Firebrick'; $status.Text = $sync.Error; $go.Enabled = $true; $choose.Enabled = $browse.Enabled = $targetBox.Enabled = $true }
        }
        return
    }
    if ($state.Finished) { return }
    $ready = 0
    foreach ($id in @($rows.Keys)) {
        $r = $sync.Results[$id]; if (-not $r) { continue }
        $w = $rows[$id]
        switch ($r.Status) {
            'Found' { $t = 'Ready'; $c = 'DarkGreen'; $ready++ }
            'Incomplete' { $t = 'Downloading...'; $c = 'DarkGoldenrod' }
            'WrongVersion' { $t = "Wrong version. Get $($w.Mod.want)"; $c = 'Firebrick' }
            default { $t = "Get $($w.Mod.want)"; $c = 'DimGray' }
        }
        if ($w.Status.Text -ne $t) { $w.Status.Text = $t; $w.Status.ForeColor = $c }
        $w.Button.Visible = $r.Status -ne 'Found'
    }
    $go.Enabled = $ready -eq $rows.Count -and -not $problem
}
$choose.Add_Click({ $d = New-Object Windows.Forms.FolderBrowserDialog; $d.Description = 'Choose the folder that has your downloaded or unzipped mods'; if ($d.ShowDialog() -eq 'OK') { $sync.Folders = @($sync.Folders) + $d.SelectedPath } })
$browse.Add_Click({ $d = New-Object Windows.Forms.FolderBrowserDialog; $d.Description = 'Choose where to put the Daybreak co-op folder'; if ($d.ShowDialog() -eq 'OK') { $targetBox.Text = [IO.Path]::Combine($d.SelectedPath, 'Nightreign Daybreak Co-op') } })
$go.Add_Click({
    if ($state.Finished) { $form.Close(); return }
    if (-not [IO.Path]::IsPathRooted($targetBox.Text)) { $status.ForeColor = 'Firebrick'; $status.Text = 'Enter a full folder path, such as D:\Games\Nightreign Daybreak Co-op.'; return }
    $files = @{}; foreach ($id in $rows.Keys) { $files[$id] = $sync.Results[$id] }
    $sync.Result = $null; $sync.Error = $null; $sync.Percent = 0; $sync.Text = 'Starting...'; $state.Installing = $true
    $status.ForeColor = 'Black'; $go.Enabled = $choose.Enabled = $browse.Enabled = $targetBox.Enabled = $false
    $state.Job = Start-Background $installJob @($here, $manifest, $files, $targetBox.Text, $game, $SaveDir, [bool]$NoShortcut, $sync)
})
$form.Add_FormClosing({ if ($state.Installing) { $_.Cancel = $true; $status.Text = 'Still installing. Please wait for it to finish.' } })
$timer = New-Object Windows.Forms.Timer -Property @{ Interval = 300 }
$timer.Add_Tick({
    Update-Window
    if ($Screenshot -and $sync.Scans -ge 1) { $bmp = New-Object Drawing.Bitmap $form.Width, $form.Height; $form.DrawToBitmap($bmp, (New-Object Drawing.Rectangle 0, 0, $form.Width, $form.Height)); $bmp.Save($Screenshot); $bmp.Dispose(); $form.Close() }
})
# Hide the console only once the window is ready, so earlier errors stay visible.
Add-Type -Namespace Coop -Name Win -MemberDefinition '[DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow(); [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);'
$form.Add_Shown({ [void][Coop.Win]::ShowWindow([Coop.Win]::GetConsoleWindow(), 0); $form.Activate() })
$timer.Start(); [void]$form.ShowDialog(); $sync.Stop = $true; $timer.Stop()
[Environment]::Exit(0)
