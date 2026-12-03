param(
    [string]$Source,
    [string]$Image
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
if (!$Source) { $Source = Join-Path $projectRoot 'exchange' }
if (!$Image) { $Image = Join-Path $projectRoot 'fat12.img' }
if (!(Test-Path -LiteralPath $Source)) {
    [void](New-Item -ItemType Directory -Path $Source)
}
$Source = (Resolve-Path -LiteralPath $Source).Path
$Image = [IO.Path]::GetFullPath($Image)
if ($Image.StartsWith($Source + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
    throw 'The output image must be outside the input folder.'
}

# An 8 MiB superfloppy: 512-byte sectors, eight sectors per cluster.
# 2042 data clusters make this FAT12 by cluster count, not by its label.
$script:sectorCount = 16384
$script:clusterBytes = 4096
$script:fatSectors = 6
$script:rootEntries = 512
$script:rootSector = 13
$script:dataSector = 45
$script:clusterCount = 2042
$script:nextCluster = 2
$script:nodes = [Collections.Generic.List[object]]::new()
$script:bytes = [byte[]]::new($script:sectorCount * 512)
$script:fat = [byte[]]::new($script:fatSectors * 512)

function Set-U16([byte[]]$Buffer, [int]$Offset, [int]$Value) {
    [Array]::Copy([BitConverter]::GetBytes([uint16]$Value), 0, $Buffer, $Offset, 2)
}
function Set-U32([byte[]]$Buffer, [int]$Offset, [uint32]$Value) {
    [Array]::Copy([BitConverter]::GetBytes($Value), 0, $Buffer, $Offset, 4)
}
function Set-Text([byte[]]$Buffer, [int]$Offset, [string]$Text) {
    $encoded = [Text.Encoding]::ASCII.GetBytes($Text)
    [Array]::Copy($encoded, 0, $Buffer, $Offset, $encoded.Length)
}
function Set-Link([int]$Cluster, [int]$Next) {
    $offset = $Cluster + [int][Math]::Floor($Cluster / 2)
    $value = [int]$script:fat[$offset] -bor ([int]$script:fat[$offset + 1] -shl 8)
    if ($Cluster -band 1) { $value = ($value -band 15) -bor ($Next -shl 4) }
    else { $value = ($value -band 61440) -bor $Next }
    $script:fat[$offset] = [byte]($value -band 255)
    $script:fat[$offset + 1] = [byte](($value -shr 8) -band 255)
}
function Read-Tree([string]$Path, [string]$Name, $Parent) {
    $node = [pscustomobject]@{
        Name = $Name; Directory = $true; Parent = $Parent
        Children = [Collections.Generic.List[object]]::new()
        Length = 0; First = 0; Clusters = 0; Path = $Path
    }
    $names = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($item in (Get-ChildItem -LiteralPath $Path -Force | Sort-Object Name)) {
        if (!$names.Add($item.Name)) { throw "Duplicate DOS name: $($item.Name)" }
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw "Links are not followed: $($item.FullName)"
        }
        if ($item.Name -notmatch '^[A-Za-z0-9_~!#%&@()-]{1,8}(\.[A-Za-z0-9_~!#%&@()-]{1,3})?$') {
            throw "Use a DOS 8.3 name (for example HELLO.COM): $($item.Name)"
        }
        if ($item.PSIsContainer -and $item.Name.Contains('.')) {
            throw "Use a directory name of up to eight characters without a dot: $($item.Name)"
        }
        if ($script:nodes.Count -ge 1024) { throw 'At most 1024 files and directories are supported.' }
        if ($item.PSIsContainer) {
            $child = Read-Tree $item.FullName $item.Name.ToUpperInvariant() $node
        }
        else {
            if ($item.Length -gt 4194304) { throw "File exceeds the current 4 MiB transfer limit: $($item.Name)" }
            $child = [pscustomobject]@{
                Name = $item.Name.ToUpperInvariant(); Directory = $false; Parent = $node
                Children = $null; Length = [int]$item.Length; First = 0; Clusters = 0; Path = $item.FullName
            }
        }
        [void]$node.Children.Add($child)
        [void]$script:nodes.Add($child)
        if ($script:nodes.Count -gt 1024) { throw 'At most 1024 files and directories are supported.' }
    }
    return $node
}
function Allocate($Node) {
    $length = $Node.Length
    if ($Node.Directory) { $length = ($Node.Children.Count + 2) * 32 }
    $count = [int][Math]::Ceiling($length / $script:clusterBytes)
    if (!$count) { return }
    if (($script:nextCluster + $count) -gt ($script:clusterCount + 2)) {
        throw 'Files do not fit on the 8 MiB exchange image.'
    }
    $Node.First = $script:nextCluster
    $Node.Clusters = $count
    for ($index = 0; $index -lt $count; $index++) {
        $cluster = $script:nextCluster++
        $next = $cluster + 1
        if ($index -eq ($count - 1)) { $next = 4095 }
        Set-Link $cluster $next
    }
}
function Put-Entry([int]$Offset, [string]$Name, [int]$Cluster, [int]$Length, [bool]$Directory) {
    if ($Name -eq '.' -or $Name -eq '..') { $short = $Name.PadRight(11) }
    else {
        $parts = $Name.Split('.')
        $extension = ''
        if ($parts.Length -eq 2) { $extension = $parts[1] }
        $short = $parts[0].PadRight(8) + $extension.PadRight(3)
    }
    Set-Text $script:bytes $Offset $short
    $script:bytes[$Offset + 11] = 32
    if ($Directory) { $script:bytes[$Offset + 11] = 16 }
    $now = [DateTime]::Now
    $year = [Math]::Max(1980, [Math]::Min(2107, $now.Year))
    $date = (($year - 1980) -shl 9) -bor ($now.Month -shl 5) -bor $now.Day
    $time = ($now.Hour -shl 11) -bor ($now.Minute -shl 5) -bor [int][Math]::Floor($now.Second / 2)
    Set-U16 $script:bytes ($Offset + 22) $time
    Set-U16 $script:bytes ($Offset + 24) $date
    Set-U16 $script:bytes ($Offset + 26) $Cluster
    Set-U32 $script:bytes ($Offset + 28) $Length
}

$root = Read-Tree $Source '' $null
if ($root.Children.Count -gt $script:rootEntries) { throw 'Too many entries in the root directory.' }
foreach ($node in $script:nodes) { Allocate $node }

$script:bytes[0] = 235; $script:bytes[1] = 60; $script:bytes[2] = 144
Set-Text $script:bytes 3 'FLOPPY  '
Set-U16 $script:bytes 11 512
$script:bytes[13] = 8
Set-U16 $script:bytes 14 1
$script:bytes[16] = 2
Set-U16 $script:bytes 17 $script:rootEntries
Set-U16 $script:bytes 19 $script:sectorCount
$script:bytes[21] = 248
Set-U16 $script:bytes 22 $script:fatSectors
Set-U16 $script:bytes 24 32
Set-U16 $script:bytes 26 16
$script:bytes[36] = 128; $script:bytes[38] = 41
Set-U32 $script:bytes 39 1179406160
Set-Text $script:bytes 43 'FLOPPY_XCHG'
Set-Text $script:bytes 54 'FAT12   '
$script:bytes[510] = 85; $script:bytes[511] = 170
$script:fat[0] = 248; $script:fat[1] = 255; $script:fat[2] = 255

foreach ($node in (@($root) + $script:nodes.ToArray())) {
    if ($node -eq $root) { $offset = $script:rootSector * 512 }
    elseif ($node.First) { $offset = $script:dataSector * 512 + ($node.First - 2) * $script:clusterBytes }
    else { continue }
    if ($node.Directory) {
        if ($node -ne $root) {
            Put-Entry $offset '.' $node.First 0 $true
            Put-Entry ($offset + 32) '..' $node.Parent.First 0 $true
            $offset += 64
        }
        foreach ($child in $node.Children) {
            Put-Entry $offset $child.Name $child.First $child.Length $child.Directory
            $offset += 32
        }
    }
    else {
        $data = [IO.File]::ReadAllBytes($node.Path)
        if ($data.Length -ne $node.Length) { throw "Input changed during transfer: $($node.Name)" }
        [Array]::Copy($data, 0, $script:bytes, $offset, $data.Length)
    }
}
[Array]::Copy($script:fat, 0, $script:bytes, 512, $script:fat.Length)
[Array]::Copy($script:fat, 0, $script:bytes, (1 + $script:fatSectors) * 512, $script:fat.Length)

# Exclusive access rejects a QEMU-mounted image. Build everything before writing.
$stream = $null
$old = $null
$existed = [IO.File]::Exists($Image)
$wrote = $false
try {
    $mode = [IO.FileMode]::CreateNew
    if ($existed) { $mode = [IO.FileMode]::Open }
    $stream = [IO.File]::Open($Image, $mode, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    if ($existed) {
        if ($stream.Length -ne 8388608) { throw 'The existing target is not an 8 MiB exchange image.' }
        $old = [byte[]]::new([int]$stream.Length)
        $position = 0
        while ($position -lt $old.Length) {
            $read = $stream.Read($old, $position, $old.Length - $position)
            if (!$read) { throw 'Cannot read the existing image for rollback.' }
            $position += $read
        }
    }
    if ($existed -and ([Text.Encoding]::ASCII.GetString($old, 3, 8) -ne 'FLOPPY  ')) {
        throw 'Refusing to overwrite an image not created by this transfer tool.'
    }
    $stream.Position = 0
    $wrote = $true
    $stream.Write($script:bytes, 0, $script:bytes.Length)
    $stream.SetLength($script:bytes.Length)
    $stream.Flush($true)
}
catch {
    if ($wrote -and $stream -and $old) {
        $stream.Position = 0; $stream.Write($old, 0, $old.Length)
        $stream.SetLength($old.Length); $stream.Flush($true)
    }
    throw
}
finally { if ($stream) { $stream.Dispose() } }
Write-Host "Created FAT12 exchange image: $Image"
Write-Host "Copied $($script:nodes.Count) files/directories from: $Source"
Write-Host 'Start run.bat and open the added FAT12 disk in FloFile.'
