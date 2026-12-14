<#
.SYNOPSIS
    Moves the WinRE recovery partition behind C: to the new end of a grown disk and extends C:.
.DESCRIPTION
    Windows Server 2025 templates have a recovery partition right after C:. When a clone's disk is grown
    (e.g. 50 GB -> 300 GB), C: cannot be extended past it (Cloudbase-Init's ExtendVolumesPlugin fails too).
    Run once on the clone, after the disk was grown, as Administrator:
      1. reagentc /disable    - copies WinRE (winre.wim) back to C:\Windows\System32\Recovery
      2. deletes the old recovery partition behind C:
      3. extends C: to the end of the disk, minus the size of the new recovery partition
      4. creates the recovery partition at the end (type de94bba4-..., attributes 0x8000000000000001)
      5. reagentc /enable     - puts WinRE onto the new recovery partition
    -NoRecoveryPartition skips step 4: C: takes the whole disk and WinRE stays on C:, as on the
    Windows Server 2022 template.
    Based on the procedure of Microsoft KB5028997 (resizing the WinRE partition).
.EXAMPLE
    .\Move-RecoveryPartitionToEnd.ps1
    .\Move-RecoveryPartitionToEnd.ps1 -RecoverySizeMB 2048
    .\Move-RecoveryPartitionToEnd.ps1 -NoRecoveryPartition
#>
#Requires -RunAsAdministrator
param(
    [int]$RecoverySizeMB = 1024,
    [switch]$NoRecoveryPartition
)
$ErrorActionPreference = 'Stop'
$recoveryType = '{de94bba4-06d1-4d40-a16a-bfd50179d6ac}'

function Invoke-Diskpart([string[]]$Commands) {
    $file = New-TemporaryFile
    Set-Content -Path $file -Value $Commands -Encoding ASCII
    $out = diskpart /s $file
    $code = $LASTEXITCODE
    Remove-Item $file
    if ($code -ne 0) { throw "diskpart failed ($code):`n$($out -join "`n")" }
}

$os = Get-Partition -DriveLetter C
$disk = $os.DiskNumber
$after = @(Get-Partition -DiskNumber $disk | Where-Object { $_.Offset -gt $os.Offset })
$old = @($after | Where-Object GptType -eq $recoveryType)
if ($after.Count -ne $old.Count) {
    throw "Disk $disk has other partitions behind C: than recovery ones; refusing to touch it:`n$($after | Out-String)"
}

Write-Host '== WinRE before'; reagentc /info

# 1. WinRE back to C: (reagentc /disable moves winre.wim to C:\Windows\System32\Recovery)
reagentc /disable
if ($LASTEXITCODE -ne 0) { throw "reagentc /disable failed ($LASTEXITCODE)" }
if (-not (Test-Path -LiteralPath C:\Windows\System32\Recovery\Winre.wim -PathType Leaf)) {
    throw 'C:\Windows\System32\Recovery\Winre.wim is missing after reagentc /disable; stopping before deleting anything.'
}

# 2. Delete the old recovery partition(s) behind C: (override: they are protected)
foreach ($p in $old) {
    Write-Host "Deleting recovery partition $($p.PartitionNumber) ($([math]::Round($p.Size / 1MB)) MB)"
    Invoke-Diskpart @("select disk $disk", "select partition $($p.PartitionNumber)", 'delete partition override')
}
Update-HostStorageCache

# 3. Extend C:, leaving room for the new recovery partition
$max = (Get-PartitionSupportedSize -DriveLetter C).SizeMax
$target = if ($NoRecoveryPartition) { $max } else { $max - [int64]$RecoverySizeMB * 1MB }
if ($target -gt (Get-Partition -DriveLetter C).Size) {
    Write-Host ("Extending C: to {0:N1} GB" -f ($target / 1GB))
    Resize-Partition -DriveLetter C -Size $target
}
else { Write-Host 'C: already as large as possible' }

# 4. New recovery partition at the end of the disk
if (-not $NoRecoveryPartition) {
    Write-Host "Creating recovery partition at the end of disk $disk"
    Invoke-Diskpart @(
        "select disk $disk",
        'create partition primary',
        'format quick fs=ntfs label="Recovery"',
        'set id="de94bba4-06d1-4d40-a16a-bfd50179d6ac"',
        'gpt attributes=0x8000000000000001'
    )
}

# 5. WinRE on again (onto the recovery partition if there is one, otherwise it stays on C:)
reagentc /enable
if ($LASTEXITCODE -ne 0) { throw "reagentc /enable failed ($LASTEXITCODE)" }
Write-Host '== WinRE after'; reagentc /info
Get-Partition -DiskNumber $disk | Format-Table PartitionNumber, DriveLetter, @{ n = 'SizeGB'; e = { [math]::Round($_.Size / 1GB, 2) } }, GptType
