# Disables WinRM by removing listener and certificate
#
# Prevents sysprep from baking build-time identity into the image,
#  or leaving stale WinRM configuration if sysprep cleans up at least a part of WinRM setup.
#
# This script is uploaded to the VM and then executed as the last provisioner.
# WinRM teardown causes Packer to lose connection, but then sysprep at the end shutdowns the VM,
#  which Packer detects as successful build completion. Slight workaround is needed (just a delay)
#  to prevent Packer from shutting down the VM and continuing and converting it to template
#  shortly after it loses connection. Sysprep process still runs at that moment and have to finish
#  properly. Then it will shutdown the VM on its own. See build.pkr.hcl for details.
#
# Idea: https://hodgkins.io/blog/best-practices-with-packer-and-windows/#disable-winrm-on-build-completion-and-only-enable-it-on-first-boot

$ErrorActionPreference = 'Stop'

# EdgeUpdate registers Microsoft.MicrosoftEdge.Stable for the logged-on user only, and sysprep /generalize
# then fails (0x80073cf2: installed for a user, but not provisioned for all users). Stop it for this run only:
# the startup type and tasks stay, so clones keep updating Edge.
Get-Service edgeupdate, edgeupdatem -ErrorAction SilentlyContinue | Stop-Service -Force
Get-Process MicrosoftEdgeUpdate -ErrorAction SilentlyContinue | Stop-Process -Force
# Remove only apps installed for a user but not provisioned (the check sysprep fails on);
# removing all AppX packages breaks inbox apps. NonRemovable ones (e.g. DesktopAppInstaller on Server 2025)
# cannot be removed (0x80070032) and do not block sysprep. A failed removal only warns: sysprep itself reports
# a package that really blocks it.
$provisioned = (Get-AppxProvisionedPackage -Online).PackageName
Get-AppxPackage -AllUsers |
    Where-Object { $_.PackageFullName -notin $provisioned -and -not $_.IsFramework -and -not $_.NonRemovable -and $_.SignatureKind -ne 'System' } |
    ForEach-Object {
        $name = $_.PackageFullName
        Write-Host "Removing $name (installed for a user, not provisioned)"
        try { Remove-AppxPackage -Package $name -AllUsers }
        catch { Write-Warning "Could not remove ${name}: $($_.Exception.Message)" }
    }

Write-Host "Tearing down WinRM HTTPS listener and certificate..."
& winrm delete "winrm/config/Listener?Address=*+Transport=HTTPS" 2>$null
Get-ChildItem Cert:\LocalMachine\My | Where-Object { $_.Subject -match "CN=$env:COMPUTERNAME" } | Remove-Item -Force
Write-Host "WinRM HTTPS listener and certificate removed."

Write-Host "Performing sysprep..."
& "$env:WinDir\System32\Sysprep\sysprep.exe" /generalize /oobe /shutdown /quiet /unattend:C:\Windows\System32\Sysprep\unattend.xml

# At the end this script deletes itself, so that it's not left in the image.
Remove-Item -Path $MyInvocation.MyCommand.Path -Force -ErrorAction SilentlyContinue
