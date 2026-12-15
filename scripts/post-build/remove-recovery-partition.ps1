# Removes the recovery (WinRE) partition behind C: and keeps WinRE on C: instead
#
# Windows Server 2025 setup creates a recovery partition right after C:. In clones with a grown disk
#  it blocks extending C: (Cloudbase-Init's ExtendVolumesPlugin fails). Windows Server 2022 setup
#  creates none and keeps WinRE on C:; this makes the 2025 template the same:
#   1. reagentc /disable  - copies WinRE (winre.wim) back to C:\Windows\System32\Recovery
#   2. deletes the recovery partition(s) behind C:
#   3. extends C: to the end of the disk
#   4. reagentc /enable   - WinRE on again, now on C: (C:\Recovery\WindowsRE)

$ErrorActionPreference = 'Stop'
$recoveryType = '{de94bba4-06d1-4d40-a16a-bfd50179d6ac}'

$os = Get-Partition -DriveLetter C
$disk = $os.DiskNumber
$after = @(Get-Partition -DiskNumber $disk | Where-Object { $_.Offset -gt $os.Offset })
$recovery = @($after | Where-Object GptType -eq $recoveryType)
if ($after.Count -ne $recovery.Count) {
    throw "Disk $disk has other partitions behind C: than recovery ones; refusing to touch it:`n$($after | Out-String)"
}
if (-not $recovery) { Write-Host 'No recovery partition behind C:, nothing to do.'; reagentc /info; exit 0 }

Write-Host '== WinRE before'; reagentc /info

reagentc /disable
if ($LASTEXITCODE -ne 0) { throw "reagentc /disable failed ($LASTEXITCODE)" }
if (-not (Test-Path -LiteralPath C:\Windows\System32\Recovery\Winre.wim -PathType Leaf)) {
    throw 'C:\Windows\System32\Recovery\Winre.wim is missing after reagentc /disable; stopping before deleting anything.'
}

# Recovery partitions are protected: diskpart needs "override"
foreach ($p in $recovery) {
    Write-Host "Deleting recovery partition $($p.PartitionNumber) ($([math]::Round($p.Size / 1MB)) MB)"
    $file = New-TemporaryFile
    Set-Content -Path $file -Value "select disk $disk", "select partition $($p.PartitionNumber)", 'delete partition override' -Encoding ASCII
    $out = diskpart /s $file
    $code = $LASTEXITCODE
    Remove-Item $file
    if ($code -ne 0) { throw "diskpart failed ($code):`n$($out -join "`n")" }
}
Update-HostStorageCache

$max = (Get-PartitionSupportedSize -DriveLetter C).SizeMax
if ($max -gt (Get-Partition -DriveLetter C).Size) {
    Write-Host ("Extending C: to {0:N1} GB" -f ($max / 1GB))
    Resize-Partition -DriveLetter C -Size $max
}

reagentc /enable
if ($LASTEXITCODE -ne 0) { throw "reagentc /enable failed ($LASTEXITCODE)" }
Write-Host '== WinRE after'; reagentc /info
Get-Partition -DiskNumber $disk | Format-Table PartitionNumber, DriveLetter, @{ n = 'SizeGB'; e = { [math]::Round($_.Size / 1GB, 2) } }, GptType
