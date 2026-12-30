$here = Split-Path $MyInvocation.MyCommand.Path; . "$here\Helpers.ps1"; . "$here\..\installer\lib\Find.ps1"
Describe 'Find-Nightreign' {
    $steam = New-TestDir; $lib = Join-Path $steam 'Other Drive\Steam Library'
    $game = "$lib\steamapps\common\ELDEN RING NIGHTREIGN\Game"
    [void][IO.Directory]::CreateDirectory($game); Copy-Item "$env:WINDIR\System32\where.exe" "$game\nightreign.exe"
    Set-File "$steam\steamapps\libraryfolders.vdf" ('"libraryfolders" { "0" { "path" "' + $steam.Replace('\','\\') + '" } "1" { "path" "' + $lib.Replace('\','\\') + '" } }')
    $acf = '"AppState" { "installdir" "ELDEN RING NIGHTREIGN" "InstalledDepots" { DLC } }'
    It 'finds the game in a second library with spaces in the path' {
        Set-File "$lib\steamapps\appmanifest_2622380.acf" $acf.Replace('DLC','"3531720" { "dlcappid"		"3531720" }')
        $r = Find-Nightreign -SteamPath $steam
        $r.Path | Should Be $game; $r.HasDlc | Should Be $true; $r.Version | Should Match '^\d+\.\d+\.\d+\.\d+$'
    }
    It 'reports missing DLC' { Set-File "$lib\steamapps\appmanifest_2622380.acf" $acf.Replace('DLC',''); (Find-Nightreign -SteamPath $steam).HasDlc | Should Be $false }
    It 'returns null when the game is not installed' { Remove-Item "$lib\steamapps\appmanifest_2622380.acf"; Find-Nightreign -SteamPath $steam | Should BeNullOrEmpty }
    It 'returns null when Steam is missing' { Find-Nightreign -SteamPath 'Q:\nope' | Should BeNullOrEmpty }
    Remove-Item -LiteralPath $steam -Recurse -Force
}
Describe 'Find-ModFile' {
    $w = New-TestDir; $m = New-FakeMod $w 'alpha' @{ 'dll/a.dll'='AAAA'; 'b.txt'='bb' } 'Alpha/' 'x/' 'dll/a.dll'
    It 'finds a renamed archive' { $d=New-TestDir; Copy-Item $m.zip "$d\my stuff.zip"; $r=Find-ModFile $m @($d); $r.Status | Should Be 'Found'; $r.Path | Should Be "$d\my stuff.zip"; $r.Kind | Should Be 'Archive'; Remove-Item $d -Recurse }
    It 'finds an extracted folder, even renamed and nested' { $d=New-TestDir; [void](New-Item -ItemType Directory "$d\mods"); Copy-Item $m.srcRoot "$d\mods\Renamed [v1]" -Recurse; $r=Find-ModFile $m @($d); $r.Status | Should Be 'Found'; $r.Path | Should Be "$d\mods\Renamed [v1]"; $r.Kind | Should Be 'Folder'; Remove-Item -LiteralPath $d -Recurse }
    It 'finds it when the chosen folder is the mod folder itself' { (Find-ModFile $m @($m.srcRoot)).Status | Should Be 'Found' }
    It 'flags a wrong version' { $d=New-TestDir; Set-File "$d\Alpha 0.9.zip" 'old'; (Find-ModFile $m @($d)).Status | Should Be 'WrongVersion'; Remove-Item $d -Recurse }
    It 'prefers the right version over a wrong one' { $d=New-TestDir; Set-File "$d\Alpha 0.9.zip" 'old'; Copy-Item $m.zip "$d\Alpha 1.zip"; (Find-ModFile $m @($d)).Status | Should Be 'Found'; Remove-Item $d -Recurse }
    It 'rejects a same-size file with different contents' { $d=New-TestDir; $b=[IO.File]::ReadAllBytes($m.zip); $b[40]=$b[40] -bxor 1; [IO.File]::WriteAllBytes("$d\Alpha 1.zip",$b); (Find-ModFile $m @($d)).Status | Should Be 'WrongVersion'; Remove-Item $d -Recurse }
    foreach ($n in 'Unconfirmed 12345.crdownload','Alpha 1.zip.part','Alpha 1.zip.crdownload') { It "treats $n as still downloading" { $d=New-TestDir; Copy-Item $m.zip "$d\$n"; (Find-ModFile $m @($d)).Status | Should Be 'Incomplete'; Remove-Item $d -Recurse } }
    It 'treats a file still being written as downloading' { $d=New-TestDir; Copy-Item $m.zip "$d\Alpha 1.zip"; $h=[IO.File]::Open("$d\Alpha 1.zip",'Open','ReadWrite','None'); try { (Find-ModFile $m @($d)).Status | Should Be 'Incomplete' } finally { $h.Close() }; Remove-Item $d -Recurse }
    It 'treats an empty placeholder as still downloading' { $d=New-TestDir; Set-File "$d\Alpha 1.zip" ''; (Find-ModFile $m @($d)).Status | Should Be 'Incomplete'; Remove-Item $d -Recurse }
    It 'does not follow junctions' { $d=New-TestDir; $o=New-TestDir; Copy-Item $m.zip $o; cmd /c mklink /J "$d\link" "$o" | Out-Null; (Find-ModFile $m @($d)).Status | Should Be 'Missing'; [IO.Directory]::Delete("$d\link"); Remove-Item $d,$o -Recurse }
    It 'looks inside OneDrive style folders, which are reparse points but not links' { Test-IsLink ([pscustomobject]@{ FullName='Q:\x'; Attributes=[IO.FileAttributes]'Directory,ReparsePoint' }) | Should Be $false }
    It 'reports nothing found, and tolerates missing folders' { $d=New-TestDir; (Find-ModFile $m @($d,'Q:\nope')).Status | Should Be 'Missing'; Remove-Item $d -Recurse }
    Remove-Item -LiteralPath $w -Recurse -Force
}
Describe 'Get-DefaultSearchFolders' {
    It 'uses the installer folder first and the Windows Downloads location' {
        Mock Get-DownloadsPath { 'D:\OneDrive\My Downloads' }
        $r = Get-DefaultSearchFolders 'C:\inst'; $r[0] | Should Be 'C:\inst'; $r[1] | Should Be 'D:\OneDrive\My Downloads'
    }
}
Describe 'Get-DownloadsPath' {
    It 'reads a real Downloads path' { [IO.Directory]::Exists((Get-DownloadsPath)) | Should Be $true }
}
Describe 'manifest patterns' {
    $man = Get-Content "$here\..\installer\manifest.json" -Raw | ConvertFrom-Json
    $names = @{ daybreak='Daybreak 2.1.9.zip'; seamless='Nightreign Seamless Co-op v1.1.1-3.zip'; sixplayer='Nightreign 6 Player Fixes-596.zip'; revenant='RevenantFix 1.0.0.zip'; sixui='SixUI 1057 1.0.0.zip'; sixuidaybreak='SixUI Daybreak 2.1.9 Patch 1.0.0.zip' }
    foreach ($id in $names.Keys) { It "only $id claims '$($names[$id])'" { $hit=@($man.mods | Where-Object { $names[$id] -match $_.pattern } | ForEach-Object id); ($hit -join ',') | Should Be $id } }
}
