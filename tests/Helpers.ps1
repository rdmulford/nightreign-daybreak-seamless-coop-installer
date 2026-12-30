Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
function New-TestDir { $p = Join-Path $env:TEMP ('nrdc test ' + [guid]::NewGuid().ToString('N').Substring(0,8)); [void](New-Item -ItemType Directory $p); $p }
function Set-File($Path, $Text) { [void][IO.Directory]::CreateDirectory((Split-Path $Path)); [IO.File]::WriteAllText($Path, $Text) }
# A tiny mod: zip + matching manifest entry + file list
function New-FakeMod($Dir, $Id, [hashtable]$Files, $Prefix, $Dest, $Key) {
    $src = Join-Path $Dir "src-$Id"; $rows = @()
    foreach ($k in $Files.Keys) {
        $f = Join-Path $src ($Prefix + $k); Set-File $f $Files[$k]
        $rows += [pscustomobject]@{ src=$k; dst=$Dest+$k; size=(Get-Item -LiteralPath $f).Length; sha256=(Get-FileHash -LiteralPath $f).Hash }
    }
    [void][IO.Directory]::CreateDirectory("$Dir\files"); $rows | Export-Csv "$Dir\files\$Id.csv" -NoTypeInformation
    $zip = Join-Path $Dir "$Id.zip"; [IO.Compression.ZipFile]::CreateFromDirectory($src, $zip)
    # .NET Framework writes backslashes into zip names; real downloads use forward slashes
    $z = [IO.Compression.ZipFile]::Open($zip, 'Update')
    foreach ($e in @($z.Entries | Where-Object { $_.FullName.Contains('\') })) {
        $n = $z.CreateEntry($e.FullName.Replace('\','/')); $i=$e.Open(); $o=$n.Open(); $i.CopyTo($o); $o.Close(); $i.Close(); $e.Delete()
    }
    $z.Dispose()
    $kr = $rows | Where-Object src -eq $Key
    [pscustomobject]@{ id=$Id; name=$Id; version='1'; want="$Id 1"; url="https://example.test/$Id"; pattern="^$Id"; archivePrefix=$Prefix
        archiveSize=(Get-Item $zip).Length; archiveSha256=(Get-FileHash $zip).Hash; keyFile=$Key; keySize=$kr.size; keySha256=$kr.sha256; zip=$zip; srcRoot=(Join-Path $src $Prefix) }
}
