#=================================================================================
# This script enumerates all physical disks on a Windows system and maps them to
# their partitions and logical drive letters (e.g. C:, D:). For each disk/partition
# combination it reports SCSI addressing (Bus, Port, TargetId, LUN), which on Azure
# VMs lets you correlate a Windows disk directly to an Azure-assigned LUN number.
# The output is a flat table sorted by disk index, showing disk size, partition name,
# partition size, and whether the partition is a boot partition.
#=================================================================================

# Load the disk, partition and logical disk information
$diskDrives = Get-CimInstance -Class Win32_DiskDrive | Sort-Object -Property DeviceID
$diskDriveToDiskPartitionMappings = Get-CimInstance -Class Win32_DiskDriveToDiskPartition
$diskPartitions = Get-CimInstance -Class Win32_DiskPartition
$logicalDiskToPartitionMappings = Get-CimInstance -Class Win32_LogicalDiskToPartition
$logicalDisks = Get-CimInstance -Class Win32_LogicalDisk

# Not sure if Win32_Volume is depricated or not. It's the only place I found the name on the system reserved 
# partitions, but right now it's not being used.
#$volumes = Get-CimInstance -Class Win32_Volume

$list = $diskDrives | ForEach-Object {
  $diskDrive = $_
  if ($_)
  {
    # Get partition mappings for the current drive
    $diskDriveToDiskPartitionMapping = $diskDriveToDiskPartitionMappings |
      Where-Object { $_.Antecedent.DeviceID -eq $diskDrive.DeviceID }
      
    if($diskDriveToDiskPartitionMapping) {
      $diskDriveToDiskPartitionMapping | ForEach-Object {
        $partitionMapping = $_
        $diskPartition = $diskPartitions | 
          Where-Object { $_.Name -eq $partitionMapping.Dependent.DeviceID }

        $logicalDiskToPartitionMapping = $logicalDiskToPartitionMappings |
            Where-Object { $_.Antecedent.DeviceID -eq $partitionMapping.Dependent.DeviceID }
        
        if($logicalDiskToPartitionMapping) {
          $logicalDisk = $logicalDisks |
            Where-Object {$_.DeviceID -eq $logicalDiskToPartitionMapping.Dependent.DeviceID}
        }

        if($logicalDisk.DeviceID)
        {
            $deviceId = $logicalDisk.DeviceID
        }
        New-Object -TypeName PSObject -Property @{
          DeviceId = $deviceId
          LUN = $DiskDrive.SCSILogicalUnit
          SCSIBus = $DiskDrive.SCSIBus
          SCSIPort = $DiskDrive.SCSIPort
          SCSITargetId = $DiskDrive.SCSITargetId
          SCSILogicalUnit = $DiskDrive.SCSILogicalUnit
          DiskIndex = $DiskDrive.Index
          DiskPartitions = $DiskDrive.Partitions
          DiskInterfaceType = $DiskDrive.InterfaceType
          DiskSize = $DiskDrive.Size
          DiskSizeGB = [math]::Round($DiskDrive.Size / (1024*1024*1024))
          DiskStatus = $DiskDrive.Status
          PartitionIndex = $diskPartition.Index
          PartitionName = $diskPartition.Name
          PartitionSize = $diskPartition.Size
          PartitionSizeGB = [math]::Round($diskPartition.Size / (1024*1024*1024), 1)
          PartitionIsBoot = $diskPartition.BootPartition
        }
      }
    } else {
      New-Object -TypeName PSObject -Property @{
        DeviceId = $deviceId
        LUN = $DiskDrive.SCSILogicalUnit
        SCSIBus = $DiskDrive.SCSIBus
        SCSIPort = $DiskDrive.SCSIPort
        SCSITargetId = $DiskDrive.SCSITargetId
        SCSILogicalUnit = $DiskDrive.SCSILogicalUnit
        DiskIndex = $DiskDrive.Index
        DiskPartitions = $DiskDrive.Partitions
        DiskInterfaceType = $DiskDrive.InterfaceType
        DiskSize = $DiskDrive.Size
        DiskSizeGB = [math]::Round($DiskDrive.Size / (1024*1024*1024), 1)
        DiskStatus = $DiskDrive.Status
        PartitionIndex = $null
        PartitionName = $null
        PartitionSize = $null
        PartitionSizeGB = $null
        PartitionIsBoot = $null
      }
    }
    $logicalDisk = $null
    $logicalDiskToPartitionMapping = $null
    $diskDriveToDiskPartitionMapping = $null
    $deviceId = $null
    $diskPartition = $null
  }
}

