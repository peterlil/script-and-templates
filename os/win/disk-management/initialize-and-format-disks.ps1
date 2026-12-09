#=================================================================================
# Initializes disk 10 and disk 11 with GPT partition style, creates a single
# partition spanning the full disk, and formats it with NTFS using a 64 KB
# allocation unit size. Disk 10 is labeled "ib-data" and disk 11 "ib-log".
# Optional drive letters can be assigned per disk (set DriveLetter to $null to auto-assign).
#
# Run as Administrator.
#=================================================================================

$disks = @(
    @{ Number = 10; Label = 'ib-data'; DriveLetter = 'K' },
    @{ Number = 11; Label = 'ib-log';  DriveLetter = 'L' }
)

$isAdmin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).
    IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if (-not $isAdmin) {
    throw "This script must be run from an elevated PowerShell session (Run as Administrator)."
}

foreach ($entry in $disks) {
    $diskNumber = $entry.Number
    $label      = $entry.Label
    $driveLetter = $entry.DriveLetter
    $requestedDriveLetter = $null

    if (-not [string]::IsNullOrWhiteSpace($driveLetter)) {
        $requestedDriveLetter = $driveLetter.Trim().TrimEnd(':').ToUpperInvariant()
        if ($requestedDriveLetter.Length -ne 1 -or $requestedDriveLetter -notmatch '^[A-Z]$') {
            throw "Invalid DriveLetter '$driveLetter' for disk $diskNumber. Use a single letter like 'K'."
        }
    }

    Write-Host "Processing disk $diskNumber ($label)..."

    $disk = Get-Disk -Number $diskNumber -ErrorAction Stop

    if ($disk.PartitionStyle -ne 'RAW') {
        Write-Warning "Disk $diskNumber is already initialized ($($disk.PartitionStyle)). Skipping."
        continue
    }

    try {
        # Initialize with GPT and create one full-size partition.
        $initializedDisk = Initialize-Disk -Number $diskNumber -PartitionStyle GPT -PassThru -ErrorAction Stop

        $newPartitionParams = @{
            DiskNumber     = $initializedDisk.Number
            UseMaximumSize = $true
            ErrorAction    = 'Stop'
        }

        $newPartitionParams.AssignDriveLetter = $true

        $partition = New-Partition @newPartitionParams

        if ($requestedDriveLetter) {
            $existingVolume = Get-Volume -DriveLetter $requestedDriveLetter -ErrorAction SilentlyContinue
            if ($existingVolume) {
                throw "Drive letter $requestedDriveLetter is already in use."
            }

            if ($partition.DriveLetter -ne $requestedDriveLetter) {
                Set-Partition -DiskNumber $partition.DiskNumber `
                              -PartitionNumber $partition.PartitionNumber `
                              -NewDriveLetter $requestedDriveLetter `
                              -ErrorAction Stop | Out-Null

                $partition = Get-Partition -DiskNumber $partition.DiskNumber `
                                           -PartitionNumber $partition.PartitionNumber `
                                           -ErrorAction Stop
            }
        }

        Format-Volume -Partition $partition `
                      -FileSystem NTFS `
                      -AllocationUnitSize 65536 `
                      -NewFileSystemLabel $label `
                      -Confirm:$false `
                      -ErrorAction Stop | Out-Null

        $assignedDrive = if ($partition.DriveLetter) { "$($partition.DriveLetter):" } else { '<none>' }
        Write-Host "Disk $diskNumber initialized, partitioned, and formatted as '$label' on drive $assignedDrive."
    }
    catch {
        Write-Error "Failed processing disk $diskNumber ($label): $($_.Exception.Message)"
    }
}
