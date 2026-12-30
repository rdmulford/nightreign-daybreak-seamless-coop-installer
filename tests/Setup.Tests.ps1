$here = Split-Path $MyInvocation.MyCommand.Path; . "$here\Helpers.ps1"; . "$here\..\installer\lib\Setup.ps1"
function Get-Tree($Dir) { @(Get-ChildItem -LiteralPath $Dir -Recurse -File | ForEach-Object { $_.FullName.Substring($Dir.Length) + '=' + (Get-FileHash -LiteralPath $_.FullName).Hash } | Sort-Object) -join "`n" }
Describe 'Backup-Saves' {
    $w = New-TestDir; Set-File "$w\saves\123\NR0000.sl2" 'one'; Set-File "$w\saves\123\NR0000.co2" 'two'
    It 'copies every save exactly' { $b = Backup-Saves "$w\saves" "$w\bk"; Get-Tree $b | Should Be (Get-Tree "$w\saves") }
    It 'never overwrites an earlier backup' { $a = Backup-Saves "$w\saves" "$w\bk"; $b = Backup-Saves "$w\saves" "$w\bk"; $a | Should Not Be $b }
    It 'returns nothing when there are no saves' { Backup-Saves "$w\none" "$w\bk" | Should BeNullOrEmpty }
    Remove-Item -LiteralPath $w -Recurse -Force
}
Describe 'Install-Setup and Uninstall-Setup' {
    $w = New-TestDir; $game = "$w\Steam\Game"; Set-File "$game\nightreign.exe" 'exe'; Set-File "$w\saves\1\NR0000.db2" 'progress'
    $a = New-FakeMod $w 'alpha' @{ 'dll/a.dll'='AAAA'; '!README [x].txt'='hello' } 'Alpha/' 'x/' 'dll/a.dll'
    $b = New-FakeMod $w 'beta' @{ 'b.dll'='BBBB' } '' '' 'b.dll'
    Copy-Item "$here\..\installer\files\*" "$w\files" -Exclude *.csv -Recurse
    $man = [pscustomobject]@{ setupVersion='1'; me3Zip='me3-windows-amd64.zip'; me3Sha256=(Get-Content "$here\..\installer\manifest.json" -Raw | ConvertFrom-Json).me3Sha256; mods=@($a,$b) }
    Copy-Item "$here\..\installer\me3-windows-amd64.zip" $w; Copy-Item "$here\..\installer\lib" "$w\lib" -Recurse
    $zips = @{ alpha=@{Path=$a.zip;Kind='Archive'}; beta=@{Path=$b.zip;Kind='Archive'} }
    $t = "$w\My Games\Daybreak Co-op"; $gameBefore = Get-Tree $game; $dlBefore = (Get-FileHash $a.zip).Hash
    $go = { param($files=$zips,$target=$t) Install-Setup -Manifest $man -Files $files -Target $target -InstallerDir $w -GameDir $game }
    It 'stops before copying when the disk is too full' { Mock Get-FreeBytes { 10 }; { & $go } | Should Throw 'space'; Test-Path -LiteralPath "$t.partial" | Should Be $false; Test-Path -LiteralPath $t | Should Be $false }
    It 'installs mods, me3, profile and settings' {
        Mock Get-FreeBytes { 1TB }; & $go
        [IO.File]::ReadAllText("$t\x\dll\a.dll") | Should Be 'AAAA'; [IO.File]::ReadAllText("$t\x\!README [x].txt") | Should Be 'hello'; [IO.File]::ReadAllText("$t\b.dll") | Should Be 'BBBB'
        foreach ($f in 'me3\bin\me3.exe','daybreak-coop.me3','Play Daybreak Co-op.cmd','Uninstall Daybreak Co-op.cmd') { Test-Path -LiteralPath "$t\$f" | Should Be $true }
        (Get-Content "$t\dll\SeamlessCoop\nrsc_settings.ini") -contains 'save_file_extension = db2' | Should Be $true
        Test-Path -LiteralPath "$t.partial" | Should Be $false
    }
    It 'gives the same result from extracted folders' { Mock Get-FreeBytes { 1TB }; $t2="$w\two"; & $go @{ alpha=@{Path=$a.srcRoot;Kind='Folder'}; beta=@{Path=$b.srcRoot;Kind='Folder'} } $t2; Remove-Item "$t2\install.json"; $x=Get-Tree $t2; $keep=[IO.File]::ReadAllText("$t\install.json"); Remove-Item "$t\install.json"; $y=Get-Tree $t; [IO.File]::WriteAllText("$t\install.json",$keep); $x | Should Be $y }
    It 'rejects an extracted folder with a changed or missing file' {
        Mock Get-FreeBytes { 1TB }; Copy-Item $a.srcRoot "$w\bad" -Recurse; Set-File "$w\bad\!README [x].txt" 'HELLO'
        { & $go @{ alpha=@{Path="$w\bad";Kind='Folder'}; beta=$zips.beta } "$w\three" } | Should Throw 'different'; Remove-Item -LiteralPath "$w\bad\!README [x].txt"
        { & $go @{ alpha=@{Path="$w\bad";Kind='Folder'}; beta=$zips.beta } "$w\three" } | Should Throw 'missing'; Test-Path "$w\three" | Should Be $false }
    It 'recovers from an interrupted install' { Mock Get-FreeBytes { 1TB }; $t4="$w\four"; Set-File "$t4.partial\.daybreak-coop" ''; Set-File "$t4.partial\junk.bin" 'half'; & $go $zips $t4; Test-Path "$t4\junk.bin" | Should Be $false; Test-Path "$t4\b.dll" | Should Be $true; Test-Path "$t4.partial" | Should Be $false }
    It 'can be run again, keeping reconnect data and files the player added' {
        Mock Get-FreeBytes { 1TB }; Set-File "$t\dll\RevenantFix\RevenantFixReconnect.ini" 'me'; Set-File "$t\dll\mine.txt" 'mine'; Set-File "$t\b.dll" 'broken'; & $go
        [IO.File]::ReadAllText("$t\b.dll") | Should Be 'BBBB'; [IO.File]::ReadAllText("$t\dll\RevenantFix\RevenantFixReconnect.ini") | Should Be 'me'
        @(Get-ChildItem -LiteralPath "$w\My Games" -Recurse -Filter mine.txt).Count | Should Be 1 }
    It 'refuses the game folder and folders with other things in them' { Mock Get-FreeBytes { 1TB }; { & $go $zips "$game\mods" } | Should Throw 'game folder'; Set-File "$w\photos\cat.jpg" 'x'; { & $go $zips "$w\photos" } | Should Throw 'other files'; Test-Path "$w\photos\cat.jpg" | Should Be $true }
    It 'notices a file removed during the install, and names antivirus' { Mock Get-FreeBytes { 1TB }; $t5="$w\five"; { Install-Setup -Manifest $man -Files $zips -Target $t5 -InstallerDir $w -GameDir $game -Progress { param($d,$n,$x) if ($x -eq 'Finishing') { [IO.File]::Delete("$w\five.partial\b.dll") } } } | Should Throw 'antivirus'; Test-Path $t5 | Should Be $false }
    It 'cleans up after a failed install' { Test-Path "$w\five.partial" | Should Be $false }
    It 'checks the folder before anything is written' { { Assert-Target "$game\mods" $game } | Should Throw 'game folder'; { Assert-Target "$w\five" $game } | Should Not Throw }
    Context 'game running' {
        It 'will not uninstall while the game is running' { Mock Get-Process { 1 } -ParameterFilter { $Name -eq 'nightreign' }; { Uninstall-Setup $t } | Should Throw 'Close Nightreign'; Test-Path "$t\b.dll" | Should Be $true }
    }
    It 'makes a shortcut to the play script' { $l = New-PlayShortcut $t "$w\Desk top"; $s=(New-Object -ComObject WScript.Shell).CreateShortcut($l); $s.TargetPath | Should Be "$t\Play Daybreak Co-op.cmd"; $s.WorkingDirectory | Should Be $t }
    It 'uninstalls only its own files' {
        Set-File "$t\logs\chance.log" 'l'; Set-File "$t\keep me.txt" 'mine'; Uninstall-Setup $t
        @(Get-ChildItem -LiteralPath $t -Recurse -File).Name -join ',' | Should Be 'keep me.txt'; Test-Path "$w\Desk top\Nightreign Daybreak Co-op.lnk" | Should Be $false
        [IO.File]::ReadAllText("$w\saves\1\NR0000.db2") | Should Be 'progress'; (Get-FileHash $a.zip).Hash | Should Be $dlBefore }
    It 'refuses to uninstall a folder it did not make' { { Uninstall-Setup "$w\photos" } | Should Throw 'not a Daybreak Co-op'; Test-Path "$w\photos\cat.jpg" | Should Be $true }
    It 'never touched the game folder' { Get-Tree $game | Should Be $gameBefore }
    Remove-Item -LiteralPath $w -Recurse -Force
}