$list | Format-Table DiskIndex, DeviceId, LUN, DiskPartitions, DiskInterfaceType, DiskSizeGB, SCSIBus, SCSIPort,
  SCSITargetId, SCSILogicalUnit, PartitionName, PartitionSizeGB




#=================================================================================
# The following is a simple script to list all volumes with their drive letter, label,
# filesystem, size, free space, health status and drive type. It's not currently used
# in the main script above, but it may be useful for quick checks or future enhancements.
#=================================================================================
Get-Volume |
  Select-Object @{N='DriveLetter';E={$_.DriveLetter}},
                @{N='Label';E={$_.FileSystemLabel}},
                @{N='FileSystem';E={$_.FileSystem}},
                @{N='SizeGB';E={[math]::Round($_.Size/1GB, 2)}},
                @{N='FreeGB';E={[math]::Round($_.SizeRemaining/1GB, 2)}},
                @{N='FreePercent';E={if ($_.Size -gt 0) { [math]::Round(($_.SizeRemaining/$_.Size)*100, 1) } else { 'N/A' }}},
                @{N='HealthStatus';E={$_.HealthStatus}},
                @{N='DriveType';E={$_.DriveType}} |
  Sort-Object DriveLetter |
  Format-Table -AutoSize


#=================================================================================
# Another example of how to correlate partitions to volumes and get detailed information
# about each partition, including the drive letter, label, filesystem, size and free space.
#=================================================================================
Get-Partition |
  ForEach-Object {
    $part = $_
    $vol = $part | Get-Volume -ErrorAction SilentlyContinue
    [PSCustomObject]@{
      DiskNumber   = $part.DiskNumber
      PartitionNum = $part.PartitionNumber
      DriveLetter  = $part.DriveLetter
      Label        = $vol.FileSystemLabel
      SizeGB       = [math]::Round($part.Size/1GB, 2)
      FreeGB       = if ($vol) { [math]::Round($vol.SizeRemaining/1GB, 2) } else { 'N/A' }
      FileSystem   = $vol.FileSystem
      HealthStatus = $vol.HealthStatus
    }
  } |
  Sort-Object DiskNumber, PartitionNum |
  Format-Table -AutoSize


  # Show uninitialized / unpartitioned disks
Get-Disk | Where-Object PartitionStyle -eq 'RAW' |
  Select-Object Number, FriendlyName,
                @{N='SizeGB';E={[math]::Round($_.Size/1GB, 2)}},
                PartitionStyle, OperationalStatus |
  Format-Table -AutoSize

# Show uninitialized / unpartitioned disks with SCSI info from WMI to correlate to Azure LUN numbers
$wmiDisks = Get-CimInstance Win32_DiskDrive
Get-Disk | Where-Object PartitionStyle -eq 'RAW' | ForEach-Object {
    $disk = $_
    $wmi = $wmiDisks | Where-Object { [int]$_.Index -eq [int]$disk.Number }
    [PSCustomObject]@{
        DiskNumber     = $disk.Number
        AzureLUN       = $wmi.SCSILogicalUnit
        SizeGB         = [math]::Round($disk.Size/1GB, 2)
        PartitionStyle = $disk.PartitionStyle
        FriendlyName   = $disk.FriendlyName
        OperationalStatus = $disk.OperationalStatus
    }
} | Sort-Object AzureLUN | Format-Table -AutoSize